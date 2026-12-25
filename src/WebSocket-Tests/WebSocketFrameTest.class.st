"
I test how frames are written.
"
Class {
	#name : 'WebSocketFrameTest',
	#superclass : 'TestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketFrameTest >> testClose [

	self assert: ((WebSocketFrame close: 1000 reason: 'ok') asByteArrayMaskedBy: nil) equals: #[ 16r88 4 3 232 111 107 ].
	self assert: ((WebSocketFrame close: nil reason: 'nobody sees it') asByteArrayMaskedBy: nil) equals: #[ 16r88 0 ].
	self assert: (WebSocketFrame close: 1000 reason: (String new: 200 withAll: $a)) payloadSize equals: 125
]

{ #category : 'tests' }
WebSocketFrameTest >> testExamplesOfTheStandard [
	"RFC 6455, section 5.7."

	| text large |
	text := WebSocketFrame opcode: WebSocketFrame text payload: 'Hello' asByteArray.
	self assert: (text asByteArrayMaskedBy: nil) equals: #[ 16r81 16r05 16r48 16r65 16r6C 16r6C 16r6F ].
	self
		assert: (text asByteArrayMaskedBy: (WebSocketMask key: #[ 16r37 16rFA 16r21 16r3D ]))
		equals: #[ 16r81 16r85 16r37 16rFA 16r21 16r3D 16r7F 16r9F 16r4D 16r51 16r58 ].
	large := WebSocketFrame opcode: WebSocketFrame binary payload: (ByteArray new: 256).
	self assert: ((large asByteArrayMaskedBy: nil) first: 4) equals: #[ 16r82 16r7E 16r01 16r00 ].
	large := WebSocketFrame opcode: WebSocketFrame binary payload: (ByteArray new: 65536).
	self assert: ((large asByteArrayMaskedBy: nil) first: 10) equals: #[ 16r82 16r7F 0 0 0 0 0 1 0 0 ]
]

{ #category : 'tests' }
WebSocketFrameTest >> testFragments [

	| first last |
	first := WebSocketFrame opcode: WebSocketFrame text payload: 'Hel' asByteArray.
	first isFinal: false.
	last := WebSocketFrame opcode: WebSocketFrame continuation payload: 'lo' asByteArray.
	self assert: (first asByteArrayMaskedBy: nil) equals: #[ 16r01 16r03 16r48 16r65 16r6C ].
	self assert: (last asByteArrayMaskedBy: nil) equals: #[ 16r80 16r02 16r6C 16r6F ]
]
