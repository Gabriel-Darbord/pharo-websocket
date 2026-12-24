"
I test the check and the conversion of texts.
"
Class {
	#name : 'WebSocketUTF8Test',
	#superclass : 'TestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
WebSocketUTF8Test >> isValid: aByteArray [
	"In one piece, and cut at every place: the answer must be the same."

	| utf8 whole |
	utf8 := WebSocketUTF8 new.
	whole := (utf8 accept: aByteArray) and: [ utf8 isComplete ].
	0 to: aByteArray size do: [ :cut |
			| cutResult |
			utf8 := WebSocketUTF8 new.
			cutResult := (utf8 accept: (aByteArray first: cut)) and: [
				             (utf8 accept: (aByteArray allButFirst: cut)) and: [ utf8 isComplete ] ].
			self assert: cutResult equals: whole ].
	^ whole
]

{ #category : 'tests' }
WebSocketUTF8Test >> testBordersOfEachLength [

	#( 0 16r7F 16r80 16r7FF 16r800 16rD7FF 16rE000 16rFEFF 16rFFFF 16r10000 16r10FFFF ) do: [ :code |
			| string bytes |
			string := String with: $a with: (Character codePoint: code) with: $z.
			bytes := WebSocketUTF8 encode: string.
			self assert: bytes equals: (ZnUTF8Encoder new encodeString: string).
			self assert: (self isValid: bytes).
			self assert: (WebSocketUTF8 decode: bytes) equals: string ]
]

{ #category : 'tests' }
WebSocketUTF8Test >> testEveryPairOfBytes [
	"A character of two bytes: 16rC2 to 16rDF, then 16r80 to 16rBF."

	| utf8 |
	utf8 := WebSocketUTF8 new.
	128 to: 255 do: [ :first |
			0 to: 255 do: [ :second |
					utf8 reset.
					self
						assert: ((utf8 accept: (ByteArray with: first with: second)) and: [ utf8 isComplete ])
						equals: ((first between: 16rC2 and: 16rDF) and: [ second between: 16r80 and: 16rBF ]) ] ]
]

{ #category : 'tests' }
WebSocketUTF8Test >> testInvalid [
	"RFC 3629: no longer form than needed, no half of a surrogate pair, nothing above 16r10FFFF."

	{
		#[ 16r80 ].
		#[ 16rBF ].
		#[ 16rC0 16r80 ].
		#[ 16rC1 16rBF ].
		#[ 16rC2 ].
		#[ 16rC2 16rC2 ].
		#[ 16rE0 16r9F 16rBF ].
		#[ 16rE2 16r82 ].
		#[ 16rE2 16r82 65 ].
		#[ 16rED 16rA0 16r80 ].
		#[ 16rED 16rBF 16rBF ].
		#[ 16rF0 16r8F 16rBF 16rBF ].
		#[ 16rF0 16r9F 16r98 ].
		#[ 16rF4 16r90 16r80 16r80 ].
		#[ 16rF5 16r80 16r80 16r80 ].
		#[ 16rFF ] } do: [ :each |
			self deny: (self isValid: each).
			self deny: (self isValid: 'abcdefgh' asByteArray , each , 'xyz' asByteArray) ]
]

{ #category : 'tests' }
WebSocketUTF8Test >> testStringsOfEveryKind [
	"A ByteString with characters above 127, a WideString of ASCII only, a Symbol."

	| latin wide |
	latin := String with: (Character codePoint: 16rE9) with: $a.
	self assert: (WebSocketUTF8 encode: latin) equals: #[ 16rC3 16rA9 97 ].
	wide := WideString new: 2 withAll: $b.
	self assert: (WebSocketUTF8 encode: wide) equals: #[ 98 98 ].
	self assert: (WebSocketUTF8 encode: #symbol) equals: 'symbol' asByteArray.
	self assert: (WebSocketUTF8 encode: '') equals: #[  ]
]
