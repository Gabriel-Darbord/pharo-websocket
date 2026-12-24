"
The other side broke a rule of the protocol, or a limit. My code is the one that the connection closes with, see WebSocketCloseCode.

	[ WebSocketProtocolError signalCode: 1002 reason: 'The frame is not masked' ]
		on: WebSocketProtocolError
		do: [ :error | error code ]

The connection handles me itself. The application gets a WebSocketClosed with the same code.
"
Class {
	#name : 'WebSocketProtocolError',
	#superclass : 'WebSocketError',
	#instVars : [
		'code'
	],
	#category : 'WebSocket-Core-Errors',
	#package : 'WebSocket-Core',
	#tag : 'Errors'
}

{ #category : 'signaling' }
WebSocketProtocolError class >> signal: aString [
	"The code for a peer that does not keep to the protocol."

	^ self signalCode: WebSocketCloseCode protocolError reason: aString
]

{ #category : 'signaling' }
WebSocketProtocolError class >> signalCode: anInteger reason: aString [

	^ self new
		  code: anInteger;
		  signal: aString
]

{ #category : 'accessing' }
WebSocketProtocolError >> code [

	^ code
]

{ #category : 'accessing' }
WebSocketProtocolError >> code: anInteger [

	code := anInteger
]

{ #category : 'handling' }
WebSocketProtocolError >> endConnection: aWebSocket [

	aWebSocket failWith: self code reason: self messageText
]
