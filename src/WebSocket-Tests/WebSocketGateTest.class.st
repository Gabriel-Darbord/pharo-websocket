"
I test waiting for a change that another process makes.
"
Class {
	#name : 'WebSocketGateTest',
	#superclass : 'TestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketGateTest >> testTerminatedProcessLeavesNothing [

	| gate process |
	gate := WebSocketGate new.
	process := [
		           gate
			           when: [ false ]
			           do: [ ]
			           within: nil
			           ifTimedOut: [ ] ] forkAt: Processor activePriority + 1.
	self assert: (gate instVarNamed: #waiting) size equals: 1.
	process terminate.
	self assertEmpty: (gate instVarNamed: #waiting).
	self assert: (gate critical: [ 3 ]) equals: 3
]

{ #category : 'tests' }
WebSocketGateTest >> testTimesOut [

	| gate |
	gate := WebSocketGate new.
	self
		assert: (gate
				 when: [ false ]
				 do: [ 1 ]
				 within: 10
				 ifTimedOut: [ 2 ])
		equals: 2.
	self
		assert: (gate
				 when: [ false ]
				 do: [ 1 ]
				 within: 0
				 ifTimedOut: [ 2 ])
		equals: 2.
	self assertEmpty: (gate instVarNamed: #waiting)
]

{ #category : 'tests' }
WebSocketGateTest >> testWaitsUntilTheConditionHolds [

	| gate queue |
	gate := WebSocketGate new.
	queue := OrderedCollection new.
	[
		(Delay forMilliseconds: 5) wait.
		gate critical: [
				queue add: 42.
				gate signalAll ] ] fork.
	self
		assert: (gate
				 when: [ queue isNotEmpty ]
				 do: [ queue removeFirst ]
				 within: 5000
				 ifTimedOut: [ nil ])
		equals: 42
]
