"
I say what happens in one exchange: who sends what, and who ends the connection when and how. docs/checks.md describes me, and checks/exchanges.mjs and checks/exchanges.py read the same random numbers in the same order.

- serverMode, clientMode: how each side wants to compress, see WebSocketExchangePlan class>>modes.
- ending: #close, #abort, or #cut, which means to close in the middle of a message. Only ws can do that; for the others it is the same as #close.
- sentBefore, receivedBefore: how many messages the side that ends the connection has sent and received by then.
"
Class {
	#name : 'WebSocketExchangePlan',
	#superclass : 'Object',
	#instVars : [
		'index',
		'serverMode',
		'clientMode',
		'clientMessages',
		'serverMessages',
		'isClosedByClient',
		'ending',
		'sentBefore',
		'receivedBefore',
		'closeCode',
		'closeReason'
	],
	#category : 'WebSocket-Checks-Exchanges',
	#package : 'WebSocket-Checks',
	#tag : 'Exchanges'
}

{ #category : 'accessing' }
WebSocketExchangePlan class >> modes [
	"Whether the server keeps its window, whether the client does, and the size of both windows. nil for no compression."

	^ #( nil #( true true 15 15 ) #( false true 15 15 ) #( true false 15 15 ) #( true true 9 15 ) #( true true 15 9 )
	     #( true true 9 12 ) #( false false 9 9 ) )
]

{ #category : 'accessing' }
WebSocketExchangePlan class >> parametersFor: aMode [
	"The mode counts from 0."

	^ (self modes at: aMode + 1) ifNotNil: [ :mode |
			  WebSocketDeflateParameters new
				  serverKeepsWindow: mode first;
				  clientKeepsWindow: mode second;
				  serverWindowBits: mode third;
				  clientWindowBits: mode fourth;
				  yourself ]
]

{ #category : 'instance creation' }
WebSocketExchangePlan class >> seed: anInteger index: index pool: aPool [

	^ self new
		  readFrom: (WebSocketExchangeRandom seed: anInteger index: index + 1) pool: aPool;
		  yourself
]

{ #category : 'accessing' }
WebSocketExchangePlan >> clientMessages [

	^ clientMessages
]

{ #category : 'accessing' }
WebSocketExchangePlan >> clientMode [

	^ clientMode
]

{ #category : 'accessing' }
WebSocketExchangePlan >> closeCode [

	^ closeCode
]

{ #category : 'accessing' }
WebSocketExchangePlan >> closeReason [

	^ closeReason
]

{ #category : 'testing' }
WebSocketExchangePlan >> isAbort [

	^ ending = #abort
]

{ #category : 'testing' }
WebSocketExchangePlan >> isClosedByClient [

	^ isClosedByClient
]

{ #category : 'initialization' }
WebSocketExchangePlan >> readFrom: aRandom pool: aPool [

	| closing other |
	serverMode := aRandom pick: self class modes size.
	clientMode := aRandom pick: self class modes size.
	clientMessages := self readMessagesFrom: aRandom pool: aPool.
	serverMessages := self readMessagesFrom: aRandom pool: aPool.
	isClosedByClient := (aRandom pick: 2) = 0.
	ending := #( abort cut close close close close close close ) at: (aRandom pick: 8) + 1.
	closing := isClosedByClient
		           ifTrue: [ clientMessages ]
		           ifFalse: [ serverMessages ].
	other := isClosedByClient
		         ifTrue: [ serverMessages ]
		         ifFalse: [ clientMessages ].
	sentBefore := aRandom pick: closing size + 1.
	receivedBefore := aRandom pick: other size + 1.
	closeCode := #( 1000 1001 1003 1008 1011 3000 4999 ) at: (aRandom pick: 7) + 1.
	closeReason := {
		               ''.
		               'Enough'.
		               (String new: 61 withAll: (Character codePoint: 16rE9)) } at: (aRandom pick: 3) + 1
]

{ #category : 'private' }
WebSocketExchangePlan >> readMessagesFrom: aRandom pool: aPool [

	| size |
	size := aRandom pick: 7.
	^ (1 to: size) collect: [ :each | WebSocketExchangeMessage from: aRandom pool: aPool ]
]

{ #category : 'accessing' }
WebSocketExchangePlan >> receivedBefore [

	^ receivedBefore
]

{ #category : 'accessing' }
WebSocketExchangePlan >> sentBefore [

	^ sentBefore
]

{ #category : 'accessing' }
WebSocketExchangePlan >> serverMessages [

	^ serverMessages
]

{ #category : 'accessing' }
WebSocketExchangePlan >> serverMode [

	^ serverMode
]
