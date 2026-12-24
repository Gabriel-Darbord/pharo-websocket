"
I give the random numbers of an exchange. The same numbers come out of checks/exchanges.mjs and checks/exchanges.py, so both sides of a connection know what the other one is going to do.

	random := WebSocketExchangeRandom seed: 1 index: 17.
	random pick: 6 ""from 0 to 5""

I am Marsaglia's xorshift with 32 bits, which every language can compute.
"
Class {
	#name : 'WebSocketExchangeRandom',
	#superclass : 'Object',
	#instVars : [
		'state'
	],
	#category : 'WebSocket-Checks-Exchanges',
	#package : 'WebSocket-Checks',
	#tag : 'Exchanges'
}

{ #category : 'instance creation' }
WebSocketExchangeRandom class >> seed: seed index: index [

	^ self new setSeed: seed index: index
]

{ #category : 'accessing' }
WebSocketExchangeRandom >> next [

	state := state bitXor: ((state bitShift: 13) bitAnd: 16rFFFFFFFF).
	state := state bitXor: (state bitShift: -17).
	state := state bitXor: ((state bitShift: 5) bitAnd: 16rFFFFFFFF).
	^ state
]

{ #category : 'accessing' }
WebSocketExchangeRandom >> pick: anInteger [
	"From 0 to one less."

	^ self next \\ anInteger
]

{ #category : 'initialization' }
WebSocketExchangeRandom >> setSeed: seed index: index [
	"Neighbours begin alike, and are far from each other after some steps."

	state := seed * 1000003 + (index * 7919) + 12345 bitAnd: 16rFFFFFFFF.
	state = 0 ifTrue: [ state := 1 ].
	8 timesRepeat: [ self next ]
]
