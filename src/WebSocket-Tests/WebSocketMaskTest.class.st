"
I test masks and their keys.
"
Class {
	#name : 'WebSocketMaskTest',
	#superclass : 'TestCase',
	#category : 'WebSocket-Tests-Tests',
	#package : 'WebSocket-Tests',
	#tag : 'Tests'
}

{ #category : 'tests' }
WebSocketMaskTest >> testAgainstTheDefinition [
	"RFC 6455, section 5.3: each byte with the byte of the key that has its place modulo 4. In parts of every size, at every place of an array, and after every number of bytes."

	| key mask random |
	random := Random seed: 6455.
	key := #[ 16r37 16rFA 16r21 16r3D ].
	mask := WebSocketMask key: key.
	(0 to: 40) , #( 100 1000 4096 ) do: [ :size |
			1 to: 5 do: [ :start |
					0 to: 4 do: [ :skipped |
							| bytes expected |
							bytes := (1 to: size + 8) collect: [ :index | (random nextInteger: 256) - 1 ] as: ByteArray.
							expected := bytes copy.
							0 to: size - 1 do: [ :offset |
							expected at: start + offset put: ((bytes at: start + offset) bitXor: (key at: skipped + offset \\ 4 + 1)) ].
							mask
								applyTo: bytes
								from: start
								to: start + size - 1
								skipping: skipped.
							self assert: bytes equals: expected ] ] ]
]

{ #category : 'tests' }
WebSocketMaskTest >> testRandomKeysDiffer [
	"RFC 6455, section 5.3: the key cannot be guessed, and each frame has its own."

	| keys |
	keys := (1 to: 1000) collect: [ :index | WebSocketMask random key ] as: Set.
	self assert: keys size > 990.
	keys do: [ :each | self assert: each size equals: 4 ]
]

{ #category : 'tests' }
WebSocketMaskTest >> testRandomKeysDifferAfterForgetting [

	| before |
	before := (1 to: 100) collect: [ :index | WebSocketMask random key ].
	WebSocketMask forgetRandomBytes.
	self deny: (before includes: WebSocketMask random key)
]
