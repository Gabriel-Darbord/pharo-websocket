"
I know the numbers that say why a connection closed (RFC 6455, section 7.4).

	socket close: WebSocketCloseCode goingAway reason: 'The server stops'

An application can use the numbers 3000 to 4999 for reasons of its own. The numbers noCode and abnormal are never sent. They only tell the application how a connection ended.
"
Class {
	#name : 'WebSocketCloseCode',
	#superclass : 'Object',
	#category : 'WebSocket-Core-Frames',
	#package : 'WebSocket-Core',
	#tag : 'Frames'
}

{ #category : 'codes' }
WebSocketCloseCode class >> abnormal [
	"The connection ended without a close frame. Never sent."

	^ 1006
]

{ #category : 'testing' }
WebSocketCloseCode class >> canBeSent: anInteger [
	"RFC 6455 gives the numbers up to 1011. The registry of IANA has added 1012 to 1014. The others below 3000 are for later versions of the protocol."

	^ (anInteger between: 1000 and: 1003) or: [ (anInteger between: 1007 and: 1014) or: [ anInteger between: 3000 and: 4999 ] ]
]

{ #category : 'printing' }
WebSocketCloseCode class >> describe: anInteger [

	^ String streamContents: [ :stream |
			  stream print: anInteger.
			  self names at: anInteger ifPresent: [ :text | stream << ' (' << text << ')' ] ]
]

{ #category : 'codes' }
WebSocketCloseCode class >> goingAway [
	"A server goes down, or a browser leaves the page."

	^ 1001
]

{ #category : 'codes' }
WebSocketCloseCode class >> internalError [

	^ 1011
]

{ #category : 'codes' }
WebSocketCloseCode class >> invalidData [
	"For example a text that is not UTF-8."

	^ 1007
]

{ #category : 'codes' }
WebSocketCloseCode class >> missingExtension [

	^ 1010
]

{ #category : 'printing' }
WebSocketCloseCode class >> names [

	^ {
		  (self normal -> 'normal').
		  (self goingAway -> 'going away').
		  (self protocolError -> 'protocol error').
		  (self unsupportedData -> 'unsupported data').
		  (self noCode -> 'no code').
		  (self abnormal -> 'connection lost').
		  (self invalidData -> 'invalid data').
		  (self policyViolation -> 'policy violation').
		  (self tooBig -> 'message too big').
		  (self missingExtension -> 'missing extension').
		  (self internalError -> 'internal error') } asDictionary
]

{ #category : 'codes' }
WebSocketCloseCode class >> noCode [
	"The close frame had no code. Never sent."

	^ 1005
]

{ #category : 'codes' }
WebSocketCloseCode class >> normal [
	"The purpose of the connection has been fulfilled."

	^ 1000
]

{ #category : 'codes' }
WebSocketCloseCode class >> policyViolation [

	^ 1008
]

{ #category : 'codes' }
WebSocketCloseCode class >> protocolError [

	^ 1002
]

{ #category : 'codes' }
WebSocketCloseCode class >> tooBig [

	^ 1009
]

{ #category : 'codes' }
WebSocketCloseCode class >> unsupportedData [
	"For example a binary message, where only text is understood."

	^ 1003
]
