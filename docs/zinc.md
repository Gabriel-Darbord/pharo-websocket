# Zinc's WebSockets and these

[Zinc](https://github.com/svenvc/zinc) is the HTTP library of Pharo. Its package
`Zinc-WebSocket-Core` has WebSockets.

## When they are enough

For small messages between programs that you trust, over a network that you know, and
when a lost connection does no harm. They have been in use for years, and they are a
small amount of code.

| | `ZnWebSocket` | This library |
| --- | --- | --- |
| Compression | no | yes |
| Limit on a message | no | yes, see [Limits](limits.md) |
| Errors of the protocol | some are not seen, and the peer gets no code | the connection closes with the code of the standard |
| UTF-8 in fragments | checked at the end | checked while it arrives |
| Several processes that send | their frames can mix | one queue |
| A peer that does not read | the sender waits, and answers no ping meanwhile | `send:` waits, `trySend:` does not, and the pings go on |
| A peer that is gone | gets pings, but nobody looks for the answers | found after 40 seconds, or as you say |
| Messages larger than memory | no | as streams |
| Pages of other sites | not checked | refused, unless you allow them |
| Certificate of the server | not checked | checked |

## The report of Autobahn

The [Autobahn Testsuite](https://github.com/crossbario/autobahn-testsuite) plays a
client or a server that does right and wrong things, and looks at what the other side
does. Version 25.10.1 has 517 cases. Both libraries ran all of them in both roles.
Zinc's was at commit `fb114d59`, and had the same result as a client and as a server.

| Cases | About | How many | Pass with Zinc's | Pass with this one |
| --- | --- | --- | --- | --- |
| 1 | sizes of messages | 16 | 16 | 16 |
| 2 | pings and pongs | 11 | 10 | 11 |
| 3 | reserved bits | 7 | 0 | 7 |
| 4 | reserved kinds of frames | 10 | 0 | 10 |
| 5 | fragments | 20 | 14 | 20 |
| 6 | UTF-8 | 145 | 140 | 145 |
| 7 | closing | 37 | 34 and 3 without a judgement | 34 and 3 without a judgement |
| 9 | large messages | 54 | 54 | 54 |
| 10 | a message in many pieces | 1 | 1 | 1 |
| 12 | compression | 90 | 0 | 90 |
| 13 | parameters of the compression | 126 | 0 | 126 |
| | | **517** | **269** | **514** |

In 216 of the cases that do not pass with Zinc's, it has no compression to test. 25
fail: it takes the reserved bits as a part of the kind of a frame, and accepts
fragments that belong to no message and control frames that are too long. Four are
"non-strict", because it checks the UTF-8 of a message only when all of it is there.

### The cases without a judgement

Autobahn calls three cases "informational". The standard leaves open what happens in
them, so there is nothing to pass:

- **7.1.6**: a large message, then a close frame, then a ping. Whether the message
  still comes back depends on who is faster. RFC 6455, section 1.4: "After sending a
  control frame indicating the connection should be closed, a peer does not send any
  further data".
- **7.13.1 and 7.13.2**: a close frame with the code 5000 or 65536. RFC 6455, section
  5.5.1, says that the code is one "defined in Section 7.4", which defines none above
  4999.

### Cases that can be non-strict

In ten cases, a good message and a fault arrive together: 3.2, 3.3, 3.4, 4.1.3, 4.1.4,
4.1.5, 4.2.3, 4.2.4, 4.2.5 and 5.15. Autobahn wants the answer to the message, then
the end of the connection, and calls it "non-strict" when the answer is missing. This
library lets your program answer first, so all ten pass. But a program that needs
longer for its answer is too late. RFC 6455, section 7.1.7, allows that: "An endpoint
MUST NOT continue to attempt to process data (including a responding Close frame) from
the remote endpoint after being instructed to _Fail the WebSocket Connection_."

The check in CI accepts "non-strict" for these ten only, and prints each one with
this sentence.

## Why the protocol is written anew

The report decided it. Zinc is good at HTTP and TLS, and this library uses it for
both: the request and the answer of the handshake are a `ZnRequest` and a
`ZnResponse`, and a handler is the delegate of a `ZnServer`.

For the messages, almost every method of `ZnWebSocketFrame` and `ZnWebSocket` would
have to change:

- A frame has to know its reserved bits, because compression uses one of them.
- A frame has to be checked before its payload is read. `readFrom:` reads all of it at
  once, so that a wrong length already costs the memory.
- UTF-8 and decompression work on the bytes while they arrive, over the borders of
  frames.
- One process has to write, so that pings, answers and messages of several processes
  do not mix, and so that somebody who sends can know how much waits.
- A socket has to be read and written at the same time. The virtual machine remembers
  one wait for each socket, and forgets the one before, so a plain `SocketStream` can
  stop for good when both directions are full.

Subclasses would have replaced all of that, and would break when Zinc changes. So the
package `WebSocket-Core` knows nothing of Zinc: it needs a connected socket. The package
`WebSocket-Zinc` has the handshake. Nothing in Zinc is changed. Both libraries can be
in one image, and talk to each other.
