"
I am the handshake on the side of the server. WebSocketHandler uses me, once for each request. I answer a WebSocketResponse, or a response that says why the request is refused.
"
Class {
	#name : 'WebSocketServerHandshake',
	#superclass : 'WebSocketHandshake',
	#instVars : [
		'handler'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'instance creation' }
WebSocketServerHandshake class >> for: aWebSocketHandler request: aZnRequest [

	^ self new setHandler: aWebSocketHandler request: aZnRequest
]

{ #category : 'private' }
WebSocketServerHandshake >> acceptingResponse [

	| accepting |
	accepting := WebSocketResponse for: self.
	accepting headers
		at: 'Upgrade' put: 'websocket';
		at: 'Connection' put: 'Upgrade';
		at: 'Sec-WebSocket-Accept' put: (self class acceptFor: self key).
	subprotocol ifNotNil: [ accepting headers at: 'Sec-WebSocket-Protocol' put: subprotocol ].
	compression ifNotNil: [
			accepting headers at: 'Sec-WebSocket-Extensions' put: compression asHeader.
			compression := WebSocketDeflateParameters fromAnswer: compression ].
	^ accepting
]

{ #category : 'testing' }
WebSocketServerHandshake >> asksForWebSocket [

	^ self has: 'websocket' in: 'Upgrade' of: request
]

{ #category : 'checking' }
WebSocketServerHandshake >> checkCompression [
	"The client writes what it likes best first. An extension that is not known is left out of the answer."

	| offers |
	offers := [ WebSocketExtension readAllFrom: (self header: 'Sec-WebSocket-Extensions' of: request) ]
		          on: WebSocketProtocolError
		          do: [ :error | ^ self refuseWith: 400 because: error messageText ].
	handler compression ifNil: [ ^ self ].
	offers do: [ :each | (handler compression answerTo: each) ifNotNil: [ :answer | ^ compression := answer ] ]
]

{ #category : 'checking' }
WebSocketServerHandshake >> checkOrigin [

	| origin |
	origin := self header: 'Origin' of: request.
	(origin isEmpty or: [ handler acceptsOrigin: origin host: (self header: 'Host' of: request) ]) ifFalse: [
		self refuseWith: 403 because: 'Pages of ' , origin , ' may not connect to this server' ]
]

{ #category : 'checking' }
WebSocketServerHandshake >> checkRequest [

	request method = #GET ifFalse: [
			self refuseWith: 405 because: 'A WebSocket opens with GET'.
			^ response headers at: 'Allow' put: 'GET' ].
	self asksForWebSocket ifFalse: [ ^ self refuseVersion: 'Only a WebSocket can be opened here' ].
	request requestLine version = 'HTTP/1.0' ifTrue: [ ^ self refuseWith: 400 because: 'A WebSocket opens with HTTP/1.1' ].
	self hasHost ifFalse: [ ^ self refuseWith: 400 because: 'There has to be one header Host' ].
	(self has: 'upgrade' in: 'Connection' of: request) ifFalse: [
		^ self refuseWith: 400 because: 'The header Connection has to say: Upgrade' ].
	(self header: 'Sec-WebSocket-Version' of: request) = self class version ifFalse: [
		^ self refuseVersion: 'Only version 13 of the protocol is spoken here' ].
	self hasKey ifFalse: [ self refuseWith: 400 because: 'The header Sec-WebSocket-Key has to be 16 bytes in Base64' ]
]

{ #category : 'checking' }
WebSocketServerHandshake >> checkWithHandler [

	(handler accepts: request) ifFalse: [ self refuseWith: 403 because: 'This request is not accepted' ]
]

{ #category : 'private' }
WebSocketServerHandshake >> chooseSubprotocol [
	"The order of the server decides. Without a common one there is none, and the client can close then."

	| wanted |
	wanted := self elementsOf: 'Sec-WebSocket-Protocol' in: request.
	subprotocol := handler subprotocols detect: [ :each | wanted includes: each ] ifNone: [ nil ]
]

{ #category : 'private' }
WebSocketServerHandshake >> hasHost [
	"RFC 9112, section 3.2, refuses a request that names two."

	| host |
	host := request headers at: 'Host' ifAbsent: [ ^ false ].
	^ host isString and: [ host trimBoth isNotEmpty ]
]

{ #category : 'private' }
WebSocketServerHandshake >> hasKey [
	"16 bytes are 22 characters and two signs to fill up."

	^ self key size = 24 and: [
			  (self key endsWith: '==') and: [
				  (self key first: 22) allSatisfy: [ :each | each asInteger < 128 and: [ each isAlphaNumeric or: [ '+/' includes: each ] ] ] ] ]
]

{ #category : 'private' }
WebSocketServerHandshake >> key [

	^ self header: 'Sec-WebSocket-Key' of: request
]

{ #category : 'running' }
WebSocketServerHandshake >> openOn: aStream [
	"The response is sent. Nobody in the server catches an error from here on, and one that nobody catches ends an image without a window."

	[
		| socket firstBytes |
		firstBytes := aStream webSocketFirstBytes.
		socket := WebSocket serverOn: aStream asWebSocketTransport.
		socket
			options: handler options;
			subprotocol: subprotocol;
			compression: compression;
			startWith: firstBytes.
		handler serve: socket request: request ]
		on: Error
		do: [ :error | handler log: error ]
]

{ #category : 'private' }
WebSocketServerHandshake >> refuseVersion: aString [

	self refuseWith: 426 because: aString.
	response headers
		at: 'Upgrade' put: 'websocket';
		at: 'Connection' put: 'Upgrade';
		at: 'Sec-WebSocket-Version' put: self class version
]

{ #category : 'private' }
WebSocketServerHandshake >> refuseWith: aCode because: aString [

	response := ZnResponse new
		            statusLine: (ZnStatusLine code: aCode);
		            headers: ZnHeaders defaultResponseHeaders;
		            entity: (ZnEntity text: aString);
		            yourself
]

{ #category : 'accessing' }
WebSocketServerHandshake >> request [

	^ request
]

{ #category : 'running' }
WebSocketServerHandshake >> run [
	"Answer the response. RFC 6455, section 4.2."

	response := nil.
	self checkRequest.
	response ifNil: [ self checkOrigin ].
	response ifNil: [ self checkCompression ].
	response ifNil: [ self checkWithHandler ].
	response ifNil: [
			self chooseSubprotocol.
			response := self acceptingResponse ].
	^ response
]

{ #category : 'initialization' }
WebSocketServerHandshake >> setHandler: aWebSocketHandler request: aZnRequest [

	handler := aWebSocketHandler.
	request := aZnRequest
]
