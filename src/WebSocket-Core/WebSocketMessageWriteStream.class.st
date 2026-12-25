"
I write one message piece by piece, without holding all of it.

	socket sendTextDo: [ :stream |
		stream nextPutAll: 'a long story'; nextPutAll: ' that goes on' ]

I take characters for a text and bytes for a binary message. When the other side reads slowly, I wait. Messages that others send meanwhile come after mine.
"
Class {
	#name : 'WebSocketMessageWriteStream',
	#superclass : 'Object',
	#instVars : [
		'connection',
		'message',
		'buffer'
	],
	#category : 'WebSocket-Core-Messages',
	#package : 'WebSocket-Core',
	#tag : 'Messages'
}

{ #category : 'accessing' }
WebSocketMessageWriteStream class >> bufferSize [

	^ 16384
]

{ #category : 'instance creation' }
WebSocketMessageWriteStream class >> on: aConnection message: aMessage isText: aBoolean [

	^ self new setConnection: aConnection message: aMessage isText: aBoolean
]

{ #category : 'writing' }
WebSocketMessageWriteStream >> << anObject [

	anObject putOn: self
]

{ #category : 'writing' }
WebSocketMessageWriteStream >> finish [

	self flush.
	connection finish: message
]

{ #category : 'writing' }
WebSocketMessageWriteStream >> flush [
	"Send what is here now, instead of waiting until it is worth a frame."

	| contents |
	contents := buffer contents.
	contents ifEmpty: [ ^ self ].
	buffer reset.
	connection
		add: (self isText
				 ifTrue: [ WebSocketUTF8 encode: contents ]
				 ifFalse: [ contents ])
		to: message
]

{ #category : 'private' }
WebSocketMessageWriteStream >> flushIfLarge [

	buffer position >= self class bufferSize ifTrue: [ self flush ]
]

{ #category : 'testing' }
WebSocketMessageWriteStream >> isText [

	^ buffer originalContents isString
]

{ #category : 'writing' }
WebSocketMessageWriteStream >> nextPut: anObject [

	buffer nextPut: anObject.
	self flushIfLarge.
	^ anObject
]

{ #category : 'writing' }
WebSocketMessageWriteStream >> nextPutAll: aCollection [
	"What is large goes out in parts, so that no more than some of it waits."

	1 to: aCollection size by: self class bufferSize do: [ :start |
			buffer next: (self class bufferSize min: aCollection size - start + 1) putAll: aCollection startingAt: start.
			self flushIfLarge ].
	^ aCollection
]

{ #category : 'initialization' }
WebSocketMessageWriteStream >> setConnection: aConnection message: aMessage isText: aBoolean [

	connection := aConnection.
	message := aMessage.
	buffer := (aBoolean
		           ifTrue: [ String ]
		           ifFalse: [ ByteArray ]) new writeStream
]
