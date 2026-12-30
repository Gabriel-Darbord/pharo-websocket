"
I am one WebSocket connection, on the side of the client or of the server. WebSocketClient and WebSocketHandler open me.

	socket := WebSocketClient open: 'wss://example.org/chat'.
	socket send: 'Hello'.
	socket receive.
	socket close

A message is a String or a ByteArray: a text or a binary message.

Several processes may use me at the same time. #send: comes back when the message is in the queue. When the other side reads slowly, the queue fills, and #send: waits; #trySend: does not. Only one process should receive.

When the connection is closed, whoever uses me gets a WebSocketClosed, which knows why. Messages that arrived before are still received first, unless it was this side that closed.

I have one process that reads, for as long as I am open, and one that writes, for as long as there is something to send. They have the priority of the process that needed them.

For messages that do not fit into memory there are #receiveStream, #sendTextDo: and #sendBinaryDo:. WebSocketOptions has the limits and the times.
"
Class {
	#name : 'WebSocket',
	#superclass : 'Object',
	#instVars : [
		'transport',
		'isClient',
		'options',
		'subprotocol',
		'compression',
		'gate',
		'inbox',
		'outbox',
		'receiver',
		'writer',
		'inflater',
		'deflater',
		'closeCode',
		'closeReason',
		'isCloseReceived',
		'isFailed',
		'isEnded',
		'closeDeadline',
		'heardAt',
		'askedAt',
		'pingsSent',
		'pingsAnswered',
		'input'
	],
	#classInstVars : [
		'connections',
		'lock'
	],
	#category : 'WebSocket-Core-Connection',
	#package : 'WebSocket-Core',
	#tag : 'Connection'
}

{ #category : 'instance creation' }
WebSocket class >> clientOn: aTransport [
	"The handshake is done. Send #start next."

	^ self new transport: aTransport isClient: true
]

{ #category : 'closing' }
WebSocket class >> closeAll: aCollection within: aDuration [
	"Say to all at once that this side goes away. Those who have not answered in time are left without a word."

	| end |
	end := Time millisecondClockValue + aDuration asMilliSeconds.
	aCollection do: [ :each | each startClosing: WebSocketCloseCode goingAway reason: 'This side stops' ].
	aCollection do: [ :each | each waitUntilClosedFor: (end - Time millisecondClockValue max: 0) ].
	aCollection do: [ :each | each abort ]
]

{ #category : 'accessing' }
WebSocket class >> connections [
	"Those that are open or still closing."

	^ lock critical: [ connections asArray ]
]

{ #category : 'class initialization' }
WebSocket class >> initialize [
	"Loading a newer version keeps the connections."

	lock ifNil: [ lock := Mutex new ].
	connections ifNil: [ connections := IdentitySet new ].
	SessionManager default registerNetworkClassNamed: self name
]

{ #category : 'accessing' }
WebSocket class >> longestWait [
	"In milliseconds. The process that reads looks at the socket again after it, even when nothing has told it to."

	^ 60000
]

{ #category : 'accessing' }
WebSocket class >> millisecondsOfSilence [
	"After it, a server that leaves takes it that nothing more is on its way."

	^ 200
]

{ #category : 'accessing' }
WebSocket class >> millisecondsToLeave [
	"How long I still read when the closing handshake is done, or cannot be. A client lets the server close the network connection first (RFC 6455, section 7.1.1). And when a socket closes while something that nobody has read is there, the system tells the other side that the connection is broken, so that it may never see the close frame."

	^ 1000
]

{ #category : 'private' }
WebSocket class >> register: aConnection [

	lock critical: [ connections add: aConnection ]
]

{ #category : 'private' }
WebSocket class >> releaseEngines [

	WebSocketDeflateEngine pool removeAll.
	WebSocketInflateEngine pool removeAll
]

{ #category : 'instance creation' }
WebSocket class >> serverOn: aTransport [
	"The handshake is done. Send #start next."

	^ self new transport: aTransport isClient: false
]

{ #category : 'system startup' }
WebSocket class >> shutDown: isQuitting [
	"The image is saved, or quits, or both. An image that goes on keeps its connections."

	self releaseEngines.
	isQuitting ifTrue: [ self closeAll: self connections within: self timeToQuit ]
]

{ #category : 'system startup' }
WebSocket class >> startUp: isStarting [
	"The connections of a saved image have stayed with the image that was saved. This runs once the system is ready, so that an error is shown as others are."

	isStarting ifFalse: [ ^ self ].
	WebSocketMask forgetRandomBytes.
	SessionManager default currentSession addDeferredStartupAction: [ self connections do: [ :each | each abort ] ]
]

{ #category : 'accessing' }
WebSocket class >> timeToQuit [
	"For all connections together."

	^ 2 seconds
]

{ #category : 'class initialization' }
WebSocket class >> unload [

	SessionManager default unregisterClassNamed: self name
]

{ #category : 'private' }
WebSocket class >> unregister: aConnection [

	lock critical: [ connections remove: aConnection ifAbsent: [ ] ]
]

{ #category : 'closing' }
WebSocket >> abort [
	"End the connection at once, without a word to the other side."

	gate critical: [
			isEnded ifFalse: [
					isCloseReceived ifFalse: [ self noteCode: WebSocketCloseCode abnormal reason: 'This side has ended the connection' ].
					isFailed := true.
					inbox discard.
					outbox end ] ].
	transport destroy.
	self waitUntilClosed
]

{ #category : 'private' }
WebSocket >> add: bytes to: aMessage [
	"For a WebSocketMessageWriteStream."

	outbox add: bytes to: aMessage ifClosed: [ self signalClosed ]
]

{ #category : 'reading' }
WebSocket >> brokenBy: anError [
	"The connection has ended without a closing handshake, or has to."

	gate critical: [
			(isFailed or: [ isCloseReceived ]) ifFalse: [
					isFailed := true.
					self noteCode: WebSocketCloseCode abnormal reason: anError messageText ] ]
]

{ #category : 'private' }
WebSocket >> bytesOf: aCollection [
	"Answer a copy, which lets the application go on using its bytes. What does not fit into a byte is an error here, where the one who sends sees it, and not later in the process that writes."

	aCollection isString ifTrue: [ WebSocketError signal: 'A binary message has bytes, and no characters' ].
	^ [ ByteArray withAll: aCollection ]
		  on: Error
		  do: [ WebSocketError signal: 'A message is a String, or a ByteArray' ]
]

{ #category : 'private' }
WebSocket >> checkCloseDeadline: now [

	(closeDeadline isNotNil and: [ now >= closeDeadline ]) ifTrue: [
		WebSocketTimeout signal: 'The other side has not closed in time' ]
]

{ #category : 'private' }
WebSocket >> checkSilence: now [

	(options pingInterval isNil or: [ outbox isClosed ]) ifTrue: [ ^ self ].
	askedAt ifNotNil: [
			now - askedAt >= options pingTimeout asMilliSeconds ifTrue: [ WebSocketTimeout signal: 'The other side does not answer' ].
			^ self ].
	now - heardAt >= options pingInterval asMilliSeconds ifTrue: [
			self sendPing.
			askedAt := now ]
]

{ #category : 'closing' }
WebSocket >> close [
	"Tell the other side that there is nothing more to say, and wait until the connection is closed. What waits to be sent is sent before. What waits to be received is dropped."

	self close: WebSocketCloseCode normal reason: ''
]

{ #category : 'closing' }
WebSocket >> close: aCode reason: aString [
	"The reason is cut when it has more than 123 bytes."

	self startClosing: aCode reason: aString.
	self waitUntilClosed
]

{ #category : 'accessing' }
WebSocket >> closeCode [
	"A number of WebSocketCloseCode, or nil while I am open. It is that of the other side when it has sent one. When I had to close because the other side broke a rule, it is mine, and when the connection ended without a close frame it is 1006."

	^ closeCode
]

{ #category : 'accessing' }
WebSocket >> closeReason [

	^ closeReason
]

{ #category : 'private' }
WebSocket >> closeReceived: aCode reason: aString [

	gate critical: [
			isCloseReceived := true.
			self noteCode: aCode reason: aString.
			inbox end ]
]

{ #category : 'accessing' }
WebSocket >> compression [

	^ compression
]

{ #category : 'initialization' }
WebSocket >> compression: aWebSocketDeflateParametersOrNil [
	"What the two sides have agreed on, or nil when messages are not compressed."

	compression := aWebSocketDeflateParametersOrNil
]

{ #category : 'initialization' }
WebSocket >> createReceiver: aByteArray [

	input := WebSocketInput for: self on: transport startingWith: aByteArray.
	receiver := WebSocketReceiver new.
	receiver
		connection: self input: input inbox: inbox;
		inflater: inflater;
		expectsMask: isClient not
]

{ #category : 'initialization' }
WebSocket >> createWriter [

	writer := WebSocketWriter new.
	writer
		connection: self transport: transport outbox: outbox;
		deflater: deflater;
		isMasking: isClient;
		timeout: options sendTimeout asMilliSeconds.
	outbox writer: writer
]

{ #category : 'reading' }
WebSocket >> end [

	[
		transport close.
		outbox end.
		self class unregister: self.
		self releaseEngines ] ensure: [
			gate critical: [
					closeCode ifNil: [ self noteCode: WebSocketCloseCode abnormal reason: 'The process that reads was terminated' ].
					inbox end.
					isEnded := true.
					gate signalAll ] ]
]

{ #category : 'reading' }
WebSocket >> errorWhileReading [
	"Answer the error, or nil when both sides have closed as they should. Nothing is done about it here, because a handler runs before the locks of the code that failed are free. An error that nobody expects is a fault of this library: the other side gets 1011, and #closeReason has its description."

	^ [
		  [
			  self readAll.
			  nil ]
			  on: WebSocketError
			  do: [ :error | error ] ]
		  on: Error
		  do: [ :error |
				  WebSocketProtocolError new
					  code: WebSocketCloseCode internalError;
					  messageText: error description;
					  yourself ]
]

{ #category : 'reading' }
WebSocket >> failWith: aCode reason: aString [
	"RFC 6455, section 7.1.7: tell the other side why, and expect nothing more from it. The messages before the fault were good, and whoever waits for them gets the chance to answer."

	Processor yield.
	gate critical: [
			isFailed ifFalse: [
					isFailed := true.
					self noteCode: aCode reason: aString ].
			inbox end.
			outbox closeAfterFaultWith: (WebSocketFrame close: aCode reason: aString) ].
	self waitUntilCloseSent.
	self leave
]

{ #category : 'private' }
WebSocket >> finish: aMessage [

	outbox finish: aMessage ifClosed: [ self signalClosed ]
]

{ #category : 'reading' }
WebSocket >> finishClosing [
	"The other side has sent its close frame. It can still answer pings that crossed it. Closing TCP with unread pongs can reset the connection before it reads our reply."

	outbox closeWith: (WebSocketFrame close: (closeCode = WebSocketCloseCode noCode ifFalse: [ closeCode ]) reason: '').
	self waitUntilCloseSent.
	isClient ifTrue: [ ^ self leave ].
	pingsAnswered < pingsSent ifTrue: [ self waitForPongs ]
]

{ #category : 'sending' }
WebSocket >> flush [
	"Wait until the network has taken everything."

	gate
		when: [ isEnded or: [ outbox pendingBytes = 0 ] ]
		do: [ ]
		within: nil
		ifTimedOut: [ ]
]

{ #category : 'initialization' }
WebSocket >> initialize [

	super initialize.
	gate := WebSocketGate new.
	options := WebSocketOptions new.
	closeReason := ''.
	isCloseReceived := isFailed := isEnded := false.
	pingsSent := pingsAnswered := 0
]

{ #category : 'reading' }
WebSocket >> inputArrived [
	"The process yields, so that somebody who sends without a pause does not keep the others from running."

	heardAt := self now.
	askedAt := nil.
	self checkCloseDeadline: heardAt.
	Processor yield
]

{ #category : 'testing' }
WebSocket >> isClient [

	^ isClient
]

{ #category : 'testing' }
WebSocket >> isClosed [
	"Whether the closing is over, and the network connection too."

	^ isEnded
]

{ #category : 'testing' }
WebSocket >> isCompressed [

	^ compression isNotNil
]

{ #category : 'testing' }
WebSocket >> isOpen [
	"Whether messages can be sent."

	^ outbox isClosed not
]

{ #category : 'testing' }
WebSocket >> isSecure [

	^ transport isSecure
]

{ #category : 'reading' }
WebSocket >> leave [
	"See #millisecondsToLeave on my class side. A server that hears nothing more does not have to wait so long."

	| end |
	end := self now + self class millisecondsToLeave.
	[
		[
			closeDeadline := isClient
				                 ifTrue: [ end ]
				                 ifFalse: [ self now + self class millisecondsOfSilence min: end ].
			input
				skipAll;
				readMore ] repeat ]
		on: WebSocketError
		do: [ ]
]

{ #category : 'private' }
WebSocket >> messageNotFinished [
	"The other side has a part of the message, and there is no way to take it back. So the connection closes, unless it does already: then what has arrived is still to be received."

	gate critical: [
			(self isOpen and: [ isCloseReceived not ]) ifTrue: [
				self startClosing: WebSocketCloseCode internalError reason: 'A message was not finished' ] ]
]

{ #category : 'receiving' }
WebSocket >> messagesDo: aBlock [
	"Give each message to the block, until the connection closes for whatever reason. #closeCode tells it afterwards."

	| message |
	[ (message := inbox takeWithin: nil ifTimedOut: [ ]) isNotNil ] whileTrue: [ aBlock value: message contents ]
]

{ #category : 'private' }
WebSocket >> millisecondsUntilNextCheck: now [

	closeDeadline ifNotNil: [ ^ closeDeadline - now max: 1 ].
	options pingInterval ifNil: [ ^ self class longestWait ].
	^ (askedAt
		   ifNil: [ heardAt + options pingInterval asMilliSeconds - now ]
		   ifNotNil: [ askedAt + options pingTimeout asMilliSeconds - now ]) max: 1
]

{ #category : 'private' }
WebSocket >> nextChunkOf: aMessage [
	"For a WebSocketMessageReadStream. Answer nil at the end."

	^ inbox nextChunkOf: aMessage ifClosed: [
			  (aMessage isDropped and: [ inbox isEnded not and: [ inbox isDiscarding not ] ]) ifTrue: [
				  WebSocketError signal: 'The rest of this message was dropped, because the next one was asked for' ].
			  self signalClosed ]
]

{ #category : 'private' }
WebSocket >> noteCode: aCode reason: aString [

	closeCode := aCode.
	closeReason := aString
]

{ #category : 'private' }
WebSocket >> now [

	^ Time millisecondClockValue
]

{ #category : 'accessing' }
WebSocket >> options [

	^ options
]

{ #category : 'initialization' }
WebSocket >> options: aWebSocketOptions [

	options := aWebSocketOptions copy
]

{ #category : 'accessing' }
WebSocket >> pendingBytes [
	"What waits to be sent."

	^ outbox pendingBytes
]

{ #category : 'sending' }
WebSocket >> ping [
	"Answer how long the other side takes to answer, as a Duration."

	| start number |
	start := Time microsecondClockValue.
	number := self sendPing ifNil: [ ^ self signalClosed ].
	gate
		when: [ pingsAnswered >= number or: [ isEnded ] ]
		do: [ ]
		within: options pingTimeout asMilliSeconds
		ifTimedOut: [ ^ WebSocketTimeout signal: 'The other side does not answer a ping' ].
	pingsAnswered >= number ifFalse: [ ^ self signalClosed ].
	^ Duration microSeconds: Time microsecondClockValue - start
]

{ #category : 'private' }
WebSocket >> pingReceived: payload [

	outbox addControl: (WebSocketFrame opcode: WebSocketFrame pong payload: payload)
]

{ #category : 'private' }
WebSocket >> pongReceived: payload [
	"A pong that answers nothing is allowed. Who answers a ping has seen those before it too."

	| number |
	payload size = 8 ifFalse: [ ^ self ].
	number := payload inject: 0 into: [ :sum :byte | (sum bitShift: 8) + byte ].
	gate critical: [
			(number between: pingsAnswered + 1 and: pingsSent) ifTrue: [
					pingsAnswered := number.
					gate signalAll ] ]
]

{ #category : 'printing' }
WebSocket >> printOn: aStream [

	super printOn: aStream.
	aStream nextPutAll: (isClient
			 ifTrue: [ ' (client' ]
			 ifFalse: [ ' (server' ]).
	closeCode ifNotNil: [
			aStream
				nextPutAll: ', closed: ';
				nextPutAll: (WebSocketCloseCode describe: closeCode) ].
	aStream nextPut: $)
]

{ #category : 'reading' }
WebSocket >> readAll [

	[ isCloseReceived ] whileFalse: [ receiver readFrame ].
	self finishClosing
]

{ #category : 'receiving' }
WebSocket >> receive [
	"Wait for the next message, and answer a String or a ByteArray. Signal WebSocketClosed when no more come."

	^ self receiveMessageWithin: nil
]

{ #category : 'private' }
WebSocket >> receiveMessageWithin: milliseconds [

	^ (inbox takeWithin: milliseconds ifTimedOut: [ ^ self signalNothingCame ])
		  ifNil: [ self signalClosed ]
		  ifNotNil: [ :message | message contents ]
]

{ #category : 'receiving' }
WebSocket >> receiveStream [
	"Wait for the next message to begin, and answer a stream that reads it while it arrives."

	^ (inbox takeStreamedWithin: nil ifTimedOut: [ ])
		  ifNil: [ self signalClosed ]
		  ifNotNil: [ :message | WebSocketMessageReadStream on: self message: message ]
]

{ #category : 'receiving' }
WebSocket >> receiveWithin: aDuration [
	"The same, but signal WebSocketTimeout after this time."

	^ self receiveMessageWithin: aDuration asMilliSeconds
]

{ #category : 'reading' }
WebSocket >> releaseEngines [
	"The process that sends can still be using its engine. Then it must not go to another connection."

	inflater ifNotNil: [ inflater release ].
	deflater ifNotNil: [
			gate
				when: [ outbox isWriting not ]
				do: [ deflater release ]
				within: 1000
				ifTimedOut: [ ] ]
]

{ #category : 'accessing' }
WebSocket >> remoteAddress [
	"Of the other side, or of a proxy in between."

	^ transport remoteAddress
]

{ #category : 'reading' }
WebSocket >> run [
	"This is the process that reads. All that can go wrong with the connection comes here."

	[ self errorWhileReading ifNotNil: [ :error | error endConnection: self ] ] ensure: [ self end ]
]

{ #category : 'sending' }
WebSocket >> send: aStringOrByteArray [
	"A String becomes a text, a ByteArray a binary message."

	aStringOrByteArray isString
		ifTrue: [ self sendText: aStringOrByteArray ]
		ifFalse: [ self sendBinary: aStringOrByteArray ]
]

{ #category : 'private' }
WebSocket >> send: bytes opcode: opcode within: milliseconds [
	"Answer whether it is in the queue."

	| message |
	message := WebSocketOutgoingMessage opcode: opcode.
	message
		isCompressed: (self isCompressed and: [ bytes size >= options compressionThreshold ]);
		add: bytes;
		finish.
	outbox
		add: message
		size: bytes size
		within: milliseconds
		ifClosed: [ self signalClosed ]
		ifTimedOut: [ ^ false ].
	^ true
]

{ #category : 'sending' }
WebSocket >> sendBinary: aByteArray [

	self send: (self bytesOf: aByteArray) opcode: WebSocketFrame binary within: nil
]

{ #category : 'sending' }
WebSocket >> sendBinaryDo: aBlock [
	"The block gets a stream, which takes the message piece by piece."

	self sendOpcode: WebSocketFrame binary do: aBlock
]

{ #category : 'private' }
WebSocket >> sendOpcode: opcode do: aBlock [

	| message stream |
	message := WebSocketOutgoingMessage opcode: opcode.
	message isCompressed: self isCompressed.
	outbox
		add: message
		size: 0
		within: nil
		ifClosed: [ self signalClosed ]
		ifTimedOut: [ ].
	stream := WebSocketMessageWriteStream on: self message: message isText: opcode = WebSocketFrame text.
	[
		aBlock value: stream.
		stream finish ] ifCurtailed: [ self messageNotFinished ]
]

{ #category : 'private' }
WebSocket >> sendPing [
	"Answer the number sent in the ping, or nil if the outbox is already closed."

	^ gate critical: [
			  outbox isClosed ifTrue: [ ^ nil ].
			  pingsSent := pingsSent + 1.
			  outbox addControl: (WebSocketFrame
					   opcode: WebSocketFrame ping
					   payload: ((1 to: 8) collect: [ :index | (pingsSent bitShift: 8 * (index - 8)) bitAnd: 255 ] as: ByteArray)).
			  pingsSent ]
]

{ #category : 'sending' }
WebSocket >> sendText: aString [

	self send: (WebSocketUTF8 encode: aString) opcode: WebSocketFrame text within: nil
]

{ #category : 'sending' }
WebSocket >> sendTextDo: aBlock [
	"The block gets a stream, which takes the message piece by piece."

	self sendOpcode: WebSocketFrame text do: aBlock
]

{ #category : 'private' }
WebSocket >> signalClosed [
	"While the connection still ends, the reason can be missing."

	^ (WebSocketClosed code: (closeCode ifNil: [ WebSocketCloseCode abnormal ]) reason: closeReason) signal
]

{ #category : 'private' }
WebSocket >> signalNothingCame [

	^ WebSocketTimeout signal: 'No message has come in time'
]

{ #category : 'initialization' }
WebSocket >> start [

	self startWith: #[  ]
]

{ #category : 'closing' }
WebSocket >> startClosing: aCode reason: aString [
	"The same, but do not wait. What waits to be sent has the time that WebSocketOptions>>closeTimeout gives."

	(WebSocketCloseCode canBeSent: aCode) ifFalse: [
		WebSocketError signal: 'A close frame cannot have the code ' , aCode printString ].
	gate critical: [
			isEnded ifFalse: [
					(self isOpen and: [ isCloseReceived not ]) ifTrue: [ self noteCode: aCode reason: aString ].
					inbox discard.
					closeDeadline ifNil: [ closeDeadline := self now + options closeTimeout asMilliSeconds ].
					outbox closeWith: (WebSocketFrame close: aCode reason: aString) ] ].
	transport wakeReader
]

{ #category : 'initialization' }
WebSocket >> startWith: aByteArray [
	"The bytes came together with the handshake."

	compression ifNotNil: [
			deflater := compression deflaterForClient: isClient.
			inflater := compression inflaterForClient: isClient ].
	inbox := WebSocketInbox within: gate limit: options maximumMessageSize.
	inbox patience: options millisecondsToFindDeadPeer.
	outbox := WebSocketOutbox within: gate limit: options maximumPendingBytes.
	self createWriter.
	self createReceiver: aByteArray.
	heardAt := self now.
	self class register: self.
	[ self run ] forkNamed: 'WebSocket reader'
]

{ #category : 'accessing' }
WebSocket >> subprotocol [
	"The one that the server has chosen, or nil."

	^ subprotocol
]

{ #category : 'initialization' }
WebSocket >> subprotocol: aStringOrNil [

	subprotocol := aStringOrNil
]

{ #category : 'initialization' }
WebSocket >> transport: aTransport isClient: aBoolean [

	transport := aTransport.
	isClient := aBoolean
]

{ #category : 'sending' }
WebSocket >> trySend: aStringOrByteArray [
	"Answer false, and send nothing, when too much waits already. For who sends the same to many connections, and cannot wait for the slowest one."

	^ aStringOrByteArray isString
		  ifTrue: [ self send: (WebSocketUTF8 encode: aStringOrByteArray) opcode: WebSocketFrame text within: 0 ]
		  ifFalse: [ self send: (self bytesOf: aStringOrByteArray) opcode: WebSocketFrame binary within: 0 ]
]

{ #category : 'reading' }
WebSocket >> waitForInput: millisecondsOrNil [
	"Answer false when nothing has come for this time. There may be other reasons to go on."

	| now wait |
	now := self now.
	self checkCloseDeadline: now.
	self checkSilence: now.
	wait := self millisecondsUntilNextCheck: now.
	(millisecondsOrNil isNil or: [ wait <= millisecondsOrNil ]) ifTrue: [
			transport waitForInput: wait.
			^ true ].
	transport waitForInput: millisecondsOrNil.
	^ self now - now < millisecondsOrNil
]

{ #category : 'reading' }
WebSocket >> waitForPongs [
	"Give the client time to read the pings that crossed its close frame. The deadline covers all replies together. A missing or invalid reply cannot change the close code."

	closeDeadline := self now + self class millisecondsToLeave.
	[ [ pingsAnswered < pingsSent ] whileTrue: [ receiver readPingOrPong ifFalse: [ ^ self ] ] ]
		on: WebSocketError
		do: [ ^ self ]
]

{ #category : 'reading' }
WebSocket >> waitUntilCloseSent [

	gate
		when: [ outbox isCloseSent or: [ outbox isEnded ] ]
		do: [ ]
		within: options closeTimeout asMilliSeconds
		ifTimedOut: [ ]
]

{ #category : 'closing' }
WebSocket >> waitUntilClosed [

	self waitUntilClosedFor: nil
]

{ #category : 'private' }
WebSocket >> waitUntilClosedFor: milliseconds [

	gate
		when: [ isEnded ]
		do: [ ]
		within: milliseconds
		ifTimedOut: [ ]
]

{ #category : 'private' }
WebSocket >> writerFailed: anError [
	"When the other side has closed the network connection, it can have sent something before, so I go on reading until its end. When it only does not read, there is no such end."

	outbox end.
	anError class = WebSocketTransportError ifTrue: [ ^ self ].
	self brokenBy: anError.
	inbox end.
	transport destroy
]
