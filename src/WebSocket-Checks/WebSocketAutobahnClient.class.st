"
I am the client that the server of Autobahn examines (wstest -m fuzzingserver).

	(WebSocketAutobahnClient to: 'ws://127.0.0.1:9001') run

The server says how many cases there are. For each of them I open a connection and send back what comes, until the server closes it. At the end the server writes its report. What it thinks of me is in that report only, see checks/autobahn.py.
"
Class {
	#name : 'WebSocketAutobahnClient',
	#superclass : 'Object',
	#instVars : [
		'url',
		'agent'
	],
	#category : 'WebSocket-Checks-Autobahn',
	#package : 'WebSocket-Checks',
	#tag : 'Autobahn'
}

{ #category : 'instance creation' }
WebSocketAutobahnClient class >> to: anUrl [

	^ self new setUrl: anUrl
]

{ #category : 'private' }
WebSocketAutobahnClient >> clientFor: aPath [

	^ WebSocketClient new
		  url: url , aPath;
		  yourself
]

{ #category : 'running' }
WebSocketAutobahnClient >> numberOfCases [

	^ (WebSocketClient open: (self clientFor: '/getCaseCount') url do: [ :socket | socket receive ]) asInteger
]

{ #category : 'running' }
WebSocketAutobahnClient >> run [

	| count |
	count := self numberOfCases.
	1 to: count do: [ :index | self runCase: index ].
	self writeReport.
	^ count
]

{ #category : 'running' }
WebSocketAutobahnClient >> runCase: anInteger [
	"The end of a case is that the connection closes, for whatever reason."

	| socket |
	socket := (self clientFor: '/runCase?case=' , anInteger printString , '&agent=' , agent) open.
	[ socket messagesDo: [ :message | socket send: message ] ]
		on: WebSocketClosed
		do: [ :closed | closed return ].
	socket waitUntilClosed
]

{ #category : 'initialization' }
WebSocketAutobahnClient >> setUrl: aString [

	url := aString.
	agent := 'WebSocket'
]

{ #category : 'running' }
WebSocketAutobahnClient >> writeReport [

	(self clientFor: '/updateReports?agent=' , agent) openDo: [ :socket | socket waitUntilClosed ]
]
