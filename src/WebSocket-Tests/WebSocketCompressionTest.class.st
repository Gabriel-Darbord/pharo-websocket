"
I test connections with compressed messages (RFC 7692).
"
Class {
	#name : 'WebSocketCompressionTest',
	#superclass : 'WebSocketTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketCompressionTest >> testConversation [

	| text |
	text := self textOf: 20000.
	{
		WebSocketDeflateParameters new.
		(WebSocketDeflateParameters new
			 serverKeepsWindow: false;
			 clientWindowBits: 8;
			 yourself).
		(WebSocketDeflateParameters new
			 clientKeepsWindow: false;
			 serverWindowBits: 9;
			 yourself) } do: [ :each |
			self
				setUp;
				openBothWith: each.
			3 timesRepeat: [
					socket
						send: text;
						send: 'short';
						send: '';
						send: (ByteArray new: 200000).
					self assert: peer receive equals: text.
					self assert: peer receive equals: 'short'.
					self assert: peer receive equals: ''.
					self assert: peer receive equals: (ByteArray new: 200000).
					peer send: text.
					self assert: socket receive equals: text ].
			socket close ]
]

{ #category : 'tests' }
WebSocketCompressionTest >> testExampleOfTheStandard [
	"RFC 7692, section 7.2.3.1: in one frame, then cut into two, where only the first says that it is compressed."

	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16rC1 payload: #[ 16rF2 16r48 16rCD 16rC9 16rC9 16r07 16r00 ].
	self assert: socket receive equals: 'Hello'.
	peer sendMaskedFrame: 16r41 payload: #[ 16rF2 16r48 16rCD ].
	peer sendMaskedFrame: 16r89 payload: #[  ].
	peer sendMaskedFrame: 16r80 payload: #[ 16rC9 16rC9 16r07 16r00 ].
	self assert: socket receive equals: 'Hello'
]

{ #category : 'tests' }
WebSocketCompressionTest >> testMessageThatIsNotCompressedKeepsTheWindow [

	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16rC1 payload: #[ 16rF2 16r48 16rCD 16rC9 16rC9 16r07 16r00 ].
	peer sendMaskedFrame: 16r81 payload: 'plain' asByteArray.
	peer sendMaskedFrame: 16rC1 payload: #[ 16rF2 16r00 16r11 16r00 16r00 ].
	self assert: socket receive equals: 'Hello'.
	self assert: socket receive equals: 'plain'.
	self assert: socket receive equals: 'Hello'
]

{ #category : 'tests' }
WebSocketCompressionTest >> testOnlyLongMessagesAreCompressed [

	options compressionThreshold: 10.
	self openServerWith: WebSocketDeflateParameters new.
	socket
		send: 'aaaaaaaaa';
		send: 'aaaaaaaaaa'.
	self assert: peer nextFrame first equals: 16r81.
	self assert: peer nextFrame first equals: 16rC1
]

{ #category : 'tests' }
WebSocketCompressionTest >> testRefusesReservedBitOfContinuation [

	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16r41 payload: #[ 16rF2 16r48 16rCD ].
	peer sendMaskedFrame: 16rC0 payload: #[ 16rC9 16rC9 16r07 16r00 ].
	self assertPeerGetsClose: 1002
]

{ #category : 'tests' }
WebSocketCompressionTest >> testRefusesReservedBitOfControlFrame [

	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16rC9 payload: #[  ].
	self assertPeerGetsClose: 1002
]

{ #category : 'tests' }
WebSocketCompressionTest >> testRefusesTextThatIsInvalidOnceDecompressed [

	| compressed |
	compressed := (WebSocketDeflater windowBits: 15 keepsWindow: false)
		              deflate: #[ 65 16rCE 65 ]
		              from: 1
		              to: 3
		              isLast: true.
	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16rC1 payload: compressed.
	self assertPeerGetsClose: 1007
]

{ #category : 'tests' }
WebSocketCompressionTest >> testRefusesWrongData [

	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16rC2 payload: #[ 16r07 0 ].
	self assertPeerGetsClose: 1007
]

{ #category : 'tests' }
WebSocketCompressionTest >> testSmallMessageThatBecomesLarge [

	| compressed |
	options maximumMessageSize: 100000.
	compressed := (WebSocketDeflater windowBits: 15 keepsWindow: false)
		              deflate: (ByteArray new: 5000000)
		              from: 1
		              to: 5000000
		              isLast: true.
	self openServerWith: WebSocketDeflateParameters new.
	peer sendMaskedFrame: 16rC2 payload: compressed.
	self should: [ socket receive ] raise: WebSocketClosed.
	self assert: socket closeCode equals: 1009
]

{ #category : 'tests' }
WebSocketCompressionTest >> testStream [
	"Its frames are compressed one after the other, with nothing between them lost."

	| text |
	text := self textOf: 100000.
	self openBothWith: WebSocketDeflateParameters new.
	[
		socket sendTextDo: [ :out |
				1 to: text size by: 1000 do: [ :start |
						out
							nextPutAll: (text copyFrom: start to: start + 999);
							flush ] ] ] fork.
	self assert: peer receiveStream upToEnd equals: text
]
