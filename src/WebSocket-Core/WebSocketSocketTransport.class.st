"
I carry the bytes of a connection over TCP, without TLS.

	WebSocketSocketTransport on: aConnectedSocket

The virtual machine keeps one wait for each socket, the last one (aioHandle in its sources). A process that waits to write is then never told that it can, once another process has looked for bytes to read. In the same way a write that finds no room takes the place of the wait of the process that reads. So the one that waits to write tries again every few milliseconds, and each time wakes the one that reads, so that it asks again too. This only happens while the other side does not read.
"
Class {
	#name : 'WebSocketSocketTransport',
	#superclass : 'WebSocketTransport',
	#instVars : [
		'socket',
		'remoteAddress'
	],
	#category : 'WebSocket-Core-Transport',
	#package : 'WebSocket-Core',
	#tag : 'Transport'
}

{ #category : 'accessing' }
WebSocketSocketTransport class >> millisecondsBetweenAttempts [

	^ 5
]

{ #category : 'instance creation' }
WebSocketSocketTransport class >> on: aSocket [
	"The socket is connected. It belongs to me from now on."

	^ self new initializeSocket: aSocket
]

{ #category : 'closing' }
WebSocketSocketTransport >> close [
	"A socket that is destroyed without being closed tells the other side that the connection broke, and what was sent can be lost."

	self ifBroken: [ ] do: [ socket isValid ifTrue: [ socket close ] ].
	socket destroy
]

{ #category : 'closing' }
WebSocketSocketTransport >> destroy [
	"The virtual machine signals no semaphore of a socket that is gone, so I wake the process that reads."

	| semaphore |
	semaphore := socket readSemaphore.
	socket destroy.
	semaphore ifNotNil: [ semaphore signal ]
]

{ #category : 'private' }
WebSocketSocketTransport >> ifBroken: brokenBlock do: aBlock [
	"Another process can destroy the socket at any moment, which makes its primitives fail."

	^ aBlock
		  on: NetworkError , SocketError , PrimitiveFailed
		  do: [ brokenBlock value ]
]

{ #category : 'initialization' }
WebSocketSocketTransport >> initializeSocket: aSocket [
	"Small messages go out at once too. Without the option, the system holds a small write back until the other side has confirmed the one before (Nagle's algorithm), and Linux can take 40 ms to confirm. The address of the other side is only known while the socket is open."

	socket := aSocket.
	self ifBroken: [ ] do: [
			remoteAddress := socket remoteAddress.
			socket setOption: 'TCP_NODELAY' value: true ]
]

{ #category : 'testing' }
WebSocketSocketTransport >> isOpen [

	^ socket isConnected
]

{ #category : 'receiving' }
WebSocketSocketTransport >> receiveInto: aByteArray startingAt: anInteger [

	^ self ifBroken: [ 0 ] do: [
			  socket dataAvailable
				  ifTrue: [
						  socket
							  primSocket: socket socketHandle
							  receiveDataInto: aByteArray
							  startingAt: anInteger
							  count: aByteArray size - anInteger + 1 ]
				  ifFalse: [ 0 ] ]
]

{ #category : 'accessing' }
WebSocketSocketTransport >> remoteAddress [

	^ remoteAddress
]

{ #category : 'sending' }
WebSocketSocketTransport >> send: aByteArray from: start to: stop within: milliseconds [

	| begin next |
	begin := Time millisecondClockValue.
	next := start.
	[ next <= stop ] whileTrue: [
			| count |
			count := self sendNow: aByteArray from: next to: stop.
			next := next + count.
			count = 0 ifTrue: [
					(Time millisecondsSince: begin) >= milliseconds ifTrue: [
						WebSocketTimeout signal: 'The other side does not read what is sent' ].
					self waitForRoom ] ]
]

{ #category : 'private' }
WebSocketSocketTransport >> sendNow: aByteArray from: start to: stop [
	"Answer how many bytes were taken, 0 when there is no room."

	^ self ifBroken: [ self signalBroken ] do: [
			  socket isConnected ifFalse: [ self signalBroken ].
			  socket
				  primSocket: socket socketHandle
				  sendData: aByteArray
				  startIndex: start
				  count: stop - start + 1 ]
]

{ #category : 'private' }
WebSocketSocketTransport >> signalBroken [

	WebSocketTransportError signal: 'The other side has closed the connection'
]

{ #category : 'receiving' }
WebSocketSocketTransport >> waitForInput: milliseconds [

	socket readSemaphore ifNotNil: [ :semaphore |
			self ifBroken: [ ^ self ] do: [ (socket dataAvailable or: [ socket isConnected not ]) ifTrue: [ ^ self ] ].
			semaphore waitTimeoutMilliseconds: milliseconds ]
]

{ #category : 'private' }
WebSocketSocketTransport >> waitForRoom [
	"See my comment for the reader."

	self wakeReader.
	socket writeSemaphore ifNotNil: [ :semaphore | semaphore waitTimeoutMilliseconds: self class millisecondsBetweenAttempts ]
]

{ #category : 'receiving' }
WebSocketSocketTransport >> wakeReader [

	socket readSemaphore ifNotNil: [ :semaphore | semaphore signal ]
]
