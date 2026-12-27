"
I am one direction of a connection that exists only in memory. I hold at most as many bytes as my capacity, like the buffers of a network.
"
Class {
	#name : 'WebSocketMemoryPipe',
	#superclass : 'Object',
	#instVars : [
		'gate',
		'bytes',
		'capacity',
		'isClosed'
	],
	#category : 'WebSocket-Tests-Support',
	#package : 'WebSocket-Tests',
	#tag : 'Support'
}

{ #category : 'accessing' }
WebSocketMemoryPipe >> capacity: anInteger [

	capacity := anInteger
]

{ #category : 'accessing' }
WebSocketMemoryPipe >> close [

	gate critical: [
			isClosed := true.
			gate signalAll ]
]

{ #category : 'initialization' }
WebSocketMemoryPipe >> initialize [

	super initialize.
	gate := WebSocketGate new.
	bytes := #[  ].
	capacity := 100000.
	isClosed := false
]

{ #category : 'testing' }
WebSocketMemoryPipe >> isClosed [

	^ isClosed
]

{ #category : 'reading' }
WebSocketMemoryPipe >> readInto: aByteArray startingAt: start atMost: anInteger [

	^ gate critical: [
			  | count |
			  count := (aByteArray size - start + 1 min: anInteger) min: bytes size.
			  aByteArray
				  replaceFrom: start
				  to: start + count - 1
				  with: bytes
				  startingAt: 1.
			  bytes := bytes allButFirst: count.
			  gate signalAll.
			  count ]
]

{ #category : 'reading' }
WebSocketMemoryPipe >> waitWithin: milliseconds orUntil: aBlock [

	gate
		when: [ isClosed or: [ bytes isNotEmpty or: aBlock ] ]
		do: [ ]
		within: milliseconds
		ifTimedOut: [ ]
]

{ #category : 'reading' }
WebSocketMemoryPipe >> wakeReader [

	gate critical: [ gate signalAll ]
]

{ #category : 'writing' }
WebSocketMemoryPipe >> write: aByteArray within: milliseconds [
	"The errors are signaled without the lock."

	| rest wasClosed |
	rest := aByteArray.
	[ rest isEmpty ] whileFalse: [
			gate
				when: [ isClosed or: [ bytes size < capacity ] ]
				do: [
						wasClosed := isClosed.
						isClosed ifFalse: [
								| count |
								count := rest size min: capacity - bytes size.
								bytes := bytes , (rest first: count).
								rest := rest allButFirst: count.
								gate signalAll ] ]
				within: milliseconds
				ifTimedOut: [ ^ WebSocketTimeout signal: 'The other side does not read what is sent' ].
			wasClosed ifTrue: [ ^ WebSocketTransportError signal: 'Closed' ] ]
]
