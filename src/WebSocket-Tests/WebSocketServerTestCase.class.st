"
I start a server of Zinc on a free port of this machine for the tests, and stop it after each of them.

- handler: a WebSocketHandler that sends back what it receives, unless the test says something else.
- opened: the connections of the clients.
"
Class {
	#name : 'WebSocketServerTestCase',
	#superclass : 'TestCase',
	#instVars : [
		'server',
		'handler',
		'opened'
	],
	#category : 'WebSocket-Tests-Support',
	#package : 'WebSocket-Tests',
	#tag : 'Support'
}

{ #category : 'testing' }
WebSocketServerTestCase class >> isAbstract [

	^ self = WebSocketServerTestCase
]

{ #category : 'helpers' }
WebSocketServerTestCase >> client [

	^ WebSocketClient new
		  url: self url;
		  yourself
]

{ #category : 'running' }
WebSocketServerTestCase >> freePort [
	"The system chooses it."

	| socket |
	socket := Socket newTCP.
	^ [
		  socket listenOn: 0 backlogSize: 1 interface: self loopback.
		  socket localPort ] ensure: [ socket destroy ]
]

{ #category : 'running' }
WebSocketServerTestCase >> loopback [

	^ #[ 127 0 0 1 ]
]

{ #category : 'helpers' }
WebSocketServerTestCase >> open [

	^ self open: self client
]

{ #category : 'helpers' }
WebSocketServerTestCase >> open: aWebSocketClient [

	^ opened add: aWebSocketClient open
]

{ #category : 'running' }
WebSocketServerTestCase >> setUp [

	super setUp.
	opened := OrderedCollection new.
	handler := WebSocketHandler do: [ :socket | socket messagesDo: [ :message | socket send: message ] ].
	server := ZnServer on: self freePort.
	server
		bindingAddress: self loopback;
		delegate: handler;
		start.
	self assert: server isListening
]

{ #category : 'running' }
WebSocketServerTestCase >> tearDown [

	server stop.
	opened do: [ :each | each abort ].
	super tearDown
]

{ #category : 'helpers' }
WebSocketServerTestCase >> url [

	^ 'ws://127.0.0.1:' , server port printString , '/'
]

{ #category : 'helpers' }
WebSocketServerTestCase >> wait: aDuration until: aBlock [
	"What happens in another process needs a moment."

	| end |
	end := DateAndTime now + aDuration.
	[ aBlock value or: [ DateAndTime now > end ] ] whileFalse: [ 5 milliSeconds wait ].
	self assert: aBlock value
]
