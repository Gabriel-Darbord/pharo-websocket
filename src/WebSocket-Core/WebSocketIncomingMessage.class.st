"
I am a message that has arrived, or is still arriving. WebSocketInbox holds me, and all that happens to me happens within its gate.

- isStreamed: the application reads me piece by piece.
- isDropped: the application has gone on to the next message before my end, so what still comes of me is thrown away.
"
Class {
	#name : 'WebSocketIncomingMessage',
	#superclass : 'Object',
	#instVars : [
		'isText',
		'isComplete',
		'isStreamed',
		'isDropped',
		'bytes'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'instance creation' }
WebSocketIncomingMessage class >> isText: aBoolean [

	^ self new setText: aBoolean
]

{ #category : 'accessing' }
WebSocketIncomingMessage >> bytes [

	^ bytes
]

{ #category : 'accessing' }
WebSocketIncomingMessage >> contents [
	"Only for a complete message that the inbox has given away."

	| contents |
	contents := bytes removeAll.
	^ isText
		  ifTrue: [ WebSocketUTF8 decode: contents ]
		  ifFalse: [ contents ]
]

{ #category : 'changing' }
WebSocketIncomingMessage >> drop [

	isDropped := true.
	bytes reset
]

{ #category : 'changing' }
WebSocketIncomingMessage >> finish [

	isComplete := true
]

{ #category : 'initialization' }
WebSocketIncomingMessage >> initialize [

	super initialize.
	isComplete := isStreamed := isDropped := false.
	bytes := WebSocketByteQueue new
]

{ #category : 'testing' }
WebSocketIncomingMessage >> isComplete [

	^ isComplete
]

{ #category : 'testing' }
WebSocketIncomingMessage >> isDropped [

	^ isDropped
]

{ #category : 'testing' }
WebSocketIncomingMessage >> isStreamed [

	^ isStreamed
]

{ #category : 'testing' }
WebSocketIncomingMessage >> isText [

	^ isText
]

{ #category : 'initialization' }
WebSocketIncomingMessage >> setText: aBoolean [

	isText := aBoolean
]

{ #category : 'accessing' }
WebSocketIncomingMessage >> size [

	^ bytes size
]

{ #category : 'changing' }
WebSocketIncomingMessage >> stream [

	isStreamed := true
]
