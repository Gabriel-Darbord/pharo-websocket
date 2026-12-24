"
I am the superclass of all errors of this library.

	[ WebSocketClient open: 'wss://example.org/chat' ]
		on: WebSocketError
		do: [ :error | error messageText ]
"
Class {
	#name : 'WebSocketError',
	#superclass : 'Error',
	#category : 'WebSocket-Core-Errors',
	#package : 'WebSocket-Core',
	#tag : 'Errors'
}

{ #category : 'handling' }
WebSocketError >> endConnection: aWebSocket [
	"I have stopped the process that reads."

	aWebSocket brokenBy: self
]
