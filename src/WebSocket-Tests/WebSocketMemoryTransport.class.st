"
I connect two sides within the image, without a socket.

	ends := WebSocketMemoryTransport pair.

largestRead: how many bytes one read gives at most. With 1, everything arrives byte by byte.
"
Class {
	#name : 'WebSocketMemoryTransport',
	#superclass : 'WebSocketTransport',
	#instVars : [
		'incoming',
		'outgoing',
		'largestRead',
		'isAwake'
	],
	#category : 'WebSocket-Tests-Support',
	#package : 'WebSocket-Tests',
	#tag : 'Support'
}

{ #category : 'instance creation' }
WebSocketMemoryTransport class >> from: aPipe to: anotherPipe [

	^ self new setIncoming: aPipe outgoing: anotherPipe
]

{ #category : 'instance creation' }
WebSocketMemoryTransport class >> pair [

	| there back |
	there := WebSocketMemoryPipe new.
	back := WebSocketMemoryPipe new.
	^ {
		  (self from: back to: there).
		  (self from: there to: back) }
]

{ #category : 'accessing' }
WebSocketMemoryTransport >> capacity: anInteger [
	"How many bytes of mine the other side can leave unread before I have to wait."

	outgoing capacity: anInteger
]

{ #category : 'closing' }
WebSocketMemoryTransport >> close [

	incoming close.
	outgoing close
]

{ #category : 'testing' }
WebSocketMemoryTransport >> isOpen [

	^ incoming isClosed not
]

{ #category : 'accessing' }
WebSocketMemoryTransport >> largestRead: anInteger [

	largestRead := anInteger
]

{ #category : 'receiving' }
WebSocketMemoryTransport >> receiveInto: aByteArray startingAt: anInteger [

	^ incoming readInto: aByteArray startingAt: anInteger atMost: largestRead
]

{ #category : 'sending' }
WebSocketMemoryTransport >> send: aByteArray from: start to: stop within: milliseconds [

	outgoing write: (aByteArray copyFrom: start to: stop) within: milliseconds
]

{ #category : 'initialization' }
WebSocketMemoryTransport >> setIncoming: aPipe outgoing: anotherPipe [

	incoming := aPipe.
	outgoing := anotherPipe.
	largestRead := SmallInteger maxVal.
	isAwake := false
]

{ #category : 'receiving' }
WebSocketMemoryTransport >> waitForInput: milliseconds [

	incoming waitWithin: milliseconds orUntil: [ isAwake ].
	isAwake := false
]

{ #category : 'receiving' }
WebSocketMemoryTransport >> wakeReader [

	isAwake := true.
	incoming wakeReader
]
