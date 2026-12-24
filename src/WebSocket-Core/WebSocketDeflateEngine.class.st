"
I compress with DEFLATE (RFC 1951), one piece after the other. WebSocketDeflater uses me.

	engine := WebSocketDeflateEngine new.
	engine startFor: self history: #[  ] windowBits: 15.
	compressed := engine compress: bytes from: 1 to: bytes size isLast: true

What I answer ends at a whole byte, so that it can be sent at once. After the last piece of a message I leave out the four bytes that RFC 7692, section 7.2.1, takes away.

My superclass finds the matches, with a primitive that always looks 32,768 bytes back. For a smaller window I let it see no more than the window: half of it is history, and half is new. The tables that it searches are large, so WebSocketEnginePool shares me between the connections. My owner is the one whose history I still have.

I choose the codes of each block myself. My superclass builds the trees of a dynamic block even for ten bytes, which takes longer than everything else, and it takes the longer one of the fixed and the dynamic codes.
"
Class {
	#name : 'WebSocketDeflateEngine',
	#superclass : 'ZipWriteStream',
	#instVars : [
		'owner',
		'historyLimit',
		'positionLimit'
	],
	#pools : [
		'ZipConstants'
	],
	#classInstVars : [
		'pool'
	],
	#category : 'WebSocket-Core-Compression',
	#package : 'WebSocket-Core',
	#tag : 'Compression'
}

{ #category : 'instance creation' }
WebSocketDeflateEngine class >> new [

	^ self basicNew initialize
]

{ #category : 'accessing' }
WebSocketDeflateEngine class >> pool [

	^ pool ifNil: [ pool := WebSocketEnginePool of: self ]
]

{ #category : 'initialization' }
WebSocketDeflateEngine >> clear [

	owner := nil.
	position := blockPosition := blockStart := 0.
	self clearHashTables.
	self initializeNewBlock
]

{ #category : 'initialization' }
WebSocketDeflateEngine >> clearHashTables [
	"An entry of hashTail is found only by way of hashHead, and it is written before that."

	hashHead atAllPut: 0
]

{ #category : 'compressing' }
WebSocketDeflateEngine >> compress: bytes from: start to: stop isLast: aBoolean [

	| index count |
	index := start.
	[ index <= stop ] whileTrue: [
			position >= positionLimit ifTrue: [ self moveContentsToFront ].
			count := stop - index + 1 min: positionLimit - position.
			collection
				replaceFrom: position + 1
				to: position + count
				with: bytes
				startingAt: index.
			position := position + count.
			index := index + count.
			self findMatchesThen: [ self sendBlock ] ].
	blockPosition > blockStart ifTrue: [ self sendBlock ].
	self endPiece: aBoolean.
	^ self takeEncoded
]

{ #category : 'accessing' }
WebSocketDeflateEngine >> dynamicBlockMinimum [
	"With fewer literals and matches than this, the codes of a dynamic block take more time and room than they save."

	^ 256
]

{ #category : 'private' }
WebSocketDeflateEngine >> endPiece: isLast [
	"An empty stored block ends at a whole byte. Its last four bytes are always the same."

	encoder nextBits: 3 put: StoredBlock.
	encoder flushBits.
	isLast ifTrue: [ ^ self ].
	encoder nextBits: 16 put: 0.
	encoder nextBits: 16 put: 16rFFFF
]

{ #category : 'private' }
WebSocketDeflateEngine >> findMatchesThen: aBlock [
	"The block is for when there is no more room for what has been found. The hash is that of the next two bytes, which may not have been there yet when the last search ended."

	1 to: MinMatch - 1 do: [ :offset | hashValue := self updateHashAt: blockPosition + offset ].
	[ blockPosition < position ] whileTrue: [
		(self deflateBlock: position - 1 chainLength: self hashChainLength goodMatch: self goodMatchLength) ifTrue: [ aBlock value ] ]
]

{ #category : 'private' }
WebSocketDeflateEngine >> fixedBlockSize [
	"In bits."

	| size |
	size := 3.
	1 to: literalFreq size do: [ :index |
			| frequency |
			(frequency := literalFreq at: index) > 0 ifTrue: [
					size := size + (frequency * (FixedLiteralTree bitLengthAt: index - 1)).
					index > (EndBlock + 1) ifTrue: [ size := size + (frequency * (ExtraLengthBits at: index - 1 - EndBlock)) ] ] ].
	1 to: distanceFreq size do: [ :index | size := size + ((distanceFreq at: index) * (5 + (ExtraDistanceBits at: index))) ].
	^ size
]

{ #category : 'accessing' }
WebSocketDeflateEngine >> goodMatchLength [

	^ 32
]

{ #category : 'accessing' }
WebSocketDeflateEngine >> hashChainLength [
	"How many places to try. More costs time, and seldom makes a message much smaller."

	^ 32
]

{ #category : 'accessing' }
WebSocketDeflateEngine >> history [
	"What a match in the next message can point to."

	| limit |
	limit := historyLimit = 0
		         ifTrue: [ positionLimit ]
		         ifFalse: [ historyLimit ].
	^ collection copyFrom: (position - limit max: 0) + 1 to: position
]

{ #category : 'initialization' }
WebSocketDeflateEngine >> initialize [

	super initialize.
	collection := ByteArray new: WindowSize * 2.
	writeLimit := collection size.
	encoder := ZipEncoder on: (ByteArray new: 4096).
	position := 0.
	blockStart := 0.
	self windowBits: MaxBits
]

{ #category : 'private' }
WebSocketDeflateEngine >> moveContentsToFront [

	| delta |
	litCount > 4096 ifTrue: [ self sendBlock ].
	delta := blockPosition - historyLimit.
	collection
		replaceFrom: 1
		to: position - delta
		with: collection
		startingAt: delta + 1.
	position := position - delta.
	blockPosition := blockPosition - delta.
	blockStart := blockStart - delta.
	historyLimit = 0
		ifTrue: [ self clearHashTables ]
		ifFalse: [ self moveHashTablesBy: delta ]
]

{ #category : 'private' }
WebSocketDeflateEngine >> moveHashTablesBy: delta [
	"The place of an entry in hashTail comes from its position, so the entries move along. My superclass forgets that, and loses most matches."

	| shift first rest |
	self updateHashTable: hashHead delta: delta.
	self updateHashTable: hashTail delta: delta.
	shift := delta bitAnd: WindowMask.
	first := hashTail copyFrom: 1 to: shift.
	rest := hashTail size - shift.
	hashTail
		replaceFrom: 1
		to: rest
		with: hashTail
		startingAt: shift + 1.
	hashTail
		replaceFrom: rest + 1
		to: hashTail size
		with: first
		startingAt: 1
]

{ #category : 'accessing' }
WebSocketDeflateEngine >> owner [

	^ owner
]

{ #category : 'private' }
WebSocketDeflateEngine >> sendBlock [
	"The bytes of a block are gone from my buffer when it began before the last move. Then it cannot be stored."

	| fixedSize storedSize |
	fixedSize := self fixedBlockSize.
	storedSize := blockStart < 0
		              ifTrue: [ SmallInteger maxVal ]
		              ifFalse: [ self storedBlockSize ].
	(litCount >= self dynamicBlockMinimum and: [ self sendDynamicBlockSmallerThan: (fixedSize min: storedSize) ]) ifFalse: [
			storedSize < fixedSize
				ifTrue: [
						self
							sendHeader: StoredBlock;
							sendStoredBlock ]
				ifFalse: [
						self
							sendHeader: FixedBlock;
							sendFixedBlock ] ].
	self startBlock
]

{ #category : 'private' }
WebSocketDeflateEngine >> sendDynamicBlockSmallerThan: aSize [
	"Answer whether it was sent. Building a tree can fail, when some literals are many times as frequent as others."

	| literalTree distanceTree lengths lengthFrequencies lengthTree |
	[
		literalTree := ZipEncoderTree buildTreeFrom: literalFreq maxDepth: MaxBits.
		distanceTree := ZipEncoderTree buildTreeFrom: distanceFreq maxDepth: MaxBits.
		lengths := literalTree bitLengths , distanceTree bitLengths.
		lengthFrequencies := WordArray new: MaxBitLengthCodes.
		self scanBitLengths: lengths into: lengthFrequencies.
		lengthTree := ZipEncoderTree buildTreeFrom: lengthFrequencies maxDepth: MaxBitLengthBits ]
		on: Error
		do: [ ^ false ].
	(self
		 dynamicBlockSizeFor: literalTree
		 and: distanceTree
		 using: lengthTree
		 and: lengthFrequencies) < aSize ifFalse: [ ^ false ].
	self sendHeader: DynamicBlock.
	self
		sendDynamicBlock: lengthTree
		literalTree: literalTree
		distanceTree: distanceTree
		bitLengths: lengths.
	^ true
]

{ #category : 'private' }
WebSocketDeflateEngine >> sendHeader: blockType [

	encoder nextBits: 3 put: (blockType bitShift: 1)
]

{ #category : 'private' }
WebSocketDeflateEngine >> sendStoredBlock [
	"The same as my superclass, without a send for each byte."

	| size |
	size := blockPosition - blockStart.
	encoder flushBits.
	encoder nextBits: 16 put: size.
	encoder nextBits: 16 put: (size bitXor: 16rFFFF).
	encoder flush.
	encoder encodedStream next: size putAll: collection startingAt: blockStart + 1
]

{ #category : 'private' }
WebSocketDeflateEngine >> startBlock [

	self initializeNewBlock.
	blockStart := blockPosition
]

{ #category : 'initialization' }
WebSocketDeflateEngine >> startFor: anObject history: aByteArray windowBits: anInteger [
	"The history is what its last messages end with, as #history has answered it. The tables are made again from it."

	owner == anObject ifTrue: [ ^ self ].
	self clear.
	self windowBits: anInteger.
	collection
		replaceFrom: 1
		to: aByteArray size
		with: aByteArray
		startingAt: 1.
	position := aByteArray size.
	self findMatchesThen: [ self startBlock ].
	self startBlock.
	owner := anObject
]

{ #category : 'private' }
WebSocketDeflateEngine >> takeEncoded [

	| encoded |
	encoder flush.
	encoded := encoder encodedStream contents.
	encoder encodedStream reset.
	^ encoded
]

{ #category : 'initialization' }
WebSocketDeflateEngine >> windowBits: anInteger [
	"To move the tables along costs as much as to compress several thousand bytes. A small window has less, so it starts again without a history when it is full."

	anInteger = MaxBits
		ifTrue: [ "The primitive needs room for one more match behind the last position."
				historyLimit := WindowSize.
				positionLimit := collection size - MaxMatch - MinMatch ]
		ifFalse: [
				positionLimit := 1 bitShift: anInteger.
				historyLimit := positionLimit < 8192
					                ifTrue: [ 0 ]
					                ifFalse: [ positionLimit // 2 ] ]
]
