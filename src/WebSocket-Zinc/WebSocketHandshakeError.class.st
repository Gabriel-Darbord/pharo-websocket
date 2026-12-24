"
A client could not open a connection. My message says why, and #response is what the server has answered, when it has answered at all.

	[ WebSocketClient open: 'wss://example.org/chat' ]
		on: WebSocketHandshakeError
		do: [ :error | error status = 401 ifTrue: [ self askForPassword ] ]
"
Class {
	#name : 'WebSocketHandshakeError',
	#superclass : 'WebSocketError',
	#instVars : [
		'response'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'accessing' }
WebSocketHandshakeError >> response [
	"The ZnResponse, or nil when none has come."

	^ response
]

{ #category : 'accessing' }
WebSocketHandshakeError >> response: aZnResponse [

	response := aZnResponse
]

{ #category : 'accessing' }
WebSocketHandshakeError >> status [
	"The HTTP status that the server has answered, or nil."

	^ response ifNotNil: [ response code ]
]
