Extension { #name : 'ZdcSecureSocketStream' }

{ #category : '*WebSocket-Zinc' }
ZdcSecureSocketStream >> asWebSocketTransport [
	"What is still encrypted is in the session, not in me."

	^ WebSocketSecureTransport on: super asWebSocketTransport session: sslSession
]
