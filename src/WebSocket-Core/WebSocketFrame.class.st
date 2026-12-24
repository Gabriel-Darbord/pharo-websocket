"
I am a frame to be sent (RFC 6455, section 5.2).

	(WebSocketFrame opcode: WebSocketFrame text payload: 'Hello' utf8Encoded) asByteArrayMaskedBy: nil

My payload is a part of an array, which I never change. A client masks its frames, a server does not. A compressed message has the first reserved bit set in its first frame (RFC 7692).

My class side knows the opcodes. WebSocketReceiver reads frames, and it does so without me, because it handles a payload while it arrives.
"
Class {
	#name : 'WebSocketFrame',
	#superclass : 'Object',
	#instVars : [
		'opcode',
		'isFinal',
		'isCompressed',
		'bytes',
		'start',
		'stop'
	],
	#category : 'WebSocket-Core-Frames',
	#package : 'WebSocket-Core',
	#tag : 'Frames'
}

{ #category : 'opcodes' }
WebSocketFrame class >> binary [

	^ 2
]

{ #category : 'opcodes' }
WebSocketFrame class >> close [

	^ 8
]

{ #category : 'instance creation' }
WebSocketFrame class >> close: aCode reason: aString [
	"The reason is cut to what fits, between two characters. Without a code there is no payload."

	| reason size |
	aCode ifNil: [ ^ self opcode: self close payload: #[  ] ].
	reason := WebSocketUTF8 encode: aString.
	size := reason size min: self largestControlPayload - 2.
	[ size < reason size and: [ size > 0 and: [ ((reason at: size + 1) bitAnd: 16rC0) = 16r80 ] ] ] whileTrue: [ size := size - 1 ].
	^ self opcode: self close payload: (ByteArray streamContents: [ :stream |
				   stream
					   nextPut: (aCode bitShift: -8);
					   nextPut: (aCode bitAnd: 255);
					   next: size putAll: reason startingAt: 1 ])
]

{ #category : 'opcodes' }
WebSocketFrame class >> continuation [

	^ 0
]

{ #category : 'accessing' }
WebSocketFrame class >> largestControlPayload [

	^ 125
]

{ #category : 'accessing' }
WebSocketFrame class >> largestHeader [
	"Two bytes, eight for the length, four for the mask."

	^ 14
]

{ #category : 'instance creation' }
WebSocketFrame class >> opcode: anInteger bytes: aByteArray from: start to: stop [

	^ self new
		  setOpcode: anInteger
		  bytes: aByteArray
		  from: start
		  to: stop
]

{ #category : 'instance creation' }
WebSocketFrame class >> opcode: anInteger payload: aByteArray [

	^ self new
		  setOpcode: anInteger
		  bytes: aByteArray
		  from: 1
		  to: aByteArray size
]

{ #category : 'opcodes' }
WebSocketFrame class >> ping [

	^ 9
]

{ #category : 'opcodes' }
WebSocketFrame class >> pong [

	^ 10
]

{ #category : 'opcodes' }
WebSocketFrame class >> text [

	^ 1
]

{ #category : 'converting' }
WebSocketFrame >> asByteArrayMaskedBy: aMaskOrNil [

	| buffer |
	buffer := ByteArray new: self size.
	^ buffer first: (self writeInto: buffer after: 0 maskedBy: aMaskOrNil)
]

{ #category : 'accessing' }
WebSocketFrame >> charge [
	"How many bytes of the outbox are free once I am sent."

	self isControl ifTrue: [ ^ 0 ].
	^ isFinal
		  ifTrue: [ self payloadSize + WebSocketOutgoingMessage charge ]
		  ifFalse: [ self payloadSize ]
]

{ #category : 'compressing' }
WebSocketFrame >> deflatedBy: aDeflater [

	| compressed |
	compressed := aDeflater
		              deflate: bytes
		              from: start
		              to: stop
		              isLast: isFinal.
	^ (self class opcode: opcode payload: compressed)
		  isFinal: isFinal;
		  isCompressed: opcode ~= self class continuation;
		  yourself
]

{ #category : 'initialization' }
WebSocketFrame >> initialize [

	super initialize.
	isFinal := true.
	isCompressed := false
]

{ #category : 'testing' }
WebSocketFrame >> isCompressed [

	^ isCompressed
]

{ #category : 'accessing' }
WebSocketFrame >> isCompressed: aBoolean [

	isCompressed := aBoolean
]

{ #category : 'testing' }
WebSocketFrame >> isControl [

	^ opcode >= self class close
]

{ #category : 'testing' }
WebSocketFrame >> isFinal [

	^ isFinal
]

{ #category : 'accessing' }
WebSocketFrame >> isFinal: aBoolean [

	isFinal := aBoolean
]

{ #category : 'accessing' }
WebSocketFrame >> opcode [

	^ opcode
]

{ #category : 'accessing' }
WebSocketFrame >> payloadSize [

	^ stop - start + 1
]

{ #category : 'initialization' }
WebSocketFrame >> setOpcode: anInteger bytes: aByteArray from: first to: last [

	opcode := anInteger.
	bytes := aByteArray.
	start := first.
	stop := last
]

{ #category : 'accessing' }
WebSocketFrame >> size [
	"Of all my bytes when I am masked, which is never less than without."

	^ self class largestHeader + self payloadSize
]

{ #category : 'writing' }
WebSocketFrame >> writeHeaderInto: buffer after: index isMasked: isMasked [

	| size maskBit |
	size := self payloadSize.
	maskBit := isMasked
		           ifTrue: [ 128 ]
		           ifFalse: [ 0 ].
	buffer at: index + 1 put: opcode + (isFinal
			 ifTrue: [ 128 ]
			 ifFalse: [ 0 ]) + (isCompressed
			 ifTrue: [ 64 ]
			 ifFalse: [ 0 ]).
	size < 126 ifTrue: [
			buffer at: index + 2 put: maskBit + size.
			^ index + 2 ].
	size < 65536 ifTrue: [
			buffer at: index + 2 put: maskBit + 126.
			^ self
				  writeSize: size
				  bytes: 2
				  into: buffer
				  after: index + 2 ].
	buffer at: index + 2 put: maskBit + 127.
	^ self
		  writeSize: size
		  bytes: 8
		  into: buffer
		  after: index + 2
]

{ #category : 'writing' }
WebSocketFrame >> writeInto: buffer after: index maskedBy: aMaskOrNil [
	"Answer the place of my last byte. The buffer has room for my size."

	| place |
	place := self writeHeaderInto: buffer after: index isMasked: aMaskOrNil isNotNil.
	aMaskOrNil ifNotNil: [
			buffer
				replaceFrom: place + 1
				to: place + 4
				with: aMaskOrNil key
				startingAt: 1.
			place := place + 4 ].
	buffer
		replaceFrom: place + 1
		to: place + self payloadSize
		with: bytes
		startingAt: start.
	aMaskOrNil ifNotNil: [
			aMaskOrNil
				applyTo: buffer
				from: place + 1
				to: place + self payloadSize
				skipping: 0 ].
	^ place + self payloadSize
]

{ #category : 'writing' }
WebSocketFrame >> writeSize: size bytes: count into: buffer after: index [

	1 to: count do: [ :offset | buffer at: index + offset put: ((size bitShift: 8 * (offset - count)) bitAnd: 255) ].
	^ index + count
]
