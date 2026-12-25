# Compression

Both sides compress when both can: the client offers it, and the server agrees. All
browsers do. `socket isCompressed` tells whether they agreed.

Messages with fewer bytes than `compressionThreshold` of the
[options](limits.md) are sent as they are, because they would hardly become smaller.

`compression: nil` turns it off, for a `WebSocketClient` or a `WebSocketHandler`.

## The four parameters

The extension is `permessage-deflate`, [RFC 7692](https://www.rfc-editor.org/rfc/rfc7692).
A message can refer to what the messages before it had in common with it, as far as
the window goes. That makes small messages much smaller. The price is memory for the
window, on both sides, as long as the connection is open.

```smalltalk
client compression: (WebSocketDeflateParameters new
	serverKeepsWindow: false;
	clientWindowBits: 10;
	yourself)
```

| Message | Name in the RFC | Meaning |
| --- | --- | --- |
| `serverKeepsWindow: false` | `server_no_context_takeover` | the server forgets the earlier messages |
| `clientKeepsWindow: false` | `client_no_context_takeover` | the client forgets them |
| `serverWindowBits:` | `server_max_window_bits` | how far back the server refers, as a power of two from 8 to 15 |
| `clientWindowBits:` | `client_max_window_bits` | how far back the client refers |

At first both sides keep their window, and its size is 15 bits, which is 32 KB. Both
the client and the server can ask for less, and the stricter wish decides.

A client may only be told to use a smaller window when it has offered to. When it has
not, a handler with `clientWindowBits:` below 15 agrees to nothing, and the messages
are not compressed.

## Memory

An engine that compresses needs several hundred kilobytes. All connections share a
few of them, so a connection that has nothing to send only keeps its window.
[Limits](limits.md#what-an-open-connection-costs) counts it.

## Secrets

When a message has a secret together with text that a stranger can choose, its
compressed size tells something about the secret. This attack is known as CRIME. Send
the secret in a message of its own, with `serverKeepsWindow: false`, or turn
compression off.
