# WebSocket for Pharo

[![Pharo](https://img.shields.io/badge/Pharo-13--15-%23aac9ff.svg)](https://github.com/pharo-project/pharo)
[![CI](https://github.com/Gabriel-Darbord/pharo-websocket/actions/workflows/ci.yml/badge.svg?branch=main&event=push)](https://github.com/Gabriel-Darbord/pharo-websocket/actions/workflows/ci.yml?query=branch%3Amain+event%3Apush)

WebSockets for a client or a server in Pharo, with compressed messages. A
WebSocket is one connection on which both sides send messages at any time. Live
pages, chats and programs that share a document use it.

It follows the whole standard, [RFC 6455](https://www.rfc-editor.org/rfc/rfc6455),
and its compression, [RFC 7692](https://www.rfc-editor.org/rfc/rfc7692). Every
pull request runs all cases of the
[Autobahn Testsuite](https://github.com/crossbario/autobahn-testsuite), for the
client and for the server.

## Example

A server that sends each message back, and a client:

```smalltalk
handler := WebSocketHandler do: [ :socket |
	socket messagesDo: [ :message | socket send: message ] ].
server := ZnServer startOn: 8080.
server delegate: handler.

socket := WebSocketClient open: 'ws://localhost:8080'.
socket send: 'Hello'.
answer := socket receive.

socket close.
server stop.
answer
```

It answers `'Hello'`. A message is a `String` or a `ByteArray`. With
`wss://`, the connection uses TLS, and the certificate of the server is checked.

## Install

```smalltalk
Metacello new
	githubUser: 'Gabriel-Darbord' project: 'pharo-websocket' commitish: 'main' path: 'src';
	baseline: 'WebSocket';
	load
```

This loads the client and the server, without the tests. The other groups are
`tests`, `checks` and `all`. The library is written in Pharo alone. It uses
[Zinc](https://github.com/svenvc/zinc) for HTTP and TLS, which every Pharo image
has.

## When Zinc is enough

Zinc has WebSockets too, in the package `Zinc-WebSocket-Core`. They are enough
for small messages between programs that you trust, when a lost connection does no
harm. Use this library for browsers and strangers, for large or compressed
messages, or when several processes use one connection.
[Zinc's WebSockets and these](docs/zinc.md) has the report of Autobahn for both.
[Moving from ZnWebSocket](docs/migration.md) shows how code changes.

## What it does not do

- **Connect again.** When a connection is lost, your program opens a new one.
- **WebSocket over HTTP/2 or HTTP/3** (RFC 8441, RFC 9220). Each WebSocket is a
  TCP connection of its own.
- **Redirects.** A server that answers with one refuses the connection, and the
  error has its answer.
- **`ws://` through an HTTP proxy.**
- **Other extensions** than `permessage-deflate`. No other one is in use.

It was not run on Windows.

## Documentation

- [Client](docs/client.md): addresses, headers, subprotocols, TLS and errors
- [Server](docs/server.md): handlers, who may connect, and stopping
- [Messages](docs/messages.md): sending, receiving, streams, several processes,
  closing, and what happens when the image is saved
- [Compression](docs/compression.md): its four parameters, and what it costs
- [Limits](docs/limits.md): the defaults, and what a stranger can ask of your
  image
- [Zinc's WebSockets and these](docs/zinc.md): why this library exists, and the
  report of Autobahn before and after
- [Moving from ZnWebSocket](docs/migration.md)
- [Tests and checks](docs/checks.md): Autobahn, other libraries, hostile peers and
  planted faults
- [Changelog](CHANGELOG.md)

## License

[MIT](LICENSE)
