"
I protect something that several processes share, and let a process wait until it has changed.

	gate := WebSocketGate new.
	queue := OrderedCollection new.
	[ gate critical: [ queue add: 1. gate signalAll ] ] fork.
	gate
		when: [ queue isNotEmpty ]
		do: [ queue removeFirst ]
		within: 1000
		ifTimedOut: [ nil ]

A process that waits does not hold my lock, so it can be terminated at any moment.

Signal no error while the lock is held. A handler runs before the lock is free, and a debugger keeps the process there: then all others would wait.
"
Class {
	#name : 'WebSocketGate',
	#superclass : 'Object',
	#instVars : [
		'lock',
		'waiting'
	],
	#category : 'WebSocket-Core-Connection',
	#package : 'WebSocket-Core',
	#tag : 'Connection'
}

{ #category : 'locking' }
WebSocketGate >> critical: aBlock [

	^ lock critical: aBlock
]

{ #category : 'private' }
WebSocketGate >> forget: aSemaphore [

	lock critical: [ waiting remove: aSemaphore ifAbsent: [ ] ]
]

{ #category : 'initialization' }
WebSocketGate >> initialize [

	super initialize.
	lock := Mutex new.
	waiting := OrderedCollection new
]

{ #category : 'waiting' }
WebSocketGate >> signalAll [
	"Wakes all who wait, so that they look again. Send me with the lock held."

	waiting isEmpty ifTrue: [ ^ self ].
	waiting do: [ :each | each signal ].
	waiting removeAll
]

{ #category : 'private' }
WebSocketGate >> waitFor: aSemaphore milliseconds: millisecondsOrNil [
	"The semaphore stays in my list only when nobody has signaled it."

	| timedOut |
	timedOut := true.
	[
		timedOut := millisecondsOrNil
			            ifNil: [
					            aSemaphore wait.
					            false ]
			            ifNotNil: [ aSemaphore waitTimeoutMilliseconds: millisecondsOrNil ] ] ensure: [
		timedOut ifTrue: [ self forget: aSemaphore ] ]
]

{ #category : 'waiting' }
WebSocketGate >> when: conditionBlock do: aBlock within: millisecondsOrNil ifTimedOut: timeoutBlock [
	"Waits until the condition holds, then runs aBlock before anything can change it. nil sets no limit. The last block runs without the lock."

	| start change remaining |
	start := Time millisecondClockValue.
	[
		lock critical: [
				conditionBlock value ifTrue: [ ^ aBlock value ].
				change := waiting add: Semaphore new ].
		remaining := millisecondsOrNil ifNotNil: [ millisecondsOrNil - (Time millisecondsSince: start) ].
		(remaining isNotNil and: [ remaining <= 0 ]) ifTrue: [
				self forget: change.
				^ timeoutBlock value ].
		self waitFor: change milliseconds: remaining ] repeat
]
