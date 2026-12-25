"
I am the server that the other programs in checks/ talk to.

	WebSocketCheckServer run ""prints a line such as: listening echo=9001 modes=9002,9003""

- echo: sends back what comes. The path /state answers what is left of all connections, and /deaf never receives.
- modes: one port for each way to compress, for random exchanges. The path /exchange does the one that its query names by seed and index, and /report answers what was wrong.
"
Class {
	#name : 'WebSocketCheckServer',
	#superclass : 'Object',
	#instVars : [
		'pools',
		'problems',
		'lock',
		'certificate'
	],
	#category : 'WebSocket-Checks-Server',
	#package : 'WebSocket-Checks',
	#tag : 'Server'
}

{ #category : 'running' }
WebSocketCheckServer class >> run [
	"Until the process is stopped."

	self new run
]

{ #category : 'running' }
WebSocketCheckServer class >> runWithCertificate: aPath [
	"The file has a certificate and its key. macOS takes the name of a certificate in the keychain instead, so there only the client is checked with TLS."

	self new
		certificate: aPath;
		run
]

{ #category : 'accessing' }
WebSocketCheckServer >> certificate: aPath [

	certificate := aPath
]

{ #category : 'handlers' }
WebSocketCheckServer >> echo [

	| handler |
	handler := WebSocketHandler do: [ :socket :request | self echo: socket for: request uri path ].
	handler allowAnyOrigin.
	^ handler
]

{ #category : 'handlers' }
WebSocketCheckServer >> echo: aWebSocket for: aPath [

	aPath = 'state' ifTrue: [ ^ aWebSocket send: self state ].
	aPath = 'deaf' ifTrue: [ ^ [ aWebSocket isOpen ] whileTrue: [ (Delay forMilliseconds: 100) wait ] ].
	aWebSocket messagesDo: [ :message | aWebSocket send: message ]
]

{ #category : 'handlers' }
WebSocketCheckServer >> exchange: aWebSocket for: aZnRequest [

	| seed index problem |
	aZnRequest uri path = 'report' ifTrue: [ ^ aWebSocket send: self report ].
	seed := (aZnRequest uri queryAt: 'seed') asInteger.
	index := (aZnRequest uri queryAt: 'index') asInteger.
	problem := (WebSocketExchange plan: (WebSocketExchangePlan seed: seed index: index pool: (self poolFor: seed)) on: aWebSocket)
		           run.
	problem ifNotNil: [ lock critical: [ problems add: index asString , ', server: ' , problem ] ]
]

{ #category : 'handlers' }
WebSocketCheckServer >> exchangesWith: aWebSocketDeflateParametersOrNil [

	^ (WebSocketHandler do: [ :socket :request | self exchange: socket for: request ])
		  allowAnyOrigin;
		  compression: aWebSocketDeflateParametersOrNil;
		  yourself
]

{ #category : 'private' }
WebSocketCheckServer >> freePort [
	"The system chooses it."

	| socket |
	socket := Socket newTCP.
	^ [
		  socket listenOn: 0 backlogSize: 1 interface: #[ 127 0 0 1 ].
		  socket localPort ] ensure: [ socket destroy ]
]

{ #category : 'initialization' }
WebSocketCheckServer >> initialize [

	super initialize.
	pools := Dictionary new.
	problems := OrderedCollection new.
	lock := Mutex new
]

{ #category : 'private' }
WebSocketCheckServer >> poolFor: seed [

	^ lock critical: [ pools at: seed ifAbsentPut: [ WebSocketExchangePool seed: seed ] ]
]

{ #category : 'handlers' }
WebSocketCheckServer >> report [
	"Answer 'ok', or a line for each problem, and forget them."

	^ lock critical: [
			  | text |
			  text := problems isEmpty
				          ifTrue: [ 'ok' ]
				          ifFalse: [ String lf join: problems ].
			  problems removeAll.
			  text ]
]

{ #category : 'running' }
WebSocketCheckServer >> run [

	| echo modes |
	Smalltalk vm maxExternalSemaphoresSilently: 8192.
	echo := self serve: self echo on: ZnServer defaultServerClass new.
	modes := (0 to: WebSocketExchangePlan modes size - 1) collect: [ :mode |
		         self serve: (self exchangesWith: (WebSocketExchangePlan parametersFor: mode)) on: ZnServer defaultServerClass new ].
	self say: (String streamContents: [ :stream |
				 stream << 'listening echo=' << echo asString << ' modes='.
				 modes do: [ :each | stream << each asString ] separatedBy: [ stream << ',' ].
				 certificate ifNotNil: [ stream << ' tls=' << self serveSecurely asString ] ]).
	Semaphore new wait
]

{ #category : 'private' }
WebSocketCheckServer >> say: aString [

	Stdio stdout
		nextPutAll: aString;
		lf;
		flush
]

{ #category : 'running' }
WebSocketCheckServer >> serve: aHandler on: aServer [
	"Answer the port."

	aServer
		port: self freePort;
		bindingAddress: #[ 127 0 0 1 ];
		maximumNumberOfConcurrentConnections: 2000;
		delegate: aHandler;
		start.
	aServer isListening ifFalse: [ self error: 'The server does not listen' ].
	^ aServer port
]

{ #category : 'running' }
WebSocketCheckServer >> serveSecurely [

	^ self serve: self echo on: (WebSocketCheckSecureServer new
			   certificate: certificate;
			   yourself)
]

{ #category : 'handlers' }
WebSocketCheckServer >> state [
	"What is left of connections, as JSON. The one that asks is counted too."

	3 timesRepeat: [ Smalltalk garbageCollect ].
	^ String streamContents: [ :stream |
			  stream << '{"connections": ' << WebSocket connections size asString << ', "sockets": '
			  << (Socket allSubInstances count: [ :each | each isValid ]) asString << ', "processes": '
			  << (Process allSubInstances count: [ :each | each isTerminated not ]) asString << ', "bytes": '
			  << Smalltalk vm memorySize asString << '}' ]
]
