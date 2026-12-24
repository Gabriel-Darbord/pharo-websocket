"
I test compression and decompression alone, without a connection.
"
Class {
	#name : 'WebSocketDeflateTest',
	#superclass : 'TestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
WebSocketDeflateTest >> deflate: aByteArray with: deflater [

	^ deflater
		  deflate: aByteArray
		  from: 1
		  to: aByteArray size
		  isLast: true
]

{ #category : 'helpers' }
WebSocketDeflateTest >> inflate: aByteArray with: inflater [

	^ ByteArray streamContents: [ :stream |
			  inflater
				  inflate: aByteArray
				  from: 1
				  to: aByteArray size
				  isLast: true
				  do: [ :bytes :start :stop | stream next: stop - start + 1 putAll: bytes startingAt: start ] ]
]

{ #category : 'helpers' }
WebSocketDeflateTest >> messages [
	"Always the same ones: empty, small, alike, long, and some that cannot be compressed."

	| random |
	random := Random seed: 7692.
	^ (1 to: 60) collect: [ :index |
			  | size |
			  size := #( 0 1 10 500 5000 40000 ) atRandom: random.
			  index \\ 3 = 0
				  ifTrue: [ (1 to: size) collect: [ :each | (random nextInteger: 256) - 1 ] as: ByteArray ]
				  ifFalse: [
						  (String streamContents: [ :stream |
								   [ stream position < size ] whileTrue: [
										   stream
											   << '{"id": ';
											   print: (random nextInteger: 500);
											   << ', "name": "some name"}' ] ]) asByteArray ] ]
]

{ #category : 'tests' }
WebSocketDeflateTest >> testAgainstAnotherInflater [
	"Pharo has one of its own, for files. It sees all messages as one, with the four bytes that RFC 7692 leaves out put back."

	| deflater compressed |
	deflater := WebSocketDeflater windowBits: 15 keepsWindow: true.
	compressed := ByteArray streamContents: [ :stream |
			              self messages do: [ :each |
					              stream
						              nextPutAll: (self deflate: each with: deflater);
						              nextPutAll: #[ 0 0 16rFF 16rFF ] ].
			              stream nextPutAll: #[ 1 0 0 16rFF 16rFF ] ].
	deflater release.
	self
		assert: (InflateStream on: compressed) upToEnd
		equals: (ByteArray streamContents: [ :stream | self messages do: [ :each | stream nextPutAll: each ] ])
]

{ #category : 'tests' }
WebSocketDeflateTest >> testEveryWindow [

	8 to: 15 do: [ :bits |
			#( true false ) do: [ :keeps |
					| deflater inflater |
					deflater := WebSocketDeflater windowBits: bits keepsWindow: keeps.
					inflater := WebSocketInflater windowBits: bits keepsWindow: keeps.
					self messages do: [ :each | self assert: (self inflate: (self deflate: each with: deflater) with: inflater) equals: each ].
					deflater release.
					inflater release ] ]
]

{ #category : 'tests' }
WebSocketDeflateTest >> testExamplesOfTheStandard [
	"RFC 7692, section 7.2.3."

	| inflater |
	inflater := WebSocketInflater windowBits: 15 keepsWindow: true.
	"One block, then the same again as a match into the window."
	self assert: (self inflate: #[ 16rF2 16r48 16rCD 16rC9 16rC9 16r07 16r00 ] with: inflater) asString equals: 'Hello'.
	self assert: (self inflate: #[ 16rF2 16r00 16r11 16r00 16r00 ] with: inflater) asString equals: 'Hello'.
	"A block that is not compressed, one that is marked as the last, two blocks."
	self
		assert: (self inflate: #[ 16r00 16r05 16r00 16rFA 16rFF 16r48 16r65 16r6C 16r6C 16r6F 16r00 ] with: inflater) asString
		equals: 'Hello'.
	self assert: (self inflate: #[ 16rF3 16r48 16rCD 16rC9 16rC9 16r07 16r00 16r00 ] with: inflater) asString equals: 'Hello'.
	self
		assert:
		(self inflate: #[ 16rF2 16r48 16r05 16r00 16r00 16r00 16rFF 16rFF 16rCA 16rC9 16rC9 16r07 16r00 ] with: inflater) asString
		equals: 'Hello'.
	self assert: (self inflate: #[ 16r00 ] with: inflater) equals: #[  ]
]

{ #category : 'tests' }
WebSocketDeflateTest >> testInPieces [
	"Compressed in pieces, and decompressed byte by byte."

	| deflater inflater bytes received |
	deflater := WebSocketDeflater windowBits: 12 keepsWindow: true.
	inflater := WebSocketInflater windowBits: 12 keepsWindow: true.
	bytes := self messages fifth , self messages second , self messages fourth.
	received := ByteArray streamContents: [ :stream |
			            1 to: bytes size by: 777 do: [ :start |
					            | piece isLast |
					            isLast := start + 777 > bytes size.
					            piece := deflater
						                     deflate: bytes
						                     from: start
						                     to: (start + 776 min: bytes size)
						                     isLast: isLast.
					            1 to: piece size do: [ :index |
							            inflater
								            inflate: piece
								            from: index
								            to: index
								            isLast: (isLast and: [ index = piece size ])
								            do: [ :part :first :last | stream next: last - first + 1 putAll: part startingAt: first ] ] ] ].
	self assert: received equals: bytes
]

{ #category : 'tests' }
WebSocketDeflateTest >> testInflaterForgetsItsWindow [
	"The second message points into the first one, which it must not when the window is not kept."

	| inflater |
	inflater := WebSocketInflater windowBits: 15 keepsWindow: false.
	self assert: (self inflate: #[ 16rF2 16r48 16rCD 16rC9 16rC9 16r07 16r00 ] with: inflater) asString equals: 'Hello'.
	self should: [ self inflate: #[ 16rF2 16r00 16r11 16r00 16r00 ] with: inflater ] raise: WebSocketProtocolError
]

{ #category : 'tests' }
WebSocketDeflateTest >> testMatchesStayInTheWindow [
	"The second half of the message is the first one again, 600 bytes back. A window of 512 bytes does not reach it."

	| random bytes sizes |
	random := Random seed: 1.
	bytes := (1 to: 600) collect: [ :each | (random nextInteger: 256) - 1 ] as: ByteArray.
	sizes := #( 9 11 ) collect: [ :bits |
		         (self deflate: bytes , bytes with: (WebSocketDeflater windowBits: bits keepsWindow: false)) size ].
	self assert: sizes first > 1200.
	self assert: sizes second < 700
]

{ #category : 'tests' }
WebSocketDeflateTest >> testMoreConnectionsThanEngines [
	"They take turns, so that each engine loses its window again and again."

	| pairs messages |
	messages := self messages.
	pairs := (1 to: WebSocketEnginePool largestIdle * 2 + 1) collect: [ :index |
		         (WebSocketDeflater windowBits: 15 keepsWindow: true) -> (WebSocketInflater windowBits: 15 keepsWindow: true) ].
	messages do: [ :each |
		pairs do: [ :pair | self assert: (self inflate: (self deflate: each with: pair key) with: pair value) equals: each ] ].
	pairs do: [ :pair |
			pair key release.
			pair value release ]
]

{ #category : 'tests' }
WebSocketDeflateTest >> testRefusesWhatIsNotCompressed [
	"A block of the type that does not exist, a wrong length, a match before the beginning, an end within a block."

	{
		#[ 16r07 0 ].
		#[ 16r00 5 0 0 0 1 2 3 4 5 0 ].
		#[ 16rF2 16r00 16r11 16r00 16r00 ].
		#[ 16rF2 16r48 ] } do: [ :each |
		self should: [ self inflate: each with: (WebSocketInflater windowBits: 15 keepsWindow: true) ] raise: WebSocketProtocolError ]
]

{ #category : 'tests' }
WebSocketDeflateTest >> testSmallMessageThatBecomesLarge [
	"The block is called with a part at a time, and stops when it has seen enough."

	| compressed count |
	compressed := self deflate: (ByteArray new: 5000000) with: (WebSocketDeflater windowBits: 15 keepsWindow: false).
	self assert: compressed size < 50000.
	count := 0.
	self
		should: [
				(WebSocketInflater windowBits: 15 keepsWindow: false)
					inflate: compressed
					from: 1
					to: compressed size
					isLast: true
					do: [ :bytes :start :stop |
							count := count + stop - start + 1.
							count > 100000 ifTrue: [ WebSocketProtocolError signal: 'enough' ] ] ]
		raise: WebSocketProtocolError.
	self assert: count < 170000
]

{ #category : 'tests' }
WebSocketDeflateTest >> testWindowIsKeptOrNot [

	| keeping forgetting text |
	text := 'The quick brown fox jumps over the lazy dog' asByteArray.
	keeping := WebSocketDeflater windowBits: 15 keepsWindow: true.
	forgetting := WebSocketDeflater windowBits: 15 keepsWindow: false.
	self assert: (self deflate: text with: forgetting) equals: (self deflate: text with: forgetting).
	self deflate: text with: keeping.
	self assert: (self deflate: text with: keeping) size < 10.
	keeping release
]
