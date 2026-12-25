"
I am the bytes that a connection receives, in a buffer. The process that reads asks me for what it needs, and waits within me.

	input need: 2.
	first := input next.
	second := input next

To handle a payload while it arrives, use my buffer directly: the bytes from start to stop are there, and #skip: says how many of them are done.

My buffer is small while little comes, and grows up to 64 kilobytes when it is full each time. When nothing comes for a while, it gets small again, because most connections of a server are silent most of the time.
"
Class {
	#name : 'WebSocketInput',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'transport',
		'buffer',
		'position',
		'limit'
	],
	#category : 'WebSocket-Core-Transport',
	#package : 'WebSocket-Core',
	#tag : 'Transport'
}

{ #category : 'instance creation' }
WebSocketInput class >> for: aConnection on: aTransport startingWith: aByteArray [
	"The bytes are what came together with the handshake."

	^ self new setConnection: aConnection transport: aTransport first: aByteArray
]

{ #category : 'accessing' }
WebSocketInput class >> largestBuffer [

	^ 65536
]

{ #category : 'accessing' }
WebSocketInput class >> millisecondsUntilSmall [

	^ 1000
]

{ #category : 'accessing' }
WebSocketInput class >> smallestBuffer [

	^ 4096
]

{ #category : 'accessing' }
WebSocketInput >> available [

	^ limit - position
]

{ #category : 'accessing' }
WebSocketInput >> buffer [

	^ buffer
]

{ #category : 'private' }
WebSocketInput >> makeRoom [
	"A buffer that was filled to the end was too small."

	position < limit ifTrue: [ ^ self moveToFront ].
	(limit = buffer size and: [ limit < self class largestBuffer ]) ifTrue: [
		buffer := ByteArray new: (limit * 4 min: self class largestBuffer) ].
	position := limit := 0
]

{ #category : 'private' }
WebSocketInput >> moveToFront [

	buffer
		replaceFrom: 1
		to: self available
		with: buffer
		startingAt: self start.
	limit := self available.
	position := 0
]

{ #category : 'accessing' }
WebSocketInput >> need: anInteger [
	"Wait until so many bytes are in my buffer, 125 at most."

	[ self available < anInteger ] whileTrue: [ self readMore ]
]

{ #category : 'accessing' }
WebSocketInput >> next [

	^ buffer at: (position := position + 1)
]

{ #category : 'accessing' }
WebSocketInput >> next: anInteger [

	position := position + anInteger.
	^ buffer copyFrom: position - anInteger + 1 to: position
]

{ #category : 'reading' }
WebSocketInput >> readMore [
	"Wait for at least one byte. Whether the transport was open has to be asked before: what came until then can be read even when it closes right after."

	| wasOpen count |
	self makeRoom.
	[
		wasOpen := transport isOpen.
		count := transport receiveInto: buffer startingAt: limit + 1.
		count = 0 ] whileTrue: [
			wasOpen ifFalse: [ WebSocketTransportError signal: 'The connection ended without a closing handshake' ].
			self wait ].
	limit := limit + count.
	connection inputArrived
]

{ #category : 'initialization' }
WebSocketInput >> setConnection: aConnection transport: aTransport first: aByteArray [

	connection := aConnection.
	transport := aTransport.
	buffer := ByteArray new: (aByteArray size max: self class smallestBuffer).
	buffer
		replaceFrom: 1
		to: aByteArray size
		with: aByteArray
		startingAt: 1.
	position := 0.
	limit := aByteArray size
]

{ #category : 'accessing' }
WebSocketInput >> skip: anInteger [

	position := position + anInteger
]

{ #category : 'accessing' }
WebSocketInput >> skipAll [

	position := limit
]

{ #category : 'accessing' }
WebSocketInput >> start [

	^ position + 1
]

{ #category : 'private' }
WebSocketInput >> wait [

	(buffer size > self class smallestBuffer and: [ limit = 0 ]) ifFalse: [ ^ connection waitForInput: nil ].
	(connection waitForInput: self class millisecondsUntilSmall) ifFalse: [ buffer := ByteArray new: self class smallestBuffer ]
]
