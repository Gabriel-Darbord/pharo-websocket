"
I am the client of many random exchanges, several at the same time.

	(WebSocketExchangeRun ports: #( 9001 9002 ... ) seed: 1) runFrom: 0 to: 2499

The server listens on one port for each way to compress. At the end I ask it what it has seen on its side.
"
Class {
	#name : 'WebSocketExchangeRun',
	#superclass : 'Object',
	#instVars : [
		'ports',
		'seed',
		'pool',
		'problems',
		'compressedCount',
		'lock'
	],
	#category : 'WebSocket-Checks-Exchanges',
	#package : 'WebSocket-Checks',
	#tag : 'Exchanges'
}

{ #category : 'accessing' }
WebSocketExchangeRun class >> numberOfProcesses [

	^ 8
]

{ #category : 'instance creation' }
WebSocketExchangeRun class >> ports: anArray seed: anInteger [

	^ self new setPorts: anArray seed: anInteger
]

{ #category : 'private' }
WebSocketExchangeRun >> ask: aPath [

	^ WebSocketClient open: 'ws://127.0.0.1:' , ports first printString , aPath do: [ :socket | socket receive ]
]

{ #category : 'private' }
WebSocketExchangeRun >> note: aString [

	lock critical: [ problems add: aString ]
]

{ #category : 'private' }
WebSocketExchangeRun >> report: count [

	problems ifNotEmpty: [
			self error: (String streamContents: [ :stream |
						 stream << problems size asString << ' of ' << count asString << ' exchanges went wrong:'.
						 (problems first: (problems size min: 20)) do: [ :each |
								 stream
									 lf;
									 << each ] ]) ].
	^ String streamContents: [ :stream |
		  stream << count asString << ' exchanges as the client, ' << compressedCount asString << ' of them compressed' ]
]

{ #category : 'running' }
WebSocketExchangeRun >> run: index [

	| plan client socket problem |
	plan := WebSocketExchangePlan seed: seed index: index pool: pool.
	client := WebSocketClient new.
	client
		url: (String streamContents: [ :stream |
						 stream << 'ws://127.0.0.1:' << (ports at: plan serverMode + 1) asString << '/exchange?seed=' << seed asString << '&index='
						 << index asString ]);
		compression: (WebSocketExchangePlan parametersFor: plan clientMode).
	problem := [
		           socket := client open.
		           socket isCompressed ifTrue: [ lock critical: [ compressedCount := compressedCount + 1 ] ].
		           (WebSocketExchange plan: plan on: socket) run ]
		           on: Error
		           do: [ :error | error description ].
	problem ifNotNil: [ self note: index asString , ', client: ' , problem ]
]

{ #category : 'running' }
WebSocketExchangeRun >> runFrom: first to: last [
	"Answer what was done. Signal an error when any exchange was not as planned, on either side."

	| next done report |
	next := first - 1.
	done := Semaphore new.
	self class numberOfProcesses timesRepeat: [
			[
				| index |
				[ (index := lock critical: [ next := next + 1 ]) <= last ] whileTrue: [ self run: index ].
				done signal ] fork ].
	self class numberOfProcesses timesRepeat: [ done wait ].
	report := self ask: '/report'.
	report = 'ok' ifFalse: [ report linesDo: [ :line | self note: line ] ].
	^ self report: last - first + 1
]

{ #category : 'initialization' }
WebSocketExchangeRun >> setPorts: anArray seed: anInteger [

	ports := anArray.
	seed := anInteger.
	pool := WebSocketExchangePool seed: seed.
	problems := OrderedCollection new.
	compressedCount := 0.
	lock := Mutex new
]
