"
I test peers that want too much: endless messages, a queue that nobody empties, a connection that never closes.
"
Class {
	#name : 'WebSocketLimitsTest',
	#superclass : 'WebSocketTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketLimitsTest >> testAnnouncedLengthCostsNothing [
	"A frame says that it has 2^63 - 1 bytes, and sends three."

	| stream |
	self openServer.
	peer send: #[ 16r82 16rFF 16r7F 16rFF 16rFF 16rFF 16rFF 16rFF 16rFF 16rFF 0 0 0 0 1 2 3 ].
	stream := socket receiveStream.
	self assert: (stream next: 3) equals: #[ 1 2 3 ].
	self assert: (socket instVarNamed: #inbox) size equals: 0
]

{ #category : 'tests' }
WebSocketLimitsTest >> testCompressedByteByByte [
	"Data with a flush after each byte has far more bytes compressed, and is still good. The first two bytes of each part are the letter, the others an empty block."

	| part |
	self openServerWith: WebSocketDeflateParameters new.
	part := #[ 16r4A 4 0 0 0 16rFF 16rFF ].
	peer sendMaskedFrame: 16r41 payload: part.
	[
		19998 timesRepeat: [ peer sendMaskedFrame: 16r00 payload: part ].
		peer sendMaskedFrame: 16r80 payload: #[ 16r4A 4 0 ] ] fork.
	self assert: socket receive equals: (String new: 20000 withAll: $a)
]

{ #category : 'tests' }
WebSocketLimitsTest >> testCompressedFragmentsWithoutData [
	"Each is an empty block that is stored as it is. It has bytes, but gives none."

	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16r41 payload: #[ 0 0 0 16rFF 16rFF ].
	self fork: [ :sender | 50000 timesRepeat: [ sender sendMaskedFrame: 16r00 payload: #[ 0 0 0 16rFF 16rFF ] ] ] with: peer.
	self assertPeerGetsClose: 1008
]

{ #category : 'tests' }
WebSocketLimitsTest >> testCompressedFrameWithoutData [
	"The same in one frame, which has not ended yet."

	| blocks |
	self openServerWith: WebSocketDeflateParameters new.
	peer send: #[ 16rC1 16rFF 0 0 0 0 16r40 0 0 0 0 0 0 0 ].
	blocks := ByteArray streamContents: [ :stream | 1000 timesRepeat: [ stream nextPutAll: #[ 0 0 0 16rFF 16rFF ] ] ].
	self fork: [ :sender | 50 timesRepeat: [ sender send: blocks ] ] with: peer.
	self assertPeerGetsClose: 1008
]

{ #category : 'tests' }
WebSocketLimitsTest >> testEndlessEmptyFragments [

	self openServer.
	peer sendMaskedFrame: 16r01 payload: #[  ].
	self fork: [ :sender | 2000 timesRepeat: [ sender sendMaskedFrame: 16r00 payload: #[  ] ] ] with: peer.
	self assertPeerGetsClose: 1008
]

{ #category : 'tests' }
WebSocketLimitsTest >> testEndlessFragments [

	options maximumMessageSize: 1000.
	self openServer.
	peer sendMaskedFrame: 16r01 payload: 'a' asByteArray.
	self fork: [ :sender | 2000 timesRepeat: [ sender sendMaskedFrame: 16r00 payload: 'a' asByteArray ] ] with: peer.
	self should: [ socket receive ] raise: WebSocketClosed.
	self assert: socket closeCode equals: 1009
]

{ #category : 'tests' }
WebSocketLimitsTest >> testMessageTooLarge [

	options maximumMessageSize: 100000.
	self openBoth.
	socket send: (ByteArray new: 100000).
	self assert: peer receive size equals: 100000.
	socket send: (ByteArray new: 100001).
	self should: [ peer receive ] raise: WebSocketClosed.
	self assertClosed: peer with: 1009.
	self assertClosed: socket with: 1009
]

{ #category : 'tests' }
WebSocketLimitsTest >> testMessagesBeyondTheCount [
	"However small they are, no more than so many wait. The others come when there is room."

	| waiting |
	self openServer.
	waiting := (socket instVarNamed: #inbox) instVarNamed: #messages.
	peer sendMessages: WebSocketInbox largestCount + 100.
	self waitUntil: [ waiting size >= WebSocketInbox largestCount ].
	(Delay forMilliseconds: 50) wait.
	self assert: waiting size equals: WebSocketInbox largestCount.
	WebSocketInbox largestCount + 100 timesRepeat: [ self assert: socket receive equals: 'a' ].
	self assert: socket isOpen
]

{ #category : 'tests' }
WebSocketLimitsTest >> testMessagesThatNobodyReceives [
	"The one that sends has to wait, instead of filling the memory of the other side."

	| sent |
	options
		maximumMessageSize: 50000;
		maximumPendingBytes: 50000.
	self openBoth.
	sent := 0.
	self
		fork: [ :sender |
				[
					sender send: (ByteArray new: 10000).
					sent := sent + 1 ] repeat ]
		with: socket.
	self waitUntil: [ sent >= 10 ].
	(Delay forMilliseconds: 100) wait.
	"50000 on each side, 100000 in the pipe, and what the two processes have in hand."
	self assert: sent <= 45.
	self assert: (peer instVarNamed: #inbox) size <= 50000.
	self assert: socket pendingBytes <= 50000.
	self assert: peer receive size equals: 10000
]

{ #category : 'tests' }
WebSocketLimitsTest >> testPeerThatNeverCloses [

	options closeTimeout: 50 milliSeconds.
	self openServer.
	socket close.
	self assert: socket closeCode equals: 1006.
	self assert: peer nextFrame first equals: 16r88
]

{ #category : 'tests' }
WebSocketLimitsTest >> testPeerThatNeverReads [

	options
		sendTimeout: 50 milliSeconds;
		maximumPendingBytes: 20000.
	self openServer.
	ends second capacity: 1000.
	self should: [ [ socket send: (ByteArray new: 10000) ] repeat ] raise: WebSocketClosed.
	self assertClosed: socket with: 1006
]

{ #category : 'tests' }
WebSocketLimitsTest >> testPeerThatSendsForeverAfterClose [

	options closeTimeout: 50 milliSeconds.
	self openServer.
	self
		fork: [ :sender |
				[
					sender sendMaskedFrame: 16r81 payload: 'still here' asByteArray.
					Processor yield ] repeat ]
		with: peer.
	socket close.
	self assert: socket closeCode equals: 1006
]

{ #category : 'tests' }
WebSocketLimitsTest >> testPingsWithoutEnd [
	"The peer never reads the pongs."

	self openServer.
	ends second capacity: 100.
	500 timesRepeat: [ peer sendMaskedFrame: 16r89 payload: 'ping' asByteArray ].
	(Delay forMilliseconds: 20) wait.
	self assert: ((socket instVarNamed: #outbox) instVarNamed: #controls) size <= 100.
	self assert: socket isOpen
]

{ #category : 'tests' }
WebSocketLimitsTest >> testTrySend [

	| count |
	options maximumPendingBytes: 50000.
	self openServer.
	ends second capacity: 1000.
	count := 0.
	[ count < 100 and: [ socket trySend: (ByteArray new: 10000) ] ] whileTrue: [ count := count + 1 ].
	self assert: (count between: 4 and: 10).
	self assert: socket isOpen
]
