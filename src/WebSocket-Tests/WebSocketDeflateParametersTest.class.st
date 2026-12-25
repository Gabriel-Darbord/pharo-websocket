"
I test how two sides agree on compression.
"
Class {
	#name : 'WebSocketDeflateParametersTest',
	#superclass : 'TestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
WebSocketDeflateParametersTest >> answerOf: parameters to: aString [

	^ (parameters answerTo: (self extension: aString)) ifNotNil: [ :answer | answer asHeader allButFirst: 18 ]
]

{ #category : 'helpers' }
WebSocketDeflateParametersTest >> extension: aString [

	^ (WebSocketExtension readAllFrom: 'permessage-deflate' , aString) first
]

{ #category : 'helpers' }
WebSocketDeflateParametersTest >> small [

	^ WebSocketDeflateParameters new
		  serverKeepsWindow: false;
		  clientKeepsWindow: false;
		  serverWindowBits: 9;
		  clientWindowBits: 10;
		  yourself
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testAnswerOfServerWithWishes [
	"A client that says nothing about its own window cannot be asked to make it smaller."

	self
		assert: (self answerOf: self small to: '')
		equals: '; server_no_context_takeover; client_no_context_takeover; server_max_window_bits=9'.
	self
		assert: (self answerOf: self small to: '; client_max_window_bits; server_max_window_bits=8')
		equals: '; server_no_context_takeover; client_no_context_takeover; server_max_window_bits=8; client_max_window_bits=10'
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testAnswerOfServerWithoutWishes [

	| server |
	server := WebSocketDeflateParameters new.
	self assert: (self answerOf: server to: '') equals: ''.
	self assert: (self answerOf: server to: '; client_max_window_bits') equals: ''.
	self assert: (self answerOf: server to: '; client_max_window_bits=9') equals: '; client_max_window_bits=9'.
	self assert: (self answerOf: server to: '; server_max_window_bits=9') equals: '; server_max_window_bits=9'.
	self
		assert: (self answerOf: server to: '; client_no_context_takeover; server_no_context_takeover')
		equals: '; server_no_context_takeover; client_no_context_takeover'
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testClientDoesLessThanItMay [

	| agreed |
	agreed := self small acceptAnswer: (self extension: '; server_no_context_takeover; server_max_window_bits=9').
	self deny: agreed clientKeepsWindow.
	self assert: agreed clientWindowBits equals: 10
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testClientReadsAnswer [

	| agreed |
	agreed := WebSocketDeflateParameters new acceptAnswer: (self extension: '; server_no_context_takeover; client_max_window_bits=9').
	self deny: agreed serverKeepsWindow.
	self assert: agreed clientKeepsWindow.
	self assert: agreed serverWindowBits equals: 15.
	self assert: agreed clientWindowBits equals: 9
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testClientRefusesAnswers [
	"The last two do not do what the client asked for."

	#( '; foo' '; client_max_window_bits' '; server_max_window_bits=16' '; server_max_window_bits' '; server_max_window_bits=9'
	   '; server_no_context_takeover' ) do: [ :each |
		self should: [ self small acceptAnswer: (self extension: each) ] raise: WebSocketProtocolError ]
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testOffer [

	self assert: WebSocketDeflateParameters new asOffer asHeader equals: 'permessage-deflate; client_max_window_bits'.
	self
		assert: self small asOffer asHeader
		equals:
		'permessage-deflate; server_no_context_takeover; client_no_context_takeover; server_max_window_bits=9; client_max_window_bits=10'
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testRefusesWrongWindow [

	self should: [ WebSocketDeflateParameters new clientWindowBits: 7 ] raise: WebSocketError.
	self should: [ WebSocketDeflateParameters new serverWindowBits: 16 ] raise: WebSocketError
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testServerDeclinesInvalidOffers [
	"RFC 7692, section 7: an unknown name, a wrong value, a name that is there twice."

	#( '; foo' '; server_max_window_bits' '; server_max_window_bits=7' '; server_max_window_bits=16' '; server_max_window_bits=09'
	   '; client_max_window_bits=x' '; server_no_context_takeover=1' '; client_no_context_takeover; client_no_context_takeover' )
		do: [ :each | self assert: (WebSocketDeflateParameters new answerTo: (self extension: each)) isNil ].
	self assert: (WebSocketDeflateParameters new answerTo: (WebSocketExtension named: 'foo')) isNil
]

{ #category : 'tests' }
WebSocketDeflateParametersTest >> testServerReadsItsOwnAnswer [
	"The server does what it has answered, which it does not read from a header."

	| agreed |
	agreed := WebSocketDeflateParameters fromAnswer: (self small answerTo: (self extension: '; client_max_window_bits')).
	self assert: agreed serverWindowBits equals: 9.
	self assert: agreed clientWindowBits equals: 10.
	self deny: agreed serverKeepsWindow.
	self deny: agreed clientKeepsWindow
]
