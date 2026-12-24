"
I open connections to a server.

	socket := WebSocketClient open: 'wss://example.org/chat'.
	socket send: 'Hello'.
	socket receive.
	socket close

When the server wants more than an address, tell me first. I can be used again, for example to connect again after a connection was lost.

	client := WebSocketClient new.
	client
		url: 'wss://example.org/chat';
		subprotocols: #( 'chat.v2' 'chat.v1' );
		headerAt: 'Authorization' put: 'Bearer 1234';
		timeout: 10 seconds.
	client options pingInterval: 60 seconds.
	socket := client open

With wss I check the certificate of the server, which ZnClient does not. Every refusal is a WebSocketHandshakeError.

- compression: what I offer, or nil for no compression.
- timeout: for the whole handshake.
"
Class {
	#name : 'WebSocketClient',
	#superclass : 'Object',
	#instVars : [
		'url',
		'subprotocols',
		'headers',
		'compression',
		'options',
		'timeout',
		'checksCertificate'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'opening' }
WebSocketClient class >> open: anUrl [
	"Answer a WebSocket. The one who opens it closes it."

	^ self new
		  url: anUrl;
		  open
]

{ #category : 'opening' }
WebSocketClient class >> open: anUrl do: aBlock [
	"Answer what the block answers. The connection is closed when it ends, in whatever way."

	^ self new
		  url: anUrl;
		  openDo: aBlock
]

{ #category : 'accessing' }
WebSocketClient >> checksCertificate [

	^ checksCertificate
]

{ #category : 'accessing' }
WebSocketClient >> checksCertificate: aBoolean [
	"False accepts everybody who says to be the server. It is for a certificate that you have made yourself, on a network that you know."

	checksCertificate := aBoolean
]

{ #category : 'accessing' }
WebSocketClient >> compression [

	^ compression
]

{ #category : 'accessing' }
WebSocketClient >> compression: aWebSocketDeflateParametersOrNil [

	compression := aWebSocketDeflateParametersOrNil
]

{ #category : 'accessing' }
WebSocketClient >> headerAt: aName put: aString [
	"For example Authorization, Cookie or Origin."

	(aString includesAny: String crlf) ifTrue: [ WebSocketHandshakeError signal: 'A header cannot have more than one line' ].
	headers at: aName put: aString
]

{ #category : 'accessing' }
WebSocketClient >> headers [

	^ headers
]

{ #category : 'initialization' }
WebSocketClient >> initialize [

	super initialize.
	subprotocols := #(  ).
	headers := OrderedDictionary new.
	compression := WebSocketDeflateParameters new.
	options := WebSocketOptions new.
	timeout := 30 seconds.
	checksCertificate := true
]

{ #category : 'opening' }
WebSocketClient >> open [
	"Answer a WebSocket, or signal a WebSocketHandshakeError."

	| handshake socket |
	url ifNil: [ WebSocketHandshakeError signal: 'There is no address to connect to' ].
	handshake := WebSocketClientHandshake for: self.
	handshake run.
	socket := WebSocket clientOn: handshake transport.
	socket
		options: options;
		subprotocol: handshake subprotocol;
		compression: handshake compression;
		startWith: handshake firstBytes.
	^ socket
]

{ #category : 'opening' }
WebSocketClient >> openDo: aBlock [

	| socket |
	socket := self open.
	^ [ aBlock value: socket ] ensure: [ socket close ]
]

{ #category : 'accessing' }
WebSocketClient >> options [

	^ options
]

{ #category : 'accessing' }
WebSocketClient >> options: aWebSocketOptions [

	options := aWebSocketOptions
]

{ #category : 'accessing' }
WebSocketClient >> subprotocols [

	^ subprotocols
]

{ #category : 'accessing' }
WebSocketClient >> subprotocols: aCollectionOfStrings [
	"The first is the one that I like best. The server chooses one of them, or none: see WebSocket>>subprotocol."

	subprotocols := aCollectionOfStrings
]

{ #category : 'accessing' }
WebSocketClient >> timeout [

	^ timeout
]

{ #category : 'accessing' }
WebSocketClient >> timeout: aDuration [
	"For the whole handshake, from the connection to the last header of the answer."

	timeout := aDuration
]

{ #category : 'accessing' }
WebSocketClient >> url [

	^ url
]

{ #category : 'accessing' }
WebSocketClient >> url: aStringOrUrl [
	"The scheme is ws or wss."

	url := aStringOrUrl asZnUrl.
	(#( 'ws' 'wss' ) includes: url scheme) ifFalse: [
		WebSocketHandshakeError signal: 'The address of a WebSocket begins with ws:// or wss://, not as ' , url printString ]
]
