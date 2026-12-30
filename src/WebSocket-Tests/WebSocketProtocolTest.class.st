"
I test one side of a connection against bytes that a test writes by hand: what RFC 6455 allows and what it forbids.
"
Class {
	#name : 'WebSocketProtocolTest',
	#superclass : 'WebSocketTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> assertServerRefuses: aByteArray with: aCode [

	self openServer.
	peer send: aByteArray.
	self assertPeerGetsClose: aCode.
	peer close.
	self assertClosed: socket with: aCode.
	self should: [ socket receive ] raise: WebSocketClosed
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> assertServerRefusesFrame: firstByte payload: aByteArray with: aCode [

	self openServer.
	peer sendMaskedFrame: firstByte payload: aByteArray.
	self assertPeerGetsClose: aCode.
	peer close.
	self assertClosed: socket with: aCode
]

{ #category : 'helpers' }
WebSocketProtocolTest >> nextMessage [

	| frame bytes |
	bytes := #[  ].
	[
		frame := peer nextFrame.
		bytes := bytes , frame second.
		frame first < 128 ] whileTrue.
	^ bytes
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testAnswerBeforeFaultIsStillSent [
	"A good message and a fault come in one piece."

	self openServer.
	[ socket messagesDo: [ :message | socket send: message ] ] fork.
	peer send: #[ 16r81 16r82 0 0 0 0 72 105 16r83 16r80 0 0 0 0 ].
	self assert: peer nextFrame second asString equals: 'Hi'.
	self assertPeerGetsClose: 1002
]

{ #category : 'tests - text' }
WebSocketProtocolTest >> testByteOrderMarkStays [

	self openServer.
	peer sendMaskedFrame: 16r81 payload: #[ 16rEF 16rBB 16rBF 65 ].
	self assert: socket receive equals: (String with: (Character codePoint: 16rFEFF) with: $A)
]

{ #category : 'tests - text' }
WebSocketProtocolTest >> testCharacterCutBetweenFragments [

	| bytes |
	bytes := (String with: (Character codePoint: 16r1F600)) utf8Encoded.
	self openServer.
	peer
		sendMaskedFrame: 16r01 payload: (bytes first: 1);
		sendMaskedFrame: 16r00 payload: (bytes copyFrom: 2 to: 3);
		sendMaskedFrame: 16r80 payload: (bytes last: 1).
	self assert: socket receive equals: bytes utf8Decoded
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testClientAnswersCloseDuringFragment [
	"The server closes before it sees the pings. A new message cannot start in the middle of the one we have begun."

	self openClient.
	peer sendFrame: 16r82 payload: #[ 42 ].
	self
		should: [
			socket sendTextDo: [ :stream |
				stream
					nextPutAll: 'part';
					flush.
				self assert: peer nextFrame equals: {
					16r01.
					'part' asByteArray }.
				socket
					send: 'behind';
					sendPing;
					sendPing.
				peer sendFrame: 16r88 payload: #[ 3 235 ].
				self assert: socket receive equals: #[ 42 ].
				self should: [ socket receive ] raise: WebSocketClosed.
				ends second capacity: 1.
				2 timesRepeat: [
					| ping |
					ping := peer nextFrame.
					self assert: ping first equals: 16r89.
					peer sendFrame: 16r8A payload: ping second ] ] ]
		raise: WebSocketClosed.
	self assertPeerGetsClose: 1003.
	self assertClosed: socket with: 1003
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testClientMasks [

	| header |
	self openClient.
	socket send: 'Hello'.
	socket flush.
	header := ByteArray new: 2.
	ends second receiveInto: header startingAt: 1.
	self assert: header equals: #[ 16r81 16r85 ]
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testClientRefusesFrameWithMask [

	self openClient.
	peer sendMaskedFrame: 16r81 payload: 'Hello' asByteArray.
	self assertPeerGetsClose: 1002
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testCloseBeforeFirstFragment [
	"An empty stream has sent no frame. Skipping it still leaves room for the next message."

	self openServer.
	self
		should: [
			socket sendTextDo: [ :stream |
				socket
					send: 'behind';
					startClosing: 1003 reason: '' ] ]
		raise: WebSocketClosed.
	self assert: peer nextFrame equals: {
		16r81.
		'behind' asByteArray }.
	self assert: peer nextFrame equals: #( 16r88 #[ 3 235 ] ).
	peer sendMaskedFrame: 16r88 payload: #[ 3 235 ].
	self assertClosed: socket with: 1003
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testCloses [

	| closing |
	self openServer.
	socket send: 'last words'.
	closing := [ socket close: 3001 reason: 'done' ] fork.
	self assert: peer nextFrame second asString equals: 'last words'.
	self assert: peer nextFrame equals: {
			16r88.
			(#[ 16r0B 16rB9 ] , 'done' asByteArray) }.
	self deny: socket isClosed.
	peer sendMaskedFrame: 16r88 payload: #[ 16r0B 16rB9 ].
	self assertClosed: socket with: 3001.
	self assert: peer nextFrame isNil
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testConnectionLost [

	self openServer.
	peer sendMaskedFrame: 16r81 payload: 'before' asByteArray.
	peer close.
	self assert: socket receive equals: 'before'.
	self should: [ socket receive ] raise: WebSocketClosed.
	self assertClosed: socket with: 1006
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testControlFramesBetweenFragments [

	self openServer.
	peer
		sendMaskedFrame: 16r01 payload: 'Hel' asByteArray;
		sendMaskedFrame: 16r89 payload: 'are you there' asByteArray;
		sendMaskedFrame: 16r8A payload: 'nobody asked' asByteArray;
		sendMaskedFrame: 16r80 payload: 'lo' asByteArray.
	self assert: peer nextFrame equals: {
			16r8A.
			'are you there' asByteArray }.
	self assert: socket receive equals: 'Hello'
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testDelayedPongsAfterClose [
	"The client pauses before reading our pings. It waits for the server to close TCP after both replies."

	| first last |
	self openServer.
	socket sendPing; sendPing.
	peer sendMaskedFrame: 16r88 payload: #[ 3 235 ].
	first := peer nextFrame.
	last := peer nextFrame.
	self assert: peer nextFrame equals: #( 16r88 #[ 3 235 ] ).
	socket waitUntilClosedFor: WebSocket millisecondsOfSilence + 100.
	self deny: socket isClosed.
	ends first capacity: 1.
	peer sendMaskedFrame: 16r8A payload: first second.
	peer sendMaskedFrame: 16r8A payload: last second.
	self assertClosed: socket within: 500 milliSeconds with: 1003
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testDisconnectDuringFragment [

	self openClient.
	peer sendFrame: 16r82 payload: #[ 42 ].
	socket sendPing.
	self assert: peer nextFrame first equals: 16r89.
	peer sendFrame: 16r01 payload: 'part' asByteArray.
	peer close.
	self assert: socket receive equals: #[ 42 ].
	self assertClosed: socket with: 1006.
	self should: [ socket receive ] raise: WebSocketClosed
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testEveryByteAlone [

	| text |
	text := self textOf: 300.
	self openServer.
	ends second largestRead: 1.
	peer sendMaskedFrame: 16r81 payload: text utf8Encoded.
	self assert: socket receive equals: text
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testFragmentedText [

	self openClient.
	peer send: #[ 16r01 3 16r48 16r65 16r6C 16r80 2 16r6C 16r6F ].
	self assert: socket receive equals: 'Hello'
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testLargeMessageIsSentInFrames [
	"So a pong does not have to wait until its end."

	| frames |
	self openServer.
	socket send: (ByteArray new: 200000).
	frames := (1 to: 4) collect: [ :index | peer nextFrame ].
	self assert: (frames collect: [ :each | each first ]) equals: #( 2 0 0 128 ).
	self assert: (frames collect: [ :each | each second size ]) equals: #( 65536 65536 65536 3392 )
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testLengths [
	"Around the lengths where the header changes, and with every byte coming alone too."

	self openServer.
	#( 0 1 125 126 127 65535 65536 65537 200000 ) do: [ :size |
			| bytes |
			bytes := (1 to: size) collect: [ :index | index * 7 \\ 251 ] as: ByteArray.
			[ peer sendMaskedFrame: 16r82 payload: bytes ] fork.
			self assert: socket receive equals: bytes.
			socket send: bytes.
			self assert: self nextMessage equals: bytes ]
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testLongReasonIsCutBetweenCharacters [

	| reason |
	self openServer.
	socket startClosing: 1000 reason: (String new: 100 withAll: (Character codePoint: 16rE9)).
	reason := peer nextFrame second allButFirst: 2.
	self assert: reason utf8Decoded equals: (String new: 61 withAll: (Character codePoint: 16rE9))
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testMissingPongAfterClose [
	"A peer can start a pong and never finish it."

	self openServer.
	socket sendPing.
	self assert: peer nextFrame first equals: 16r89.
	peer sendMaskedFrame: 16r88 payload: #[ 3 235 ].
	peer send: #[ 16r8A 16r88 0 0 0 0 0 ].
	self assert: peer nextFrame equals: #( 16r88 #[ 3 235 ] ).
	self assertClosed: socket within: 2 seconds with: 1003
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testNothingIsReadAfterClose [

	self openServer.
	peer
		sendMaskedFrame: 16r81 payload: 'before' asByteArray;
		sendMaskedFrame: 16r88 payload: #[ 3 232 ];
		sendMaskedFrame: 16r81 payload: 'after' asByteArray.
	self assert: socket receive equals: 'before'.
	self should: [ socket receive ] raise: WebSocketClosed.
	self assertClosed: socket with: 1000
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testPeerCloses [
	"The answer has the same code, and the server closes the network connection first."

	self openServer.
	peer sendMaskedFrame: 16r88 payload: #[ 16r0F 16rA0 ] , 'enough' asByteArray.
	self assertPeerGetsClose: 4000.
	self assertClosed: socket with: 4000.
	self assert: socket closeReason equals: 'enough'
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testPeerClosesWithoutCode [

	self openServer.
	peer sendMaskedFrame: 16r88 payload: #[  ].
	self assert: peer framesUntilEnd equals: { {
			16r88.
			#[  ] } }.
	self assertClosed: socket with: 1005
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testPingAfterCloseBeforePongs [
	"The client sent its own ping before it saw ours. The server still reads both pongs, without replying to the ping after Close."

	self openServer.
	socket sendPing; sendPing.
	peer sendMaskedFrame: 16r88 payload: #[ 3 235 ].
	peer sendMaskedFrame: 16r89 payload: 'hello' asByteArray.
	ends first capacity: 1.
	2 timesRepeat: [
			| ping |
			ping := peer nextFrame.
			self assert: ping first equals: 16r89.
			peer sendMaskedFrame: 16r8A payload: ping second ].
	self assertClosed: socket within: 500 milliSeconds with: 1003.
	self assertPeerGetsClose: 1003
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testPingWhileClosing [
	"The close frame has gone out. No new ping can be sent or answered."

	options pingTimeout: 100 milliSeconds.
	self openServer.
	socket startClosing: 1003 reason: ''.
	self assert: peer nextFrame equals: #( 16r88 #[ 3 235 ] ).
	self should: [ socket ping ] raise: WebSocketClosed.
	peer sendMaskedFrame: 16r88 payload: #[ 3 235 ].
	self assertClosed: socket within: 500 milliSeconds with: 1003
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testPongsAfterClose [
	"The client sent Close before it saw our pings. With room for only one byte, its pongs cannot go through unless we still read."

	self openServer.
	peer sendMaskedFrame: 16r82 payload: #[ 42 ].
	socket
		sendPing;
		sendPing;
		send: 'last';
		flush.
	peer sendMaskedFrame: 16r88 payload: #[ 3 235 ].
	self assert: socket receive equals: #[ 42 ].
	self should: [ socket receive ] raise: WebSocketClosed.
	ends first capacity: 1.
	2 timesRepeat: [
		| ping |
		ping := peer nextFrame.
		self assert: ping first equals: 16r89.
		peer sendMaskedFrame: 16r8A payload: ping second ].
	self assert: peer nextFrame second asString equals: 'last'.
	self assertPeerGetsClose: 1003.
	self assertClosed: socket with: 1003
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesContinuationOfNothing [

	self assertServerRefusesFrame: 16r80 payload: 'Hello' asByteArray with: 1002
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesControlFrameInPieces [

	self assertServerRefusesFrame: 16r09 payload: #[  ] with: 1002
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesFrameWithoutMask [

	self assertServerRefuses: #[ 16r81 1 65 ] with: 1002
]

{ #category : 'tests - text' }
WebSocketProtocolTest >> testRefusesInvalidTextAcrossFragments [
	"16rCE begins a character of two bytes, and 65 cannot end it. Each fragment alone could be right."

	self openServer.
	peer
		sendMaskedFrame: 16r01 payload: #[ 65 16rCE ];
		sendMaskedFrame: 16r80 payload: #[ 65 ].
	self assertPeerGetsClose: 1007
]

{ #category : 'tests - text' }
WebSocketProtocolTest >> testRefusesInvalidTextBeforeItsEnd [
	"The message has not ended, and neither has the frame."

	self openServer.
	peer send: #[ 16r01 16rFE 1 0 0 0 0 0 65 16rFF ].
	self assertPeerGetsClose: 1007
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesLengthNotInShortestWay [

	self assertServerRefuses: #[ 16r82 16rFE 0 125 ] with: 1002.
	self
		setUp;
		assertServerRefuses: #[ 16r82 16rFF 0 0 0 0 0 0 16rFF 16rFF ] with: 1002
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesLengthWithHighestBit [

	self assertServerRefuses: #[ 16r82 16rFF 128 0 0 0 0 0 0 0 ] with: 1002
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesLongControlFrame [

	self assertServerRefusesFrame: 16r89 payload: (ByteArray new: 126) with: 1002
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesMessageWithinMessage [

	self openServer.
	peer
		sendMaskedFrame: 16r01 payload: 'Hel' asByteArray;
		sendMaskedFrame: 16r81 payload: 'lo' asByteArray.
	self assertPeerGetsClose: 1002
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesReservedBits [

	#( 16r91 16rA1 16rC1 16rF1 16rC9 ) do: [ :first |
			self
				setUp;
				assertServerRefusesFrame: first payload: 'Hello' asByteArray with: 1002 ]
]

{ #category : 'tests - text' }
WebSocketProtocolTest >> testRefusesTextThatEndsWithinCharacter [

	self assertServerRefusesFrame: 16r81 payload: #[ 65 16rE2 16r82 ] with: 1007
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testRefusesToSendWrongCode [

	self openServer.
	self should: [ socket close: 1005 reason: '' ] raise: WebSocketError.
	self assert: socket isOpen
]

{ #category : 'tests - refusals' }
WebSocketProtocolTest >> testRefusesUnknownOpcodes [

	#( 3 4 5 6 7 11 12 13 14 15 ) do: [ :opcode |
			self
				setUp;
				assertServerRefusesFrame: 128 + opcode payload: #[  ] with: 1002 ]
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testRefusesWrongCloseFrames [
	"Half a code, codes that nobody may send, and a reason that is not UTF-8."

	self assertServerRefusesFrame: 16r88 payload: #[ 3 ] with: 1002.
	#( 0 999 1004 1005 1006 1015 1016 2999 5000 65535 ) do: [ :code |
			self
				setUp;
				assertServerRefusesFrame: 16r88 payload: (peer bytesOf: code count: 2) with: 1002 ].
	self
		setUp;
		assertServerRefusesFrame: 16r88 payload: #[ 3 232 16rFF ] with: 1007
]

{ #category : 'tests - closing' }
WebSocketProtocolTest >> testSecondCloseInsteadOfPong [
	"A second close frame must not change the result of the handshake."

	self openServer.
	socket sendPing.
	self assert: peer nextFrame first equals: 16r89.
	peer send: #[ 16r88 16r82 0 0 0 0 3 235 16r88 16r82 0 0 0 0 3 232 ].
	self assertClosed: socket with: 1003.
	self assertPeerGetsClose: 1003
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testTextFromClient [
	"The example of RFC 6455, section 5.7."

	self openServer.
	peer send: #[ 16r81 16r85 16r37 16rFA 16r21 16r3D 16r7F 16r9F 16r4D 16r51 16r58 ].
	self assert: socket receive equals: 'Hello'
]

{ #category : 'tests - messages' }
WebSocketProtocolTest >> testTextFromServer [

	self openClient.
	peer send: #[ 16r81 5 16r48 16r65 16r6C 16r6C 16r6F ].
	self assert: socket receive equals: 'Hello'
]

{ #category : 'tests - text' }
WebSocketProtocolTest >> testTextStartsAnewWithEachMessage [

	self openServer.
	peer
		sendMaskedFrame: 16r82 payload: #[ 65 16rE2 16r82 ];
		sendMaskedFrame: 16r81 payload: #[ 65 ].
	self assert: socket receive equals: #[ 65 16rE2 16r82 ].
	self assert: socket receive equals: 'A'
]
