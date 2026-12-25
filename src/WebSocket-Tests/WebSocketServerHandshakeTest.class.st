Class {
	#name : 'WebSocketServerHandshakeTest',
	#superclass : 'TestCase',
	#instVars : [
		'handler',
		'request'
	],
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
WebSocketServerHandshakeTest >> assertAccepted [

	| response |
	response := handler handleRequest: request.
	self assert: response code equals: 101.
	^ response
]

{ #category : 'helpers' }
WebSocketServerHandshakeTest >> assertRefusedWith: aCode [

	| response |
	response := handler handleRequest: request.
	self assert: response code equals: aCode.
	self denyEmpty: response contents.
	^ response
]

{ #category : 'helpers' }
WebSocketServerHandshakeTest >> header: aName is: aValue [

	request headers at: aName put: aValue
]

{ #category : 'running' }
WebSocketServerHandshakeTest >> setUp [

	super setUp.
	handler := WebSocketHandler do: [ :socket |  ].
	request := ZnRequest get: 'http://chat.example.org/chat'.
	self header: 'Host' is: 'chat.example.org'.
	self header: 'Upgrade' is: 'websocket'.
	self header: 'Connection' is: 'Upgrade'.
	self header: 'Sec-WebSocket-Key' is: 'dGhlIHNhbXBsZSBub25jZQ=='.
	self header: 'Sec-WebSocket-Version' is: '13'
]

{ #category : 'tests - accepting' }
WebSocketServerHandshakeTest >> testAcceptHeader [
	"The example of RFC 6455, section 1.3."

	| response |
	response := self assertAccepted.
	self assert: (response headers at: 'Sec-WebSocket-Accept') equals: 's3pPLMBiTxaQ9kYGzzhZRbK+xOo='.
	self assert: (response headers at: 'Upgrade') equals: 'websocket'.
	self assert: (response headers at: 'Connection') equals: 'Upgrade'.
	self deny: (response headers includesKey: 'Sec-WebSocket-Protocol').
	self deny: (response headers includesKey: 'Sec-WebSocket-Extensions')
]

{ #category : 'tests - accepting' }
WebSocketServerHandshakeTest >> testAcceptWhen [

	handler acceptWhen: [ :each | each uri path = 'chat' ].
	self assertAccepted.
	handler acceptWhen: [ :each | each uri path = 'news' ].
	self assertRefusedWith: 403
]

{ #category : 'tests - accepting' }
WebSocketServerHandshakeTest >> testAcceptWhenIsAskedLast [
	"So the block needs to look at nothing that is checked here."

	| isAsked |
	isAsked := false.
	handler acceptWhen: [ isAsked := true ].
	self header: 'Origin' is: 'https://elsewhere.example'.
	self assertRefusedWith: 403.
	self deny: isAsked
]

{ #category : 'tests - accepting' }
WebSocketServerHandshakeTest >> testCompression [

	self header: 'Sec-WebSocket-Extensions' is: 'x-unknown, permessage-deflate; client_max_window_bits'.
	self assert: ((self assertAccepted headers at: 'Sec-WebSocket-Extensions') beginsWith: 'permessage-deflate')
]

{ #category : 'tests - accepting' }
WebSocketServerHandshakeTest >> testCompressionIsOff [

	handler compression: nil.
	self header: 'Sec-WebSocket-Extensions' is: 'permessage-deflate'.
	self deny: (self assertAccepted headers includesKey: 'Sec-WebSocket-Extensions')
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testConnectionHeader [
	"Firefox sends two words."

	self header: 'Connection' is: 'keep-alive, upgrade'.
	self assertAccepted.
	self header: 'Connection' is: 'keep-alive'.
	self assertRefusedWith: 400
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testExtensionsThatAreNoList [

	self header: 'Sec-WebSocket-Extensions' is: 'permessage-deflate; ='.
	self assertRefusedWith: 400
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testHost [
	"RFC 6455, section 4.2.1. Two are refused by RFC 9112, section 3.2."

	request headers removeKey: 'Host'.
	self assertRefusedWith: 400.
	self header: 'Host' is: ''.
	self assertRefusedWith: 400.
	self header: 'Host' is: #( 'chat.example.org' 'www.example.org' ).
	self assertRefusedWith: 400
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testIsWebSocketRequest [

	self assert: (WebSocketHandler isWebSocketRequest: request).
	self header: 'Upgrade' is: 'WebSocket'.
	self assert: (WebSocketHandler isWebSocketRequest: request).
	self deny: (WebSocketHandler isWebSocketRequest: (ZnRequest get: 'http://chat.example.org/chat'))
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testKey [

	#( '' 'short' 'dGhlIHNhbXBsZSBub25jZQ=' 'dGhlIHNhbXBsZSBub25jZQ===' 'dGhl IHNhbXBsZSBub25jZQ=' 'dGhlIHNhbXBsZSBub25jZQAA' ) do: [
			:each |
			self header: 'Sec-WebSocket-Key' is: each.
			self assertRefusedWith: 400 ].
	request headers removeKey: 'Sec-WebSocket-Key'.
	self assertRefusedWith: 400
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testMethod [

	request method: #POST.
	self assert: ((self assertRefusedWith: 405) headers at: 'Allow') equals: 'GET'
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testOldHttp [

	request requestLine version: 'HTTP/1.0'.
	self assertRefusedWith: 400
]

{ #category : 'tests - origin' }
WebSocketServerHandshakeTest >> testOriginAllowed [

	handler allowedOrigins: #( 'https://example.org' 'http://localhost:3000' ).
	#( 'https://example.org' 'HTTPS://EXAMPLE.ORG' 'http://localhost:3000' ) do: [ :each |
			self header: 'Origin' is: each.
			self assertAccepted ].
	#( 'http://example.org' 'https://example.org:8443' 'https://chat.example.org' 'http://chat.example.org' 'null' ) do: [ :each |
			self header: 'Origin' is: each.
			self assertRefusedWith: 403 ]
]

{ #category : 'tests - origin' }
WebSocketServerHandshakeTest >> testOriginAny [

	handler allowAnyOrigin.
	#( 'https://elsewhere.example' 'null' ) do: [ :each |
			self header: 'Origin' is: each.
			self assertAccepted ]
]

{ #category : 'tests - origin' }
WebSocketServerHandshakeTest >> testOriginIsMissing [
	"Programs send none."

	handler allowedOrigins: #(  ).
	self assertAccepted
]

{ #category : 'tests - origin' }
WebSocketServerHandshakeTest >> testOriginOfSameHost [

	#( 'http://chat.example.org' 'https://chat.example.org' 'http://chat.example.org:80' 'http://CHAT.example.org' ) do: [ :each |
			self header: 'Origin' is: each.
			self assertAccepted ].
	#( 'http://example.org' 'http://chat.example.org.evil.example' 'http://chat.example.org:8080' 'null' 'chat.example.org'
	   '://' ) do: [ :each |
			self header: 'Origin' is: each.
			self assertRefusedWith: 403 ].
	self header: 'Host' is: 'chat.example.org:8080'.
	self header: 'Origin' is: 'http://chat.example.org:8080'.
	self assertAccepted
]

{ #category : 'tests - accepting' }
WebSocketServerHandshakeTest >> testSeveralHeadersOfOneName [

	self header: 'Sec-WebSocket-Protocol' is: #( 'v1' 'v2, v3' ).
	handler subprotocols: #( 'v3' ).
	self assert: (self assertAccepted headers at: 'Sec-WebSocket-Protocol') equals: 'v3'
]

{ #category : 'tests - accepting' }
WebSocketServerHandshakeTest >> testSubprotocol [
	"The order of the server counts."

	self header: 'Sec-WebSocket-Protocol' is: 'v1, v2,v3'.
	self deny: (self assertAccepted headers includesKey: 'Sec-WebSocket-Protocol').
	handler subprotocols: #( 'v4' 'v3' 'v1' ).
	self assert: (self assertAccepted headers at: 'Sec-WebSocket-Protocol') equals: 'v3'.
	handler subprotocols: #( 'V1' ).
	self deny: (self assertAccepted headers includesKey: 'Sec-WebSocket-Protocol')
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testUpgradeHeader [

	| response |
	self header: 'Upgrade' is: 'WebSocket'.
	self assertAccepted.
	request headers removeKey: 'Upgrade'.
	response := self assertRefusedWith: 426.
	self assert: (response headers at: 'Upgrade') equals: 'websocket'
]

{ #category : 'tests - refusing' }
WebSocketServerHandshakeTest >> testVersion [

	#( '8' '' '013' '13, 8' ) do: [ :each |
			self header: 'Sec-WebSocket-Version' is: each.
			self assert: ((self assertRefusedWith: 426) headers at: 'Sec-WebSocket-Version') equals: '13' ]
]
