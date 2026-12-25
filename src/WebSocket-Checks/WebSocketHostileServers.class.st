"
I am a client of servers that want to harm (checks/hostile.py). Each path of the url is another one.

	(WebSocketHostileServers to: 'ws://127.0.0.1:9001') run

Every connection has to end with the right code, in time and in little memory. docs/limits.md has the numbers.
"
Class {
	#name : 'WebSocketHostileServers',
	#superclass : 'Object',
	#instVars : [
		'url',
		'failures',
		'lines'
	],
	#category : 'WebSocket-Checks-Hostile',
	#package : 'WebSocket-Checks',
	#tag : 'Hostile'
}

{ #category : 'accessing' }
WebSocketHostileServers class >> memoryLimit [
	"In MB, for one connection with the default options."

	^ 150
]

{ #category : 'instance creation' }
WebSocketHostileServers class >> to: anUrl [

	^ self new setUrl: anUrl
]

{ #category : 'running' }
WebSocketHostileServers >> expect: aCode from: aPath within: seconds do: aBlock [
	"Open a connection, do something with it, and look at how it ends."

	self
		expect: 'the code ' , aCode printString
		from: aPath
		within: seconds
		when: [
				| socket |
				socket := self open: aPath.
				[ aBlock value: socket ]
					on: WebSocketClosed
					do: [ ].
				socket waitUntilClosed.
				'the code ' , socket closeCode printString ]
]

{ #category : 'running' }
WebSocketHostileServers >> expect: aString from: aPath within: seconds when: aBlock [

	| before highest watcher end growth start result |
	3 timesRepeat: [ Smalltalk garbageCollect ].
	before := highest := Smalltalk vm memorySize.
	watcher := [
		           [
			           highest := highest max: Smalltalk vm memorySize.
			           20 milliSeconds wait ] repeat ] forkAt: Processor activePriority + 1.
	start := Time millisecondClockValue.
	result := aBlock value.
	end := Time millisecondClockValue - start.
	watcher terminate.
	growth := highest - before // 1048576.
	self
		note: ('{1}: {2} after {3} ms, memory grew by {4} MB' format: {
					 aPath allButFirst.
					 result.
					 end.
					 growth })
		if: ((result includesSubstring: aString) and: [ end < (seconds * 1000) and: [ growth < self class memoryLimit ] ])
]

{ #category : 'private' }
WebSocketHostileServers >> note: aString if: isRight [

	lines add: aString.
	isRight ifFalse: [ failures add: aString ]
]

{ #category : 'private' }
WebSocketHostileServers >> open: aPath [
	"With shorter times than the default ones, so that nobody waits long."

	^ WebSocketClient new
		  url: url , aPath;
		  timeout: 3 seconds;
		  options: (WebSocketOptions new
				   sendTimeout: 3 seconds;
				   closeTimeout: 3 seconds;
				   pingInterval: 2 seconds;
				   pingTimeout: 2 seconds;
				   yourself);
		  open
]

{ #category : 'running' }
WebSocketHostileServers >> run [
	"Answer a line for each server. Signal an error when one of them had success."

	self
		expect: 1009
		from: '/bomb'
		within: 10
		do: [ :socket | socket receive ].
	self
		expect: 1002
		from: '/wrong-length'
		within: 3
		do: [ :socket | socket receive ].
	self
		expect: 1006
		from: '/huge'
		within: 8
		do: [ :socket | socket receive ].
	self
		expect: 1009
		from: '/fragments'
		within: 20
		do: [ :socket | socket receive ].
	self
		expect: 1006
		from: '/no-pong'
		within: 8
		do: [ :socket | socket receive ].
	self
		expect: 1006
		from: '/never-reads'
		within: 8
		do: [ :socket | [ socket send: (ByteArray new: 100000) ] repeat ].
	self
		expect: 1006
		from: '/never-closes'
		within: 5
		do: [ :socket | socket close ].
	self
		expect: 'WebSocketHandshakeError'
		from: '/endless-head'
		within: 5
		when: [
				[
					(self open: '/endless-head') abort.
					'a connection' ]
					on: WebSocketHandshakeError
					do: [ :error | error class name asString ] ].
	failures ifNotEmpty: [ self error: 'Wrong: ' , (String lf join: failures) ].
	^ String lf join: lines
]

{ #category : 'initialization' }
WebSocketHostileServers >> setUrl: aString [

	url := aString.
	lines := OrderedCollection new.
	failures := OrderedCollection new
]
