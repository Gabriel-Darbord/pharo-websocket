"
I am the other side of a connection in the tests. I send the bytes that a test gives me, right or wrong, and read frames as they are. I use nothing of the library for it, so that a fault in it cannot hide itself.

	peer send: #[ 16r81 5 ] , 'Hello' asByteArray.
	peer nextFrame    ""-> an array: the first byte, the payload""
"
Class {
	#name : 'WebSocketRawPeer',
	#superclass : 'Object',
	#instVars : [
		'transport',
		'received'
	],
	#category : 'WebSocket-Tests-Support',
	#package : 'WebSocket-Tests',
	#tag : 'Support'
}

{ #category : 'instance creation' }
WebSocketRawPeer class >> on: aTransport [

	^ self new setTransport: aTransport
]

{ #category : 'private' }
WebSocketRawPeer >> bytesOf: anInteger count: count [

	^ (count - 1 to: 0 by: -1) collect: [ :place | (anInteger bitShift: -8 * place) bitAnd: 255 ] as: ByteArray
]

{ #category : 'closing' }
WebSocketRawPeer >> close [

	transport close
]

{ #category : 'reading' }
WebSocketRawPeer >> framesUntilEnd [

	| frame |
	^ Array streamContents: [ :stream | [ (frame := self nextFrame) isNil ] whileFalse: [ stream nextPut: frame ] ]
]

{ #category : 'private' }
WebSocketRawPeer >> headerOf: firstByte size: size maskBit: maskBit [

	size < 126 ifTrue: [ ^ ByteArray with: firstByte with: maskBit + size ].
	size < 65536 ifTrue: [ ^ (ByteArray with: firstByte with: maskBit + 126) , (self bytesOf: size count: 2) ].
	^ (ByteArray with: firstByte with: maskBit + 127) , (self bytesOf: size count: 8)
]

{ #category : 'private' }
WebSocketRawPeer >> mask: aByteArray with: key [

	^ aByteArray collectWithIndex: [ :byte :index | byte bitXor: (key at: index - 1 \\ 4 + 1) ]
]

{ #category : 'private' }
WebSocketRawPeer >> next: anInteger [
	"Answer nil when the connection has ended."

	| bytes |
	bytes := #[  ].
	[ bytes size < anInteger ] whileTrue: [
			received atEnd ifTrue: [ self readMore ifFalse: [ ^ nil ] ].
			bytes := bytes , (received next: (anInteger - bytes size min: received size - received position)) ].
	^ bytes
]

{ #category : 'reading' }
WebSocketRawPeer >> nextFrame [
	"Answer the first byte and the payload, without its mask, or nil when the connection has ended."

	| first second key payload |
	first := self next: 1.
	first ifNil: [ ^ nil ].
	second := (self next: 1) first.
	payload := self readSize: (second bitAnd: 127).
	key := second >= 128 ifTrue: [ self next: 4 ].
	payload := self next: payload.
	key ifNotNil: [ payload := self mask: payload with: key ].
	^ {
		  first first.
		  payload }
]

{ #category : 'private' }
WebSocketRawPeer >> readMore [
	"Answer whether something has come."

	| buffer count wasOpen |
	buffer := ByteArray new: 65536.
	[
		wasOpen := transport isOpen.
		(count := transport receiveInto: buffer startingAt: 1) = 0 ] whileTrue: [
			wasOpen ifFalse: [ ^ false ].
			transport waitForInput: 100 ].
	received := (buffer first: count) readStream.
	^ true
]

{ #category : 'private' }
WebSocketRawPeer >> readSize: anInteger [

	anInteger = 126 ifTrue: [ ^ (self next: 2) asInteger ].
	anInteger = 127 ifTrue: [ ^ (self next: 8) asInteger ].
	^ anInteger
]

{ #category : 'sending' }
WebSocketRawPeer >> send: aByteArray [

	transport
		send: aByteArray
		from: 1
		to: aByteArray size
		within: 5000
]

{ #category : 'sending' }
WebSocketRawPeer >> sendFrame: firstByte payload: aByteArray [
	"As a server does, without a mask."

	self send: (self headerOf: firstByte size: aByteArray size maskBit: 0) , aByteArray
]

{ #category : 'sending' }
WebSocketRawPeer >> sendMaskedFrame: firstByte payload: aByteArray [
	"As a client does."

	| key |
	key := #[ 16r37 16rFA 16r21 16r3D ].
	self send: (self headerOf: firstByte size: aByteArray size maskBit: 128) , key , (self mask: aByteArray with: key)
]

{ #category : 'sending' }
WebSocketRawPeer >> sendMessages: anInteger [
	"Small texts, all in one part, as a client."

	self send: (ByteArray streamContents: [ :stream | anInteger timesRepeat: [ stream nextPutAll: #[ 16r81 16r81 0 0 0 0 97 ] ] ])
]

{ #category : 'initialization' }
WebSocketRawPeer >> setTransport: aTransport [

	transport := aTransport.
	received := ReadStream on: #[  ]
]
