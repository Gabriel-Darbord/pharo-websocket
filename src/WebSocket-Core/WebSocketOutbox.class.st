"
I hold what waits to be sent on a connection.

Processes of the application put messages into me, and wait when I hold as many bytes as my limit. One process, that of WebSocketWriter, takes frames out. I decide about the order: pings and pongs first, even between two frames of a message, then the messages one after the other, and at last the close frame.

- pendingBytes: what I hold and what the writer has not sent yet, with something added for each message, so that empty ones cannot fill the memory.
- isClosing: the close frame is here, so no message can follow.
- isWriting: the process of the writer runs.
"
Class {
	#name : 'WebSocketOutbox',
	#superclass : 'Object',
	#instVars : [
		'gate',
		'limit',
		'controls',
		'messages',
		'pendingBytes',
		'closeFrame',
		'isClosing',
		'isCloseSent',
		'isWriting',
		'isEnded',
		'writer',
		'isCloseTaken'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
WebSocketOutbox class >> largestControlCount [
	"The other side can send pings and never read the pongs. RFC 6455, section 5.5.3, asks for no more than an answer to the last one."

	^ 100
]

{ #category : 'instance creation' }
WebSocketOutbox class >> within: aGate limit: anInteger [

	^ self new setGate: aGate limit: anInteger
]

{ #category : 'filling' }
WebSocketOutbox >> add: aMessage size: anInteger within: milliseconds ifClosed: closedBlock ifTimedOut: timeoutBlock [
	"Put a new message at the end, with the bytes that it already has. The two blocks run without the lock."

	| size isAdded |
	size := anInteger + WebSocketOutgoingMessage charge.
	isAdded := gate
		           when: [ self isClosed or: [ self hasRoomFor: size ] ]
		           do: [
				           self isClosed ifFalse: [
						           messages addLast: aMessage.
						           self noteAdded: size ].
				           self isClosed not ]
		           within: milliseconds
		           ifTimedOut: [ ^ timeoutBlock value ].
	isAdded ifFalse: [ closedBlock value ]
]

{ #category : 'filling' }
WebSocketOutbox >> add: bytes to: aMessage ifClosed: aBlock [
	"The message is one that is written as a stream. Those behind it can have taken all my room, and cannot go before it ends, so it may always have one part here. The block runs without the lock."

	| isAdded |
	isAdded := gate
		           when: [ self isClosed or: [ aMessage isWaiting or: [ self hasRoomFor: bytes size ] ] ]
		           do: [
				           self isClosed ifFalse: [
						           aMessage add: bytes.
						           self noteAdded: bytes size ].
				           self isClosed not ]
		           within: nil
		           ifTimedOut: [ ].
	isAdded ifFalse: [ aBlock value ]
]

{ #category : 'filling' }
WebSocketOutbox >> addControl: aFrame [

	gate critical: [
			self isClosed ifFalse: [
					controls size >= self class largestControlCount ifTrue: [ controls removeFirst ].
					controls addLast: aFrame.
					self startWriting ] ]
]

{ #category : 'closing' }
WebSocketOutbox >> closeAfterFaultWith: aFrame [
	"The other side has broken a rule. It still gets what was sent before. When a close frame is waiting already, this one takes its place."

	gate critical: [
			isClosing := true.
			(isEnded or: [ isCloseTaken ]) ifFalse: [ closeFrame := aFrame ].
			self discardUnfinishedMessages.
			self startWriting.
			gate signalAll ]
]

{ #category : 'taking' }
WebSocketOutbox >> closeSent [

	gate critical: [
			isCloseSent := true.
			gate signalAll ]
]

{ #category : 'closing' }
WebSocketOutbox >> closeWith: aFrame [
	"Send the complete messages that can still go before the close frame."

	gate critical: [
			self isClosed ifFalse: [
					isClosing := true.
					closeFrame := aFrame.
					self discardUnfinishedMessages.
					self startWriting.
					gate signalAll ] ]
]

{ #category : 'private' }
WebSocketOutbox >> discardUnfinishedMessages [
	"Only the first message can have a fragment on the wire. If it cannot end, no later data frame can follow it."

	messages ifEmpty: [ ^ self ].
	(messages first isStarted and: [ messages first isFinished not ])
		ifTrue: [ messages removeAll ]
		ifFalse: [ messages := messages select: [ :each | each isFinished ] ]
]

{ #category : 'closing' }
WebSocketOutbox >> end [
	"The connection has gone."

	gate critical: [
			isEnded := true.
			controls removeAll.
			messages removeAll.
			closeFrame := nil.
			pendingBytes := 0.
			gate signalAll ]
]

{ #category : 'filling' }
WebSocketOutbox >> finish: aMessage ifClosed: aBlock [
	"The block runs without the lock."

	| isFinished |
	isFinished := gate critical: [
			              self isClosed ifFalse: [
					              aMessage finish.
					              self startWriting ].
			              self isClosed not ].
	isFinished ifFalse: [ aBlock value ]
]

{ #category : 'private' }
WebSocketOutbox >> hasRoomFor: size [
	"What is larger than my limit has to wait until I am empty."

	^ pendingBytes = 0 or: [ pendingBytes + size <= limit ]
]

{ #category : 'initialization' }
WebSocketOutbox >> initialize [

	super initialize.
	controls := OrderedCollection new.
	messages := OrderedCollection new.
	pendingBytes := 0.
	isClosing := isCloseTaken := isCloseSent := isWriting := isEnded := false
]

{ #category : 'testing' }
WebSocketOutbox >> isCloseSent [

	^ isCloseSent
]

{ #category : 'testing' }
WebSocketOutbox >> isClosed [

	^ isClosing or: [ isEnded ]
]

{ #category : 'testing' }
WebSocketOutbox >> isClosing [

	^ isClosing
]

{ #category : 'testing' }
WebSocketOutbox >> isEnded [

	^ isEnded
]

{ #category : 'testing' }
WebSocketOutbox >> isWriting [

	^ isWriting
]

{ #category : 'private' }
WebSocketOutbox >> nextFrame [

	| frame |
	controls ifNotEmpty: [ ^ controls removeFirst ].
	messages ifNotEmpty: [
			frame := messages first nextFrame.
			(frame isNotNil and: [ frame isFinal ]) ifTrue: [ messages removeFirst ].
			^ frame ].
	closeFrame ifNil: [ ^ nil ].
	isCloseTaken := true.
	frame := closeFrame.
	closeFrame := nil.
	^ frame
]

{ #category : 'taking' }
WebSocketOutbox >> nextFrameOrStop: canStop [
	"For the writer. Answer nil when there is nothing to send now. When it can stop then, it has to, because the next message starts it again."

	^ gate critical: [
			  | frame |
			  frame := self nextFrame.
			  (frame isNil and: [ canStop ]) ifTrue: [
					  isWriting := false.
					  isEnded ifTrue: [ gate signalAll ] ].
			  frame ]
]

{ #category : 'private' }
WebSocketOutbox >> noteAdded: size [

	pendingBytes := pendingBytes + size.
	self startWriting
]

{ #category : 'accessing' }
WebSocketOutbox >> pendingBytes [

	^ pendingBytes
]

{ #category : 'taking' }
WebSocketOutbox >> sent: anInteger [
	"The writer has sent frames that took so many bytes of my room."

	gate critical: [
			pendingBytes := pendingBytes - anInteger max: 0.
			gate signalAll ]
]

{ #category : 'initialization' }
WebSocketOutbox >> setGate: aGate limit: anInteger [

	gate := aGate.
	limit := anInteger
]

{ #category : 'private' }
WebSocketOutbox >> startWriting [

	isWriting ifTrue: [ ^ self ].
	isWriting := true.
	writer start
]

{ #category : 'taking' }
WebSocketOutbox >> stopped [
	"The writer has failed, and sends nothing more."

	gate critical: [
			isWriting := false.
			gate signalAll ]
]

{ #category : 'initialization' }
WebSocketOutbox >> writer: aWriter [

	writer := aWriter
]
