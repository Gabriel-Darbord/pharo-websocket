"
I hold the messages that a connection has received, until the application takes them.

The process that reads from the network puts bytes into me: #begin:, #add:from:to:, #finish. It has to wait when I hold as many bytes as my limit. Then it reads no more from the network either, and the other side finds that it cannot send. So a message can be larger than memory, as long as the application reads it as a stream. But then nobody sees either whether the other side is still there. So when the application takes nothing for the time of my patience, I end the connection.

The application takes messages out: #takeWithin:ifTimedOut:, #takeStreamedWithin:ifTimedOut:. When it asks for a whole message and that one alone fills me, the message is too large: I refuse it, and the connection closes with the code 1009.

- current: the message that is still arriving.
- isFull: the process that reads waits for room.
- isDiscarding: the application has closed the connection, so nothing is of interest any more.
- isEnded: nothing more comes. Messages that are complete can still be taken.
"
Class {
	#name : 'WebSocketInbox',
	#superclass : 'Object',
	#instVars : [
		'gate',
		'limit',
		'messages',
		'current',
		'size',
		'isFull',
		'isRefused',
		'isDiscarding',
		'isEnded',
		'patience'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
WebSocketInbox class >> largestCount [
	"Of messages, whatever their size. An empty one needs memory too."

	^ 4096
]

{ #category : 'instance creation' }
WebSocketInbox class >> within: aGate limit: anInteger [

	^ self new setGate: aGate limit: anInteger
]

{ #category : 'filling' }
WebSocketInbox >> add: bytes from: start to: stop [
	"The bytes are copied. Wait while there is no room."

	| next |
	next := start.
	[ next <= stop and: [ isDiscarding not ] ] whileTrue: [
			self waitUntil: [ size < limit or: [ current isDropped ] ] thenDo: [
					next := current isDropped
						        ifTrue: [ stop + 1 ]
						        ifFalse: [ self addNow: bytes from: next to: stop ] ] ]
]

{ #category : 'private' }
WebSocketInbox >> addNow: bytes from: start to: stop [
	"Answer where to go on."

	| count |
	count := stop - start + 1 min: limit - size.
	current bytes add: bytes from: start to: start + count - 1.
	size := size + count.
	current isStreamed ifTrue: [ gate signalAll ].
	^ start + count
]

{ #category : 'filling' }
WebSocketInbox >> begin: isText [

	self waitUntil: [ messages size < self class largestCount ] thenDo: [
			current := messages addLast: (WebSocketIncomingMessage isText: isText).
			gate signalAll ]
]

{ #category : 'closing' }
WebSocketInbox >> discard [
	"This side has closed the connection."

	gate critical: [
			isDiscarding := true.
			messages do: [ :each | each drop ].
			messages removeAll.
			size := 0.
			gate signalAll ]
]

{ #category : 'private' }
WebSocketInbox >> dropStreamed [

	gate critical: [ (messages isNotEmpty and: [ messages first isStreamed ]) ifTrue: [ self removeFirst drop ] ]
]

{ #category : 'closing' }
WebSocketInbox >> end [
	"Who reads a message as a stream still gets what is there of it."

	gate critical: [
			isEnded := true.
			(messages isNotEmpty and: [ messages last isComplete not ]) ifTrue: [ messages removeLast ].
			gate signalAll ]
]

{ #category : 'filling' }
WebSocketInbox >> finish [

	gate critical: [
			current ifNotNil: [
					current finish.
					current := nil.
					gate signalAll ] ]
]

{ #category : 'private' }
WebSocketInbox >> hasRoom: roomBlock [
	"Who waits for the end of a message has to know that there is no more room for it."

	isFull := roomBlock value not.
	isFull ifTrue: [ gate signalAll ].
	^ isFull not
]

{ #category : 'initialization' }
WebSocketInbox >> initialize [

	super initialize.
	messages := OrderedCollection new.
	size := 0.
	isFull := isRefused := isDiscarding := isEnded := false
]

{ #category : 'testing' }
WebSocketInbox >> isDiscarding [

	^ isDiscarding
]

{ #category : 'testing' }
WebSocketInbox >> isEnded [

	^ isEnded
]

{ #category : 'private' }
WebSocketInbox >> isWholeReady [
	"Refuse a message that fills all my room and is not complete."

	messages ifEmpty: [ ^ isDiscarding or: [ isEnded ] ].
	messages first isComplete ifTrue: [ ^ true ].
	(isFull and: [ size >= limit ]) ifTrue: [
			isRefused := true.
			gate signalAll ].
	^ false
]

{ #category : 'taking' }
WebSocketInbox >> nextChunkOf: aMessage ifClosed: aBlock [
	"Answer some bytes of a streamed message, or nil at its end. The block runs without the lock."

	| chunk isCut |
	chunk := gate
		         when: [
		         aMessage bytes isNotEmpty or: [ aMessage isComplete or: [ aMessage isDropped or: [ isEnded or: [ isDiscarding ] ] ] ] ]
		         do: [
				         isCut := aMessage bytes isEmpty and: [ aMessage isDropped or: [ aMessage isComplete not ] ].
				         aMessage bytes isEmpty
					         ifFalse: [ self takeChunkOf: aMessage ]
					         ifTrue: [
							         isCut ifFalse: [
									         messages remove: aMessage ifAbsent: [ ].
									         gate signalAll ].
							         nil ] ]
		         within: nil
		         ifTimedOut: [ ].
	^ isCut
		  ifTrue: [ aBlock value ]
		  ifFalse: [ chunk ]
]

{ #category : 'initialization' }
WebSocketInbox >> patience: millisecondsOrNil [
	"How long the process that reads waits for room. nil sets no limit."

	patience := millisecondsOrNil
]

{ #category : 'private' }
WebSocketInbox >> reasonToStop [
	"Answer an error when nothing more can be put into me, or nil."

	isEnded ifTrue: [ ^ WebSocketTransportError new messageText: 'The connection has ended' ].
	isRefused ifFalse: [ ^ nil ].
	^ WebSocketProtocolError new
		  code: WebSocketCloseCode tooBig;
		  messageText: 'The message has more than ' , limit printString , ' bytes'
]

{ #category : 'private' }
WebSocketInbox >> removeFirst [

	| message |
	message := messages removeFirst.
	size := size - message size.
	gate signalAll.
	^ message
]

{ #category : 'initialization' }
WebSocketInbox >> setGate: aGate limit: anInteger [

	gate := aGate.
	limit := anInteger
]

{ #category : 'accessing' }
WebSocketInbox >> size [
	"In bytes."

	^ size
]

{ #category : 'private' }
WebSocketInbox >> takeChunkOf: aMessage [

	| chunk |
	chunk := aMessage bytes removeFirst.
	size := size - chunk size.
	gate signalAll.
	^ chunk
]

{ #category : 'taking' }
WebSocketInbox >> takeStreamedWithin: milliseconds ifTimedOut: aBlock [
	"Answer the next message as soon as it begins, or nil when no more come."

	self dropStreamed.
	^ gate
		  when: [ messages isNotEmpty or: [ isDiscarding or: [ isEnded ] ] ]
		  do: [
				  messages
					  ifNotEmpty: [
							  messages first
								  stream;
								  yourself ]
					  ifEmpty: [ nil ] ]
		  within: milliseconds
		  ifTimedOut: aBlock
]

{ #category : 'taking' }
WebSocketInbox >> takeWithin: milliseconds ifTimedOut: aBlock [
	"Answer the next message when it is complete, or nil when no more come."

	self dropStreamed.
	^ gate
		  when: [ self isWholeReady ]
		  do: [ messages ifNotEmpty: [ self removeFirst ] ifEmpty: [ nil ] ]
		  within: milliseconds
		  ifTimedOut: aBlock
]

{ #category : 'private' }
WebSocketInbox >> waitUntil: roomBlock thenDo: aBlock [
	"For the process that reads from the network. The errors are signaled without the lock."

	| error |
	error := gate
		         when: [ isDiscarding or: [ isEnded or: [ isRefused or: [ self hasRoom: roomBlock ] ] ] ]
		         do: [
				         isDiscarding ifTrue: [ ^ self ].
				         self reasonToStop ifNil: [
						         aBlock value.
						         nil ] ]
		         within: patience
		         ifTimedOut: [
				         WebSocketTimeout new messageText:
					         'This side has received nothing for too long, so it cannot know whether the other side is still there' ].
	error ifNotNil: [ error signal ]
]
