"
I decompress DEFLATE (RFC 1951) from pieces that arrive one after the other. WebSocketInflater uses me.

	engine := WebSocketInflateEngine new.
	engine startFor: self history: #[  ].
	engine inflate: compressed from: 1 to: compressed size isLast: true do: [ :bytes :start :stop | ... ]

My superclass wants all bytes of a block at once, and it believes them. The primitive that makes it fast reads and copies without a look at the limits. So before I call it, I make sure of what it needs:

- There are always some bytes after the last one that it may read. What is left of a piece waits for the next piece.
- There are always 32,768 bytes of history in front of what it writes, the longest way back that a match can point. Before I have that many, I decode in Smalltalk, and check each distance.
- A code that means nothing leads to an entry of the table at which the primitive gives up.

My buffers are large, so WebSocketEnginePool shares me between the connections. My owner is the one whose history I still have.
"
Class {
	#name : 'WebSocketInflateEngine',
	#superclass : 'FastInflateStream',
	#instVars : [
		'owner',
		'sourceEnd',
		'isLast',
		'isFinalBlock',
		'historySize',
		'emitted'
	],
	#classVars : [
		'DistanceValues',
		'FixedDistances',
		'FixedLengths',
		'LengthValues'
	],
	#classInstVars : [
		'pool'
	],
	#category : 'WebSocket-Core-Compression',
	#package : 'WebSocket-Core',
	#tag : 'Compression'
}

{ #category : 'accessing' }
WebSocketInflateEngine class >> historyLimit [

	^ 32768
]

{ #category : 'class initialization' }
WebSocketInflateEngine class >> initialize [
	"The codes for lengths and distances that RFC 1951 leaves out lead to an entry that asks for more bits than there can be. Both the primitive and #decodeValueFrom: refuse it."

	| engine |
	LengthValues := LiteralLengthMap copy.
	LengthValues
		at: 287 put: self invalidEntry;
		at: 288 put: self invalidEntry.
	DistanceValues := DistanceMap copy.
	DistanceValues
		at: 31 put: self invalidEntry;
		at: 32 put: self invalidEntry.
	engine := self basicNew.
	FixedLengths := engine huffmanTableFrom: FixedLitCodes mappedBy: LengthValues.
	FixedDistances := engine huffmanTableFrom: FixedDistCodes mappedBy: DistanceValues
]

{ #category : 'accessing' }
WebSocketInflateEngine class >> invalidEntry [
	"MaxBits + 1 more bits."

	^ 17 bitShift: 24
]

{ #category : 'accessing' }
WebSocketInflateEngine class >> longestHeader [
	"In bytes, for a block with codes of its own: 3 + 14 + 19 * 3 bits, and at most 316 lengths of 7 + 7 bits."

	^ 570
]

{ #category : 'accessing' }
WebSocketInflateEngine class >> margin [
	"One length with its distance takes at most 48 bits."

	^ 8
]

{ #category : 'instance creation' }
WebSocketInflateEngine class >> new [

	^ self basicNew initialize
]

{ #category : 'accessing' }
WebSocketInflateEngine class >> outputSize [
	"How much I decompress before I hand it on."

	^ 65536
]

{ #category : 'accessing' }
WebSocketInflateEngine class >> pool [

	^ pool ifNil: [ pool := WebSocketEnginePool of: self ]
]

{ #category : 'accessing' }
WebSocketInflateEngine class >> sourceSize [

	^ 16384
]

{ #category : 'private' }
WebSocketInflateEngine >> addTail [
	"RFC 7692, section 7.2.2: these four bytes were left out. The zeros after them are never part of a message, but the primitive may read them."

	source
		replaceFrom: sourceEnd + 1
		to: sourceEnd + 4 + self class margin
		with: #[ 0 0 255 255 0 0 0 0 0 0 0 0 ]
		startingAt: 1.
	sourceEnd := sourceEnd + 4.
	isLast := true
]

{ #category : 'private' }
WebSocketInflateEngine >> beginBlock [
	"RFC 7692, section 7.2.3.4: more blocks may come after one that says it is the final one. They begin at a whole byte."

	| type |
	isFinalBlock := (self nextBits: 1) = 1.
	type := self nextBits: 2.
	state := BlockProceedBit.
	type = 0 ifTrue: [ ^ self beginStored ].
	type = 1 ifTrue: [
			litTable := FixedLengths.
			distTable := FixedDistances.
			^ self ].
	type = 2 ifTrue: [ ^ self beginDynamic ].
	self invalid: 'a block has an unknown type'
]

{ #category : 'private' }
WebSocketInflateEngine >> beginDynamic [

	| lengthCount distanceCount codeCount order codeLengths table |
	lengthCount := (self nextBits: 5) + 257.
	distanceCount := (self nextBits: 5) + 1.
	codeCount := (self nextBits: 4) + 4.
	(lengthCount > 286 or: [ distanceCount > 30 ]) ifTrue: [ self invalid: 'a block has too many codes' ].
	order := #( 16 17 18 0 8 7 9 6 10 5 11 4 12 3 13 2 14 1 15 ).
	codeLengths := Array new: 19 withAll: 0.
	1 to: codeCount do: [ :index | codeLengths at: (order at: index) + 1 put: (self nextBits: 3) ].
	self checkCodes: codeLengths canBeOne: false.
	table := self huffmanTableFrom: codeLengths mappedBy: nil.
	codeLengths := self decodeDynamicTable: lengthCount + distanceCount from: table.
	litTable := self lengthTableFrom: (codeLengths first: lengthCount).
	distTable := self distanceTableFrom: (codeLengths last: distanceCount)
]

{ #category : 'private' }
WebSocketInflateEngine >> beginStored [
	"distTable is how many bytes are still to be copied, as in my superclass."

	self nextBits: bitPos.
	distTable := self nextBits: 16.
	(self nextBits: 16) = (distTable bitXor: 16rFFFF) ifFalse: [ self invalid: 'a stored block has a wrong length' ].
	litTable := nil
]

{ #category : 'private' }
WebSocketInflateEngine >> canGoOn [

	isLast ifTrue: [ ^ state ~= StateNewBlock or: [ sourcePos < sourceEnd ] ].
	^ sourceEnd - sourcePos >= (state = StateNewBlock
		   ifTrue: [ self class longestHeader ]
		   ifFalse: [ self class margin ])
]

{ #category : 'private' }
WebSocketInflateEngine >> checkCodes: codeLengths canBeOne: aBoolean [
	"The codes have to fill the tree, no more and no less. Only a block that needs a single code may leave the other half of it empty."

	| free longest |
	free := 1 bitShift: 15.
	longest := 0.
	codeLengths do: [ :length |
			length > 0 ifTrue: [
					length > longest ifTrue: [ longest := length ].
					free := free - (1 bitShift: 15 - length) ] ].
	free = 0 ifTrue: [ ^ self ].
	(free > 0 and: [ aBoolean and: [ longest <= 1 ] ]) ifTrue: [ ^ self ].
	self invalid: 'the codes of a block do not fit together'
]

{ #category : 'initialization' }
WebSocketInflateEngine >> clear [

	owner := nil.
	readLimit := emitted := self class historyLimit.
	historySize := 0.
	self startMessage
]

{ #category : 'private' }
WebSocketInflateEngine >> copyStored [

	| count |
	count := distTable min: (sourceEnd - sourcePos min: collection size - readLimit).
	collection
		replaceFrom: readLimit + 1
		to: readLimit + count
		with: source
		startingAt: sourcePos + 1.
	readLimit := readLimit + count.
	sourcePos := sourcePos + count.
	distTable := distTable - count.
	distTable = 0 ifTrue: [ ^ state := StateNewBlock ].
	(isLast and: [ sourcePos >= sourceEnd ]) ifTrue: [ self invalid: 'a stored block is cut' ]
]

{ #category : 'private' }
WebSocketInflateEngine >> decodeDynamicTable: count from: table [
	"The last code can repeat a length more often than there is room, which my superclass does not expect."

	^ [ super decodeDynamicTable: count from: table ]
		  on: SubscriptOutOfBounds
		  do: [ self invalid: 'a block has too many codes' ]
]

{ #category : 'private' }
WebSocketInflateEngine >> distanceTableFrom: codeLengths [
	"A block without any match needs no code for a distance."

	self checkCodes: codeLengths canBeOne: true.
	^ (self huffmanTableFrom: codeLengths mappedBy: DistanceValues)
		  ifNil: [ WordArray with: (1 bitShift: 24) + 2 with: self class invalidEntry with: self class invalidEntry ]
		  ifNotNil: [ :table | self refuseEmptyEntriesOf: table ]
]

{ #category : 'private' }
WebSocketInflateEngine >> error: aString [

	self invalid: aString
]

{ #category : 'accessing' }
WebSocketInflateEngine >> history: anInteger [
	"The last bytes that I have decompressed, at most so many."

	^ collection copyFrom: readLimit - (historySize min: anInteger) + 1 to: readLimit
]

{ #category : 'decompressing' }
WebSocketInflateEngine >> inflate: bytes from: start to: stop isLast: aBoolean do: aBlock [
	"The block gets an array and the first and the last place in it, each time that there is something new."

	| index count |
	index := start.
	[
		self moveSourceToFront.
		count := stop - index + 1 min: self class sourceSize.
		source
			replaceFrom: sourceEnd + 1
			to: sourceEnd + count
			with: bytes
			startingAt: index.
		sourceEnd := sourceEnd + count.
		index := index + count.
		index > stop ifTrue: [ aBoolean ifTrue: [ self addTail ] ].
		self inflateDo: aBlock.
		index <= stop ] whileTrue
]

{ #category : 'private' }
WebSocketInflateEngine >> inflateBlock [

	sourceLimit := isLast
		               ifTrue: [ sourceEnd ]
		               ifFalse: [ sourceEnd - self class margin ].
	historySize < self class historyLimit
		ifTrue: [ self inflateCarefully ]
		ifFalse: [ self decompressBlock: litTable with: distTable ].
	(isLast and: [ sourcePos > sourceEnd or: [ sourcePos = sourceEnd and: [ state ~= StateNewBlock ] ] ]) ifTrue: [
		self invalid: 'the message ends within a block' ]
]

{ #category : 'private' }
WebSocketInflateEngine >> inflateCarefully [
	"The same as the primitive, for as long as a distance can point to a place before the first byte."

	| value extra length distance first |
	first := readLimit - historySize.
	[ readLimit - first < self class historyLimit and: [ sourcePos <= sourceLimit ] ] whileTrue: [
			value := self decodeValueFrom: litTable.
			value < 256
				ifTrue: [ collection at: (readLimit := readLimit + 1) put: value ]
				ifFalse: [
						value = 256 ifTrue: [ ^ state := StateNewBlock ].
						extra := (value bitShift: -16) - 1.
						length := value bitAnd: 16rFFFF.
						extra > 0 ifTrue: [ length := length + (self nextBits: extra) ].
						value := self decodeValueFrom: distTable.
						extra := value bitShift: -16.
						distance := value bitAnd: 16rFFFF.
						extra > 0 ifTrue: [ distance := distance + (self nextBits: extra) ].
						distance > (readLimit - first) ifTrue: [ self invalid: 'a match points before the first byte' ].
						readLimit + 1 to: readLimit + length do: [ :index | collection at: index put: (collection at: index - distance) ].
						readLimit := readLimit + length ] ]
]

{ #category : 'private' }
WebSocketInflateEngine >> inflateDo: aBlock [

	[ self canGoOn ] whileTrue: [
			collection size - readLimit < 300 ifTrue: [ self moveContentsToFront ].
			self inflateSome.
			readLimit > emitted ifTrue: [
					self class historyLimit > historySize ifTrue: [
						historySize := historySize + readLimit - emitted min: self class historyLimit ].
					aBlock value: collection value: emitted + 1 value: readLimit.
					emitted := readLimit ] ]
]

{ #category : 'private' }
WebSocketInflateEngine >> inflateSome [

	state = StateNewBlock ifTrue: [ self beginBlock ].
	litTable ifNil: [ self copyStored ] ifNotNil: [ self inflateBlock ].
	(state = StateNewBlock and: [ isFinalBlock ]) ifTrue: [ self nextBits: bitPos ]
]

{ #category : 'initialization' }
WebSocketInflateEngine >> initialize [

	super initialize.
	collection := ByteArray new: self class historyLimit + self class outputSize.
	source := ByteArray new: self class sourceSize + self class longestHeader + self class margin + 4.
	position := 0.
	self clear
]

{ #category : 'private' }
WebSocketInflateEngine >> invalid: aString [

	WebSocketProtocolError signalCode: WebSocketCloseCode invalidData reason: 'The compressed data is wrong: ' , aString
]

{ #category : 'private' }
WebSocketInflateEngine >> lengthTableFrom: codeLengths [

	| table |
	(codeLengths at: 257) = 0 ifTrue: [ self invalid: 'a block has no code for its end' ].
	self checkCodes: codeLengths canBeOne: true.
	table := self huffmanTableFrom: codeLengths mappedBy: LengthValues.
	^ codeLengths first = 0
		  ifTrue: [ self refuseEmptyEntriesOf: table ]
		  ifFalse: [ table ]
]

{ #category : 'private' }
WebSocketInflateEngine >> moveContentsToFront [
	"Everything in my buffer has been handed on."

	collection
		replaceFrom: 1
		to: self class historyLimit
		with: collection
		startingAt: readLimit - self class historyLimit + 1.
	readLimit := emitted := self class historyLimit
]

{ #category : 'private' }
WebSocketInflateEngine >> moveSourceToFront [

	| rest |
	rest := sourceEnd - sourcePos.
	source
		replaceFrom: 1
		to: rest
		with: source
		startingAt: sourcePos + 1.
	sourcePos := 0.
	sourceEnd := rest
]

{ #category : 'private' }
WebSocketInflateEngine >> nextByte [

	sourcePos >= sourceEnd ifTrue: [ self invalid: 'the message ends too early' ].
	^ source at: (sourcePos := sourcePos + 1)
]

{ #category : 'accessing' }
WebSocketInflateEngine >> owner [

	^ owner
]

{ #category : 'private' }
WebSocketInflateEngine >> refuseEmptyEntriesOf: table [
	"No code of the block leads there."

	table withIndexDo: [ :entry :index | entry = 0 ifTrue: [ table at: index put: self class invalidEntry ] ].
	^ table
]

{ #category : 'initialization' }
WebSocketInflateEngine >> startFor: anObject history: aByteArray [
	"The history is what its last messages end with, as #history has answered it."

	owner == anObject ifTrue: [ ^ self startMessage ].
	self clear.
	owner := anObject.
	historySize := aByteArray size.
	collection
		replaceFrom: readLimit - historySize + 1
		to: readLimit
		with: aByteArray
		startingAt: 1
]

{ #category : 'initialization' }
WebSocketInflateEngine >> startMessage [

	sourcePos := sourceEnd := sourceLimit := 0.
	bitBuf := bitPos := 0.
	state := StateNewBlock.
	litTable := distTable := nil.
	isFinalBlock := false.
	isLast := false
]
