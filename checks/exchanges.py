# /// script
# requires-python = ">=3.11"
# dependencies = ["websockets==17.4"]
# ///
"""Random exchanges with websockets on one side and Pharo on the other.

    uv run --script exchanges.py client SEED FIRST LAST PORT,PORT,...
    uv run --script exchanges.py server

docs/checks.md says what an exchange is. The plan of an exchange comes out of its random
numbers. WebSocketExchangePlan and exchanges.mjs read the same numbers in the same order.
https://github.com/python-websockets/websockets
"""

import asyncio
import logging
import sys
from types import SimpleNamespace
from urllib.parse import parse_qs, urlsplit

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed
from websockets.extensions.permessage_deflate import (
    ClientPerMessageDeflateFactory,
    ServerPerMessageDeflateFactory,
)

HALF = 131072
SIZES = [0, 1, 125, 126, 127, 65535, 65536]
CODES = [1000, 1001, 1003, 1008, 1011, 3000, 4999]
REASONS = ["", "Enough", "é" * 61]

# Whether the server keeps its window, whether the client does, and the size of both.
MODES = [
    None,
    (True, True, 15, 15),
    (False, True, 15, 15),
    (True, False, 15, 15),
    (True, True, 9, 15),
    (True, True, 15, 9),
    (True, True, 9, 12),
    (False, False, 9, 9),
]


class Random:
    def __init__(self, seed, index):
        self.state = (seed * 1000003 + index * 7919 + 12345) & 0xFFFFFFFF or 1
        for _ in range(8):
            self.next()

    def next(self):
        x = self.state
        x ^= (x << 13) & 0xFFFFFFFF
        x ^= x >> 17
        x ^= (x << 5) & 0xFFFFFFFF
        self.state = x
        return x

    def pick(self, n):
        return self.next() % n


def character_for(n):
    if n < 52:
        return chr(97 + n % 26)
    if n < 56:
        return " "
    if n < 60:
        return "é"
    if n < 62:
        return "€"
    return "\U0001f600" if n == 62 else "\n"


class Pool:
    def __init__(self, seed):
        random = Random(seed, 0)
        data, text = bytearray(), []
        for _ in range(HALF):
            data.append(random.pick(256))
            text.append(character_for(random.pick(64)))
        for _ in range(HALF):
            data.append(97 + random.pick(4))
            text.append(chr(97 + random.pick(3)))
        self.data, self.text = bytes(data), "".join(text)


def read_message(random, pool):
    is_text = random.pick(2) == 1
    choice = random.pick(16)
    if choice < 7:
        size = SIZES[choice]
    else:
        size = random.pick(200000 if choice == 7 else 200 if choice < 12 else 4000)
    if is_text and 2 <= choice <= 6:
        start = HALF + random.pick(65536)
    else:
        start = random.pick(2 * HALF - size)
    contents = (pool.text if is_text else pool.data)[start : start + size]
    fragments = 1 + random.pick(5) if random.pick(4) == 0 else 1
    parts = [contents[size * i // fragments : size * (i + 1) // fragments] for i in range(fragments)]
    return SimpleNamespace(contents=contents, parts=parts, is_after_ping=random.pick(8) == 0)


def read_messages(random, pool):
    return [read_message(random, pool) for _ in range(random.pick(7))]


pools = {}


def plan_of(seed, index):
    pool = pools.get(seed) or pools.setdefault(seed, Pool(seed))
    random = Random(seed, index + 1)
    plan = SimpleNamespace(server_mode=random.pick(len(MODES)), client_mode=random.pick(len(MODES)))
    plan.client_messages = read_messages(random, pool)
    plan.server_messages = read_messages(random, pool)
    plan.is_closed_by_client = random.pick(2) == 0
    plan.is_abort = random.pick(8) == 0
    closing, other = plan.client_messages, plan.server_messages
    if not plan.is_closed_by_client:
        closing, other = other, closing
    plan.sent_before = random.pick(len(closing) + 1)
    plan.received_before = random.pick(len(other) + 1)
    plan.code = CODES[random.pick(7)]
    plan.reason = REASONS[random.pick(3)]
    return plan


async def exchange(plan, connection, is_client):
    """Do one side of an exchange, and answer what was wrong, or None."""
    is_ending = plan.is_closed_by_client == is_client
    sent = plan.client_messages if is_client else plan.server_messages
    expected = plan.server_messages if is_client else plan.client_messages
    problems = []
    count = 0
    enough = asyncio.Event()

    def expect(wanted, got, what):
        if wanted != got:
            problems.append(f"{what} {got!r} in place of {wanted!r}")

    async def receive():
        nonlocal count
        if plan.received_before == 0:
            enough.set()
        try:
            while True:
                message = await connection.recv()
                if count >= len(expected):
                    problems.append("too many messages")
                elif message != expected[count].contents:
                    problems.append(f"message {count + 1} is another one")
                count += 1
                if count == plan.received_before:
                    enough.set()
        except ConnectionClosed:
            enough.set()

    async def send():
        try:
            for message in sent[: plan.sent_before] if is_ending else sent:
                if message.is_after_ping:
                    (await connection.ping()).add_done_callback(lambda pong: pong.exception())
                await connection.send(message.parts if len(message.parts) > 1 else message.contents)
        except ConnectionClosed as closed:
            if is_ending:
                problems.append(f"closed while sending: {closed}")
        if is_ending:
            await enough.wait()
            if plan.is_abort:
                connection.transport.abort()
            else:
                await connection.close(plan.code, plan.reason)

    await asyncio.gather(receive(), send())
    await connection.wait_closed()
    if plan.is_abort:
        if not is_ending:
            expect(1006, connection.close_code, "code")
    else:
        expect(plan.code, connection.close_code, "code")
        if not is_ending:
            expect(plan.sent_before, count, "number of messages")
            expect(plan.reason, connection.close_reason, "reason")
    return problems[0] if problems else None


def extensions(mode, factory, client_bits):
    """client_bits is what stands for a window of the client that nobody limits."""
    if MODES[mode] is None:
        return None
    server, client, server_window, client_window = MODES[mode]
    return [
        factory(
            server_no_context_takeover=not server,
            client_no_context_takeover=not client,
            server_max_window_bits=server_window if server_window < 15 else None,
            client_max_window_bits=client_window if client_window < 15 else client_bits,
        )
    ]


# compression=None switches off what the library would add on its own.
COMMON = {"compression": None, "max_size": 1 << 24, "ping_interval": None}


async def run_client(seed, first, last, ports):
    problems = []
    compressed = 0
    indices = iter(range(first, last + 1))

    async def work():
        nonlocal compressed
        for index in indices:
            plan = plan_of(seed, index)
            url = f"ws://127.0.0.1:{ports[plan.server_mode]}/exchange?seed={seed}&index={index}"
            try:
                connection = await connect(
                    url, extensions=extensions(plan.client_mode, ClientPerMessageDeflateFactory, True), **COMMON
                )
                compressed += bool(connection.protocol.extensions)
                problem = await exchange(plan, connection, True)
            except Exception as error:  # Whatever it is, it belongs into the report.
                problem = repr(error)
            if problem:
                problems.append(f"{index}, client: {problem}")

    await asyncio.gather(*(work() for _ in range(8)))
    async with connect(f"ws://127.0.0.1:{ports[0]}/report") as connection:
        report = await connection.recv()
    if report != "ok":
        problems.extend(report.split("\n"))
    count = last - first + 1
    if problems:
        sys.exit(f"{len(problems)} problems in {count} exchanges:\n" + "\n".join(problems[:20]))
    print(f"{count} exchanges with websockets as the client, {compressed} of them compressed")


async def run_server():
    problems = []

    async def handle(connection):
        url = urlsplit(connection.request.path)
        if url.path == "/report":
            await connection.send("\n".join(problems) or "ok")
            problems.clear()
            return
        query = parse_qs(url.query)
        index = int(query["index"][0])
        problem = await exchange(plan_of(int(query["seed"][0]), index), connection, False)
        if problem:
            problems.append(f"{index}, server: {problem}")

    servers = [
        await serve(handle, "127.0.0.1", 0, extensions=extensions(mode, ServerPerMessageDeflateFactory, None), **COMMON)
        for mode in range(len(MODES))
    ]
    ports = [str(server.sockets[0].getsockname()[1]) for server in servers]
    print("listening modes=" + ",".join(ports), flush=True)
    await asyncio.Future()


if __name__ == "__main__":
    logging.getLogger("websockets").addHandler(logging.NullHandler())
    if sys.argv[1] == "client":
        seed, first, last = map(int, sys.argv[2:5])
        asyncio.run(run_client(seed, first, last, sys.argv[5].split(",")))
    else:
        asyncio.run(run_server())
