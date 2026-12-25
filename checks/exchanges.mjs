// Random exchanges with ws (https://github.com/websockets/ws) on one side and Pharo on
// the other. docs/checks.md says what an exchange is.
//
//   node exchanges.mjs client SEED FIRST LAST PORT,PORT,...
//   node exchanges.mjs server SEED
//
// The plan of an exchange comes out of its random numbers. WebSocketExchangePlan and
// exchanges.py read the same numbers in the same order.
import { WebSocket, WebSocketServer } from 'ws'

const HALF = 131072
const SIZES = [0, 1, 125, 126, 127, 65535, 65536]
const CODES = [1000, 1001, 1003, 1008, 1011, 3000, 4999]
const ENDINGS = ['abort', 'cut', 'close', 'close', 'close', 'close', 'close', 'close']
const REASONS = ['', 'Enough', 'é'.repeat(61)]

// Whether the server keeps its window, whether the client does, and the size of both.
const MODES = [
	null,
	[true, true, 15, 15],
	[false, true, 15, 15],
	[true, false, 15, 15],
	[true, true, 9, 15],
	[true, true, 15, 9],
	[true, true, 9, 12],
	[false, false, 9, 9],
]

class Random {
	constructor(seed, index) {
		this.state = (seed * 1000003 + index * 7919 + 12345) % 4294967296 || 1
		for (let i = 0; i < 8; i++) this.next()
	}

	next() {
		let x = this.state
		x ^= x << 13
		x ^= x >>> 17
		x ^= x << 5
		return (this.state = x >>> 0)
	}

	pick(n) {
		return this.next() % n
	}
}

class Pool {
	constructor(seed) {
		const random = new Random(seed, 0)
		this.bytes = Buffer.alloc(2 * HALF)
		this.text = []
		for (let i = 0; i < HALF; i++) {
			this.bytes[i] = random.pick(256)
			this.text.push(characterFor(random.pick(64)))
		}
		for (let i = HALF; i < 2 * HALF; i++) {
			this.bytes[i] = 97 + random.pick(4)
			this.text.push(String.fromCodePoint(97 + random.pick(3)))
		}
	}
}

function characterFor(n) {
	if (n < 52) return String.fromCodePoint(97 + (n % 26))
	if (n < 56) return ' '
	if (n < 60) return 'é'
	if (n < 62) return '€'
	return n === 62 ? '\u{1F600}' : '\n'
}

function readMessage(random, pool) {
	const isText = random.pick(2) === 1
	const choice = random.pick(16)
	const size = choice < 7 ? SIZES[choice] : random.pick(choice === 7 ? 200000 : choice < 12 ? 200 : 4000)
	const start = isText && choice >= 2 && choice <= 6 ? HALF + random.pick(65536) : random.pick(2 * HALF - size)
	const units = isText ? pool.text.slice(start, start + size) : pool.bytes.subarray(start, start + size)
	const fragments = random.pick(4) === 0 ? 1 + random.pick(5) : 1
	const join = part => (isText ? part.join('') : part)
	return {
		isText,
		contents: join(units),
		parts: Array.from({ length: fragments }, (_, i) =>
			join(units.slice(Math.floor((size * i) / fragments), Math.floor((size * (i + 1)) / fragments)))),
		isAfterPing: random.pick(8) === 0,
	}
}

function readMessages(random, pool) {
	return Array.from({ length: random.pick(7) }, () => readMessage(random, pool))
}

const pools = new Map()

function planOf(seed, index) {
	if (!pools.has(seed)) pools.set(seed, new Pool(seed))
	const pool = pools.get(seed)
	const random = new Random(seed, index + 1)
	const plan = { serverMode: random.pick(MODES.length), clientMode: random.pick(MODES.length) }
	plan.clientMessages = readMessages(random, pool)
	plan.serverMessages = readMessages(random, pool)
	plan.isClosedByClient = random.pick(2) === 0
	plan.ending = ENDINGS[random.pick(8)]
	const [closing, other] = plan.isClosedByClient
		? [plan.clientMessages, plan.serverMessages]
		: [plan.serverMessages, plan.clientMessages]
	plan.sentBefore = random.pick(closing.length + 1)
	plan.receivedBefore = random.pick(other.length + 1)
	plan.code = CODES[random.pick(7)]
	plan.reason = REASONS[random.pick(3)]
	return plan
}

// Does one side of an exchange, and answers what was wrong, or null.
function exchange(plan, socket, isClient) {
	const isEnding = plan.isClosedByClient === isClient
	const sent = isClient ? plan.clientMessages : plan.serverMessages
	const expected = isClient ? plan.serverMessages : plan.clientMessages
	let count = 0
	let problem = null
	let isSent = false
	const note = text => (problem ??= text)
	const expect = (wanted, got, what) => {
		if (wanted !== got) note(`${what} ${JSON.stringify(got)} in place of ${JSON.stringify(wanted)}`)
	}

	const endWhenReady = () => {
		if (!isEnding || !isSent || count < plan.receivedBefore || socket.readyState !== WebSocket.OPEN) return
		if (plan.ending === 'abort') return socket.terminate()
		if (plan.ending === 'cut') socket.send('never finished', { fin: false })
		socket.close(plan.code, plan.reason)
	}

	return new Promise(resolve => {
		socket.on('error', error => isEnding || plan.ending !== 'abort' ? note(`error: ${error.message}`) : null)
		socket.on('message', (data, isBinary) => {
			const wanted = expected[count++]
			if (!wanted) return note('too many messages')
			const same = wanted.isText ? !isBinary && data.toString() === wanted.contents : isBinary && data.equals(wanted.contents)
			if (!same) note(`message ${count} is another one`)
			endWhenReady()
		})
		socket.on('close', (code, reason) => {
			if (plan.ending === 'abort') {
				if (!isEnding) expect(1006, code, 'code')
			} else {
				expect(plan.code, code, 'code')
				if (!isEnding) {
					expect(plan.sentBefore, count, 'number of messages')
					expect(plan.reason, reason.toString(), 'reason')
				}
			}
			resolve(problem)
		})
		// The other side can end the connection at any moment, so nobody asks whether it worked.
		for (const message of isEnding ? sent.slice(0, plan.sentBefore) : sent) {
			if (message.isAfterPing) socket.ping(() => {})
			message.parts.forEach((part, i) =>
				socket.send(part, { binary: !message.isText, fin: i === message.parts.length - 1, compress: true }, () => {}))
		}
		isSent = true
		endWhenReady()
	})
}

function deflateOptions(mode, isClient) {
	const parameters = MODES[mode]
	if (!parameters) return false
	const [server, client, serverBits, wantedBits] = parameters
	// As a server, ws answers 400 to a client whose window is smaller than the one it asks for.
	// So it asks for the smallest one.
	const clientBits = isClient || wantedBits === 15 ? wantedBits : 9
	return {
		threshold: 0,
		...(server ? {} : { serverNoContextTakeover: true }),
		...(client ? {} : { clientNoContextTakeover: true }),
		...(serverBits < 15 ? { serverMaxWindowBits: serverBits } : {}),
		...(clientBits < 15 ? { clientMaxWindowBits: clientBits } : isClient ? { clientMaxWindowBits: true } : {}),
	}
}

async function ask(url) {
	const socket = new WebSocket(url)
	return new Promise((resolve, reject) => {
		socket.on('message', data => resolve(data.toString()))
		socket.on('error', reject)
	})
}

async function runClient(seed, first, last, ports) {
	const problems = []
	let compressed = 0
	let next = first
	const work = async () => {
		while (next <= last) {
			const index = next++
			const plan = planOf(seed, index)
			const socket = new WebSocket(`ws://127.0.0.1:${ports[plan.serverMode]}/exchange?seed=${seed}&index=${index}`, {
				perMessageDeflate: deflateOptions(plan.clientMode, true),
				maxPayload: 1 << 24,
			})
			// Not before the connection is open, but before anything that comes with the answer is read.
			const problem = await new Promise(resolve => {
				socket.once('open', () => {
					if (socket.extensions) compressed++
					resolve(exchange(plan, socket, true))
				})
				socket.once('error', error => resolve(`error: ${error.message}`))
			})
			if (problem) problems.push(`${index}, client: ${problem}`)
		}
	}
	await Promise.all(Array.from({ length: 8 }, work))
	const report = await ask(`ws://127.0.0.1:${ports[0]}/report`)
	if (report !== 'ok') problems.push(...report.split('\n'))
	const count = last - first + 1
	if (problems.length) {
		console.log(`${problems.length} problems in ${count} exchanges:\n${problems.slice(0, 20).join('\n')}`)
		process.exit(1)
	}
	console.log(`${count} exchanges with ws as the client, ${compressed} of them compressed`)
}

async function runServer() {
	const problems = []
	const ports = []
	for (const mode of MODES.keys()) {
		const server = new WebSocketServer({ host: '127.0.0.1', port: 0, perMessageDeflate: deflateOptions(mode, false), maxPayload: 1 << 24 })
		server.on('connection', async (socket, request) => {
			const url = new URL(request.url, 'ws://127.0.0.1')
			if (url.pathname === '/report') {
				socket.send(problems.splice(0).join('\n') || 'ok')
				return
			}
			const [seed, index] = ['seed', 'index'].map(name => Number(url.searchParams.get(name)))
			const problem = await exchange(planOf(seed, index), socket, false)
			if (problem) problems.push(`${index}, server: ${problem}`)
		})
		await new Promise(resolve => server.once('listening', resolve))
		ports.push(server.address().port)
	}
	console.log(`listening modes=${ports.join(',')}`)
}

const [role, seed, first, last, ports] = process.argv.slice(2)
if (role === 'client') await runClient(Number(seed), Number(first), Number(last), ports.split(','))
else await runServer()
