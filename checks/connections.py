# /// script
# requires-python = ">=3.11"
# dependencies = ["websockets==17.4"]
# ///
"""Many connections to the server of Pharo at the same time, and what is left of them.

    uv run --script connections.py PORT CONNECTIONS SECONDS PID

Each connection sends a message about every ten seconds and waits for it to come back. A
tenth of them ends without a closing handshake.
"""

import asyncio
import json
import random
import subprocess
import sys
import time

from websockets.asyncio.client import connect

port, count, seconds, pid = map(int, sys.argv[1:])
url = f"ws://127.0.0.1:{port}"
slowest = 0


def memory():
    return int(subprocess.check_output(["ps", "-o", "rss=", "-p", str(pid)])) // 1024


async def state():
    async with connect(f"{url}/state") as connection:
        return json.loads(await connection.recv())


async def talk(connection, end, index):
    """Until the end, and answer how many messages came back."""
    global slowest
    random_numbers = random.Random(index)
    messages = 0
    while (left := end - time.monotonic()) > 0:
        await asyncio.sleep(min(left, random_numbers.uniform(5, 15)))
        message = f"{index}, {messages}: " + "text " * random_numbers.randrange(400)
        start = time.monotonic()
        await connection.send(message)
        if await asyncio.wait_for(connection.recv(), 60) != message:
            raise ValueError(f"connection {index} got another message")
        slowest = max(slowest, time.monotonic() - start)
        messages += 1
    return messages


async def main():
    before = await state()
    print(f"before: {before}, {memory()} MB")
    start = time.monotonic()
    at_once = asyncio.Semaphore(20)

    async def open_one():
        async with at_once:
            return await connect(f"{url}/echo", open_timeout=60, max_size=None)

    connections = await asyncio.gather(*(open_one() for _ in range(count)))
    print(f"{count} connections opened in {time.monotonic() - start:.1f} s")
    during = await state()
    print(f"open: {during}, {memory()} MB")
    if during["connections"] != before["connections"] + count:
        sys.exit("The server does not know all of them")
    end = time.monotonic() + seconds
    messages = sum(await asyncio.gather(*(talk(each, end, i) for i, each in enumerate(connections))))
    print(f"{messages} messages in {seconds} s, the slowest came back after {slowest:.2f} s, {memory()} MB")
    start = time.monotonic()

    async def close(index, connection):
        if index % 10 == 0:
            connection.transport.abort()
        await connection.close()
        await connection.wait_closed()
        if index % 10 and connection.close_code != 1000:
            sys.exit(f"Connection {index} closed with {connection.close_code}")

    await asyncio.gather(*(close(i, each) for i, each in enumerate(connections)))
    print(f"closed in {time.monotonic() - start:.1f} s")

    # The server needs a moment for those that were cut.
    for _ in range(30):
        after = await state()
        left = {key: after[key] - before[key] for key in ("connections", "sockets", "processes")}
        if not any(left.values()):
            break
        await asyncio.sleep(1)
    print(f"after: {after}, {memory()} MB")
    if any(left.values()):
        sys.exit(f"Something is left: {left}")
    if after["bytes"] - before["bytes"] > 50_000_000:
        sys.exit("Memory is left")


asyncio.run(main())
