# Changelog

## Unreleased

- A server lets the peer answer pings that cross a close frame. This keeps the
  TCP connection from resetting before the peer reads the close code.
- Closing during a streamed message no longer starts another message between
  its first fragment and the close frame.
- A client, `WebSocketClient`: subprotocols, headers of your own, TLS with a check
  of the certificate, a time limit for the handshake, and an error that says why a
  connection was refused.
- A server, `WebSocketHandler`, which is the delegate of a server of Zinc or serves
  one of its paths. It checks where a page comes from.
- A connection, `WebSocket`: messages as strings and byte arrays, from several
  processes at the same time, streams for messages that do not fit into memory, the
  closing handshake, and pings that find a dead peer.
- Compressed messages, `permessage-deflate`, with all four parameters.
- Limits with defaults for what the other side can ask.
- A clean end of the connections when the image is closed or started again.
