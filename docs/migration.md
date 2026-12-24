# Moving from ZnWebSocket

## A client

```smalltalk
"Zinc"
socket := ZnWebSocket to: 'ws://example.org/chat'.
[ socket sendMessage: 'Hello'; readMessage ] ensure: [ socket close ].

"This library"
WebSocketClient open: 'ws://example.org/chat' do: [ :socket |
	socket send: 'Hello'; receive ]
```

| Zinc | This library |
| --- | --- |
| `ZnWebSocket to: url` | `WebSocketClient open: url` |
| `ZnWebSocket to: url config: [ :client \| … ]` | `WebSocketClient new url: url; headerAt:put:; timeout:; open` |
| `sendMessage:` | `send:` |
| `sendText:`, `sendBytes:` | `sendText:`, `sendBinary:` |
| `sendTextFrames:`, `sendByteFrames:` | `sendTextDo:`, `sendBinaryDo:` |
| `readMessage` | `receive` |
| `runWith: aBlock` | `messagesDo: aBlock` |
| `ping:`, `pong:` | not needed. `ping` answers how long it took. |
| `isConnected` | `isOpen` |
| `stream` | no equal, because only one process may use the socket |

## A server

```smalltalk
"Zinc"
delegate map: 'chat' to: (ZnWebSocketDelegate handler: [ :socket |
	[ socket runWith: [ :message | socket sendMessage: message ] ]
		on: ConnectionClosed do: [ ] ]).

"This library"
delegate map: 'chat' to: (WebSocketHandler do: [ :socket |
	socket messagesDo: [ :message | socket send: message ] ])
```

| Zinc | This library |
| --- | --- |
| `ZnWebSocketDelegate handler: aBlock` | `WebSocketHandler do: aBlock` |
| `isValidWebSocketRequest:` | `WebSocketHandler isWebSocketRequest:` |
| `webSocketResponseForRequest:` | `handleRequest:` |
| `ZnWebSocket startServerOn: 8080 do: aBlock` | `(ZnServer startOn: 8080) delegate: (WebSocketHandler do: aBlock)` |

## What is different

- **`messagesDo:` ends** when the connection closes. `runWith:` signals an error.
- **Errors.** `receive` and `send:` signal `WebSocketClosed`, which knows the code and
  the reason. There is no `ConnectionClosed` or `ConnectionTimedOut` to handle. A
  refused handshake is a `WebSocketHandshakeError`.
- **`close` waits** until the other side has answered, for 5 seconds at most.
  `startClosing:reason:` does not wait.
- **`send:` can wait**, when the other side reads slowly. `trySend:` does not.
- **There are limits.** A message of more than 16 MB is refused until you allow more,
  see [Limits](limits.md).
- **Pages of other sites are refused**, see
  [Who may connect](server.md#who-may-connect).
- **The certificate of the server is checked**, see [TLS](client.md#tls).
- **Your program does not ping.** The connection does it by itself.

## An example: pharo-yjs

[pharo-yjs](https://github.com/Gabriel-Darbord/pharo-yjs) lets several programs edit
one document. It had a subclass of `ZnWebSocket` of its own, with a queue, limits,
pings and closing codes, and a subclass of `Socket` that reads and writes at the same
time. We moved it in a branch, to try this library.

- Both subclasses went away. A small class is left, which knows the codes of that
  program. There were 168 new lines and 401 fewer.
- All its tests pass, and so do its sessions with the unmodified `y-websocket` for
  JavaScript, as a client and as a server, while connections are cut.
- Its messages are compressed now, without a change in the program.

What had to change in the tests shows what to look for in yours:

- A test built a frame in memory and read it with a `ZnWebSocket`. It uses a pair of
  sockets now: `WebSocket clientOn: (WebSocketSocketTransport on: aSocket)`, then
  `start`.
- A test had a slow client, and sent it the same letter many times. Compressed, that
  is almost nothing, so the client was not slow any more. It says `compression: nil`
  now.
- That program refuses a large message with a code of its own, 4413, because the other
  side connects again after 1009. It reads each message with `receiveStream`, and closes
  with its code when one byte too many comes. Before, it refused as soon as a frame
  said how long it was.
