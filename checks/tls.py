# /// script
# requires-python = ">=3.11"
# dependencies = ["websockets==17.4"]
# ///
"""TLS with websockets on the other side.

uv run --script tls.py server FILE         an echo server with this certificate and key
uv run --script tls.py client PORT FILE    asks the server of Pharo, and trusts this certificate
"""

import asyncio
import os
import ssl
import sys

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve


async def run_server(path):
    async def echo(connection):
        async for message in connection:
            await connection.send(message)

    context = ssl.create_default_context(ssl.Purpose.CLIENT_AUTH)
    context.load_cert_chain(path)
    server = await serve(echo, "127.0.0.1", 0, ssl=context, max_size=None)
    print(f"listening tls={server.sockets[0].getsockname()[1]}", flush=True)
    await asyncio.Future()


async def run_client(port, path):
    context = ssl.create_default_context(cafile=path)
    async with connect(f"wss://localhost:{port}/echo", ssl=context, max_size=None) as connection:
        for message in ["Hello", "é" * 100_000, os.urandom(1_000_000)]:
            await connection.send(message)
            if await connection.recv() != message:
                sys.exit("Another message came back")
        await connection.close()
        print(f"The server of Pharo with TLS: 3 messages came back, closed with {connection.close_code}")


asyncio.run(run_server(sys.argv[2]) if sys.argv[1] == "server" else run_client(*sys.argv[2:]))
