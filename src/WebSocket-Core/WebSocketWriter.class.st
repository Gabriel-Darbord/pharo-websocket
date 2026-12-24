"
I send what is in the outbox of a connection: I take a frame, compress it, mask it, and write it to the network.

I run in a process of my own, which starts when there is something to send and ends when there is nothing left. So a connection that is silent has no process for sending, and the application does not wait for the network.

Small frames that are there together go out together, because each write costs more than the bytes.

- buffer, count: the frames that are ready.
- takenBytes: how much room they make in the outbox once they are sent.
"
Class {
	#name : 'WebSocketWriter',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'transport',
		'outbox',
		'deflater',
		'isMasking',
		'timeout',
		'buffer',
		'count',
		'takenBytes',
		'isDeflating',
		'hasClose'
	],
	#category : 'WebSocket-Core-Frames',
	#package : 'WebSocket-Core',
	#tag : 'Frames'
}

{ #category : 'accessing' }
WebSocketWriter class >> enoughBytes [
	"With so many bytes ready, I do not look for more before I send them."

	^ 32768
]

{ #category : 'accessing' }
WebSocketWriter class >> smallestBuffer [

	^ 1024
]

{ #category : 'private' }
WebSocketWriter >> add: aFrame [

	| frame |
	frame := self deflate: aFrame.
	self ensureRoomFor: frame size.
	count := frame writeInto: buffer after: count maskedBy: (isMasking ifTrue: [ WebSocketMask random ]).
	takenBytes := takenBytes + aFrame charge.
	aFrame opcode = WebSocketFrame close ifTrue: [ hasClose := true ]
]

{ #category : 'initialization' }
WebSocketWriter >> connection: aConnection transport: aTransport outbox: anOutbox [

	connection := aConnection.
	transport := aTransport.
	outbox := anOutbox
]

{ #category : 'private' }
WebSocketWriter >> deflate: aFrame [
	"Only the first frame of a message says that it is compressed."

	aFrame isControl ifTrue: [ ^ aFrame ].
	aFrame opcode = WebSocketFrame continuation ifFalse: [ isDeflating := aFrame isCompressed ].
	^ isDeflating
		  ifTrue: [ aFrame deflatedBy: deflater ]
		  ifFalse: [ aFrame ]
]

{ #category : 'initialization' }
WebSocketWriter >> deflater: aDeflaterOrNil [

	deflater := aDeflaterOrNil
]

{ #category : 'private' }
WebSocketWriter >> ensureRoomFor: anInteger [

	| larger |
	count + anInteger <= buffer size ifTrue: [ ^ self ].
	larger := ByteArray new: ((count + anInteger max: buffer size * 2) max: self class smallestBuffer).
	larger
		replaceFrom: 1
		to: count
		with: buffer
		startingAt: 1.
	buffer := larger
]

{ #category : 'private' }
WebSocketWriter >> failed: anError [

	outbox stopped.
	connection writerFailed: anError
]

{ #category : 'private' }
WebSocketWriter >> flush [

	transport
		send: buffer
		from: 1
		to: count
		within: timeout.
	count := 0.
	buffer size > self class smallestBuffer ifTrue: [ buffer := #[  ] ].
	outbox sent: takenBytes.
	takenBytes := 0.
	hasClose ifTrue: [
			hasClose := false.
			outbox closeSent ]
]

{ #category : 'initialization' }
WebSocketWriter >> initialize [

	super initialize.
	buffer := #[  ].
	count := takenBytes := 0.
	isDeflating := hasClose := isMasking := false
]

{ #category : 'initialization' }
WebSocketWriter >> isMasking: aBoolean [

	isMasking := aBoolean
]

{ #category : 'running' }
WebSocketWriter >> run [
	"Nobody could send any more when I end without a word, so the connection has to know."

	| failure |
	failure := WebSocketTransportError new messageText: 'The process that sends was terminated'.
	[
		failure := [
			           self sendAll.
			           nil ]
			           on: Error
			           do: [ :error | error ] ] ensure: [ failure ifNotNil: [ self failed: failure ] ]
]

{ #category : 'private' }
WebSocketWriter >> sendAll [

	[ self sendSome ] whileTrue
]

{ #category : 'private' }
WebSocketWriter >> sendSome [
	"Answer whether there can be more."

	| frame |
	frame := outbox nextFrameOrStop: count = 0.
	frame ifNil: [
			count = 0 ifTrue: [ ^ false ].
			self flush.
			^ true ].
	self add: frame.
	count >= self class enoughBytes ifTrue: [ self flush ].
	^ true
]

{ #category : 'running' }
WebSocketWriter >> start [

	[ self run ] forkNamed: 'WebSocket writer'
]

{ #category : 'initialization' }
WebSocketWriter >> timeout: milliseconds [

	timeout := milliseconds
]
