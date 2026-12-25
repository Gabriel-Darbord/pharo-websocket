"
I accept connections for a server of Zinc, and run a block for each of them.

	handler := WebSocketHandler do: [ :socket | socket messagesDo: [ :message | socket send: message ] ].
	server := ZnServer startOn: 8080.
	server delegate: handler

I can also serve one path among others:

	server delegate: (ZnDefaultServerDelegate new map: 'chat' to: handler; yourself)

The block runs in a process of its own. It gets the WebSocket, and the ZnRequest when it wants a second argument. When it ends, the connection closes. When it fails, the error goes to the log of the server, and the other side gets the code 1011.

A browser lets every page open a connection to every server, and sends the cookies of the user along. So I look at the header Origin, and accept only pages that come from the same host as I do, unless #allowedOrigins: or #allowAnyOrigin says something else. A request without this header does not come from a browser, and I accept it.

- compression: what I agree to, or nil for no compression.
- connections: those that are open. #close ends all of them, and a server of which I am the delegate sends it when it stops.
"
Class {
	#name : 'WebSocketHandler',
	#superclass : 'Object',
	#instVars : [
		'block',
		'options',
		'compression',
		'subprotocols',
		'acceptBlock',
		'connections',
		'lock',
		'originBlock'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'instance creation' }
WebSocketHandler class >> do: aBlock [
	"The block takes a WebSocket, and a ZnRequest if it wants to."

	^ self new setBlock: aBlock
]

{ #category : 'testing' }
WebSocketHandler class >> isWebSocketRequest: aZnRequest [
	"Whether it asks for a WebSocket, rightly or not. For a delegate that answers pages at the same path."

	^ (WebSocketServerHandshake for: nil request: aZnRequest) asksForWebSocket
]

{ #category : 'accessing' }
WebSocketHandler >> acceptWhen: aBlock [
	"The block gets the ZnRequest, and answers whether it is accepted. If not, the client gets 403. For another answer, signal ZnRespond with it:

	handler acceptWhen: [ :request |
		(request headers includesKey: 'Authorization') ifFalse: [ ZnRespond signalWith: ZnResponse unauthorized ].
		true ]"

	acceptBlock := aBlock
]

{ #category : 'serving' }
WebSocketHandler >> accepts: aZnRequest [

	^ acceptBlock cull: aZnRequest
]

{ #category : 'origin' }
WebSocketHandler >> acceptsOrigin: anOrigin host: aHost [

	^ originBlock cull: anOrigin cull: aHost
]

{ #category : 'origin' }
WebSocketHandler >> allowAnyOrigin [
	"For a service that is open to everybody, or that does not know its users by a cookie."

	originBlock := [ true ]
]

{ #category : 'origin' }
WebSocketHandler >> allowedOrigins: aCollectionOfStrings [
	"As a browser writes them: 'https://example.org', with a port when it is not the usual one, and without a path."

	| allowed |
	allowed := aCollectionOfStrings collect: [ :each | each asLowercase ].
	originBlock := [ :origin | allowed includes: origin asLowercase ]
]

{ #category : 'closing' }
WebSocketHandler >> close [
	"Say to all that the server goes away. Those who do not answer are given up after the time that my options say."

	| all |
	all := self connections.
	all do: [ :each | each startClosing: WebSocketCloseCode goingAway reason: 'The server stops' ].
	all do: [ :each | each waitUntilClosed ]
]

{ #category : 'accessing' }
WebSocketHandler >> compression [

	^ compression
]

{ #category : 'accessing' }
WebSocketHandler >> compression: aWebSocketDeflateParametersOrNil [

	compression := aWebSocketDeflateParametersOrNil
]

{ #category : 'accessing' }
WebSocketHandler >> connections [

	^ lock critical: [ connections asArray ]
]

{ #category : 'serving' }
WebSocketHandler >> handleRequest: aZnRequest [
	"A server of Zinc sends this to its delegate."

	^ (WebSocketServerHandshake for: self request: aZnRequest) run
]

{ #category : 'initialization' }
WebSocketHandler >> initialize [

	super initialize.
	options := WebSocketOptions new.
	compression := WebSocketDeflateParameters new.
	subprotocols := #(  ).
	acceptBlock := [ true ].
	originBlock := [ :origin :host | self isOrigin: origin sameAs: host ].
	connections := IdentitySet new.
	lock := Mutex new
]

{ #category : 'origin' }
WebSocketHandler >> isOrigin: anOrigin sameAs: aHost [
	"The header Host has no port when it is the usual one, and does not say the scheme. An origin that a browser hides is 'null', and is nobody's."

	| origin host |
	[
		origin := ZnUrl fromString: anOrigin.
		host := ZnUrl fromString: origin scheme , '://' , aHost ]
		on: Error
		do: [ ^ false ].
	^ origin hasHost and: [ (origin host sameAs: host host) and: [ origin portOrDefault = host portOrDefault ] ]
]

{ #category : 'private' }
WebSocketHandler >> log: anError [
	"As the server does with an error in its own handler, which it also shows in a debugger when it is in debug mode."

	ZnCurrentServer value ifNotNil: [ :server |
			server debugMode ifTrue: [ anError pass ].
			server logServerHandlerError: anError ]
]

{ #category : 'accessing' }
WebSocketHandler >> options [

	^ options
]

{ #category : 'accessing' }
WebSocketHandler >> options: aWebSocketOptions [

	options := aWebSocketOptions
]

{ #category : 'private' }
WebSocketHandler >> run: aWebSocket request: aZnRequest [
	"That the connection has closed is the usual end of a block that receives. A closed connection of somebody else is an error like others."

	[
		[
			block cull: aWebSocket cull: aZnRequest.
			aWebSocket close ]
			on: WebSocketClosed
			do: [ :closed |
					aWebSocket isOpen ifTrue: [ closed pass ].
					aWebSocket waitUntilClosed ] ]
		on: Error
		do: [ :error |
				self log: error.
				aWebSocket close: WebSocketCloseCode internalError reason: '' ]
]

{ #category : 'serving' }
WebSocketHandler >> serve: aWebSocket request: aZnRequest [

	lock critical: [ connections add: aWebSocket ].
	[ self run: aWebSocket request: aZnRequest ] ensure: [
			aWebSocket isClosed ifFalse: [ aWebSocket abort ].
			lock critical: [ connections remove: aWebSocket ifAbsent: [ ] ] ]
]

{ #category : 'initialization' }
WebSocketHandler >> setBlock: aBlock [

	block := aBlock
]

{ #category : 'accessing' }
WebSocketHandler >> subprotocols [

	^ subprotocols
]

{ #category : 'accessing' }
WebSocketHandler >> subprotocols: aCollectionOfStrings [
	"The first of them that the client offers too is chosen."

	subprotocols := aCollectionOfStrings
]

{ #category : 'serving' }
WebSocketHandler >> value: aZnRequest [
	"ZnDefaultServerDelegate sends this to what is mapped to a path."

	^ self handleRequest: aZnRequest
]
