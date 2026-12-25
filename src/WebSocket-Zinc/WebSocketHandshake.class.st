"
I am the exchange of one HTTP request and one response that opens a connection (RFC 6455, section 4). My subclasses are the two sides of it.

- subprotocol: the one that both agree on, or nil.
- compression: the WebSocketDeflateParameters that both agree on, or nil.
"
Class {
	#name : 'WebSocketHandshake',
	#superclass : 'Object',
	#instVars : [
		'request',
		'response',
		'subprotocol',
		'compression'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'computing' }
WebSocketHandshake class >> acceptFor: aKey [
	"RFC 6455, section 4.2.2: what a server makes of the key of the client."

	^ (SHA1 hashMessage: (aKey , '258EAFA5-E914-47DA-95CA-C5AB0DC85B11') asByteArray) base64Encoded
]

{ #category : 'computing' }
WebSocketHandshake class >> newKey [
	"16 bytes that nobody can guess. Each key of a mask has four."

	^ (ByteArray streamContents: [ :stream | 4 timesRepeat: [ stream nextPutAll: WebSocketMask random key ] ]) base64Encoded
]

{ #category : 'accessing' }
WebSocketHandshake class >> version [
	"The only one that has become a standard."

	^ '13'
]

{ #category : 'accessing' }
WebSocketHandshake >> compression [

	^ compression
]

{ #category : 'private' }
WebSocketHandshake >> elementsOf: aName in: aMessage [

	^ (((self header: aName of: aMessage) splitOn: ',') collect: [ :each | each trimBoth ]) reject: [ :each | each isEmpty ]
]

{ #category : 'private' }
WebSocketHandshake >> has: aToken in: aName of: aMessage [
	"Neither case nor the elements beside it matter."

	^ (self elementsOf: aName in: aMessage) anySatisfy: [ :each | each sameAs: aToken ]
]

{ #category : 'private' }
WebSocketHandshake >> header: aName of: aMessage [
	"Answer an empty string when it is missing. A header that is there several times means the same as one with commas."

	| value |
	value := aMessage headers at: aName ifAbsent: [ ^ '' ].
	^ (value isString
		   ifTrue: [ value ]
		   ifFalse: [ ', ' join: value ]) trimBoth
]

{ #category : 'running' }
WebSocketHandshake >> run [
	"Do my side of the exchange."

	^ self subclassResponsibility
]

{ #category : 'accessing' }
WebSocketHandshake >> subprotocol [

	^ subprotocol
]
