Class {
	#name : 'WebSocketServingTest',
	#superclass : 'WebSocketServerTestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketServingTest >> testBlockFails [

	| socket |
	handler := WebSocketHandler do: [ :each | each receive foo ].
	server delegate: handler.
	socket := self open.
	socket send: 'Hello'.
	socket waitUntilClosed.
	self assert: socket closeCode equals: 1011.
	self wait: 1 second until: [ handler connections isEmpty ]
]

{ #category : 'tests' }
WebSocketServingTest >> testBlockGetsTheRequest [

	server delegate: (WebSocketHandler do: [ :socket :request | socket send: (request uri queryAt: 'room') ]).
	self
		assert: (self open: (self client
					  url: self url , '?room=garden';
					  yourself)) receive
		equals: 'garden'
]

{ #category : 'tests' }
WebSocketServingTest >> testBlockThatEndsCloses [

	| socket |
	server delegate: (WebSocketHandler do: [ :each | each send: 'Bye' ]).
	socket := self open.
	self assert: socket receive equals: 'Bye'.
	socket waitUntilClosed.
	self assert: socket closeCode equals: 1000
]

{ #category : 'tests' }
WebSocketServingTest >> testConnectionsAtTheSameTime [

	| sockets |
	sockets := (1 to: 20) collect: [ :each | self open ].
	self assert: handler connections size equals: 20.
	sockets withIndexDo: [ :each :index | each send: index printString ].
	sockets withIndexDo: [ :each :index | self assert: each receive equals: index printString ].
	sockets do: [ :each | each close ].
	self wait: 1 second until: [ handler connections isEmpty ]
]

{ #category : 'tests' }
WebSocketServingTest >> testEcho [

	| socket bytes |
	socket := self open.
	bytes := (1 to: 100000) collect: [ :each | each \\ 251 ] as: ByteArray.
	socket
		send: 'Hello';
		send: bytes.
	self assert: socket receive equals: 'Hello'.
	self assert: socket receive equals: bytes.
	self assert: socket compression isNotNil.
	socket close: 3000 reason: 'Enough'.
	self assert: socket closeCode equals: 3000
]

{ #category : 'tests' }
WebSocketServingTest >> testFirstMessageComesWithTheResponse [
	"The server is faster than the client here, so its message can be read together with the response."

	server delegate: (WebSocketHandler do: [ :socket |
				 socket send: 'Welcome'.
				 socket receive ]).
	20 timesRepeat: [ self assert: self open receive equals: 'Welcome' ]
]

{ #category : 'tests' }
WebSocketServingTest >> testOpenDoCloses [

	| kept |
	self
		assert: (WebSocketClient open: self url do: [ :socket |
					 kept := socket.
					 socket send: 'Hello'.
					 socket receive ])
		equals: 'Hello'.
	self assert: kept isClosed.
	self
		should: [
				WebSocketClient open: self url do: [ :socket |
						kept := socket.
						1 / 0 ] ]
		raise: ZeroDivide.
	self assert: kept isClosed
]

{ #category : 'tests' }
WebSocketServingTest >> testOtherRequestsAreRefused [

	| client |
	client := ZnClient new.
	[
		client get: 'http://127.0.0.1:' , server port printString , '/'.
		self assert: client response code equals: 426 ] ensure: [ client close ]
]

{ #category : 'tests' }
WebSocketServingTest >> testPathAmongOthers [

	server delegate: (ZnDefaultServerDelegate new
			 map: 'chat' to: handler;
			 yourself).
	self
		assert: (WebSocketClient open: self url , 'chat' do: [ :socket |
					 socket send: 'Hello'.
					 socket receive ])
		equals: 'Hello'.
	self should: [ WebSocketClient open: self url , 'news' ] raise: WebSocketHandshakeError
]

{ #category : 'tests' }
WebSocketServingTest >> testPeerVanishes [
	"The connection breaks without a closing handshake."

	| served socket |
	server delegate: (WebSocketHandler do: [ :each |
				 served := each.
				 each receive ]).
	socket := self open.
	self wait: 1 second until: [ served isNotNil ].
	socket abort.
	served waitUntilClosed.
	self assert: served closeCode equals: 1006
]

{ #category : 'tests' }
WebSocketServingTest >> testPing [

	self assert: self open ping < 5 seconds
]

{ #category : 'tests' }
WebSocketServingTest >> testServerLimitsTheWindows [

	| socket text |
	server delegate: ((WebSocketHandler do: [ :each | each messagesDo: [ :message | each send: message ] ])
			 compression: (WebSocketDeflateParameters new
					  serverWindowBits: 9;
					  clientWindowBits: 10;
					  yourself);
			 yourself).
	socket := self open.
	self assert: socket compression serverWindowBits equals: 9.
	self assert: socket compression clientWindowBits equals: 10.
	text := String streamContents: [ :stream | 1 to: 5000 do: [ :i | stream << (i * i) printString ] ].
	2 timesRepeat: [
			socket send: text.
			self assert: socket receive equals: text ]
]

{ #category : 'tests' }
WebSocketServingTest >> testServerStops [

	| socket |
	socket := self open.
	self wait: 1 second until: [ handler connections size = 1 ].
	server stop.
	socket waitUntilClosed.
	self assert: socket closeCode equals: 1001.
	self assertEmpty: handler connections
]

{ #category : 'tests' }
WebSocketServingTest >> testServerStopsBehindAnotherDelegate [
	"ZnDefaultServerDelegate does not tell the handler, so the connections only break. See WebSocketHandler>>close."

	| socket |
	server delegate: (ZnDefaultServerDelegate new
			 map: 'chat' to: handler;
			 yourself).
	socket := self open: (self client
			           url: self url , 'chat';
			           yourself).
	self wait: 1 second until: [ handler connections size = 1 ].
	server stop.
	socket waitUntilClosed.
	self assert: socket closeCode equals: 1006.
	self wait: 1 second until: [ handler connections isEmpty ]
]

{ #category : 'tests' }
WebSocketServingTest >> testSubprotocol [

	| socket |
	handler subprotocols: #( 'v2' 'v1' ).
	socket := self open: (self client
			           subprotocols: #( 'v1' 'v2' );
			           yourself).
	self assert: socket subprotocol equals: 'v2'.
	self assert: self open subprotocol isNil
]

{ #category : 'tests' }
WebSocketServingTest >> testTwoProcessesWithOneConnection [
	"One sends while the other receives, and more is on the way than the buffers of the system hold."

	| socket message count sender |
	socket := self open: (self client
			           compression: nil;
			           yourself).
	message := ByteArray new: 1000000 withAll: 7.
	count := 20.
	sender := [ count timesRepeat: [ socket send: message ] ] fork.
	count timesRepeat: [ self assert: socket receive size equals: message size ].
	self assert: sender isTerminated
]
