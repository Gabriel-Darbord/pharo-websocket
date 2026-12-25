"
I send the request of a WebSocketClient. I am a ZnClient that looks at the certificate of the server before it sends anything.
"
Class {
	#name : 'WebSocketHttpClient',
	#superclass : 'ZnClient',
	#instVars : [
		'checksCertificate'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'private' }
WebSocketHttpClient >> checkCertificateOf: aUrl [
	"The plugin of the virtual machine has checked it, with the name of the server, and tells the result."

	| state |
	state := connection sslSession certificateVerificationState.
	state = 0 ifTrue: [ ^ self ].
	self close.
	WebSocketHandshakeError signal: 'The certificate of ' , aUrl host , ' is not valid: ' , (', ' join: (self reasonsFor: state))
]

{ #category : 'accessing' }
WebSocketHttpClient >> checksCertificate: aBoolean [

	checksCertificate := aBoolean
]

{ #category : 'initialization' }
WebSocketHttpClient >> initialize [

	super initialize.
	checksCertificate := true
]

{ #category : 'private' }
WebSocketHttpClient >> reasonsFor: state [
	"See ZdcAbstractSSLSession>>certificateVerificationState. The plugin of macOS only says that something is wrong."

	| reasons |
	state < 0 ifTrue: [ ^ #( 'there is none' ) ].
	reasons := #( 2 'nobody known has signed it' 4 'it has expired' 8 'it is for something else' 16 'it is for another name'
	              32 'it was revoked' ) pairsCollect: [ :bit :reason | (state bitAnd: bit) > 0 ifTrue: [ reason ] ].
	^ (reasons copyWithout: nil) ifEmpty: [ #( 'the system does not say why' ) ]
]

{ #category : 'private' }
WebSocketHttpClient >> setupTLSTo: aUrl [

	super setupTLSTo: aUrl.
	checksCertificate ifTrue: [ self checkCertificateOf: aUrl ]
]
