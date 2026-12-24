Extension { #name : 'ZdcAbstractSocketStream' }

{ #category : '*WebSocket-Zinc' }
ZdcAbstractSocketStream >> asWebSocketTransport [
	"The socket belongs to the transport from now on. Closing me does nothing more then."

	^ WebSocketSocketTransport on: socket
]

{ #category : '*WebSocket-Zinc' }
ZdcAbstractSocketStream >> webSocketFirstBytes [
	"What I have read already, beyond the request or the response. My buffers go back, because a connection can live long."

	| bytes |
	bytes := readBuffer contents.
	readBuffer close.
	writeBuffer close.
	^ bytes
]
