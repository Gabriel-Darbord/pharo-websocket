# Server

A `WebSocketHandler` is the delegate of a server of Zinc. It runs a block for each
connection, in a process of its own:

```smalltalk
handler := WebSocketHandler do: [ :socket |
	socket messagesDo: [ :message | socket send: message ] ].
server := ZnServer startOn: 8080.
server delegate: handler
```

When the block ends, the connection closes. When the block fails, the error goes to
the log of the server, and the other side gets the code 1011, which says that the
server had an error. [Messages](messages.md) says what the block can do with the
socket.

A block with two arguments also gets the request, a `ZnRequest`. It has the path,
the query, the cookies and the headers.

## Beside other pages

`ZnDefaultServerDelegate` gives one path to the handler:

```smalltalk
server delegate: (ZnDefaultServerDelegate new
	map: 'chat' to: handler;
	yourself)
```

A delegate of your own can ask `WebSocketHandler isWebSocketRequest: request`, and
send `handleRequest:` to the handler when the answer is true.

## Who may connect

**Pages of other sites.** A browser lets every page open a WebSocket to every
server, and sends the cookies of the user along. So the handler looks at the header
`Origin`, which browsers always send. It accepts a page that comes from the same
host and port as the server. A request without this header comes from another
program than a browser, and is accepted.

- `allowedOrigins: #( 'https://example.org' )` accepts the pages of these sites
  instead. Write an origin as a browser does, without a path.
- `allowAnyOrigin` accepts all pages. It is right for a service that is open to
  everybody, or that does not know its users by a cookie.

A proxy that changes the header `Host` needs `allowedOrigins:`.

**Your own rules.** `acceptWhen:` takes a block that gets the request and answers
whether it is accepted. If not, the client gets the status 403. Signal `ZnRespond`
for another answer:

```smalltalk
handler acceptWhen: [ :request |
	(request headers includesKey: 'Authorization') ifFalse: [
		ZnRespond signalWith: ZnResponse unauthorized ].
	true ]
```

**What is refused in any case.** A request that is no good handshake gets the status
400, 405 or 426 with a sentence that says what is wrong. Among others, it needs HTTP/1.1
and one header `Host`.

## Subprotocols

`subprotocols: #( 'chat.v2' 'chat.v1' )` says which languages the server speaks
inside of the messages. The first one that the client offers too is chosen, and
`socket subprotocol` is its name. Without a common one, the connection opens and the
name is `nil`. The block decides then whether to go on.

## Many connections

`handler connections` are the open ones. This sends a message to all of them, and
does not wait for one that reads slowly:

```smalltalk
handler connections do: [ :each |
	[ each trySend: 'News' ] on: WebSocketClosed do: [ ] ]
```

Zinc accepts 32 connections at the same time unless you say something else, and an
open WebSocket is one of them. When you allow more, first make room in the virtual
machine. Do both at each start of your program, before the server starts:

```smalltalk
Smalltalk vm maxExternalSemaphoresSilently: 8192.
server maximumNumberOfConcurrentConnections: 1000
```

**Do not raise the limit without the first line.** Each socket uses three semaphores of
the virtual machine, and the table for them is small. This tells its size:
`Smalltalk vm maxExternalSemaphores`. With 256 places, it is full before 80 connections
are open. The next connection is then an error in the process of Zinc that accepts
connections. The server accepts nobody any more, and a headless image quits with all its
connections. So anybody who can reach the server could stop it.

Choose at least three places for each connection that you allow, and some more for the
other sockets, files and programs that your image uses. 65535 is the most.

## Stopping

`handler close` says to all clients that the server goes away, with the code 1001,
and waits for them. A server whose delegate is the handler sends it when it stops.

`ZnDefaultServerDelegate` does not tell its handlers that the server stops. Then
send `handler close` before `server stop`. Without it, the clients see a lost
connection, with the code 1006.

Zinc also stops its running servers when the image is saved, and starts them again.
So the connections of a server end when you save the image.

## TLS

Any server of Zinc that speaks TLS can have the handler as its delegate, such as
`ZnSecureServer` of the package `Zinc-Zodiac-Core`. In front of most servers there is
a proxy, such as nginx, that speaks TLS for them. It has to pass on the headers
`Upgrade`, `Connection` and `Host`.
