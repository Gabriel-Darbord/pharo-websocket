"
I open connections in memory for the tests, and look after each test that nothing is left of them.

- socket: one side, which is the library.
- peer: the other side, a WebSocketRawPeer, or a WebSocket too.
"
Class {
	#name : 'WebSocketTestCase',
	#superclass : 'TestCase',
	#instVars : [
		'options',
		'opened',
		'ends',
		'peer',
		'socket'
	],
	#category : 'WebSocket-Tests-Support',
	#package : 'WebSocket-Tests',
	#tag : 'Support'
}

{ #category : 'testing' }
WebSocketTestCase class >> isAbstract [

	^ self = WebSocketTestCase
]

{ #category : 'asserting' }
WebSocketTestCase >> assertClosed: aWebSocket with: aCode [

	aWebSocket waitUntilClosed.
	self assert: aWebSocket closeCode equals: aCode
]

{ #category : 'asserting' }
WebSocketTestCase >> assertClosed: aWebSocket within: aDuration with: aCode [
	"For a fault that would leave the connection open for ever."

	aWebSocket waitUntilClosedFor: aDuration asMilliSeconds.
	self assert: aWebSocket isClosed.
	self assert: aWebSocket closeCode equals: aCode
]

{ #category : 'asserting' }
WebSocketTestCase >> assertPeerGetsClose: aCode [
	"The next frame is a close frame with this code, and nothing follows it. The peer closes the connection then, as it should, so that nobody has to wait for it."

	| frame |
	frame := peer nextFrame.
	peer close.
	self assert: frame first equals: 16r88.
	self assert: (frame second first: 2) asInteger equals: aCode.
	self assertEmpty: peer framesUntilEnd
]

{ #category : 'helpers' }
WebSocketTestCase >> fork: aBlock with: aConnection [
	"For a process that can still send when the test is over. My variables are empty then, so the block gets the connection, and the end of the connection ends the process."

	[
		[ aBlock value: aConnection ]
			on: WebSocketError
			do: [ ] ] fork
]

{ #category : 'running' }
WebSocketTestCase >> openBoth [
	"The library is on both sides: socket is the client, peer the server."

	self openBothWith: nil
]

{ #category : 'running' }
WebSocketTestCase >> openBothWith: aWebSocketDeflateParametersOrNil [

	socket := WebSocket clientOn: ends first.
	peer := WebSocket serverOn: ends second.
	{
		socket.
		peer } do: [ :each |
			each compression: aWebSocketDeflateParametersOrNil.
			self start: each ]
]

{ #category : 'running' }
WebSocketTestCase >> openClient [
	"The library is the client."

	peer := WebSocketRawPeer on: ends second.
	socket := WebSocket clientOn: ends first.
	self start: socket
]

{ #category : 'running' }
WebSocketTestCase >> openServer [
	"The library is the server."

	self openServerWith: nil
]

{ #category : 'running' }
WebSocketTestCase >> openServerWith: aWebSocketDeflateParametersOrNil [

	peer := WebSocketRawPeer on: ends first.
	socket := WebSocket serverOn: ends second.
	socket compression: aWebSocketDeflateParametersOrNil.
	self start: socket
]

{ #category : 'running' }
WebSocketTestCase >> setUp [

	super setUp.
	options := WebSocketOptions new.
	opened := OrderedCollection new.
	ends := WebSocketMemoryTransport pair
]

{ #category : 'running' }
WebSocketTestCase >> start: aWebSocket [

	opened add: aWebSocket.
	aWebSocket options: options.
	^ aWebSocket start
]

{ #category : 'running' }
WebSocketTestCase >> tearDown [

	opened do: [ :each | each abort ].
	super tearDown
]

{ #category : 'helpers' }
WebSocketTestCase >> textOf: aNumberOfCharacters [
	"Characters of one, two, three and four bytes, always the same ones."

	| random characters |
	random := Random seed: 90.
	characters := ('abcdefgh '
	               ,
	               (String
		                with: (Character codePoint: 16rE9)
		                with: (Character codePoint: 16r20AC)
		                with: (Character codePoint: 16r1F600))) asArray.
	^ String
		  new: aNumberOfCharacters
		  streamContents: [ :stream | aNumberOfCharacters timesRepeat: [ stream nextPut: (characters atRandom: random) ] ]
]

{ #category : 'helpers' }
WebSocketTestCase >> waitUntil: aBlock [
	"What happens in another process needs a moment, and more of it on a busy machine."

	| start |
	start := Time millisecondClockValue.
	[ aBlock value or: [ (Time millisecondsSince: start) > 5000 ] ] whileFalse: [ 1 milliSecond wait ].
	self assert: aBlock value
]
