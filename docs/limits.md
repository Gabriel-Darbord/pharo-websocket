# Limits

A server on a network has to live with peers that want to harm it, and with peers
that are gone. These are the limits of each connection. `WebSocketClient` and
`WebSocketHandler` have them in their `options`:

```smalltalk
handler options
	maximumMessageSize: 1024 * 1024;
	pingInterval: 60 seconds
```

| Option | At first | What it is |
| --- | --- | --- |
| `maximumMessageSize` | 16 MB | how much of the received messages may wait for your program, after decompression. A message that `receive` answers cannot be larger. |
| `maximumPendingBytes` | 1 MB | how much may wait to be sent. `send:` waits then. |
| `sendTimeout` | 30 seconds | how long the network may take for one frame, which has 64 KB at most |
| `closeTimeout` | 5 seconds | how long a closing connection waits for the other side |
| `pingInterval` | 20 seconds | after how much silence it sends a ping. `nil` never asks, and does not find a peer that vanished without closing its network connection. |
| `pingTimeout` | 20 seconds | how long the answer to a ping may take |
| `compressionThreshold` | 64 bytes | smaller messages are not compressed |

The handshake of a client has 30 seconds, see `timeout:`. The request that a server
gets is read by Zinc, with the limits of Zinc.

The options of a handler are for the connections that open after you changed them.

## What a stranger can do

| What the other side does | What happens |
| --- | --- |
| sends a message that is too large, in one frame or in many | code 1009, as soon as one byte too many has come |
| sends a small message that becomes a large one | the same. It is decompressed step by step, and what goes beyond the limit is never made. |
| announces a frame of 2^63 bytes or more | code 1002 at once, because no frame can be so large |
| announces a frame of almost 2^63 bytes | nothing is reserved for it. It ends as every message that is too large. |
| sends fragments without an end | the same, and code 1008 when more than 1024 of them in one message are empty |
| sends compressed fragments without an end that hold nothing | code 1008 after 64 KB that gave not one byte, or hardly any |
| sends thousands of small messages that you do not receive | after 4096 of them, the connection stops reading until you do, see [below](#when-you-do-not-receive) |
| sends pings and does not read the answers | after 100 waiting answers, the connection stops reading |
| does not read | `send:` waits, and the connection ends with 1006 after `sendTimeout` |
| goes away without a word, or sends half a frame and stops | 1006 after `pingInterval` and `pingTimeout` |
| does not answer when you close | the connection ends after `closeTimeout` |

### When you do not receive

When `maximumMessageSize` or 4096 messages wait for your program, the connection reads
no more. Then the other side has to wait. But the connection cannot see any more either
whether the other side is still there. So it ends with 1006 when your program takes
nothing for `pingInterval` and `pingTimeout` together. What has arrived in full can
still be received.

When your program works on one message for longer than that, while many others wait,
choose a longer `pingInterval`. With `nil`, the connection waits without an end, for a
peer that is gone too.

### Memory

A message waits as bytes, and becomes a string when you receive it. So a connection
can take a few times `maximumMessageSize` of memory for a moment. Choose this limit
by the size of your messages and the number of your connections.

[The check `hostile`](checks.md) does all this to a server and to a client. The
memory of the image may grow by 150 MB at most, with the limits above, and a client
that behaves is served meanwhile.

## What an open connection costs

- Two processes for a connection of a server, one that reads and one that runs your
  block. One for a connection of a client.
- Three semaphores of the virtual machine, which has a small table for them. A server
  that allows more connections than Zinc does by itself needs a larger one, or a peer
  can stop it: see [Many connections](server.md#many-connections).
- With compression, two windows of 32 KB at most, one for each direction, once there
  were messages in that direction. `serverKeepsWindow: false` and
  `clientKeepsWindow: false` save them.
- One engine that decompresses, about 115 KB, for a compressed message that has begun
  and has not ended. A peer can keep it as long as it sends a little now and then.

Nothing of a connection is left when it is closed. The check `connections` counts it.
