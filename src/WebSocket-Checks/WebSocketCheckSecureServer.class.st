"
I am a server of Zinc that speaks TLS, for WebSocketCheckServer. Zinc has one of its own, ZnSecureServer, in a package that is not part of Pharo.

- certificate: the path of a PEM file with the certificate and its key.
"
Class {
	#name : 'WebSocketCheckSecureServer',
	#superclass : 'ZnManagingMultiThreadedServer',
	#instVars : [
		'certificate'
	],
	#category : 'WebSocket-Checks-Server',
	#package : 'WebSocket-Checks',
	#tag : 'Server'
}

{ #category : 'accessing' }
WebSocketCheckSecureServer >> certificate: aPath [

	certificate := aPath
]

{ #category : 'accessing' }
WebSocketCheckSecureServer >> scheme [

	^ #https
]

{ #category : 'private' }
WebSocketCheckSecureServer >> socketStreamOn: aSocket [

	| stream |
	stream := ZdcSecureSocketStream on: aSocket.
	stream sslSession certificateName: certificate.
	stream
		binary;
		shouldSignal: true;
		autoFlush: false;
		accept.
	^ stream
]
