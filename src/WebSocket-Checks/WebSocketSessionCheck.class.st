"
I look at what a connection does when its image is saved, closed and started again. checks/run.sh calls me in two runs of the same image, and checks/session.py is the other side.

	WebSocketSessionCheck saveAndQuitWith: 'ws://127.0.0.1:9001'. ""in the first run""
	WebSocketSessionCheck afterStart ""in the second one""
"
Class {
	#name : 'WebSocketSessionCheck',
	#superclass : 'Object',
	#classInstVars : [
		'socket',
		'lastUrl'
	],
	#category : 'WebSocket-Checks-Lifecycle',
	#package : 'WebSocket-Checks',
	#tag : 'Lifecycle'
}

{ #category : 'running' }
WebSocketSessionCheck class >> afterStart [
	"The image was saved while the connection was open."

	socket ifNil: [ self error: 'The image was not saved with a connection' ].
	socket waitUntilClosedFor: 5000.
	socket isClosed ifFalse: [ self error: 'The connection of the saved image is still there' ].
	socket closeCode = WebSocketCloseCode abnormal ifFalse: [ self error: 'It has the code ' , socket closeCode printString ].
	WebSocket connections ifNotEmpty: [ :left | self error: left size printString , ' connections are left' ].
	WebSocketClient open: lastUrl do: [ :another | self checkEcho: another ].
	^ 'After the start: the old connection is closed, a new one works'
]

{ #category : 'private' }
WebSocketSessionCheck class >> checkEcho: aWebSocket [

	aWebSocket send: 'Hello'.
	aWebSocket receive = 'Hello' ifFalse: [ self error: 'Another message came back' ]
]

{ #category : 'running' }
WebSocketSessionCheck class >> saveAndQuitWith: anUrl [
	"The image on the disk is the one with the open connection, as after a crash. The one that runs ends as it should."

	| session |
	lastUrl := anUrl.
	socket := WebSocketClient open: anUrl.
	self checkEcho: socket.
	session := Smalltalk session.
	Smalltalk snapshot: true andQuit: false.
	Smalltalk session == session ifFalse: [ "This is the second run." Processor activeProcess terminate ].
	self checkEcho: socket.
	Stdio stdout
		nextPutAll: 'After the image was saved: the connection goes on';
		lf;
		flush.
	Smalltalk snapshot: false andQuit: true
]
