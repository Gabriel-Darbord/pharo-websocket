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
WebSocketLivenessTest >> testDeadPeerIsFoundBehindMessagesThatNobodyReceives [
	"The connection reads no more, so it cannot see an answer to a ping, nor the end of the network connection."

	options
		pingInterval: 20 milliSeconds;
		pingTimeout: 20 milliSeconds.
	self openServer.
	peer sendMessages: WebSocketInbox largestCount + 100.
	peer close.
	self assertClosed: socket within: 5 seconds with: 1006.
	WebSocketInbox largestCount timesRepeat: [ self assert: socket receive equals: 'a' ].
	self should: [ socket receive ] raise: WebSocketClosed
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
WebSocketLivenessTest >> testSlowProgramKeepsItsConnection [
	"It takes much longer for all messages than the times of a ping, but never so long for one."

	options
		maximumMessageSize: 10;
		pingInterval: 100 milliSeconds;
		pingTimeout: 100 milliSeconds.
	self openServer.
	40 timesRepeat: [ peer sendMaskedFrame: 16r81 payload: '0123456789' asByteArray ].
	40 timesRepeat: [
			(Delay forMilliseconds: 10) wait.
			self assert: socket receive equals: '0123456789' ].
	self assert: socket isOpen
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
