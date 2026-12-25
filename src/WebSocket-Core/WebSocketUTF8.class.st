"
I check that a text is UTF-8 while its bytes arrive, so that a connection can close at the first wrong byte. A character may be cut anywhere.

	check := WebSocketUTF8 new.
	check accept: #[ 72 226 130 ].
	check isComplete. ""false, one byte of the last character is missing""
	check accept: #[ 172 ].
	check isComplete

I keep how many bytes the character still needs, and the lowest and the highest value of the next byte. With these limits, no character has more bytes than it needs, none is half of a pair of UTF-16, and none is above U+10FFFF.

My class side turns a text into bytes and back. A decoder of Zinc would leave the character U+FEFF out, which belongs to the message.
"
Class {
	#name : 'WebSocketUTF8',
	#superclass : 'Object',
	#instVars : [
		'needed',
		'lowest',
		'highest'
	],
	#classVars : [
		'NotASCII'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'converting' }
WebSocketUTF8 class >> decode: aByteArray [
	"The bytes have been checked before."

	| first |
	first := self indexOfNotASCIIIn: aByteArray startingAt: 1.
	^ first = 0
		  ifTrue: [ aByteArray asString ]
		  ifFalse: [ self decodeWide: aByteArray ]
]

{ #category : 'private' }
WebSocketUTF8 class >> decodeWide: bytes [
	"A text whose characters are all below 256 becomes a ByteString, as everywhere in Pharo."

	| count highest result index code byte size |
	count := 0.
	highest := 0.
	bytes do: [ :each |
			(each bitAnd: 16rC0) = 16r80 ifFalse: [ count := count + 1 ].
			each > highest ifTrue: [ highest := each ] ].
	result := (highest <= 16rC3
		           ifTrue: [ ByteString ]
		           ifFalse: [ WideString ]) new: count.
	index := 0.
	size := bytes size.
	count := 0.
	[ index < size ] whileTrue: [
			byte := bytes at: (index := index + 1).
			code := byte.
			byte >= 16rC0 ifTrue: [
					code := byte bitAnd: (byte >= 16rF0
							         ifTrue: [ 7 ]
							         ifFalse: [
									         byte >= 16rE0
										         ifTrue: [ 15 ]
										         ifFalse: [ 31 ] ]).
					(byte >= 16rF0
						 ifTrue: [ 3 ]
						 ifFalse: [
								 byte >= 16rE0
									 ifTrue: [ 2 ]
									 ifFalse: [ 1 ] ]) timesRepeat: [ code := (code bitShift: 6) + ((bytes at: (index := index + 1)) bitAnd: 63) ] ].
			result at: (count := count + 1) put: (Character value: code) ].
	^ result
]

{ #category : 'converting' }
WebSocketUTF8 class >> encode: aString [

	^ (aString isByteString and: [ (self indexOfNotASCIIIn: aString startingAt: 1) = 0 ])
		  ifTrue: [ aString asByteArray ]
		  ifFalse: [ self encodeWide: aString ]
]

{ #category : 'private' }
WebSocketUTF8 class >> encodeWide: aString [

	| bytes index |
	bytes := ByteArray new: (aString inject: 0 into: [ :size :each | size + (self sizeOf: each asInteger) ]).
	index := 0.
	aString do: [ :each |
			| code size |
			code := each asInteger.
			size := self sizeOf: code.
			size = 1
				ifTrue: [ bytes at: index + 1 put: code ]
				ifFalse: [
						size to: 2 by: -1 do: [ :place |
								bytes at: index + place put: 16r80 + (code bitAnd: 63).
								code := code bitShift: -6 ].
						bytes at: index + 1 put: (#( 0 16rC0 16rE0 16rF0 ) at: size) + code ].
			index := index + size ].
	^ bytes
]

{ #category : 'private' }
WebSocketUTF8 class >> indexOfNotASCIIIn: aStringOrByteArray startingAt: anInteger [
	"Answers 0 when there is none."

	^ ByteString findFirstInString: aStringOrByteArray inSet: NotASCII startingAt: anInteger
]

{ #category : 'class initialization' }
WebSocketUTF8 class >> initialize [

	NotASCII := ByteArray new: 256.
	129 to: 256 do: [ :index | NotASCII at: index put: 1 ]
]

{ #category : 'private' }
WebSocketUTF8 class >> sizeOf: aCodePoint [

	aCodePoint < 16r80 ifTrue: [ ^ 1 ].
	aCodePoint < 16r800 ifTrue: [ ^ 2 ].
	((aCodePoint between: 16rD800 and: 16rDFFF) or: [ aCodePoint > 16r10FFFF ]) ifTrue: [
		WebSocketError signal: ('The character U+{1} has no form in UTF-8' format: { aCodePoint printStringHex }) ].
	^ aCodePoint < 16r10000
		  ifTrue: [ 3 ]
		  ifFalse: [ 4 ]
]

{ #category : 'checking' }
WebSocketUTF8 >> accept: bytes [

	^ self accept: bytes from: 1 to: bytes size
]

{ #category : 'checking' }
WebSocketUTF8 >> accept: bytes from: start to: stop [
	"Answers false at the first byte that cannot stand where it is."

	| index byte |
	index := start.
	[ index <= stop ] whileTrue: [
			needed = 0
				ifTrue: [
						index := self skipASCII: bytes from: index to: stop.
						index > stop ifTrue: [ ^ true ].
						(self beginCharacter: (bytes at: index)) ifFalse: [ ^ false ] ]
				ifFalse: [
						byte := bytes at: index.
						(byte < lowest or: [ byte > highest ]) ifTrue: [ ^ false ].
						lowest := 16r80.
						highest := 16rBF.
						needed := needed - 1 ].
			index := index + 1 ].
	^ true
]

{ #category : 'private' }
WebSocketUTF8 >> beginCharacter: byte [
	"The byte is not ASCII. RFC 3629, section 4."

	byte < 16rC2 ifTrue: [ ^ false ].
	byte < 16rE0 ifTrue: [
			needed := 1.
			^ true ].
	byte < 16rF0 ifTrue: [
			needed := 2.
			byte = 16rE0 ifTrue: [ lowest := 16rA0 ].
			byte = 16rED ifTrue: [ highest := 16r9F ].
			^ true ].
	byte > 16rF4 ifTrue: [ ^ false ].
	needed := 3.
	byte = 16rF0 ifTrue: [ lowest := 16r90 ].
	byte = 16rF4 ifTrue: [ highest := 16r8F ].
	^ true
]

{ #category : 'initialization' }
WebSocketUTF8 >> initialize [

	super initialize.
	self reset
]

{ #category : 'testing' }
WebSocketUTF8 >> isComplete [

	^ needed = 0
]

{ #category : 'initialization' }
WebSocketUTF8 >> reset [

	needed := 0.
	lowest := 16r80.
	highest := 16rBF
]

{ #category : 'private' }
WebSocketUTF8 >> skipASCII: bytes from: start to: stop [
	"Answers where the next byte stands that is not ASCII, or a place after stop. The primitive is worth its call only for a longer text."

	| next |
	start to: (stop min: start + 7) do: [ :index | (bytes at: index) >= 16r80 ifTrue: [ ^ index ] ].
	start + 7 >= stop ifTrue: [ ^ stop + 1 ].
	next := self class indexOfNotASCIIIn: bytes startingAt: start + 8.
	^ next = 0
		  ifTrue: [ stop + 1 ]
		  ifFalse: [ next ]
]
