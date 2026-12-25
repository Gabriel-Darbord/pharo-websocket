"
I say what the project consists of, and load it.

	Metacello new
		baseline: 'WebSocket';
		repository: 'github://Gabriel-Darbord/pharo-websocket/src';
		load

The group default is the library. The group tests has its tests too, and the group checks what compares it with other programs (docs/checks.md). Zinc, on which it stands, is part of Pharo.
"
Class {
	#name : 'BaselineOfWebSocket',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfWebSocket',
	#package : 'BaselineOfWebSocket'
}

{ #category : 'baselines' }
BaselineOfWebSocket >> baseline: spec [

	<baseline>
	spec for: #common do: [
			spec
				package: 'WebSocket-Core';
				package: 'WebSocket-Zinc' with: [ spec requires: #( 'WebSocket-Core' ) ];
				package: 'WebSocket-Tests' with: [ spec requires: #( 'WebSocket-Zinc' ) ];
				package: 'WebSocket-Checks' with: [ spec requires: #( 'WebSocket-Zinc' ) ].
			spec
				group: 'default' with: #( 'WebSocket-Zinc' );
				group: 'tests' with: #( 'default' 'WebSocket-Tests' );
				group: 'checks' with: #( 'default' 'WebSocket-Checks' );
				group: 'all' with: #( 'tests' 'checks' ) ]
]
