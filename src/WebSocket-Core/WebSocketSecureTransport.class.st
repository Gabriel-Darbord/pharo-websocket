"
I carry the bytes of a connection over TLS. The handshake of TLS is done already.

	WebSocketSecureTransport on: aSocketTransport session: aZdcSSLSession

The stream of Zinc has one pair of buffers for both directions, so it cannot read and write at the same time. I have a pair for each: received and plain for the process that reads, encrypted for the one that writes. The session itself works within one primitive, during which no other process runs.
"
Class {
	#name : 'WebSocketSecureTransport',
	#superclass : 'WebSocketTransport',
	#instVars : [
		'transport',
		'session',
		'received',
		'plain',
		'plainStart',
		'plainSize',
		'encrypted'
	],
	#category : 'WebSocket-Core-Transport',
	#package : 'WebSocket-Core',
	#tag : 'Transport'
}

{ #category : 'accessing' }
WebSocketSecureTransport class >> largestRecord [
	"In bytes of the application. RFC 8446, section 5.1."

	^ 16384
]

{ #category : 'instance creation' }
WebSocketSecureTransport class >> on: aTransport session: aSession [

	^ self new initializeTransport: aTransport session: aSession
]

{ #category : 'accessing' }
WebSocketSecureTransport class >> recordRoom [
	"What TLS adds to a record is much less than the difference."

	^ self largestRecord + 1024
]

{ #category : 'closing' }
WebSocketSecureTransport >> close [

	transport close.
	session destroy
]

{ #category : 'private' }
WebSocketSecureTransport >> decrypt: count [
	"-1 means that the record is not complete."

	| result |
	result := [
		          session
			          decrypt: received
			          from: 1
			          to: count
			          into: plain ]
		          on: PrimitiveFailed
		          do: [ -2 ].
	result < -1 ifTrue: [ WebSocketTransportError signal: 'TLS cannot read what the other side has sent' ].
	^ result max: 0
]

{ #category : 'private' }
WebSocketSecureTransport >> decryptSome [
	"The session can still hold something that it has decrypted."

	| count |
	count := 0.
	plainStart := 1.
	[ (plainSize := self decrypt: count) = 0 and: [ (count := transport receiveInto: received startingAt: 1) > 0 ] ] whileTrue
]

{ #category : 'closing' }
WebSocketSecureTransport >> destroy [

	transport destroy.
	session destroy
]

{ #category : 'private' }
WebSocketSecureTransport >> encrypt: aByteArray from: start to: stop [

	| count |
	count := [
		         session
			         encrypt: aByteArray
			         from: start
			         to: stop
			         into: encrypted ]
		         on: PrimitiveFailed
		         do: [ -2 ].
	count <= 0 ifTrue: [ WebSocketTransportError signal: 'TLS cannot send any more' ].
	^ count
]

{ #category : 'initialization' }
WebSocketSecureTransport >> initializeTransport: aTransport session: aSession [

	transport := aTransport.
	session := aSession.
	received := ByteArray new: self class recordRoom.
	plain := ByteArray new: self class recordRoom.
	encrypted := ByteArray new: self class recordRoom.
	plainStart := 1.
	plainSize := 0
]

{ #category : 'testing' }
WebSocketSecureTransport >> isOpen [

	^ transport isOpen
]

{ #category : 'testing' }
WebSocketSecureTransport >> isSecure [

	^ true
]

{ #category : 'receiving' }
WebSocketSecureTransport >> receiveInto: aByteArray startingAt: anInteger [

	| count |
	plainSize = 0 ifTrue: [ self decryptSome ].
	count := plainSize min: aByteArray size - anInteger + 1.
	aByteArray
		replaceFrom: anInteger
		to: anInteger + count - 1
		with: plain
		startingAt: plainStart.
	plainStart := plainStart + count.
	plainSize := plainSize - count.
	^ count
]

{ #category : 'accessing' }
WebSocketSecureTransport >> remoteAddress [

	^ transport remoteAddress
]

{ #category : 'sending' }
WebSocketSecureTransport >> send: aByteArray from: start to: stop within: milliseconds [

	start to: stop by: self class largestRecord do: [ :index |
			| count |
			count := self encrypt: aByteArray from: index to: (index + self class largestRecord - 1 min: stop).
			transport
				send: encrypted
				from: 1
				to: count
				within: milliseconds ]
]

{ #category : 'receiving' }
WebSocketSecureTransport >> waitForInput: milliseconds [

	transport waitForInput: milliseconds
]

{ #category : 'receiving' }
WebSocketSecureTransport >> wakeReader [

	transport wakeReader
]
