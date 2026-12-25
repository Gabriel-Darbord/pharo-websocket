"
I am one extension with its parameters, as the header Sec-WebSocket-Extensions names it (RFC 6455, section 9.1).

	WebSocketExtension readAllFrom: 'permessage-deflate; client_max_window_bits; server_max_window_bits=10, foo'

A parameter is an association of its name and its value, which is nil when it has none. A name can be there twice, which the extension may refuse, so I keep all of them.
"
Class {
	#name : 'WebSocketExtension',
	#superclass : 'Object',
	#instVars : [
		'name',
		'parameters'
	],
	#category : 'WebSocket-Core-Compression',
	#package : 'WebSocket-Core',
	#tag : 'Compression'
}

{ #category : 'testing' }
WebSocketExtension class >> isTokenCharacter: aCharacter [
	"RFC 7230, section 3.2.6."

	^ aCharacter asInteger < 128 and: [ aCharacter isAlphaNumeric or: [ '!#$%&''*+-.^_`|~' includes: aCharacter ] ]
]

{ #category : 'instance creation' }
WebSocketExtension class >> named: aString [

	^ self new name: aString
]

{ #category : 'instance creation' }
WebSocketExtension class >> readAllFrom: aString [
	"Signal a WebSocketProtocolError when it does not follow the grammar."

	| stream extensions |
	stream := aString readStream.
	extensions := OrderedCollection new.
	[
		self skipSpacesOf: stream.
		stream atEnd ] whileFalse: [ "RFC 7230 allows empty elements in a list."
			(stream peekFor: $,) ifFalse: [
					extensions add: (self readFrom: stream).
					(stream atEnd or: [ stream peekFor: $, ]) ifFalse: [ self refuse: aString ] ] ].
	^ extensions
]

{ #category : 'private' }
WebSocketExtension class >> readFrom: stream [

	| extension |
	extension := self named: (self readTokenFrom: stream).
	[
		self skipSpacesOf: stream.
		stream peekFor: $; ] whileTrue: [
			| parameter value |
			self skipSpacesOf: stream.
			parameter := self readTokenFrom: stream.
			self skipSpacesOf: stream.
			value := (stream peekFor: $=) ifTrue: [ self readValueFrom: stream ].
			extension at: parameter add: value ].
	^ extension
]

{ #category : 'private' }
WebSocketExtension class >> readTokenFrom: stream [

	| token |
	token := String streamContents: [ :out |
		         [ stream atEnd not and: [ self isTokenCharacter: stream peek ] ] whileTrue: [ out nextPut: stream next ] ].
	token ifEmpty: [ self refuse: stream contents ].
	^ token
]

{ #category : 'private' }
WebSocketExtension class >> readValueFrom: stream [
	"What stands between quotes has to be a token too."

	| value |
	self skipSpacesOf: stream.
	(stream peekFor: $") ifFalse: [ ^ self readTokenFrom: stream ].
	value := String streamContents: [ :out |
			         [ stream atEnd or: [ stream peek = $" ] ] whileFalse: [
					         stream peekFor: $\.
					         stream atEnd ifFalse: [ out nextPut: stream next ] ] ].
	((stream peekFor: $") and: [ value isNotEmpty and: [ value allSatisfy: [ :each | self isTokenCharacter: each ] ] ]) ifFalse: [
		self refuse: stream contents ].
	^ value
]

{ #category : 'private' }
WebSocketExtension class >> refuse: aString [

	WebSocketProtocolError signal: 'The header Sec-WebSocket-Extensions cannot be read: ' , aString
]

{ #category : 'private' }
WebSocketExtension class >> skipSpacesOf: stream [

	[ stream atEnd not and: [ stream peek = Character space or: [ stream peek = Character tab ] ] ] whileTrue: [ stream next ]
]

{ #category : 'accessing' }
WebSocketExtension >> add: aString [

	self at: aString add: nil
]

{ #category : 'accessing' }
WebSocketExtension >> asHeader [

	^ String streamContents: [ :stream | self writeHeaderOn: stream ]
]

{ #category : 'accessing' }
WebSocketExtension >> at: aString add: aValue [
	"The value is text, as in the header, also when it comes as a number."

	parameters add: aString -> (aValue ifNotNil: [ aValue asString ])
]

{ #category : 'initialization' }
WebSocketExtension >> initialize [

	super initialize.
	parameters := OrderedCollection new
]

{ #category : 'accessing' }
WebSocketExtension >> name [

	^ name
]

{ #category : 'accessing' }
WebSocketExtension >> name: aString [

	name := aString
]

{ #category : 'accessing' }
WebSocketExtension >> parameters [

	^ parameters
]

{ #category : 'printing' }
WebSocketExtension >> printOn: aStream [

	self writeHeaderOn: aStream
]

{ #category : 'printing' }
WebSocketExtension >> writeHeaderOn: aStream [

	aStream nextPutAll: name.
	parameters do: [ :each |
			aStream
				nextPutAll: '; ';
				nextPutAll: each key.
			each value ifNotNil: [ :value |
					aStream nextPut: $=.
					value displayStringOn: aStream ] ]
]
