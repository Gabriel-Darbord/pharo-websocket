"
I do my side of a WebSocketExchangePlan over one connection, and compare what comes with the plan.

	(WebSocketExchange plan: aPlan on: aWebSocket) run ""nil, or what was wrong""

- sent, expected: the messages of this side, and those of the other side.
- isEnding: whether it is this side that ends the connection.
"
Class {
	#name : 'WebSocketExchange',
	#superclass : 'Object',
	#instVars : [
		'plan',
		'socket',
		'sent',
		'expected',
		'isEnding',
		'count',
		'problem'
	],
	#category : 'WebSocket-Checks-Exchanges',
	#package : 'WebSocket-Checks',
	#tag : 'Exchanges'
}

{ #category : 'instance creation' }
WebSocketExchange class >> plan: aPlan on: aWebSocket [

	^ self new setPlan: aPlan socket: aWebSocket
]

{ #category : 'checking' }
WebSocketExchange >> checkEnd [
	"The side that ends the connection does so while messages for it are on the way, so it cannot know how many it gets. The other side gets all that was sent before, unless the connection broke."

	plan isAbort ifTrue: [
			isEnding ifFalse: [ self expect: 1006 toBe: socket closeCode for: 'code' ].
			^ self ].
	self expect: plan closeCode toBe: socket closeCode for: 'code'.
	isEnding ifTrue: [ ^ self ].
	self expect: plan sentBefore toBe: count for: 'number of messages'.
	self expect: plan closeReason toBe: socket closeReason for: 'reason'
]

{ #category : 'checking' }
WebSocketExchange >> checkMessage: aStringOrByteArray [

	| wanted |
	count := count + 1.
	count > expected size ifTrue: [ ^ self note: 'too many messages' ].
	wanted := (expected at: count) contents.
	(wanted isString = aStringOrByteArray isString and: [ wanted = aStringOrByteArray ]) ifFalse: [
		self note: 'message ' , count printString , ' is another one' ]
]

{ #category : 'running' }
WebSocketExchange >> end [

	self waitForMessages.
	plan isAbort
		ifTrue: [ socket abort ]
		ifFalse: [ socket close: plan closeCode reason: plan closeReason ]
]

{ #category : 'checking' }
WebSocketExchange >> expect: anObject toBe: another for: aString [

	anObject = another ifFalse: [ self note: aString , ' ' , another printString , ' in place of ' , anObject printString ]
]

{ #category : 'checking' }
WebSocketExchange >> note: aString [
	"The first problem explains the others."

	problem ifNil: [ problem := aString ]
]

{ #category : 'running' }
WebSocketExchange >> ping [
	"The answer comes while messages do, or never when the connection ends before."

	[
		[ socket ping ]
			on: WebSocketError
			do: [ :error | error return ] ] fork
]

{ #category : 'running' }
WebSocketExchange >> run [

	| receiver |
	receiver := Semaphore new.
	[ [ socket messagesDo: [ :each | self checkMessage: each ] ] ensure: [ receiver signal ] ] fork.
	self send.
	isEnding ifTrue: [ self end ].
	receiver wait.
	socket waitUntilClosed.
	self checkEnd.
	^ problem
]

{ #category : 'running' }
WebSocketExchange >> send [
	"The other side can end the connection at any moment."

	[
		(isEnding
			 ifTrue: [ sent first: plan sentBefore ]
			 ifFalse: [ sent ]) do: [ :each |
				each isAfterPing ifTrue: [ self ping ].
				each sendTo: socket ] ]
		on: WebSocketClosed
		do: [ :closed | isEnding ifTrue: [ self note: closed messageText ] ]
]

{ #category : 'initialization' }
WebSocketExchange >> setPlan: aPlan socket: aWebSocket [

	plan := aPlan.
	socket := aWebSocket.
	count := 0.
	isEnding := plan isClosedByClient = socket isClient.
	sent := socket isClient
		        ifTrue: [ plan clientMessages ]
		        ifFalse: [ plan serverMessages ].
	expected := socket isClient
		            ifTrue: [ plan serverMessages ]
		            ifFalse: [ plan clientMessages ]
]

{ #category : 'running' }
WebSocketExchange >> waitForMessages [

	[ count < plan receivedBefore and: [ socket isOpen ] ] whileTrue: [ 1 milliSecond wait ]
]
