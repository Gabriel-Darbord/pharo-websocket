"
I open connections with TLS to checks/tls.py, whose certificate nobody has signed.

	WebSocketTlsCheck refuses: 'wss://localhost:9001'. ""as long as this system does not trust the certificate""
	WebSocketTlsCheck echoes: 'wss://localhost:9001' ""once it does""
"
Class {
	#name : 'WebSocketTlsCheck',
	#superclass : 'Object',
	#category : 'WebSocket-Checks-Security',
	#package : 'WebSocket-Checks',
	#tag : 'Security'
}

{ #category : 'running' }
WebSocketTlsCheck class >> echoes: anUrl [

	^ WebSocketClient open: anUrl do: [ :socket |
			  {
				  'Hello'.
				  (String new: 100000 withAll: (Character value: 233)).
				  (ByteArray new: 1000000 withAll: 7) } do: [ :message |
					  socket send: message.
					  socket receive = message ifFalse: [ self error: 'Another message came back' ] ].
			  'A certificate that the system trusts: 3 messages came back' ]
]

{ #category : 'running' }
WebSocketTlsCheck class >> refuses: anUrl [

	^ [
		  (WebSocketClient open: anUrl) abort.
		  self error: 'The client trusts a certificate that nobody has signed' ]
		  on: WebSocketHandshakeError
		  do: [ :refusal | 'A certificate that nobody has signed: ' , refusal messageText ]
]
