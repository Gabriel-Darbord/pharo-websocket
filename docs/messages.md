# Messages

A `WebSocket` is the same on both sides. `WebSocketClient` opens one, and
`WebSocketHandler` gives one to its block.

A message is a text, which is a `String`, or binary, which is a `ByteArray`. It
arrives whole and in order, or the connection ends.

## Sending

| Message | What it does |
| --- | --- |
| `send:` | takes a string or a byte array |
| `sendText:`, `sendBinary:` | the same, for one kind only |
| `trySend:` | answers `false` instead of waiting, and then sends nothing |
| `flush` | waits until the network has taken everything |
| `pendingBytes` | how much waits to be sent |

`send:` comes back when the message is in the queue. When the other side reads
slowly, the queue fills, and `send:` waits until there is room. So a program cannot
fill the memory with messages that nobody reads. `trySend:` is for one who sends the
same to many, and cannot wait for the slowest.

## Receiving

| Message | What it does |
| --- | --- |
| `receive` | waits for the next message |
| `receiveWithin: 5 seconds` | the same, but signals `WebSocketTimeout` after that time. The connection stays open. |
| `messagesDo:` | gives each message to a block, until the connection closes |
| `receiveStream` | answers the next message as a stream, while it arrives |

`receive` signals `WebSocketClosed` when the connection is closed and no message is
left. `messagesDo:` just ends. `closeCode` and `closeReason` then say why.

## Messages larger than memory

The stream of `receiveStream` reads a message while it arrives. The message can be
larger than the [limit](limits.md) for others, because only a part of it is in
memory:

```smalltalk
stream := socket receiveStream.
stream isText.
[ stream atEnd ] whileFalse: [ file nextPutAll: stream nextChunk ]
```

`next`, `next:` and `upToEnd` are there too. When the connection ends in the middle,
the stream signals `WebSocketClosed`. To have a limit of your own, with a code of
your own, ask for one element more than you accept, and close when it comes.

`sendTextDo:` and `sendBinaryDo:` write a message piece by piece:

```smalltalk
socket sendTextDo: [ :stream |
	1 to: 1000000 do: [ :each | stream << each asString << ' ' ] ]
```

Messages that other processes send meanwhile come after it. `flush` on the stream
sends what is there. When the block fails, the connection closes, because the other
side already has the beginning.

## Several processes

All these messages may be sent from several processes at the same time, and one can
receive while another one sends. When several processes receive, each message goes to
one of them, and nobody can say to which.

A connection has one process that reads, as long as it is open. It answers pings and
the closing handshake while your program does something else. A second one writes, as
long as there is something to write.

## Finding a dead peer

When nothing has come for `pingInterval`, the connection asks the other side with a
ping. Without an answer in `pingTimeout`, it ends with the code 1006. You need not
do anything for that but receive: a connection that is full of messages reads no more,
see [Limits](limits.md#when-you-do-not-receive). `ping` asks at once, and answers how
long it took.

## Closing

| Message | What it does |
| --- | --- |
| `close` | says goodbye with the code 1000, and waits until the connection is closed |
| `close:reason:` | the same with another code, and a reason of 123 bytes at most |
| `startClosing:reason:` | does not wait |
| `abort` | cuts the connection at once |

Complete messages in the queue go out before `close`. An unfinished stream is
dropped. If a fragment of it has already gone out, the messages behind it are
dropped too. A new message cannot start in the middle of another one.

What has arrived and was not received is dropped when you close. When the other
side does not answer in `closeTimeout`, the connection ends without it.
If pings cross a close frame, the server waits for their replies after the
handshake. It closes TCP as soon as the last pong arrives. All the pongs share
one deadline, so a peer that stops reading cannot keep the connection open.

`WebSocketCloseCode` has the numbers of the standard. Those from 3000 to 4999 are
free for your program. Numbers that must not be sent are refused with an error.

`closeCode` is:

- the code that the other side has sent, when it has sent one, and 1005 when its
  close frame had none;
- the code of this side, when the other side broke a rule or a limit;
- 1006 when the connection ended without a close frame. So it is 1006 too when you
  close, and the other side goes away without an answer.

## Saving and closing the image

- **Save.** The connections of a client go on. Those of a server end, because Zinc
  stops its servers and starts them again.
- **Save and quit, or quit.** Every connection gets the code 1001, all at the same
  time, and has a short time to answer.
- **Start.** Connections that were open when the image was saved are closed. Whoever
  waits for a message gets a `WebSocketClosed`.
