"
Something took longer than allowed. The connection is still open.

	[ socket receiveWithin: 5 seconds ]
		on: WebSocketTimeout
		do: [ nil ]
"
Class {
	#name : 'WebSocketTimeout',
	#superclass : 'WebSocketError',
	#category : 'WebSocket-Core-Errors',
	#package : 'WebSocket-Core',
	#tag : 'Errors'
}
