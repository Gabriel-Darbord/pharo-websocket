Class {
	#name : 'WebSocketClientHandshakeTest',
	#superclass : 'WebSocketServerTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
WebSocketClientHandshakeTest >> answer: aBlock [
	"The block can take the request, and answers the response of the server."

	server onRequestRespond: [ :request | aBlock cull: request ]
]

{ #category : 'helpers' }
WebSocketClientHandshakeTest >> answerWith: aName value: aValue [
	"A correct response, but for one header. Without a value it is missing."

	self answer: [ :request |
			| response |
			response := self responseTo: request.
			aValue ifNil: [ response headers removeKey: aName ] ifNotNil: [ response headers at: aName put: aValue ].
			response ]
]

{ #category : 'helpers' }
WebSocketClientHandshakeTest >> assertRefused: aString [

	^ self assertRefused: aString by: self client
]

{ #category : 'helpers' }
WebSocketClientHandshakeTest >> assertRefused: aString by: aWebSocketClient [

	| error |
	error := [ self open: aWebSocketClient ]
		         on: WebSocketHandshakeError
		         do: [ :caught | caught ].
	self assert: error class equals: WebSocketHandshakeError.
	self assert: (error messageText includesSubstring: aString) description: error messageText.
	^ error
]

{ #category : 'helpers' }
WebSocketClientHandshakeTest >> responseTo: aRequest [

	| response |
	response := ZnResponse statusLine: (ZnStatusLine code: 101).
	response headers
		at: 'Upgrade' put: 'websocket';
		at: 'Connection' put: 'Upgrade';
		at: 'Sec-WebSocket-Accept' put: (WebSocketHandshake acceptFor: (aRequest headers at: 'Sec-WebSocket-Key')).
	^ response
]

{ #category : 'tests - requests' }
WebSocketClientHandshakeTest >> testAddress [

	self should: [ WebSocketClient new url: 'http://example.org/' ] raise: WebSocketHandshakeError.
	self should: [ WebSocketClient new open ] raise: WebSocketHandshakeError.
	self should: [ WebSocketClient new headerAt: 'X' put: 'a' , String crlf , 'B: c' ] raise: WebSocketHandshakeError
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testAnswerWithoutEnd [
	"There is always something to read, so only a limit for the whole handshake ends it. With a backlog of 1, the virtual machine would make the listener itself the connection, and nothing could be accepted."

	| listener peer sender lines |
	lines := 0.
	listener := Socket newTCP.
	listener listenOn: 0 backlogSize: 5 interface: #[ 127 0 0 1 ].
	sender := [
		          peer := listener waitForAcceptFor: 5.
		          [
			          peer sendData: 'HTTP/1.1 101 Switching Protocols' , String crlf.
			          [
				          peer sendData: 'X-More: and more' , String crlf.
				          lines := lines + 1.
				          10 milliSeconds wait ] repeat ]
			          on: NetworkError
			          do: [ ] ] fork.
	[
		self assertRefused: 'No answer from' by: (WebSocketClient new
				 url: 'ws://127.0.0.1:' , listener localPort printString;
				 timeout: 500 milliSeconds;
				 yourself).
		self assert: lines > 1 ] ensure: [
			sender terminate.
			peer ifNotNil: [ peer destroy ].
			listener destroy ]
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testCertificateReasons [

	| client |
	client := WebSocketHttpClient new.
	self assert: (client reasonsFor: 20) equals: #( 'it has expired' 'it is for another name' ).
	self assert: (client reasonsFor: -1) equals: #( 'there is none' ).
	self assert: (client reasonsFor: 1) size equals: 1
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testCompressionThatNobodyOffered [

	self answerWith: 'Sec-WebSocket-Extensions' value: 'permessage-deflate'.
	self assertRefused: 'nobody has offered' by: (self client
			 compression: nil;
			 yourself)
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testCompressionWithWrongParameters [

	#( 'permessage-deflate; server_max_window_bits=7' 'permessage-deflate; x' 'permessage-deflate, permessage-deflate' ) do: [ :each |
			self answerWith: 'Sec-WebSocket-Extensions' value: each.
			self assertRefused: '' ]
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testExtensionThatNobodyOffered [

	self answerWith: 'Sec-WebSocket-Extensions' value: 'x-unknown'.
	self assertRefused: 'x-unknown'
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testNoServer [

	server stop.
	self assert: (self assertRefused: 'No connection to') response isNil
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testRedirect [

	self answer: [ ZnResponse redirect: 'http://elsewhere.example/' ].
	self assert: (self assertRefused: 'elsewhere.example') status equals: 302
]

{ #category : 'tests - requests' }
WebSocketClientHandshakeTest >> testRequest [

	| seen client |
	self answer: [ :request |
			seen := request.
			self responseTo: request ].
	client := self client
		          url: self url , 'chat?room=1';
		          subprotocols: #( 'v2' 'v1' );
		          headerAt: 'Authorization' put: 'Bearer 1234';
		          yourself.
	self open: client.
	self assert: seen method equals: #GET.
	self assert: seen uri pathPrintString equals: '/chat'.
	self assert: (seen uri queryAt: 'room') equals: '1'.
	self assert: (seen headers at: 'Upgrade') equals: 'websocket'.
	self assert: (seen headers at: 'Connection') equals: 'Upgrade'.
	self assert: (seen headers at: 'Sec-WebSocket-Version') equals: '13'.
	self assert: (seen headers at: 'Sec-WebSocket-Key') base64Decoded size equals: 16.
	self assert: (seen headers at: 'Sec-WebSocket-Protocol') equals: 'v2, v1'.
	self assert: (seen headers at: 'Sec-WebSocket-Extensions') equals: 'permessage-deflate; client_max_window_bits'.
	self assert: (seen headers at: 'Authorization') equals: 'Bearer 1234'
]

{ #category : 'tests - requests' }
WebSocketClientHandshakeTest >> testRequestHasAnotherKeyEachTime [

	| keys client |
	keys := Set new.
	self answer: [ :request |
			keys add: (request headers at: 'Sec-WebSocket-Key').
			self responseTo: request ].
	client := self client.
	3 timesRepeat: [ self open: client ].
	self assert: keys size equals: 3
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testStatus [

	self answer: [ ZnResponse unauthorized ].
	self assert: (self assertRefused: '401') status equals: 401.
	self answer: [ ZnResponse serverError: 'The database sleeps' ].
	self assertRefused: 'The database sleeps'.
	self answer: [ ZnResponse ok: (ZnEntity text: 'Welcome') ].
	self assertRefused: 'Welcome'
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testSubprotocolThatNobodyOffered [

	self answerWith: 'Sec-WebSocket-Protocol' value: 'v3'.
	self assertRefused: 'v3'.
	self assertRefused: 'v3' by: (self client
			 subprotocols: #( 'v1' );
			 yourself)
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testTimeout [

	self answer: [ :request |
			2 seconds wait.
			self responseTo: request ].
	self assertRefused: 'No answer from' by: (self client
			 timeout: 500 milliSeconds;
			 yourself)
]

{ #category : 'tests - refusals' }
WebSocketClientHandshakeTest >> testWrongAnswers [

	#( 'Upgrade' 'Connection' 'Sec-WebSocket-Accept' ) do: [ :name |
			#( 'h2c' nil ) do: [ :value |
					self answerWith: name value: value.
					self assertRefused: '' ] ]
]
