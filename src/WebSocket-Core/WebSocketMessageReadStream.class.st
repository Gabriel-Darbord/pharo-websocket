"
I read one message piece by piece, while it arrives.

	stream := socket receiveStream.
	[ stream atEnd ] whileFalse: [ file nextPutAll: stream nextChunk ]

I give bytes for a binary message and characters for a text. While nobody reads from me, the other side has to wait. Who goes on to the next message drops what is left of mine.

- rest: the first bytes of a character that is not complete yet.
"
Class {
	#name : 'WebSocketMessageReadStream',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'message',
		'rest',
		'chunk',
		'position',
		'isAtEnd'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'instance creation' }
WebSocketMessageReadStream class >> on: aConnection message: aMessage [

	^ self new setConnection: aConnection message: aMessage
]

{ #category : 'testing' }
WebSocketMessageReadStream >> atEnd [
	"Wait until something comes, or the end."

	[ position < chunk size ] whileFalse: [
			isAtEnd ifTrue: [ ^ true ].
			self readChunk ].
	^ false
]

{ #category : 'private' }
WebSocketMessageReadStream >> decode: bytes [
	"A character can be cut between two chunks. The text is known to be UTF-8."

	| all size |
	all := rest , bytes.
	size := self sizeOfWholeCharactersIn: all.
	rest := all allButFirst: size.
	^ WebSocketUTF8 decode: (all first: size)
]

{ #category : 'private' }
WebSocketMessageReadStream >> emptyChunk [

	^ message isText
		  ifTrue: [ '' ]
		  ifFalse: [ #[  ] ]
]

{ #category : 'testing' }
WebSocketMessageReadStream >> isBinary [

	^ message isText not
]

{ #category : 'testing' }
WebSocketMessageReadStream >> isText [

	^ message isText
]

{ #category : 'reading' }
WebSocketMessageReadStream >> next [
	"Answer a character or a byte, or nil at the end."

	self atEnd ifTrue: [ ^ nil ].
	^ chunk at: (position := position + 1)
]

{ #category : 'reading' }
WebSocketMessageReadStream >> next: anInteger [
	"Answer fewer elements at the end. Who limits a message asks for one more than it may have, so take no memory for what may never come."

	(anInteger = 0 or: [ self atEnd ]) ifTrue: [ ^ self emptyChunk ].
	^ self emptyChunk species new: (anInteger min: chunk size) streamContents: [ :stream |
			  | missing |
			  missing := anInteger.
			  [ missing > 0 and: [ self atEnd not ] ] whileTrue: [
					  | count |
					  count := missing min: chunk size - position.
					  stream next: count putAll: chunk startingAt: position + 1.
					  position := position + count.
					  missing := missing - count ] ]
]

{ #category : 'reading' }
WebSocketMessageReadStream >> nextChunk [
	"Answer what has arrived, at least one element. At the end it is empty."

	| rested |
	self atEnd ifTrue: [ ^ self emptyChunk ].
	rested := position = 0
		          ifTrue: [ chunk ]
		          ifFalse: [ chunk allButFirst: position ].
	position := chunk size.
	^ rested
]

{ #category : 'private' }
WebSocketMessageReadStream >> readChunk [

	| bytes |
	position := 0.
	chunk := self emptyChunk.
	bytes := connection nextChunkOf: message.
	bytes ifNil: [ ^ isAtEnd := true ].
	chunk := message isText
		         ifTrue: [ self decode: bytes ]
		         ifFalse: [ bytes ]
]

{ #category : 'initialization' }
WebSocketMessageReadStream >> setConnection: aConnection message: aMessage [

	connection := aConnection.
	message := aMessage.
	rest := #[  ].
	isAtEnd := false.
	position := 0.
	chunk := self emptyChunk
]

{ #category : 'private' }
WebSocketMessageReadStream >> sizeOfWholeCharactersIn: bytes [
	"The first byte of a character says how many follow it."

	| first index length |
	index := bytes size.
	[ index > 0 and: [ ((bytes at: index) bitAnd: 16rC0) = 16r80 ] ] whileTrue: [ index := index - 1 ].
	index = 0 ifTrue: [ ^ 0 ].
	first := bytes at: index.
	length := first < 16r80
		          ifTrue: [ 1 ]
		          ifFalse: [
				          first < 16rE0
					          ifTrue: [ 2 ]
					          ifFalse: [
							          first < 16rF0
								          ifTrue: [ 3 ]
								          ifFalse: [ 4 ] ] ].
	^ index + length - 1 <= bytes size
		  ifTrue: [ index + length - 1 ]
		  ifFalse: [ index - 1 ]
]

{ #category : 'reading' }
WebSocketMessageReadStream >> upToEnd [

	^ self emptyChunk species streamContents: [ :stream | [ self atEnd ] whileFalse: [ stream nextPutAll: self nextChunk ] ]
]
