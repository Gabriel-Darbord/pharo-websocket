"
I test two sides that are both the library: messages, streams, several processes, closing.
"
Class {
	#name : 'WebSocketConversationTest',
	#superclass : 'WebSocketTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
WebSocketConversationTest >> assertFreeDuring: aBlock [
	"The block signals that the connection is closed. A handler may take as long as it wants, as a debugger does, and others can still use the connection."

	| isClosed |
	isClosed := false.
	aBlock
		on: WebSocketClosed
		do: [
				| done |
				isClosed := true.
				done := Semaphore new.
				[
					socket abort.
					done signal ] fork.
				self deny: (done waitTimeoutMilliseconds: 1000) ].
	self assert: isClosed
]

{ #category : 'tests - closing' }
WebSocketConversationTest >> testAbort [

	self openBoth.
	socket abort.
	self assertClosed: socket with: 1006.
	self assertClosed: peer with: 1006
]

{ #category : 'tests - closing' }
WebSocketConversationTest >> testBothClose [

	self openBoth.
	socket startClosing: 3001 reason: ''.
	peer startClosing: 3002 reason: ''.
	self assertClosed: socket with: 3002.
	self assertClosed: peer with: 3001
]

{ #category : 'tests' }
WebSocketConversationTest >> testBothSendAtTheSameTime [
	"More than the network and the two queues hold. If a side could only read or write, both would wait for ever."

	| bytes |
	options
		maximumPendingBytes: 100000;
		maximumMessageSize: 300000.
	self openBoth.
	bytes := ByteArray new: 250000 withAll: 7.
	[ 5 timesRepeat: [ socket send: bytes ] ] fork.
	[ 5 timesRepeat: [ peer send: bytes ] ] fork.
	5 timesRepeat: [
			self assert: socket receive equals: bytes.
			self assert: peer receive equals: bytes ]
]

{ #category : 'tests - closing' }
WebSocketConversationTest >> testClose [

	self openBoth.
	socket send: 'before'.
	socket close: 3000 reason: 'enough'.
	self assert: peer receive equals: 'before'.
	self assertClosed: socket with: 3000.
	self assertClosed: peer with: 3000.
	self assert: peer closeReason equals: 'enough'.
	self should: [ socket send: 'after' ] raise: WebSocketClosed.
	self should: [ socket receive ] raise: WebSocketClosed.
	self should: [ peer send: 'after' ] raise: WebSocketClosed
]

{ #category : 'tests - closing' }
WebSocketConversationTest >> testCloseTwice [

	self openBoth.
	socket close.
	socket close.
	peer close.
	self assertClosed: socket with: 1000.
	self assertClosed: peer with: 1000
]

{ #category : 'tests - closing' }
WebSocketConversationTest >> testCloseWakesWhoWaits [

	| ended |
	self openBoth.
	ended := Semaphore new.
	[
		[ socket receive ]
			on: WebSocketClosed
			do: [ ended signal ] ] fork.
	[
		[ peer receive ]
			on: WebSocketClosed
			do: [ ended signal ] ] fork.
	socket close.
	2 timesRepeat: [ self deny: (ended waitTimeoutSeconds: 5) ]
]

{ #category : 'tests' }
WebSocketConversationTest >> testErrorsLeaveTheConnectionFree [

	| stream |
	self openServer.
	peer sendMaskedFrame: 16r02 payload: #[ 1 ].
	stream := socket receiveStream.
	stream next.
	self assertFreeDuring: [
			socket sendBinaryDo: [ :out |
					peer close.
					socket waitUntilClosed.
					out
						nextPut: 1;
						flush ] ].
	self assertFreeDuring: [ socket sendBinaryDo: [ :out |  ] ].
	self assertFreeDuring: [ socket send: 'late' ].
	self assertFreeDuring: [ socket ping ].
	self assertFreeDuring: [ socket receive ].
	self assertFreeDuring: [ stream next ]
]

{ #category : 'tests' }
WebSocketConversationTest >> testMessagesDo [

	| received |
	received := OrderedCollection new.
	self openBoth.
	socket
		send: 'one';
		send: 'two'.
	socket startClosing: 1000 reason: ''.
	peer messagesDo: [ :each | received add: each ].
	self assert: received asArray equals: #( 'one' 'two' ).
	self assertClosed: peer with: 1000
]

{ #category : 'tests - closing' }
WebSocketConversationTest >> testNothingIsLeft [

	self openBoth.
	self assertCollection: WebSocket connections includesAll: {
			socket.
			peer }.
	socket close.
	peer waitUntilClosed.
	self denyCollection: WebSocket connections includesAny: {
			socket.
			peer }
]

{ #category : 'tests' }
WebSocketConversationTest >> testReceiveWithin [

	self openBoth.
	self should: [ socket receiveWithin: 10 milliSeconds ] raise: WebSocketTimeout.
	peer send: 'late'.
	self assert: (socket receiveWithin: 5 seconds) equals: 'late'
]

{ #category : 'tests' }
WebSocketConversationTest >> testSentBytesCanChangeAfterwards [

	| bytes |
	self openBoth.
	bytes := #[ 1 2 3 ] copy.
	socket send: bytes.
	bytes at: 1 put: 9.
	self assert: peer receive equals: #[ 1 2 3 ]
]

{ #category : 'tests' }
WebSocketConversationTest >> testSeveralProcessesSend [
	"The messages of each process arrive in its order, and none is cut by another one."

	| received |
	self openBoth.
	1 to: 5 do: [ :sender | [ 1 to: 40 do: [ :index | socket send: (ByteArray new: sender * index * 100 withAll: sender) ] ] fork ].
	received := (1 to: 200) collect: [ :index | peer receive ].
	1 to: 5 do: [ :sender |
			| own |
			own := received select: [ :each | each first = sender ].
			self assert: own equals: ((1 to: 40) collect: [ :index | ByteArray new: sender * index * 100 withAll: sender ]) ]
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamIsAskedForTooMuch [
	"It answers what there is, and does not make room for the rest first."

	| stream |
	self openBoth.
	socket send: #[ 1 2 3 ].
	stream := peer receiveStream.
	self assertEmpty: (stream next: 0).
	self assert: (stream next: 2 ** 40) equals: #[ 1 2 3 ].
	self assertEmpty: (stream next: 2 ** 40)
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamKeepsItsPlace [
	"Messages that come while a stream is being written wait behind it, even when they fill the queue."

	| begun |
	options maximumPendingBytes: 20000.
	begun := Semaphore new.
	self openBoth.
	[
		socket sendBinaryDo: [ :out |
				begun signal.
				(Delay forMilliseconds: 20) wait.
				10 timesRepeat: [ out nextPutAll: (ByteArray new: 20000) ] ] ] fork.
	begun wait.
	[ 5 timesRepeat: [ socket send: (String new: 15000 withAll: $a) ] ] fork.
	self assert: peer receive equals: (ByteArray new: 200000).
	5 timesRepeat: [ self assert: peer receive equals: (String new: 15000 withAll: $a) ]
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamLargerThanAllLimits [

	| count stream |
	options
		maximumMessageSize: 50000;
		maximumPendingBytes: 50000.
	self openBoth.
	[ socket sendBinaryDo: [ :out | 100 timesRepeat: [ out nextPutAll: (ByteArray new: 10000 withAll: 5) ] ] ] fork.
	stream := peer receiveStream.
	count := 0.
	[ stream atEnd ] whileFalse: [
			count := count + stream nextChunk size.
			self assert: (peer instVarNamed: #inbox) size <= 50000 ].
	self assert: count equals: 1000000
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamOfLostConnection [

	| stream |
	self openClient.
	peer sendFrame: 16r01 payload: 'Hel' asByteArray.
	stream := socket receiveStream.
	self assert: (stream next: 3) equals: 'Hel'.
	peer close.
	self should: [ stream next ] raise: WebSocketClosed
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamOfPieces [
	"#flush sends what is there. A character that was cut waits for its rest."

	| stream euro |
	euro := Character codePoint: 16r20AC.
	self openClient.
	stream := nil.
	peer sendFrame: 16r01 payload: #[ 65 16rE2 16r82 ].
	stream := socket receiveStream.
	self assert: stream nextChunk equals: 'A'.
	peer sendFrame: 16r80 payload: #[ 16rAC 66 ].
	self assert: stream upToEnd equals: (String with: euro with: $B)
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamThatFails [
	"The other side has the beginning already, so the connection cannot go on."

	self openBoth.
	self
		should: [
				socket sendTextDo: [ :out |
						out
							nextPutAll: 'Hel';
							flush.
						NotFound signal: 'no more' ] ]
		raise: NotFound.
	self assertClosed: peer with: 1011
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamThatIsNotReadToItsEnd [

	| stream |
	options maximumMessageSize: 30000.
	self openBoth.
	[
		socket send: (String new: 200000 withAll: $a).
		socket send: 'next' ] fork.
	stream := peer receiveStream.
	self assert: (stream next: 3) equals: 'aaa'.
	self assert: peer receive equals: 'next'.
	self should: [ stream upToEnd ] raise: WebSocketError
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreamThatTheOtherSideCutsKeepsWhatArrived [
	"The message cannot be finished, because the other side has closed. That does not make it this side that closes."

	self openBoth.
	peer send: 'Hello'.
	self
		should: [
				socket sendTextDo: [ :out |
						peer startClosing: 1000 reason: 'Enough'.
						[ socket isOpen ] whileTrue: [ 1 milliSecond wait ].
						out nextPutAll: 'too late' ] ]
		raise: WebSocketClosed.
	self assert: socket receive equals: 'Hello'.
	self should: [ socket receive ] raise: WebSocketClosed.
	self assertClosed: socket with: 1000
]

{ #category : 'tests - streams' }
WebSocketConversationTest >> testStreams [

	| text stream |
	text := self textOf: 50000.
	self openBoth.
	[ socket sendTextDo: [ :out | text do: [ :each | out nextPut: each ] ] ] fork.
	stream := peer receiveStream.
	self assert: stream isText.
	self assert: stream upToEnd equals: text.
	self assert: stream next isNil
]

{ #category : 'tests' }
WebSocketConversationTest >> testTextAndBinary [

	| text |
	text := self textOf: 1000.
	self openBoth.
	socket
		send: text;
		send: #[ 1 2 3 ];
		send: '';
		send: #[  ].
	self assert: peer receive equals: text.
	self assert: peer receive equals: #[ 1 2 3 ].
	self assert: peer receive equals: ''.
	self assert: peer receive equals: #[  ]
]

{ #category : 'tests' }
WebSocketConversationTest >> testWhatIsNoBytesIsRefusedAtOnce [
	"The one that sends it gets the error, and the connection stays open."

	self openBoth.
	{
		#( 1000 $a ).
		(IntegerArray with: 1000).
		42.
		nil } do: [ :each |
			self should: [ socket send: each ] raise: WebSocketError.
			self should: [ socket trySend: each ] raise: WebSocketError ].
	self should: [ socket sendBinary: 'text' ] raise: WebSocketError.
	socket send: #( 1 2 3 ).
	self assert: peer receive equals: #[ 1 2 3 ]
]
