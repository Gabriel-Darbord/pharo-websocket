"
I compress what one connection sends (RFC 7692). A message may come in several pieces, and each piece can be sent as soon as I answer it.

	deflater := WebSocketDeflater windowBits: 15 keepsWindow: true.
	deflater deflate: bytes from: 1 to: bytes size isLast: true

When I keep the window, a message can refer to the messages before it, and gets much smaller when they are alike. The other side has to do the same, so the two agree on it in the handshake: see WebSocketDeflateParameters.
"
Class {
	#name : 'WebSocketDeflater',
	#superclass : 'Object',
	#instVars : [
		'windowBits',
		'keepsWindow',
		'history'
	],
	#category : 'WebSocket-Core-Compression',
	#package : 'WebSocket-Core',
	#tag : 'Compression'
}

{ #category : 'instance creation' }
WebSocketDeflater class >> windowBits: anInteger keepsWindow: aBoolean [

	^ self new initializeWindowBits: anInteger keepsWindow: aBoolean
]

{ #category : 'compressing' }
WebSocketDeflater >> deflate: bytes from: start to: stop isLast: aBoolean [

	| engine compressed |
	engine := self pool takeFor: self.
	engine startFor: self history: history windowBits: windowBits.
	history := #[  ].
	compressed := engine
		              compress: bytes
		              from: start
		              to: stop
		              isLast: aBoolean.
	(aBoolean and: [ keepsWindow not ]) ifTrue: [ engine clear ].
	self pool give: engine.
	^ compressed
]

{ #category : 'initialization' }
WebSocketDeflater >> initializeWindowBits: anInteger keepsWindow: aBoolean [

	windowBits := anInteger.
	keepsWindow := aBoolean.
	history := #[  ]
]

{ #category : 'accessing' }
WebSocketDeflater >> keepHistoryOf: engine [

	history := engine history
]

{ #category : 'private' }
WebSocketDeflater >> pool [

	^ WebSocketDeflateEngine pool
]

{ #category : 'initialization' }
WebSocketDeflater >> release [
	"My connection has ended."

	self pool forget: self
]
