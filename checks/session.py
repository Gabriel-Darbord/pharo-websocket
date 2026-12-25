# /// script
# requires-python = ">=3.11"
# dependencies = ["websockets==17.4"]
# ///
"""The other side of an image that is saved, closed and started again.

    uv run --script session.py             an echo server that remembers how connections ended
    uv run --script session.py seen PORT   asks it

See WebSocketSessionCheck.
"""

import asyncio
import sys
from contextlib import suppress

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed


async def run_server():
    ends = []

    async def handle(connection):
        if connection.request.path == "/seen":
            await connection.send("\n".join(ends))
            return
        with suppress(ConnectionClosed):
            async for message in connection:
                await connection.send(message)
        ends.append(f"{connection.close_code} {connection.close_reason}")

    server = await serve(handle, "127.0.0.1", 0)
    print(f"listening plain={server.sockets[0].getsockname()[1]}", flush=True)
    await asyncio.Future()


async def ask(port):
    async with connect(f"ws://127.0.0.1:{port}/seen") as connection:
        ends = (await connection.recv()).split("\n")
    print(f"The other side saw: {ends}")
    if ends != ["1001 This side stops", "1000 "]:
        sys.exit("It should have seen a 1001 when the image quit, and a 1000 after the start")


asyncio.run(ask(sys.argv[2]) if sys.argv[1:2] == ["seen"] else run_server())
