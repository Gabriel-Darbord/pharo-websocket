"
I am the bytes and the characters from which all messages of a run are cut. The first half is hard to compress, the second half is easy, and has only characters of one byte.
"
Class {
	#name : 'WebSocketExchangePool',
	#superclass : 'Object',
	#instVars : [
		'bytes',
		'text'
	],
	#category : 'WebSocket-Checks-Exchanges',
	#package : 'WebSocket-Checks',
	#tag : 'Exchanges'
}

{ #category : 'accessing' }
WebSocketExchangePool class >> halfSize [

	^ 131072
]

{ #category : 'instance creation' }
WebSocketExchangePool class >> seed: anInteger [

	^ self new setSeed: anInteger
]

{ #category : 'private' }
WebSocketExchangePool >> characterFor: anInteger [
	"A letter, a space, an end of a line, or one of two, three or four bytes."

	anInteger < 52 ifTrue: [ ^ Character codePoint: 97 + (anInteger \\ 26) ].
	anInteger < 56 ifTrue: [ ^ Character space ].
	anInteger < 60 ifTrue: [ ^ Character codePoint: 16rE9 ].
	anInteger < 62 ifTrue: [ ^ Character codePoint: 16r20AC ].
	^ anInteger = 62
		  ifTrue: [ Character codePoint: 16r1F600 ]
		  ifFalse: [ Character lf ]
]

{ #category : 'accessing' }
WebSocketExchangePool >> contentsIsText: aBoolean from: start size: size [
	"The start counts from 0, as in the other languages."

	| contents |
	aBoolean ifFalse: [ ^ bytes copyFrom: start + 1 to: start + size ].
	contents := text copyFrom: start + 1 to: start + size.
	^ (contents allSatisfy: [ :each | each asInteger < 256 ])
		  ifTrue: [ contents asByteString ]
		  ifFalse: [ contents ]
]

{ #category : 'initialization' }
WebSocketExchangePool >> setSeed: anInteger [

	| random half |
	random := WebSocketExchangeRandom seed: anInteger index: 0.
	half := self class halfSize.
	bytes := ByteArray new: 2 * half.
	text := WideString new: 2 * half.
	1 to: half do: [ :index |
			bytes at: index put: (random pick: 256).
			text at: index put: (self characterFor: (random pick: 64)) ].
	half + 1 to: 2 * half do: [ :index |
			bytes at: index put: 97 + (random pick: 4).
			text at: index put: (Character codePoint: 97 + (random pick: 3)) ]
]
