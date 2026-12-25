"
I am how two sides compress their messages: the four parameters of permessage-deflate (RFC 7692, section 7.1).

	WebSocketDeflateParameters new
		serverKeepsWindow: false;
		clientWindowBits: 10;
		yourself

- serverKeepsWindow, clientKeepsWindow: whether the messages that this side sends can refer to earlier ones. False saves the other side the memory for the window, and costs compression. In the header, server_no_context_takeover and client_no_context_takeover say no.
- serverWindowBits, clientWindowBits: how far back a match of this side can point, as a power of two from 8 to 15.

An application gives me to a client or to a server as what it wants. What the two have agreed on is also one of me: a client makes an offer with #asOffer and reads the answer with #acceptAnswer:, a server answers an offer with #answerTo:.
"
Class {
	#name : 'WebSocketDeflateParameters',
	#superclass : 'Object',
	#instVars : [
		'serverKeepsWindow',
		'clientKeepsWindow',
		'serverWindowBits',
		'clientWindowBits'
	],
	#category : 'WebSocket-Core-Compression',
	#package : 'WebSocket-Core',
	#tag : 'Compression'
}

{ #category : 'reading' }
WebSocketDeflateParameters class >> checkNoValueOf: anAssociation ifInvalid: aBlock [

	anAssociation value ifNotNil: [ aBlock value: anAssociation key , ' takes no value' ]
]

{ #category : 'accessing' }
WebSocketDeflateParameters class >> extensionName [

	^ 'permessage-deflate'
]

{ #category : 'instance creation' }
WebSocketDeflateParameters class >> fromAnswer: anExtension [
	"What the two sides do after this answer of the server. Signal a WebSocketProtocolError when the RFC does not allow it."

	| parameters read |
	parameters := self new.
	read := self readParametersOf: anExtension ifInvalid: [ :reason | ^ WebSocketProtocolError signal: reason ].
	parameters
		serverKeepsWindow: (read includesKey: 'server_no_context_takeover') not;
		clientKeepsWindow: (read includesKey: 'client_no_context_takeover') not;
		serverWindowBits: (read at: 'server_max_window_bits' ifAbsent: [ self largestWindowBits ]);
		clientWindowBits: ((read at: 'client_max_window_bits' ifAbsent: [ self largestWindowBits ]) ifNil: [
					 WebSocketProtocolError signal: 'The server gives no value for client_max_window_bits' ]).
	^ parameters
]

{ #category : 'accessing' }
WebSocketDeflateParameters class >> largestWindowBits [

	^ 15
]

{ #category : 'reading' }
WebSocketDeflateParameters class >> readParametersOf: anExtension ifInvalid: aBlock [
	"Answer a dictionary. Only a client may leave out the value of its own window."

	| read |
	read := Dictionary new.
	anExtension parameters do: [ :each |
			(read includesKey: each key) ifTrue: [ ^ aBlock value: each key , ' is there twice' ].
			read at: each key put: (each key
					 caseOf: {
							 ([ 'server_no_context_takeover' ] -> [ self checkNoValueOf: each ifInvalid: [ :reason | ^ aBlock value: reason ] ]).
							 ([ 'client_no_context_takeover' ] -> [ self checkNoValueOf: each ifInvalid: [ :reason | ^ aBlock value: reason ] ]).
							 ([ 'server_max_window_bits' ] -> [ self readWindowBitsOf: each ifInvalid: [ :reason | ^ aBlock value: reason ] ]).
							 ([ 'client_max_window_bits' ]
							  -> [ each value ifNotNil: [ self readWindowBitsOf: each ifInvalid: [ :reason | ^ aBlock value: reason ] ] ]) }
					 otherwise: [ ^ aBlock value: 'permessage-deflate has no parameter ' , each key ]) ].
	^ read
]

{ #category : 'reading' }
WebSocketDeflateParameters class >> readWindowBitsOf: anAssociation ifInvalid: aBlock [
	"A number without zeros in front, so these are all of them."

	^ (#( '8' '9' '10' '11' '12' '13' '14' '15' ) includes: anAssociation value)
		  ifTrue: [ anAssociation value asInteger ]
		  ifFalse: [ aBlock value: anAssociation key , ' has to be a number from 8 to 15' ]
]

{ #category : 'accessing' }
WebSocketDeflateParameters class >> smallestWindowBits [

	^ 8
]

{ #category : 'negotiating' }
WebSocketDeflateParameters >> acceptAnswer: anExtension [
	"For a client whose offer I was. Answer what the two do from now on. The server has to do what I asked it to do, and I may always do less than it allows me."

	| agreed |
	agreed := self class fromAnswer: anExtension.
	(serverKeepsWindow not and: [ agreed serverKeepsWindow ]) ifTrue: [
		WebSocketProtocolError signal: 'The server did not agree to server_no_context_takeover' ].
	agreed serverWindowBits > serverWindowBits ifTrue: [
		WebSocketProtocolError signal: 'The server did not agree to server_max_window_bits' ].
	^ agreed
		  clientKeepsWindow: (agreed clientKeepsWindow and: [ clientKeepsWindow ]);
		  clientWindowBits: (agreed clientWindowBits min: clientWindowBits);
		  yourself
]

{ #category : 'negotiating' }
WebSocketDeflateParameters >> answerTo: anOffer [
	"For a server that wants what I say. Answer nil when the offer cannot be accepted. RFC 7692, section 7.1: what the client asks of the server is accepted by repeating it, and its own window is only spoken of when it did so first."

	| read answer clientBits |
	anOffer name = self class extensionName ifFalse: [ ^ nil ].
	read := self class readParametersOf: anOffer ifInvalid: [ :reason | ^ nil ].
	answer := WebSocketExtension named: self class extensionName.
	(serverKeepsWindow not or: [ read includesKey: 'server_no_context_takeover' ]) ifTrue: [
		answer add: 'server_no_context_takeover' ].
	(clientKeepsWindow not or: [ read includesKey: 'client_no_context_takeover' ]) ifTrue: [
		answer add: 'client_no_context_takeover' ].
	read
		at: 'server_max_window_bits'
		ifPresent: [ :bits | answer at: 'server_max_window_bits' add: (bits min: serverWindowBits) ]
		ifAbsent: [
		serverWindowBits < self class largestWindowBits ifTrue: [ answer at: 'server_max_window_bits' add: serverWindowBits ] ].
	(read includesKey: 'client_max_window_bits') ifTrue: [
			clientBits := ((read at: 'client_max_window_bits') ifNil: [ clientWindowBits ]) min: clientWindowBits.
			clientBits < self class largestWindowBits ifTrue: [ answer at: 'client_max_window_bits' add: clientBits ] ].
	^ answer
]

{ #category : 'negotiating' }
WebSocketDeflateParameters >> asOffer [
	"For a client. It always says that it can use a smaller window, so that the server may ask for one."

	| offer |
	offer := WebSocketExtension named: self class extensionName.
	serverKeepsWindow ifFalse: [ offer add: 'server_no_context_takeover' ].
	clientKeepsWindow ifFalse: [ offer add: 'client_no_context_takeover' ].
	serverWindowBits < self class largestWindowBits ifTrue: [ offer at: 'server_max_window_bits' add: serverWindowBits ].
	offer at: 'client_max_window_bits' add: (clientWindowBits < self class largestWindowBits ifTrue: [ clientWindowBits ]).
	^ offer
]

{ #category : 'private' }
WebSocketDeflateParameters >> checkWindowBits: anInteger [

	(anInteger between: self class smallestWindowBits and: self class largestWindowBits) ifFalse: [
		WebSocketError signal: 'A window has 8 to 15 bits, not ' , anInteger printString ].
	^ anInteger
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> clientKeepsWindow [

	^ clientKeepsWindow
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> clientKeepsWindow: aBoolean [

	clientKeepsWindow := aBoolean
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> clientWindowBits [

	^ clientWindowBits
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> clientWindowBits: anInteger [

	clientWindowBits := self checkWindowBits: anInteger
]

{ #category : 'converting' }
WebSocketDeflateParameters >> deflaterForClient: aBoolean [

	^ aBoolean
		  ifTrue: [ WebSocketDeflater windowBits: clientWindowBits keepsWindow: clientKeepsWindow ]
		  ifFalse: [ WebSocketDeflater windowBits: serverWindowBits keepsWindow: serverKeepsWindow ]
]

{ #category : 'converting' }
WebSocketDeflateParameters >> inflaterForClient: aBoolean [

	^ aBoolean
		  ifTrue: [ WebSocketInflater windowBits: serverWindowBits keepsWindow: serverKeepsWindow ]
		  ifFalse: [ WebSocketInflater windowBits: clientWindowBits keepsWindow: clientKeepsWindow ]
]

{ #category : 'initialization' }
WebSocketDeflateParameters >> initialize [

	super initialize.
	serverKeepsWindow := clientKeepsWindow := true.
	serverWindowBits := clientWindowBits := self class largestWindowBits
]

{ #category : 'printing' }
WebSocketDeflateParameters >> printOn: aStream [

	super printOn: aStream.
	aStream nextPut: $(.
	self asOffer printOn: aStream.
	aStream nextPut: $)
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> serverKeepsWindow [

	^ serverKeepsWindow
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> serverKeepsWindow: aBoolean [

	serverKeepsWindow := aBoolean
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> serverWindowBits [

	^ serverWindowBits
]

{ #category : 'accessing' }
WebSocketDeflateParameters >> serverWindowBits: anInteger [

	serverWindowBits := self checkWindowBits: anInteger
]
