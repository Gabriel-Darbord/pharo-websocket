# Client

```smalltalk
socket := WebSocketClient open: 'wss://example.org/chat'.
socket send: 'Hello'.
socket receive.
socket close
```

Whoever opens a connection closes it. `open:do:` closes it for you, also when the
block fails, and answers what the block answers:

```smalltalk
WebSocketClient open: 'wss://example.org/chat' do: [ :socket |
	socket send: 'Hello'.
	socket receive ]
```

[Messages](messages.md) says what a connection can do.

## When the server wants more than an address

```smalltalk
client := WebSocketClient new.
client
	url: 'wss://example.org/chat';
	subprotocols: #( 'chat.v2' 'chat.v1' );
	headerAt: 'Authorization' put: 'Bearer 1234';
	timeout: 10 seconds.
socket := client open
```

- `subprotocols:` says which languages you speak inside of the messages, the best
  first. `socket subprotocol` is the one that the server has chosen, or `nil` when
  it has chosen none. A server that chooses one that you did not offer is refused.
- `headerAt:put:` adds a header to the request, such as `Authorization`, `Cookie`
  or `Origin`.
- `timeout:` is for the whole handshake: finding the address, TLS, the request and
  the answer. It is 30 seconds at first.
- `options` has the [limits and times](limits.md) of the connection.
- `compression:` takes what you offer, see [Compression](compression.md).

A client can open several connections, one after the other or at the same time.

## TLS

An address that begins with `wss://` uses TLS. The client checks that the
certificate of the server is for its name, and that somebody whom the system trusts
has signed it. `ZnClient` does not check that by itself.

For a certificate that you made yourself, on a network that you know, there is
`checksCertificate: false`. On Linux, you can instead put the certificate into a
file, and name the file in the environment variable `SSL_CERT_FILE` before the image
starts.

## When it does not open

Every refusal is a `WebSocketHandshakeError`. Its message says why. When the server
has answered with something else than a WebSocket, `response` is that answer, and
`status` its number:

```smalltalk
[ WebSocketClient open: 'wss://example.org/chat' ]
	on: WebSocketHandshakeError
	do: [ :error | error status = 401 ifTrue: [ self askForPassword ] ]
```

A redirect is such an answer. The client does not follow it, because it would send
your headers to an address that you did not choose.

`WebSocketHandshakeError` and all other errors of the library are
`WebSocketError`s.

## Connecting again

The library does not do it, because only your program knows what the other side
missed. This is a loop that waits a little longer after each failure:

```smalltalk
wait := 1.
[
	[
		client openDo: [ :socket |
			wait := 1.
			socket messagesDo: [ :message | self handle: message ] ] ]
		on: WebSocketHandshakeError
		do: [ :error | wait := wait * 2 min: 60 ].
	wait seconds wait ] repeat
```
