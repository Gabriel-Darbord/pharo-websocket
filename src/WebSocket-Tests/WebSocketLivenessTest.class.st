"
I test pings, dead peers, and what is left of a connection.
"
Class {
	#name : 'WebSocketLivenessTest',
	#superclass : 'WebSocketTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketLivenessTest >> testDeadPeerIsFound [
	"It does not answer, but its network connection is still there."

	options
		pingInterval: 20 milliSeconds;
		pingTimeout: 20 milliSeconds.
	self openServer.
	self assertClosed: socket with: 1006.
	self assert: peer nextFrame first equals: 16r89
]

{ #category : 'tests' }
WebSocketLivenessTest >> testNoPings [

	options pingInterval: nil.
	self openServer.
	peer sendMaskedFrame: 16r81 payload: #[ 65 ].
	self assert: socket receive equals: 'A'.
	socket close: 1000 reason: ''.
	self assert: peer nextFrame first equals: 16r88
]

{ #category : 'tests' }
WebSocketLivenessTest >> testPing [

	self openBoth.
	self assert: socket ping < 5 seconds.
	self assert: peer ping < 5 seconds
]

{ #category : 'tests' }
WebSocketLivenessTest >> testPingWithoutAnswer [

	options pingTimeout: 20 milliSeconds.
	self openServer.
	self should: [ socket ping ] raise: WebSocketTimeout
]

{ #category : 'tests' }
WebSocketLivenessTest >> testSilentConnectionHasOneProcess [

	| count |
	count := [ Process allSubInstances count: [ :each | (each name beginsWith: 'WebSocket') and: [ each isTerminated not ] ] ].
	self assert: count value equals: 0.
	self openBoth.
	socket send: 'Hello'.
	peer receive.
	(Delay forMilliseconds: 5) wait.
	self assert: count value equals: 2.
	socket close.
	peer waitUntilClosed.
	(Delay forMilliseconds: 5) wait.
	self assert: count value equals: 0
]

{ #category : 'tests' }
WebSocketLivenessTest >> testSilentPeerThatAnswersStays [

	options
		pingInterval: 10 milliSeconds;
		pingTimeout: 2 seconds.
	self openBoth.
	(Delay forMilliseconds: 100) wait.
	self assert: socket isOpen.
	self assert: peer isOpen
]

{ #category : 'tests' }
WebSocketLivenessTest >> testUnexpectedErrorCloses [
	"A fault of the library ends one connection, and not a headless image."

	self openBoth.
	(socket instVarNamed: #receiver) instVarNamed: #input put: 'not an input'.
	peer
		send: 'Hello';
		send: 'Hello'.
	self assertClosed: peer with: 1011.
	self assertClosed: socket with: 1011.
	self denyCollection: WebSocket connections includesAny: {
			socket.
			peer }
]
