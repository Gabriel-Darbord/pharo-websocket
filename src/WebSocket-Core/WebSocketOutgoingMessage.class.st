"
I am a message that waits to be sent. WebSocketOutbox holds me, and all that happens to me happens within its gate.

	message := WebSocketOutgoingMessage opcode: WebSocketFrame binary.
	message add: bytes; finish.
	message nextFrame

A message that is written as a stream gets its bytes little by little, and may have none at the moment. A long one is sent in several frames, so that a pong does not have to wait until its end.

- position: how many bytes of the first chunk are sent already.
"
Class {
	#name : 'WebSocketOutgoingMessage',
	#superclass : 'Object',
	#instVars : [
		'opcode',
		'chunks',
		'position',
		'isFinished',
		'isStarted',
		'isCompressed'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
WebSocketOutgoingMessage class >> charge [
	"How many bytes a message counts beside its own."

	^ 64
]

{ #category : 'accessing' }
WebSocketOutgoingMessage class >> largestFrame [

	^ 65536
]

{ #category : 'instance creation' }
WebSocketOutgoingMessage class >> opcode: anInteger [

	^ self new setOpcode: anInteger
]

{ #category : 'accessing' }
WebSocketOutgoingMessage >> add: aByteArray [
	"The bytes belong to me from now on."

	aByteArray ifNotEmpty: [ chunks addLast: aByteArray ]
]

{ #category : 'accessing' }
WebSocketOutgoingMessage >> finish [

	isFinished := true
]

{ #category : 'private' }
WebSocketOutgoingMessage >> frameOf: bytes from: start to: stop [

	| frame |
	frame := WebSocketFrame
		         opcode: (isStarted
				          ifTrue: [ WebSocketFrame continuation ]
				          ifFalse: [ opcode ])
		         bytes: bytes
		         from: start
		         to: stop.
	frame
		isFinal: (isFinished and: [ chunks isEmpty ]);
		isCompressed: (isCompressed and: [ isStarted not ]).
	isStarted := true.
	^ frame
]

{ #category : 'initialization' }
WebSocketOutgoingMessage >> initialize [

	super initialize.
	chunks := OrderedCollection new: 1.
	position := 0.
	isFinished := isCompressed := isStarted := false
]

{ #category : 'accessing' }
WebSocketOutgoingMessage >> isCompressed: aBoolean [

	isCompressed := aBoolean
]

{ #category : 'testing' }
WebSocketOutgoingMessage >> isFinished [

	^ isFinished
]

{ #category : 'testing' }
WebSocketOutgoingMessage >> isStarted [
	"The writer has taken at least one frame."

	^ isStarted
]

{ #category : 'testing' }
WebSocketOutgoingMessage >> isWaiting [
	"There is nothing of me to send now."

	^ chunks isEmpty
]

{ #category : 'accessing' }
WebSocketOutgoingMessage >> nextFrame [
	"Answer nil when there is nothing to send now."

	| chunk start stop |
	chunks ifEmpty: [ ^ isFinished ifTrue: [ self frameOf: #[  ] from: 1 to: 0 ] ].
	chunk := chunks first.
	start := position + 1.
	stop := position + self class largestFrame min: chunk size.
	position := stop.
	position = chunk size ifTrue: [
			chunks removeFirst.
			position := 0 ].
	^ self frameOf: chunk from: start to: stop
]

{ #category : 'initialization' }
WebSocketOutgoingMessage >> setOpcode: anInteger [

	opcode := anInteger
]
