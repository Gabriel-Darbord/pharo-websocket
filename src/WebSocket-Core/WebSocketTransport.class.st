"
I carry the bytes of one connection. One process reads from me while another one writes.

	transport send: bytes from: 1 to: bytes size within: 30000.
	[ (count := transport receiveInto: buffer startingAt: 1) = 0 ] whileTrue: [ transport waitForInput: 1000 ]

Reading never waits: #receiveInto:startingAt: answers how many bytes were there. #waitForInput: waits until there can be some, or for a time, and #wakeReader ends that wait. When I was not open and there was still nothing to read, nothing more comes.

My subclasses say how: WebSocketSocketTransport over TCP, WebSocketSecureTransport over TLS.
"
Class {
	#name : 'WebSocketTransport',
	#superclass : 'Object',
	#category : 'WebSocket-Core-Transport',
	#package : 'WebSocket-Core',
	#tag : 'Transport'
}

{ #category : 'closing' }
WebSocketTransport >> close [
	"What was sent before still reaches the other side."

	self subclassResponsibility
]

{ #category : 'closing' }
WebSocketTransport >> destroy [
	"End the connection at once."

	self close
]

{ #category : 'testing' }
WebSocketTransport >> isOpen [
	"Whether something can still come."

	self subclassResponsibility
]

{ #category : 'testing' }
WebSocketTransport >> isSecure [

	^ false
]

{ #category : 'receiving' }
WebSocketTransport >> receiveInto: aByteArray startingAt: anInteger [
	"Answer how many bytes were there. Never wait."

	self subclassResponsibility
]

{ #category : 'accessing' }
WebSocketTransport >> remoteAddress [
	"The address of the other side as Pharo and Zinc have it, or nil when it is not known."

	^ nil
]

{ #category : 'sending' }
WebSocketTransport >> send: aByteArray from: start to: stop within: milliseconds [
	"Wait until the network has taken all of them. Signal WebSocketTimeout when it has not after this time, and WebSocketTransportError when the connection is broken."

	self subclassResponsibility
]

{ #category : 'receiving' }
WebSocketTransport >> waitForInput: milliseconds [
	"Wait until there may be something to read, for this time at most. It can end earlier without a reason."

	self subclassResponsibility
]

{ #category : 'receiving' }
WebSocketTransport >> wakeReader [
	"End the wait of the process that reads."

	self subclassResponsibility
]
