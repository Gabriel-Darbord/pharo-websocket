# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Peers that want to harm. docs/limits.md has the limits that they must not break.

    uv run --script hostile.py clients PORT PID   against the server of Pharo, process PID
    uv run --script hostile.py server             for WebSocketHostileServers

They speak in raw bytes, because no library would send this.
"""

import base64
import hashlib
import socket
import struct
import subprocess
import sys
import threading
import time
import zlib

KEY = "dGhlIHNhbXBsZSBub25jZQ=="
DEFLATE = "Sec-WebSocket-Extensions: permessage-deflate\r\n"
GIGABYTE = 1 << 30
MEGABYTE = 1 << 20

# How far the memory of the server may grow, for one peer that sends too much. A message
# may have 16 MB, and its text is there as bytes and as a string.
MEMORY = 150 * MEGABYTE


def frame(opcode, payload, fin=True, compressed=False, masked=True, length=None):
    """length is what the frame announces, when that is a lie."""
    length = len(payload) if length is None else length
    head = bytes([fin << 7 | compressed << 6 | opcode])
    mask_bit = masked << 7
    if length < 126:
        head += bytes([mask_bit | length])
    elif length < 1 << 16:
        head += struct.pack("!BH", mask_bit | 126, length)
    else:
        head += struct.pack("!BQ", mask_bit | 127, length)
    return head + (b"\0\0\0\0" if masked else b"") + payload  # A mask of zeros changes nothing.


CLOSE = frame(8, struct.pack("!H", 1000))


def bomb():
    """A message of about 1 MB that becomes 1 GB."""
    deflate = zlib.compressobj(9, zlib.DEFLATED, -15)
    zeros = bytes(MEGABYTE)
    data = b"".join(deflate.compress(zeros) for _ in range(GIGABYTE // MEGABYTE))
    return (data + deflate.flush(zlib.Z_SYNC_FLUSH))[:-4]


def empty_dynamic_blocks():
    """Compressed data that gives nothing, with new tables for each block. Eight blocks fill whole bytes."""
    lengths = [0, 0, 1] + [0] * 14 + [1]  # In the order of RFC 1951: 18 repeats a zero, 1 is a length of 1.
    fields = [(0, 1), (2, 2), (0, 5), (0, 5), (len(lengths) - 4, 4)] + [(length, 3) for length in lengths]
    # The byte 0 and the end of the block have codes, the 255 between them have none, and one distance has.
    fields += [(0, 1), (1, 1), (127, 7), (1, 1), (106, 7), (0, 1), (0, 1), (1, 1)]
    bits = "".join(format(value, f"0{count}b")[::-1] for value, count in fields) * 8
    return bytes(int(bits[i : i + 8][::-1], 2) for i in range(0, len(bits), 8))


def read_head(peer):
    head = b""
    while not head.endswith(b"\r\n\r\n"):
        byte = peer.recv(1)
        if not byte:
            raise ConnectionError(f"closed in the handshake: {head!r}")
        head += byte
    return head.decode()


def read_exactly(peer, count):
    data = b""
    while len(data) < count:
        more = peer.recv(count - len(data))
        if not more:
            raise ConnectionError("closed without a close frame")
        data += more
    return data


def close_code(peer):
    """Read until the close frame, and answer its code."""
    while True:
        first, second = read_exactly(peer, 2)
        length = second & 127
        if length == 126:
            length = struct.unpack("!H", read_exactly(peer, 2))[0]
        elif length == 127:
            length = struct.unpack("!Q", read_exactly(peer, 8))[0]
        if second & 128:
            read_exactly(peer, 4)
        payload = read_exactly(peer, length)
        if first & 15 == 8:
            return struct.unpack("!H", payload[:2])[0]


def wait_for_end(peer):
    """Read until the other side has closed the network connection."""
    try:
        while peer.recv(65536):
            pass
    except ConnectionError:
        pass


def send_endlessly(peer, data):
    """Until the other side has had enough."""
    try:
        while True:
            peer.sendall(data)
    except OSError:
        pass


# --- As clients


class Clients:
    def __init__(self, port, pid):
        self.port, self.pid = port, pid
        self.failures = []

    def open(self, extensions="", path="echo"):
        peer = socket.create_connection(("127.0.0.1", self.port), timeout=120)
        peer.sendall(
            f"GET /{path} HTTP/1.1\r\nHost: 127.0.0.1:{self.port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            f"Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: {KEY}\r\n{extensions}\r\n".encode()
        )
        if " 101 " not in read_head(peer):
            raise ConnectionError("no handshake")
        return peer

    def memory(self):
        return int(subprocess.check_output(["ps", "-o", "rss=", "-p", str(self.pid)])) * 1024

    def expect(self, name, is_right, text):
        print(f"{name}: {text}" + ("" if is_right else "   WRONG"), flush=True)
        if not is_right:
            self.failures.append(name)

    def check_memory(self, name, attack, code, seconds):
        """An attack that sends too much has to end with this code, in time, and in little memory."""
        before = highest = self.memory()
        done = threading.Event()

        def watch():
            nonlocal highest
            while not done.wait(0.02):
                highest = max(highest, self.memory())

        watcher = threading.Thread(target=watch)
        watcher.start()
        start = time.monotonic()
        try:
            got = attack()
        except OSError as error:
            got = repr(error)
        took = time.monotonic() - start
        done.set()
        watcher.join()
        growth = highest - before
        self.expect(
            name,
            got == code and took < seconds and growth < MEMORY,
            f"{got} after {took:.1f} s, memory grew by {growth // MEGABYTE} MB",
        )

    def bomb(self):
        peer = self.open(DEFLATE)
        peer.sendall(frame(1, BOMB, compressed=True))
        return close_code(peer)

    def fragmented_bomb(self):
        peer = self.open(DEFLATE)
        parts = [BOMB[i : i + 1000] for i in range(0, len(BOMB), 1000)]
        data = b"".join(
            frame(0 if i else 1, part, fin=i == len(parts) - 1, compressed=i == 0) for i, part in enumerate(parts)
        )
        threading.Thread(target=lambda: suppress(peer.sendall, data), daemon=True).start()
        return close_code(peer)

    def announce(self, length):
        peer = self.open()
        peer.sendall(frame(2, b"only this", length=length))
        threading.Thread(target=send_endlessly, args=(peer, bytes(MEGABYTE)), daemon=True).start()
        return close_code(peer)

    def fragments(self, size):
        peer = self.open()
        peer.sendall(frame(2, b"first", fin=False))
        data = frame(0, bytes(size), fin=False) * (MEGABYTE // (size + 6))
        threading.Thread(target=send_endlessly, args=(peer, data), daemon=True).start()
        return close_code(peer)

    def empty_fragments(self):
        """These need no memory, so the limit of a message does not end them."""
        peer = self.open()
        peer.sendall(frame(1, b"a", fin=False))
        threading.Thread(target=send_endlessly, args=(peer, frame(0, b"", fin=False) * 1000), daemon=True).start()
        return close_code(peer)

    def empty_blocks(self, block):
        """These have bytes, but nothing comes out of them."""
        peer = self.open(DEFLATE)
        peer.sendall(frame(1, block, fin=False, compressed=True))
        data = frame(0, block * (60000 // len(block)), fin=False)
        threading.Thread(target=send_endlessly, args=(peer, data), daemon=True).start()
        return close_code(peer)

    def talks_to_the_deaf(self, last_words):
        """More messages than may wait, to a server that receives none. So nobody there sees what comes after them."""
        peer = self.open(path="deaf")
        peer.sendall(frame(1, b"a") * 5000)
        last_words(peer)
        wait_for_end(peer)

    def never_reads(self):
        peer = self.open()
        peer.settimeout(None)
        send_endlessly(peer, frame(2, bytes(100000)))

    def never_closes(self):
        peer = self.open()
        peer.sendall(frame(3, b""))  # There is no opcode 3, so the server closes.
        wait_for_end(peer)

    def answers_no_ping(self):
        wait_for_end(self.open())

    def stops_in_a_frame(self):
        peer = self.open()
        peer.sendall(frame(1, b"half", length=(1 << 63) - 1))
        wait_for_end(peer)

    def check_time(self, name, attack, seconds):
        start = time.monotonic()
        try:
            attack()
            took = time.monotonic() - start
            self.expect(name, took < seconds, f"the server ended the connection after {took:.1f} s")
        except OSError as error:
            self.expect(name, False, repr(error))

    def run(self):
        self.check_memory("1 MB that becomes 1 GB", self.bomb, 1009, 10)
        self.check_memory("the same in fragments", self.fragmented_bomb, 1009, 10)
        self.check_memory("a frame of 2^63 bytes", lambda: self.announce(1 << 63), 1002, 2)
        self.check_memory("a frame of 2^63 - 1 bytes", lambda: self.announce((1 << 63) - 1), 1009, 10)
        self.check_memory("endless fragments of 1000 bytes", lambda: self.fragments(1000), 1009, 20)
        self.check_memory("endless fragments of 1 byte", lambda: self.fragments(1), 1009, 300)
        self.check_memory("endless empty fragments", self.empty_fragments, 1008, 10)
        self.check_memory("endless empty blocks", lambda: self.empty_blocks(b"\0\0\0\xff\xff"), 1008, 10)
        self.check_memory("the same with tables", lambda: self.empty_blocks(empty_dynamic_blocks()), 1008, 10)

        # These at the same time, and a good client beside them.
        before = highest = self.memory()
        attacks = [
            ("never reads", self.never_reads, 45),
            ("never closes", self.never_closes, 8),
            ("answers no ping", self.answers_no_ping, 45),
            ("stops in the middle of a frame", self.stops_in_a_frame, 45),
            ("sends what nobody receives", lambda: self.talks_to_the_deaf(lambda peer: None), 45),
            ("the same, and a close frame", lambda: self.talks_to_the_deaf(lambda peer: peer.sendall(CLOSE)), 45),
            ("the same, and is gone", lambda: self.talks_to_the_deaf(lambda peer: peer.shutdown(socket.SHUT_WR)), 45),
        ]
        threads = [threading.Thread(target=self.check_time, args=attack) for attack in attacks]
        for thread in threads:
            thread.start()
        good, slowest = self.open(), 0
        while any(thread.is_alive() for thread in threads):
            start = time.monotonic()
            good.sendall(frame(1, b"ok"))
            answer = read_exactly(good, 4)
            while answer == b"\x89\x04" + answer[2:]:  # A ping comes in between, which wants its answer.
                good.sendall(frame(10, answer[2:] + read_exactly(good, 2)))
                answer = read_exactly(good, 4)
            slowest = max(slowest, time.monotonic() - start)
            if answer != b"\x81\x02ok":
                self.expect("a good client meanwhile", False, repr(answer))
                break
            highest = max(highest, self.memory())
            time.sleep(0.05)
        growth = highest - before
        self.expect(
            "a good client meanwhile",
            slowest < 2 and growth < MEMORY,
            f"waited {slowest * 1000:.0f} ms at most, memory grew by {growth // MEGABYTE} MB",
        )
        if self.failures:
            sys.exit("Wrong: " + ", ".join(self.failures))


def suppress(action, *arguments):
    try:
        action(*arguments)
    except OSError:
        pass


# --- As a server


def serve_one(peer):
    head = read_head(peer)
    path = head.split(" ")[1]
    key = next(line.split(": ", 1)[1] for line in head.split("\r\n") if line.lower().startswith("sec-websocket-key"))
    accept = base64.b64encode(hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
    if path == "/endless-head":
        peer.sendall(b"HTTP/1.1 101 Switching Protocols\r\n")
        send_endlessly(peer, b"X-More: and more\r\n" * 1000)
        return
    extensions = DEFLATE if path == "/bomb" else ""
    peer.sendall(
        "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
        f"{extensions}Sec-WebSocket-Accept: {accept}\r\n\r\n".encode()
    )
    if path == "/bomb":
        peer.sendall(frame(1, BOMB, compressed=True, masked=False))
    elif path == "/huge":
        peer.sendall(frame(2, b"only this", masked=False, length=(1 << 63) - 1))
    elif path == "/wrong-length":
        peer.sendall(frame(2, b"only this", masked=False, length=1 << 63))
    elif path == "/fragments":
        peer.sendall(frame(2, b"first", fin=False, masked=False))
        send_endlessly(peer, frame(0, bytes(1000), fin=False, masked=False) * 1000)
    elif path in ("/never-reads", "/no-pong"):
        time.sleep(600)
    wait_for_end(peer)  # /never-closes only reads.


def run_server():
    listener = socket.create_server(("127.0.0.1", 0), backlog=20)
    print(f"listening plain={listener.getsockname()[1]}", flush=True)
    while True:
        peer, _ = listener.accept()
        threading.Thread(target=suppress, args=(serve_one, peer), daemon=True).start()


if __name__ == "__main__":
    BOMB = bomb()
    if sys.argv[1] == "clients":
        Clients(int(sys.argv[2]), int(sys.argv[3])).run()
    else:
        run_server()
