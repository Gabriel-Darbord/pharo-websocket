"
I am the key of four bytes that hides the payload of a frame which a client sends (RFC 6455, section 5.3). Applying me a second time gives the payload back.

	bytes := 'Hello' utf8Encoded.
	mask := WebSocketMask random.
	mask applyTo: bytes from: 1 to: bytes size skipping: 0

The key has to come from a strong source, so that a page cannot choose what a proxy sees. I take it from the random bytes of the system, and where there are none from a chain of SHA-256.

Long payloads go through BitBlt, which combines whole words.
"
Class {
	#name : 'WebSocketMask',
	#superclass : 'Object',
	#instVars : [
		'key'
	],
	#classVars : [
		'Lock'
	],
	#classInstVars : [
		'randomBytes',
		'position'
	],
	#category : 'WebSocket-Core-Frames',
	#package : 'WebSocket-Core',
	#tag : 'Frames'
}

{ #category : 'private - random' }
WebSocketMask class >> forgetRandomBytes [
	"Two copies of an image must not go on with the same bytes."

	randomBytes := #[  ].
	position := 0
]

{ #category : 'private - random' }
WebSocketMask class >> hashedBytes [
	"For Windows. The generator of UUIDs is seeded from the clock and the machine. SHA-256 keeps one key from telling the next one."

	^ SHA256 hashMessage: (ByteArray streamContents: [ :stream |
				   3 timesRepeat: [ stream nextPutAll: UUID new asByteArray ].
				   stream nextPutAll: Time microsecondClockValue asByteArray.
				   stream nextPutAll: randomBytes ])
]

{ #category : 'class initialization' }
WebSocketMask class >> initialize [

	Lock := Mutex new.
	self forgetRandomBytes
]

{ #category : 'instance creation' }
WebSocketMask class >> key: aByteArray [

	^ self basicNew initializeKey: aByteArray
]

{ #category : 'private - random' }
WebSocketMask class >> moreRandomBytes [

	| source |
	source := '/dev/urandom' asFileReference.
	^ [ source binaryReadStreamDo: [ :stream | stream next: 4096 ] ]
		  on: Error
		  do: [ self hashedBytes ]
]

{ #category : 'private - random' }
WebSocketMask class >> nextRandomKey [

	position + 4 > randomBytes size ifTrue: [
			randomBytes := self moreRandomBytes.
			position := 0 ].
	position := position + 4.
	^ randomBytes copyFrom: position - 3 to: position
]

{ #category : 'instance creation' }
WebSocketMask class >> random [

	^ self key: (Lock critical: [ self nextRandomKey ])
]

{ #category : 'accessing' }
WebSocketMask class >> shortSize [
	"Below this size, preparing BitBlt takes longer than the bytes."

	^ 128
]

{ #category : 'private' }
WebSocketMask >> applyBytesTo: bytes from: start to: stop skipping: count [

	| shift |
	shift := count - start.
	start to: stop do: [ :index | bytes at: index put: ((bytes at: index) bitXor: (key at: (index + shift bitAnd: 3) + 1)) ]
]

{ #category : 'applying' }
WebSocketMask >> applyTo: bytes from: start to: stop skipping: count [
	"count is how many bytes of the payload came before these. BitBlt works on words of the whole array, so the bytes before the first word and after the last one are done alone."

	| firstWord lastWord wordStart wordStop |
	stop - start < self class shortSize ifTrue: [
			^ self
				  applyBytesTo: bytes
				  from: start
				  to: stop
				  skipping: count ].
	firstWord := start + 2 // 4.
	lastWord := stop // 4.
	wordStart := firstWord * 4 + 1.
	wordStop := lastWord * 4.
	self
		applyBytesTo: bytes
		from: start
		to: wordStart - 1
		skipping: count.
	self
		applyWordsTo: bytes
		from: firstWord
		to: lastWord
		skipping: count + wordStart - start.
	self
		applyBytesTo: bytes
		from: wordStop + 1
		to: stop
		skipping: count + wordStop + 1 - start
]

{ #category : 'private' }
WebSocketMask >> applyWordsTo: bytes from: firstWord to: lastWord skipping: count [
	"The words are counted from 0, and the last one is not included. Every processor that Pharo runs on keeps the lowest byte of a word first."

	| word |
	lastWord > firstWord ifFalse: [ ^ self ].
	word := 0.
	0 to: 3 do: [ :index | word := word bitOr: ((key at: (count + index bitAnd: 3) + 1) bitShift: 8 * index) ].
	(BitBlt toForm: (Form extent: lastWord @ 1 depth: 32 bits: bytes))
		fillColor: (Bitmap with: word);
		combinationRule: Form reverse;
		destRect: (firstWord @ 0 corner: lastWord @ 1);
		copyBits
]

{ #category : 'initialization' }
WebSocketMask >> initializeKey: aByteArray [

	self initialize.
	key := aByteArray
]

{ #category : 'accessing' }
WebSocketMask >> key [

	^ key
]
