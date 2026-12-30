"
I read the frames of the other side (RFC 6455, section 5), check them, and put the messages into the inbox.

	receiver readFrame

A payload is handled while it arrives: unmasked, decompressed, checked for UTF-8. So a frame may announce any length, and costs no memory for it.

I signal a WebSocketProtocolError with the right close code for everything that the protocol forbids.
"
Class {
	#name : 'WebSocketReceiver',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'input',
		'inbox',
		'expectsMask',
		'inflater',
		'utf8',
		'isInMessage',
		'isText',
		'isCompressed',
		'emptyFrames',
		'opcode',
		'isFinal',
		'length',
		'mask',
		'fruitless'
	],
	#category : 'WebSocket-Core-Frames',
	#package : 'WebSocket-Core',
	#tag : 'Frames'
}

{ #category : 'accessing' }
WebSocketReceiver class >> largestEmptyFrameCount [
	"Frames without a payload cost no memory, so nothing else would stop a message that has no end."

	^ 1024
]

{ #category : 'accessing' }
WebSocketReceiver class >> largestFruitlessSize [
	"Compressed data can go on without giving a byte, so the limit of a message would not stop it. A sender that means well needs some for the tables of a block."

	^ 65536
]

{ #category : 'accessing' }
WebSocketReceiver class >> largestUsefulRatio [
	"How many compressed bytes may stand for one. A sender that flushes after each byte needs about seven."

	^ 8
]

{ #category : 'private' }
WebSocketReceiver >> accept: bytes from: start to: stop [

	isText ifTrue: [ (utf8 accept: bytes from: start to: stop) ifFalse: [ self refuseText ] ].
	inbox add: bytes from: start to: stop
]

{ #category : 'private' }
WebSocketReceiver >> beginFrame [

	opcode = WebSocketFrame continuation ifFalse: [
			isInMessage := true.
			isText := opcode = WebSocketFrame text.
			emptyFrames := 0.
			fruitless := 0.
			utf8 reset.
			inbox begin: isText ].
	(length = 0 and: [ isFinal not ]) ifTrue: [
			emptyFrames := emptyFrames + 1.
			emptyFrames > self class largestEmptyFrameCount ifTrue: [
				self refuseEndless: 'A message has too many frames without a payload' ] ]
]

{ #category : 'private' }
WebSocketReceiver >> checkOpcode [

	opcode = WebSocketFrame continuation ifTrue: [
			isInMessage ifFalse: [ self refuse: 'A frame continues a message, but none has begun' ].
			^ self ].
	opcode <= WebSocketFrame binary ifTrue: [
			isInMessage ifTrue: [ self refuse: 'A message begins before the end of the one before' ].
			^ self ].
	(opcode between: WebSocketFrame close and: WebSocketFrame pong) ifFalse: [
		self refuse: 'A frame has the unknown opcode ' , opcode printString ].
	isFinal ifFalse: [ self refuse: 'A control frame is cut into pieces' ]
]

{ #category : 'private' }
WebSocketReceiver >> checkReservedBits: anInteger [
	"The first of the three says that a message is compressed, and stands in its first frame only."

	| mayBeCompressed |
	mayBeCompressed := inflater isNotNil and: [ opcode between: WebSocketFrame text and: WebSocketFrame binary ].
	(anInteger = 0 or: [ anInteger = 64 and: [ mayBeCompressed ] ]) ifFalse: [
		self refuse: 'A frame has a reserved bit that no extension uses' ].
	mayBeCompressed ifTrue: [ isCompressed := anInteger = 64 ].
	inflater ifNil: [ isCompressed := false ]
]

{ #category : 'initialization' }
WebSocketReceiver >> connection: aConnection input: anInput inbox: anInbox [

	connection := aConnection.
	input := anInput.
	inbox := anInbox
]

{ #category : 'initialization' }
WebSocketReceiver >> expectsMask: aBoolean [
	"A client masks its frames, a server does not."

	expectsMask := aBoolean
]

{ #category : 'private' }
WebSocketReceiver >> finishMessage [

	(isText and: [ utf8 isComplete not and: [ inbox isDiscarding not ] ]) ifTrue: [ self refuseText ].
	isInMessage := false.
	inbox finish
]

{ #category : 'private' }
WebSocketReceiver >> inflate: bytes from: start to: stop isLast: aBoolean [

	fruitless := fruitless + stop - start + 1.
	inflater
		inflate: bytes
		from: start
		to: stop
		isLast: aBoolean
		do: [ :inflated :first :last |
				| size |
				size := last - first + 1.
				fruitless := fruitless - (size * self class largestUsefulRatio) max: 0.
				self accept: inflated from: first to: last ].
	fruitless > self class largestFruitlessSize ifTrue: [
		self refuseEndless: 'A message has too much compressed data that gives nothing' ]
]

{ #category : 'initialization' }
WebSocketReceiver >> inflater: anInflaterOrNil [

	inflater := anInflaterOrNil
]

{ #category : 'initialization' }
WebSocketReceiver >> initialize [

	super initialize.
	utf8 := WebSocketUTF8 new.
	isInMessage := false.
	expectsMask := true.
	emptyFrames := 0
]

{ #category : 'private' }
WebSocketReceiver >> readClose: payload [

	| code reason |
	payload ifEmpty: [ ^ connection closeReceived: WebSocketCloseCode noCode reason: '' ].
	payload size = 1 ifTrue: [ self refuse: 'A close frame has half a code' ].
	code := (payload first bitShift: 8) + payload second.
	(WebSocketCloseCode canBeSent: code) ifFalse: [
		self refuse: 'A close frame has the code ' , code printString , ', which nobody may send' ].
	reason := payload allButFirst: 2.
	utf8 := WebSocketUTF8 new.
	((utf8 accept: reason) and: [ utf8 isComplete ]) ifFalse: [ self refuseText ].
	connection closeReceived: code reason: (WebSocketUTF8 decode: reason)
]

{ #category : 'private' }
WebSocketReceiver >> readControl [

	| payload |
	input need: length.
	payload := input next: length.
	mask ifNotNil: [
			mask
				applyTo: payload
				from: 1
				to: length
				skipping: 0 ].
	opcode = WebSocketFrame ping ifTrue: [ ^ connection pingReceived: payload ].
	opcode = WebSocketFrame pong ifTrue: [ ^ connection pongReceived: payload ].
	self readClose: payload
]

{ #category : 'private' }
WebSocketReceiver >> readData [

	| done count |
	self beginFrame.
	done := 0.
	[
		done < length ifTrue: [ input need: 1 ].
		count := length - done min: input available.
		inbox isDiscarding ifFalse: [ self readPart: count skipping: done ].
		input skip: count.
		done := done + count.
		done < length ] whileTrue.
	isFinal ifTrue: [ self finishMessage ]
]

{ #category : 'reading' }
WebSocketReceiver >> readFrame [

	self readHeader.
	opcode >= WebSocketFrame close
		ifTrue: [ self readControl ]
		ifFalse: [ self readData ]
]

{ #category : 'private' }
WebSocketReceiver >> readHeader [

	| first second |
	input need: 2.
	first := input next.
	second := input next.
	isFinal := first >= 128.
	opcode := first bitAnd: 15.
	self checkOpcode.
	self checkReservedBits: (first bitAnd: 16r70).
	second >= 128 = expectsMask ifFalse: [
			self refuse: (expectsMask
					 ifTrue: [ 'A frame of a client has no mask' ]
					 ifFalse: [ 'A frame of a server has a mask' ]) ].
	self readLength: (second bitAnd: 127).
	mask := expectsMask ifTrue: [
			        input need: 4.
			        WebSocketMask key: (input next: 4) ]
]

{ #category : 'private' }
WebSocketReceiver >> readLength: anInteger [
	"A length has to be written in the shortest way."

	length := anInteger.
	(opcode >= WebSocketFrame close and: [ length > WebSocketFrame largestControlPayload ]) ifTrue: [
		self refuse: 'A control frame has more than 125 bytes' ].
	length = 126 ifTrue: [
			length := self readNumber: 2.
			length < 126 ifTrue: [ self refuse: 'The length of a frame is not written in the shortest way' ].
			^ self ].
	length = 127 ifTrue: [
			length := self readNumber: 8.
			length >= (1 bitShift: 63) ifTrue: [ self refuse: 'The length of a frame has its highest bit set' ].
			length < 65536 ifTrue: [ self refuse: 'The length of a frame is not written in the shortest way' ] ]
]

{ #category : 'private' }
WebSocketReceiver >> readNumber: count [

	| number |
	input need: count.
	number := 0.
	count timesRepeat: [ number := (number bitShift: 8) bitOr: input next ].
	^ number
]

{ #category : 'private' }
WebSocketReceiver >> readPart: count skipping: done [

	| bytes start stop |
	bytes := input buffer.
	start := input start.
	stop := start + count - 1.
	mask ifNotNil: [
			mask
				applyTo: bytes
				from: start
				to: stop
				skipping: done ].
	isCompressed
		ifTrue: [
				self
					inflate: bytes
					from: start
					to: stop
					isLast: (isFinal and: [ done + count = length ]) ]
		ifFalse: [ self accept: bytes from: start to: stop ]
]

{ #category : 'reading' }
WebSocketReceiver >> readPingOrPong [
	"A ping can precede the pongs we expect after Close. The closed outbox ignores the reply. Stop at data or another Close."

	self readHeader.
	opcode < WebSocketFrame ping ifTrue: [ ^ false ].
	self readControl.
	^ true
]

{ #category : 'private' }
WebSocketReceiver >> refuse: aString [

	WebSocketProtocolError signal: aString
]

{ #category : 'private' }
WebSocketReceiver >> refuseEndless: aString [

	WebSocketProtocolError signalCode: WebSocketCloseCode policyViolation reason: aString
]

{ #category : 'private' }
WebSocketReceiver >> refuseText [

	WebSocketProtocolError signalCode: WebSocketCloseCode invalidData reason: 'A text is not UTF-8'
]
