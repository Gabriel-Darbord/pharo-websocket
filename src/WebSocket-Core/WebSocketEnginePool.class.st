"
I share the engines that compress and decompress between all connections of the image. An engine needs several hundred kilobytes, and what a connection has to remember between two messages is its window, 32 kilobytes at most.

	pool := WebSocketEnginePool of: WebSocketDeflateEngine.
	engine := pool takeFor: aDeflater.
	...
	pool give: engine

An engine that comes back still holds the window of its owner, which finds it there the next time. When I need the engine for somebody else, I ask the owner to keep its window: #keepHistoryOf:. So with a few connections nothing is ever copied, and with many of them only windows are.

An engine whose work was interrupted must not come back. Nobody has to tell me: I do not know the engines that I have given away.
"
Class {
	#name : 'WebSocketEnginePool',
	#superclass : 'Object',
	#instVars : [
		'engineClass',
		'lock',
		'idle'
	],
	#category : 'WebSocket-Core-Compression',
	#package : 'WebSocket-Core',
	#tag : 'Compression'
}

{ #category : 'accessing' }
WebSocketEnginePool class >> largestIdle [
	"With more connections than this in use at the same time, their windows are copied."

	^ 8
]

{ #category : 'instance creation' }
WebSocketEnginePool class >> of: aClass [

	^ self new engineClass: aClass
]

{ #category : 'initialization' }
WebSocketEnginePool >> engineClass: aClass [

	engineClass := aClass
]

{ #category : 'accessing' }
WebSocketEnginePool >> forget: anOwner [
	"Its connection has ended."

	lock critical: [ idle do: [ :each | each owner == anOwner ifTrue: [ each clear ] ] ]
]

{ #category : 'accessing' }
WebSocketEnginePool >> give: engine [

	lock critical: [
			idle addLast: engine.
			idle size > self class largestIdle ifTrue: [ self takeOwnerFrom: idle removeFirst ] ]
]

{ #category : 'initialization' }
WebSocketEnginePool >> initialize [

	super initialize.
	lock := Semaphore forMutualExclusion.
	idle := OrderedCollection new
]

{ #category : 'accessing' }
WebSocketEnginePool >> removeAll [

	lock critical: [
			idle do: [ :each | self takeOwnerFrom: each ].
			idle removeAll ]
]

{ #category : 'accessing' }
WebSocketEnginePool >> size [

	^ idle size
]

{ #category : 'accessing' }
WebSocketEnginePool >> takeFor: anOwner [
	"The engine that holds the window of the owner, or else one that nobody will miss."

	^ lock critical: [
			  | engine |
			  engine := idle
				            detect: [ :each | each owner == anOwner ]
				            ifNone: [
				            idle detect: [ :each | each owner isNil ] ifNone: [ idle size < self class largestIdle ifFalse: [ idle first ] ] ].
			  engine ifNil: [ engineClass new ] ifNotNil: [
					  idle remove: engine.
					  engine owner == anOwner ifFalse: [ self takeOwnerFrom: engine ].
					  engine ] ]
]

{ #category : 'private' }
WebSocketEnginePool >> takeOwnerFrom: engine [

	engine owner ifNotNil: [ :owner |
			owner keepHistoryOf: engine.
			engine clear ]
]
