"
I am a message of a WebSocketExchangePlan: a String or a ByteArray, the number of frames to send it in, and whether a ping goes before it.
"
Class {
	#name : 'WebSocketExchangeMessage',
	#superclass : 'Object',
	#instVars : [
		'contents',
		'numberOfFragments',
		'isAfterPing'
	],
	#category : 'WebSocket-Checks-Exchanges',
	#package : 'WebSocket-Checks',
	#tag : 'Exchanges'
}

{ #category : 'instance creation' }
WebSocketExchangeMessage class >> from: aRandom pool: aPool [

	^ self new readFrom: aRandom pool: aPool
]

{ #category : 'accessing' }
WebSocketExchangeMessage >> contents [

	^ contents
]

{ #category : 'testing' }
WebSocketExchangeMessage >> isAfterPing [

	^ isAfterPing
]

{ #category : 'initialization' }
WebSocketExchangeMessage >> readFrom: aRandom pool: aPool [
	"The sizes at which the length of a frame changes its form come often. A text of one of them has only characters of one byte, so that its bytes are as many."

	| isText choice size start |
	isText := (aRandom pick: 2) = 1.
	choice := aRandom pick: 16.
	size := choice < 7
		        ifTrue: [ #( 0 1 125 126 127 65535 65536 ) at: choice + 1 ]
		        ifFalse: [
				        aRandom pick: (choice = 7
						         ifTrue: [ 200000 ]
						         ifFalse: [
								         choice < 12
									         ifTrue: [ 200 ]
									         ifFalse: [ 4000 ] ]) ].
	start := (isText and: [ choice between: 2 and: 6 ])
		         ifTrue: [ WebSocketExchangePool halfSize + (aRandom pick: 65536) ]
		         ifFalse: [ aRandom pick: 2 * WebSocketExchangePool halfSize - size ].
	contents := aPool contentsIsText: isText from: start size: size.
	numberOfFragments := (aRandom pick: 4) = 0
		                     ifTrue: [ 1 + (aRandom pick: 5) ]
		                     ifFalse: [ 1 ].
	isAfterPing := (aRandom pick: 8) = 0
]

{ #category : 'sending' }
WebSocketExchangeMessage >> sendTo: aWebSocket [

	numberOfFragments = 1 ifTrue: [ ^ aWebSocket send: contents ].
	contents isString
		ifTrue: [ aWebSocket sendTextDo: [ :stream | self writeTo: stream ] ]
		ifFalse: [ aWebSocket sendBinaryDo: [ :stream | self writeTo: stream ] ]
]

{ #category : 'private' }
WebSocketExchangeMessage >> writeTo: aStream [

	1 to: numberOfFragments do: [ :index |
			aStream
				nextPutAll:
					(contents copyFrom: contents size * (index - 1) // numberOfFragments + 1 to: contents size * index // numberOfFragments);
				flush ]
]
