"
I check that the tests see a fault. I put one after the other into the library, run all tests, and take it out again.

	WebSocketPlantedFaults run

An image that somebody works in is no place for me: what else uses the library meets the faults too.
"
Class {
	#name : 'WebSocketPlantedFaults',
	#superclass : 'Object',
	#category : 'WebSocket-Checks-Faults',
	#package : 'WebSocket-Checks',
	#tag : 'Faults'
}

{ #category : 'running' }
WebSocketPlantedFaults class >> run [

	^ self new run
]

{ #category : 'accessing' }
WebSocketPlantedFaults >> faults [
	"What is wrong, the class and the selector of the method, and what of its source becomes what."

	^ {
		  {
			  'The mask begins anew in the middle of a payload'.
			  WebSocketMask.
			  #applyTo:from:to:skipping:.
			  'skipping: count + wordStart - start'.
			  'skipping: wordStart - start' }.
		  {
			  'The UTF-8 check begins anew with each fragment'.
			  WebSocketReceiver.
			  #beginFrame.
			  '(length = 0'.
			  'utf8 reset. (length = 0' }.
		  {
			  'A character may end with its fragment'.
			  WebSocketReceiver.
			  #finishMessage.
			  'utf8 isComplete not'.
			  'false' }.
		  {
			  'The window for sending is kept, against what was agreed'.
			  WebSocketDeflater.
			  #deflate:from:to:isLast:.
			  'keepsWindow not'.
			  'false' }.
		  {
			  'The window for receiving is cleared, against what was agreed'.
			  WebSocketInflater.
			  #giveEngine.
			  'keepsWindow ifFalse:'.
			  'true ifTrue:' } }
]

{ #category : 'running' }
WebSocketPlantedFaults >> run [
	"Answer a line for each fault. Signal an error when the tests do not see one."

	| unexpected |
	unexpected := self runTests.
	unexpected ifNotEmpty: [ self error: 'Without a fault these tests fail: ' , unexpected printString ].
	^ String streamContents: [ :stream |
			  self faults
				  do: [ :fault |
						  | seen |
						  seen := self runTestsWith: fault.
						  seen ifEmpty: [ self error: 'Nobody saw this fault: ' , fault first ].
						  stream << fault first << ': seen by ' << seen size asString << ' tests, such as ' << seen anyOne ]
				  separatedBy: [ stream lf ] ]
]

{ #category : 'private' }
WebSocketPlantedFaults >> runTests [
	"Answer the names of those that did not pass."

	| result |
	result := (TestSuite named: 'WebSocket')
		          addTests: (self testClasses flatCollect: [ :each | each buildSuite tests ]);
		          run.
	result runCount = 0 ifTrue: [ self error: 'There are no tests' ].
	^ result failures asArray , result errors asArray collect: [ :each | each printString ]
]

{ #category : 'private' }
WebSocketPlantedFaults >> runTestsWith: aFault [

	| method source |
	method := aFault second >> aFault third.
	source := method sourceCode.
	(source includesSubstring: aFault fourth) ifFalse: [ self error: 'There is no place for this fault: ' , aFault first ].
	aFault second compile: (source copyReplaceAll: aFault fourth with: aFault fifth).
	^ [ self runTests ] ensure: [ aFault second compile: source classified: method protocolName ]
]

{ #category : 'accessing' }
WebSocketPlantedFaults >> testClasses [

	^ TestCase allSubclasses select: [ :each | each package name = 'WebSocket-Tests' and: [ each isAbstract not ] ]
]
