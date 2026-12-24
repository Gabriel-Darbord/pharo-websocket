"
I test the header Sec-WebSocket-Extensions.
"
Class {
	#name : 'WebSocketExtensionTest',
	#superclass : 'TestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketExtensionTest >> testRead [

	| extensions |
	extensions := WebSocketExtension readAllFrom:
		              'permessage-deflate; client_max_window_bits; server_max_window_bits=10 , foo;a = "b\c"'.
	self assert: (extensions collect: [ :each | each name ] as: Array) equals: #( 'permessage-deflate' 'foo' ).
	self assert: extensions first parameters asArray equals: {
			('client_max_window_bits' -> nil).
			('server_max_window_bits' -> '10') }.
	self assert: extensions second parameters asArray equals: { ('a' -> 'bc') }
]

{ #category : 'tests' }
WebSocketExtensionTest >> testReadEmptyElements [

	self assertEmpty: (WebSocketExtension readAllFrom: '').
	self assert: (WebSocketExtension readAllFrom: ', a,, b ,') size equals: 2
]

{ #category : 'tests' }
WebSocketExtensionTest >> testRefusesWhatIsNotAHeader [

	#( 'a b' 'a;' 'a; b=' 'a; =b' 'a; b="c' 'a; b=""' 'a; b="c d"' ';' 'a/b' ) do: [ :each |
		self should: [ WebSocketExtension readAllFrom: each ] raise: WebSocketProtocolError ]
]

{ #category : 'tests' }
WebSocketExtensionTest >> testWrite [

	| extension |
	extension := WebSocketExtension named: 'foo'.
	extension
		add: 'a';
		at: 'b' add: 12.
	self assert: extension asHeader equals: 'foo; a; b=12'
]
