# Tests and checks

The tests need nothing but the image. The checks run the library against other
programs.

## Tests

Load the group `tests`, then run the package `WebSocket-Tests` in the test runner.
Most tests have the other side in memory, and send it bytes that no good program would
send. Others use a server in the same image.

## Checks

```sh
checks/run.sh                        # all of them, on Pharo 14
PHARO=130 checks/run.sh exchanges    # one of them, on Pharo 13
CASES='1.* 12.3.*' checks/run.sh autobahn-client
```

It runs on macOS and on Linux. The head of [the script](../checks/run.sh) says which
programs it needs and what can be set. It downloads the newest image of that Pharo,
loads this checkout, and starts the client and the server as two processes. It ends
with an error when one check fails, and then says where the logs are.

| Check | What it does |
| --- | --- |
| `autobahn-client` | runs the cases of Autobahn, which plays the server |
| `autobahn-server` | runs them again, and Autobahn plays the client |
| `exchanges` | random conversations with two other libraries |
| `hostile` | peers that want to harm, against the server and against the client |
| `connections` | 1000 connections to one server, open for ten minutes |
| `session` | saves, quits and starts an image with an open connection |
| `tls` | certificates that are good, and one that nobody has signed |
| `faults` | puts faults into the library, and looks whether the tests see them |

The versions of the other programs are pinned in the scripts. Nothing of them is in
this repository.

### Autobahn

The [Autobahn Testsuite](https://github.com/crossbario/autobahn-testsuite) runs in its
Docker image, which exists for amd64 only. On another processor it is slow, so choose a
few cases with `CASES`.

Autobahn keeps every message for its report, which takes gigabytes, so each group of cases
has an Autobahn of its own. A script reads the report. Every case that was asked for
has to be there, and to pass. [The report](zinc.md#the-report-of-autobahn) names the few
cases with another result, and the sentence of the standard for each.

### Exchanges

10,000 conversations, a quarter of them for each of these: [ws](https://github.com/websockets/ws)
for Node and [websockets](https://github.com/python-websockets/websockets) for Python, each as
the client and as the server.

The number of an exchange and `SEED` decide what happens in it. Both sides compute the
same plan from them, so each one knows what it has to receive:

- how the messages are compressed: not at all, or with one of seven choices of
  the four parameters on each side;
- the messages of both sides, texts and bytes, many with a size around 125, 126, 127,
  65,535 and 65,536 bytes, and in how many fragments they go;
- who closes, after which message, with which code and reason, or who cuts the
  connection.

Each side has to get the same messages in the same order, and the same code at the end.
A failure gives the number of the exchange. To replay one with the Python client,
load the group `checks` and run `WebSocketCheckServer run` in a headless image.
Copy the comma-separated ports after `modes=` into the shell variable `ports`.
For example, run exchange 4381 of seed 1 alone, then with seven other clients:

```sh
uv run --script checks/exchanges.py client 1 4381 4381 "$ports"
uv run --script checks/exchanges.py client 1 4378 4385 "$ports"
```

The last two numbers are the first and last exchange, both included. The plan
is the same each time. The order in which the two sides send frames can change.

### Hostile peers

They do what the table of [Limits](limits.md#what-a-stranger-can-do) says. Every
connection has to end with the right code, in time, and the memory of the image may
grow by 150 MB at most. A client that behaves talks to the server meanwhile.

### Connections

Each of 1000 connections sends a message about every ten seconds and waits for it to
come back. Then all close, and one of ten goes away without a word. After that, the
image must have as many processes, sockets and connections as before, and its memory
must come back.

### Planted faults

Tests are only worth something when they see a fault. This check changes one method at
a time: the mask begins anew in the middle of a payload, the check of UTF-8 forgets what
the last fragment ended with, a character may end with its fragment, or the window of
the compression is kept or cleared against what was agreed. For each fault, a test has
to fail.

## In CI

Every pull request runs the tests and all checks, on Linux, with Pharo 13 and 14.
Autobahn runs all its cases for both roles, in several jobs. The connections stay open
for one minute there. Pharo 15 is still in development, so its jobs may fail.
