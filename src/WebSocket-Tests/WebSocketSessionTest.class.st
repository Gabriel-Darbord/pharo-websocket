"
I test what happens to connections when an image is saved, closed or started. The whole of it, with a real image, is in checks/run.sh session.
"
Class {
	#name : 'WebSocketSessionTest',
	#superclass : 'WebSocketTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketSessionTest >> testCloseAllAtTheSameTime [
	"The peer that does not answer costs no more than the time that is given, and its connection ends too."

	| good goodPeer start |
	self openClient.
	ends := WebSocketMemoryTransport pair.
	good := self start: (WebSocket clientOn: ends first).
	goodPeer := self start: (WebSocket serverOn: ends second).
	start := Time millisecondClockValue.
	WebSocket
		closeAll: {
				socket.
				good }
		within: 200 milliSeconds.
	self assert: Time millisecondClockValue - start < 2000.
	self assert: socket isClosed.
	self assert: good isClosed.
	self assertClosed: goodPeer with: 1001.
	self assert: goodPeer closeReason equals: 'This side stops'
]

{ #category : 'tests' }
WebSocketSessionTest >> testSavingKeepsConnections [

	self openBoth.
	socket send: 'before'.
	self assert: peer receive equals: 'before'.
	WebSocket shutDown: false.
	WebSocket startUp: false.
	socket send: 'after'.
	self assert: peer receive equals: 'after'
]
