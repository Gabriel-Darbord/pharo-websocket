"
I hold the bytes of a message until the application takes them, all at once or piece by piece.

	queue := WebSocketByteQueue new.
	queue add: #[ 0 1 2 3 ] from: 2 to: 4.
	queue removeFirst.
	queue isEmpty

Bytes that arrive in small pieces are put together, so that a message costs little more memory than its bytes. A new piece is as large as all before it, up to a limit.
"
Class {
	#name : 'WebSocketByteQueue',
	#superclass : 'Object',
	#instVars : [
		'chunks',
		'lastSize',
		'size'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
WebSocketByteQueue class >> largestSpare [

	^ 65536
]

{ #category : 'adding' }
WebSocketByteQueue >> add: bytes from: start to: stop [

	| count free next |
	count := stop - start + 1.
	count > 0 ifFalse: [ ^ self ].
	free := chunks isEmpty
		        ifTrue: [ 0 ]
		        ifFalse: [ chunks last size - lastSize min: count ].
	free > 0 ifTrue: [
			chunks last
				replaceFrom: lastSize + 1
				to: lastSize + free
				with: bytes
				startingAt: start.
			lastSize := lastSize + free ].
	next := count - free.
	next > 0 ifTrue: [
			chunks addLast: (ByteArray new: (next max: (size min: self class largestSpare))).
			chunks last
				replaceFrom: 1
				to: next
				with: bytes
				startingAt: start + free.
			lastSize := next ].
	size := size + count
]

{ #category : 'initialization' }
WebSocketByteQueue >> initialize [

	super initialize.
	self reset
]

{ #category : 'testing' }
WebSocketByteQueue >> isEmpty [

	^ size = 0
]

{ #category : 'testing' }
WebSocketByteQueue >> isNotEmpty [

	^ size > 0
]

{ #category : 'removing' }
WebSocketByteQueue >> removeAll [

	| bytes index |
	chunks size = 1 ifTrue: [ ^ self removeFirst ].
	bytes := ByteArray new: size.
	index := 0.
	[ size > 0 ] whileTrue: [
			| chunk |
			chunk := self removeFirst.
			bytes
				replaceFrom: index + 1
				to: index + chunk size
				with: chunk
				startingAt: 1.
			index := index + chunk size ].
	^ bytes
]

{ #category : 'removing' }
WebSocketByteQueue >> removeFirst [
	"Answers some of the bytes. There must be one."

	| chunk |
	chunk := chunks removeFirst.
	chunks isEmpty ifTrue: [
			lastSize < chunk size ifTrue: [ chunk := chunk first: lastSize ].
			lastSize := 0 ].
	size := size - chunk size.
	^ chunk
]

{ #category : 'initialization' }
WebSocketByteQueue >> reset [

	chunks := OrderedCollection new: 2.
	lastSize := 0.
	size := 0
]

{ #category : 'accessing' }
WebSocketByteQueue >> size [

	^ size
]
