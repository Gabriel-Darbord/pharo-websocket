"
I decompress what one connection receives (RFC 7692), while it arrives.

	inflater := WebSocketInflater windowBits: 15 keepsWindow: true.
	inflater inflate: compressed from: 1 to: compressed size isLast: true do: [ :bytes :start :stop | ... ]

The block gets at most 64 kilobytes at a time, in a buffer that is used again: who wants to keep them copies them. A small message can become a very large one, so it is up to the block to count, and to stop me with an error.

I signal a WebSocketProtocolError when the data is not compressed as RFC 1951 says.
"
Class {
	#name : 'WebSocketInflater',
	#superclass : 'Object',
	#instVars : [
		'windowBits',
		'keepsWindow',
		'history',
		'engine',
		'isEmpty'
	],
	#category : 'WebSocket-Core-Compression',
	#package : 'WebSocket-Core',
	#tag : 'Compression'
}

{ #category : 'instance creation' }
WebSocketInflater class >> windowBits: anInteger keepsWindow: aBoolean [

	^ self new initializeWindowBits: anInteger keepsWindow: aBoolean
]

{ #category : 'private' }
WebSocketInflater >> giveEngine [

	| given |
	keepsWindow ifFalse: [ engine clear ].
	given := engine.
	engine := nil.
	self pool give: given
]

{ #category : 'decompressing' }
WebSocketInflater >> inflate: bytes from: start to: stop isLast: aBoolean do: aBlock [
	"A message of no bytes at all is not compressed data, yet its meaning is clear, and other libraries accept it."

	start <= stop ifTrue: [ isEmpty := false ].
	isEmpty ifTrue: [ ^ self ].
	engine ifNil: [ self takeEngine ].
	engine
		inflate: bytes
		from: start
		to: stop
		isLast: aBoolean
		do: aBlock.
	aBoolean ifTrue: [
			isEmpty := true.
			self giveEngine ]
]

{ #category : 'initialization' }
WebSocketInflater >> initializeWindowBits: anInteger keepsWindow: aBoolean [

	windowBits := anInteger.
	keepsWindow := aBoolean.
	history := #[  ].
	isEmpty := true
]

{ #category : 'accessing' }
WebSocketInflater >> keepHistoryOf: anEngine [

	history := anEngine history: (1 bitShift: windowBits)
]

{ #category : 'private' }
WebSocketInflater >> pool [

	^ WebSocketInflateEngine pool
]

{ #category : 'initialization' }
WebSocketInflater >> release [
	"My connection has ended. An engine in the middle of a message is of no use to anybody."

	engine := nil.
	self pool forget: self
]

{ #category : 'private' }
WebSocketInflater >> takeEngine [

	engine := self pool takeFor: self.
	engine startFor: self history: history.
	history := #[  ]
]
