"
I am the response of a server that accepts a connection. Once the server has sent me, it gives me the stream of the request, and I hand it over to the WebSocketHandler until the connection is closed.
"
Class {
	#name : 'WebSocketResponse',
	#superclass : 'ZnResponse',
	#instVars : [
		'handshake'
	],
	#category : 'WebSocket-Zinc',
	#package : 'WebSocket-Zinc'
}

{ #category : 'instance creation' }
WebSocketResponse class >> for: aWebSocketServerHandshake [

	^ self new
		  statusLine: (ZnStatusLine code: 101);
		  handshake: aWebSocketServerHandshake;
		  yourself
]

{ #category : 'accessing' }
WebSocketResponse >> handshake [

	^ handshake
]

{ #category : 'accessing' }
WebSocketResponse >> handshake: aWebSocketServerHandshake [

	handshake := aWebSocketServerHandshake
]

{ #category : 'accessing' }
WebSocketResponse >> useConnection: aStream [

	handshake openOn: aStream
]

{ #category : 'testing' }
WebSocketResponse >> wantsConnectionClose [
	"The server must not read another request from it."

	^ true
]
