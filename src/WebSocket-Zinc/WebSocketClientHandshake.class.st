"
I am the handshake on the side of the client. WebSocketClient uses me, once for each connection.

- key: a random value, from which the server has to make another one, so that an answer that was made for something else is not taken for one.
"
Class {
	#name : 'WebSocketClientHandshake',
	#superclass : 'WebSocketHandshake',
	#instVars : [
		'client',
		'key',
		'offer',
		'transport',
		'firstBytes'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'instance creation' }
WebSocketClientHandshake class >> for: aWebSocketClient [

	^ self new setClient: aWebSocketClient
]

{ #category : 'accessing' }
WebSocketClientHandshake class >> largestRefusal [
	"How many bytes of an answer that refuses are read."

	^ 65536
]

{ #category : 'checking' }
WebSocketClientHandshake >> checkExtensions [

	| extensions |
	extensions := [ WebSocketExtension readAllFrom: (self header: 'Sec-WebSocket-Extensions' of: response) ]
		              on: WebSocketProtocolError
		              do: [ :error | self fail: error messageText ].
	extensions ifEmpty: [ ^ self ].
	(extensions size = 1 and: [ offer isNotNil and: [ extensions first name = offer name ] ]) ifFalse: [
		self fail:
			'The server uses an extension that nobody has offered: ' , (', ' join: (extensions collect: [ :each | each asHeader ])) ].
	compression := [ client compression acceptAnswer: extensions first ]
		               on: WebSocketProtocolError
		               do: [ :error | self fail: error messageText ]
]

{ #category : 'checking' }
WebSocketClientHandshake >> checkResponse [
	"RFC 6455, section 4.1."

	response code = 101 ifFalse: [ self failWithStatus ].
	((self header: 'Upgrade' of: response) sameAs: 'websocket') ifFalse: [ self fail: 'The server does not upgrade to websocket' ].
	(self has: 'upgrade' in: 'Connection' of: response) ifFalse: [ self fail: 'The server does not upgrade the connection' ].
	(self header: 'Sec-WebSocket-Accept' of: response) = (self class acceptFor: key) ifFalse: [
		self fail: 'The server does not prove that it has read the request' ].
	self checkSubprotocol.
	self checkExtensions
]

{ #category : 'checking' }
WebSocketClientHandshake >> checkSubprotocol [

	(self header: 'Sec-WebSocket-Protocol' of: response) ifNotEmpty: [ :name |
			(client subprotocols includes: name) ifFalse: [
				self fail: 'The server has chosen the subprotocol ' , name , ', which nobody has offered' ].
			subprotocol := name ]
]

{ #category : 'private' }
WebSocketClientHandshake >> fail: aString [

	^ WebSocketHandshakeError new
		  response: response;
		  signal: aString
]

{ #category : 'checking' }
WebSocketClientHandshake >> failWithStatus [
	"Servers often write the reason into a short text. An address to go to instead is for the application to decide about, because it may have sent a password."

	self fail: (String streamContents: [ :stream |
				 stream
					 << 'The server does not open a WebSocket. It answers ';
					 print: response code;
					 space;
					 << response statusLine reason.
				 response isRedirect ifTrue: [ stream << ', and names the address ' << (self header: 'Location' of: response) ].
				 self textOfResponse ifNotEmpty: [ :text | stream << ': ' << text ] ])
]

{ #category : 'accessing' }
WebSocketClientHandshake >> firstBytes [
	"A server can send its first message together with its answer."

	^ firstBytes
]

{ #category : 'private' }
WebSocketClientHandshake >> newHttpClient [
	"Its timeout is for each step only. The one of the whole handshake is in #responseFrom:, and shall come first."

	| httpClient |
	httpClient := WebSocketHttpClient new.
	httpClient
		checksCertificate: client checksCertificate;
		timeout: client timeout asSeconds ceiling + 1;
		numberOfRetries: 0;
		dontFollowRedirects;
		maximumEntitySize: self class largestRefusal;
		url: client url copy;
		method: #GET.
	self writeHeadersTo: httpClient.
	^ httpClient
]

{ #category : 'private' }
WebSocketClientHandshake >> responseFrom: httpClient [
	"The one who opens a connection should not have to know what can go wrong within Zinc."

	^ [
		  [
			  httpClient execute.
			  httpClient response ]
			  valueWithin: client timeout
			  onTimeout: [ self fail: 'No answer from ' , client url printString , ' within ' , client timeout humanReadablePrintString ] ]
		  on: Error - WebSocketHandshakeError
		  do: [ :error | self fail: 'No connection to ' , client url printString , ': ' , error description ]
]

{ #category : 'running' }
WebSocketClientHandshake >> run [

	| httpClient isDone |
	httpClient := self newHttpClient.
	isDone := false.
	[
		response := self responseFrom: httpClient.
		self checkResponse.
		firstBytes := httpClient connection webSocketFirstBytes.
		transport := httpClient connection asWebSocketTransport.
		isDone := true ] ensure: [ isDone ifFalse: [ httpClient close ] ]
]

{ #category : 'initialization' }
WebSocketClientHandshake >> setClient: aWebSocketClient [

	client := aWebSocketClient.
	key := self class newKey.
	offer := client compression ifNotNil: [ :wanted | wanted asOffer ]
]

{ #category : 'private' }
WebSocketClientHandshake >> textOfResponse [

	^ (response hasEntity and: [ response contentType matches: ZnMimeType textPlain ])
		  ifTrue: [ (response contents truncateTo: 200) trimBoth ]
		  ifFalse: [ '' ]
]

{ #category : 'accessing' }
WebSocketClientHandshake >> transport [

	^ transport
]

{ #category : 'private' }
WebSocketClientHandshake >> writeHeadersTo: httpClient [

	client headers keysAndValuesDo: [ :name :value | httpClient headerAt: name put: value ].
	httpClient
		headerAt: 'Connection' put: 'Upgrade';
		headerAt: 'Upgrade' put: 'websocket';
		headerAt: 'Sec-WebSocket-Version' put: self class version;
		headerAt: 'Sec-WebSocket-Key' put: key.
	client subprotocols ifNotEmpty: [ :names | httpClient headerAt: 'Sec-WebSocket-Protocol' put: (', ' join: names) ].
	offer ifNotNil: [ httpClient headerAt: 'Sec-WebSocket-Extensions' put: offer asHeader ]
]
