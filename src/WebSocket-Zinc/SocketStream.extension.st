Extension { #name : 'SocketStream' }

{ #category : '*WebSocket-Zinc' }
SocketStream >> asWebSocketTransport [
	"The socket belongs to the transport from now on. Closing me does nothing more then."

	^ WebSocketSocketTransport on: socket
]

{ #category : '*WebSocket-Zinc' }
SocketStream >> webSocketFirstBytes [
	"What I have read already, beyond the request or the response."

	^ (inBuffer copyFrom: lastRead + 1 to: inNextToWrite - 1) asByteArray
]
