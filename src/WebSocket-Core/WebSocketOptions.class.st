"
I am the limits and the times of a connection.

	WebSocketOptions new
		maximumMessageSize: 1024 * 1024;
		pingInterval: 30 seconds;
		yourself

- maximumMessageSize: how many bytes of received messages may wait for the application, after decompression. A message that #receive is to answer cannot be larger. One that is read as a stream can.
- maximumPendingBytes: how many bytes may wait to be sent. Who sends more has to wait.
- sendTimeout: how long the other side may take to read one frame of ours, 64 kilobytes at most. After that the connection ends.
- closeTimeout: how long a closing connection waits for the other side.
- pingInterval: after how much silence I ask the other side whether it is still there. nil never asks, and does not find a peer that vanished without closing its network connection.
- pingTimeout: how long it may take to answer. After that the connection ends. It also ends when the application takes nothing out of a full inbox for these two times together.
- compressionThreshold: messages with fewer bytes are sent as they are.
"
Class {
	#name : 'WebSocketOptions',
	#superclass : 'Object',
	#instVars : [
		'maximumMessageSize',
		'maximumPendingBytes',
		'sendTimeout',
		'closeTimeout',
		'pingInterval',
		'pingTimeout',
		'compressionThreshold'
	],
	#category : 'WebSocket-Core-Connection',
	#package : 'WebSocket-Core',
	#tag : 'Connection'
}

{ #category : 'accessing' }
WebSocketOptions >> closeTimeout [

	^ closeTimeout
]

{ #category : 'accessing' }
WebSocketOptions >> closeTimeout: aDuration [

	closeTimeout := aDuration
]

{ #category : 'accessing' }
WebSocketOptions >> compressionThreshold [

	^ compressionThreshold
]

{ #category : 'accessing' }
WebSocketOptions >> compressionThreshold: anInteger [

	compressionThreshold := anInteger
]

{ #category : 'initialization' }
WebSocketOptions >> initialize [

	super initialize.
	maximumMessageSize := 16 * 1024 * 1024.
	maximumPendingBytes := 1024 * 1024.
	sendTimeout := 30 seconds.
	closeTimeout := 5 seconds.
	pingInterval := 20 seconds.
	pingTimeout := 20 seconds.
	compressionThreshold := 64
]

{ #category : 'accessing' }
WebSocketOptions >> maximumMessageSize [

	^ maximumMessageSize
]

{ #category : 'accessing' }
WebSocketOptions >> maximumMessageSize: anInteger [

	maximumMessageSize := anInteger
]

{ #category : 'accessing' }
WebSocketOptions >> maximumPendingBytes [

	^ maximumPendingBytes
]

{ #category : 'accessing' }
WebSocketOptions >> maximumPendingBytes: anInteger [

	maximumPendingBytes := anInteger
]

{ #category : 'accessing' }
WebSocketOptions >> millisecondsToFindDeadPeer [
	"From the last sign of the other side until the connection ends, or nil when nobody asks."

	^ pingInterval ifNotNil: [ (pingInterval + pingTimeout) asMilliSeconds ]
]

{ #category : 'accessing' }
WebSocketOptions >> pingInterval [

	^ pingInterval
]

{ #category : 'accessing' }
WebSocketOptions >> pingInterval: aDurationOrNil [

	pingInterval := aDurationOrNil
]

{ #category : 'accessing' }
WebSocketOptions >> pingTimeout [

	^ pingTimeout
]

{ #category : 'accessing' }
WebSocketOptions >> pingTimeout: aDuration [

	pingTimeout := aDuration
]

{ #category : 'accessing' }
WebSocketOptions >> sendTimeout [

	^ sendTimeout
]

{ #category : 'accessing' }
WebSocketOptions >> sendTimeout: aDuration [

	sendTimeout := aDuration
]
