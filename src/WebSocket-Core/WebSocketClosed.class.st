"
Someone used a connection that is closed. I know why it closed: my code is a number of WebSocketCloseCode, and my reason is a text, often an empty one.

	[ [ socket receive ] repeat ]
		on: WebSocketClosed
		do: [ :closed | closed code ]
"
Class {
	#name : 'WebSocketClosed',
	#superclass : 'WebSocketError',
	#instVars : [
		'code',
		'reason'
	],
	#category : 'WebSocket-Core-Errors',
	#package : 'WebSocket-Core',
	#tag : 'Errors'
}

{ #category : 'instance creation' }
WebSocketClosed class >> code: anInteger reason: aString [

	^ self basicNew initializeCode: anInteger reason: aString
]

{ #category : 'accessing' }
WebSocketClosed >> code [

	^ code
]

{ #category : 'initialization' }
WebSocketClosed >> initializeCode: anInteger reason: aString [

	self initialize.
	code := anInteger.
	reason := aString
]

{ #category : 'accessing' }
WebSocketClosed >> messageText [

	^ messageText ifNil: [
			  String streamContents: [ :stream |
					  stream << 'The connection is closed: '.
					  stream << (WebSocketCloseCode describe: code).
					  reason isEmpty ifFalse: [ stream << '. ' << reason ] ] ]
]

{ #category : 'accessing' }
WebSocketClosed >> reason [

	^ reason
]
