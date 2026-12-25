#!/usr/bin/env bash
# Checks this checkout against other programs. docs/checks.md says what for.
#
#   checks/run.sh                          all checks, on Pharo 14
#   PHARO=130 checks/run.sh hostile        one of them, on Pharo 13
#   CASES='1.* 12.3.*' checks/run.sh autobahn-client autobahn-server
#
# The checks: autobahn-client autobahn-server exchanges hostile connections session tls faults
#
# It downloads the newest image and VM of that Pharo. To use others:
#
#   WEBSOCKET_IMAGE=some.image WEBSOCKET_VM=/path/to/pharo checks/run.sh
#
# The image is copied and not changed. EXCHANGES is how many random exchanges there are
# in all, and SEED begins their random numbers. The check connections keeps CONNECTIONS
# open for SECONDS_OPEN.
#
# Needs curl, node with npm, openssl, unzip and uv (https://docs.astral.sh/uv/), and docker
# for Autobahn. WSTEST=/path/to/wstest takes a program of this machine in place of docker.
# Everything is in a temporary directory, which is removed at the end with all processes.
# Every server listens on this machine only.
set -euo pipefail

AUTOBAHN=crossbario/autobahn-testsuite:25.10.1@sha256:519915fb568b04c9383f70a1c405ae3ff44ab9e35835b085239c258b6fac3074

checks=${*:-autobahn-client autobahn-server exchanges hostile connections session tls faults}
pharo=${PHARO:-140}
cases=${CASES:-*}
exchanges=${EXCHANGES:-10000}
seed=${SEED:-1}
connections=${CONNECTIONS:-1000}
seconds=${SECONDS_OPEN:-600}

here=$(cd "$(dirname "$0")" && pwd)
checkout=$(dirname "$here")
work=$(mktemp -d "${TMPDIR:-/tmp}/pharo-websocket.XXXXXX")
pids=''
containers=''

# --- Processes

stop() {
	status=$?
	trap - EXIT
	end_all
	if [ $status -eq 0 ]; then
		rm -rf "$work"
	else
		show_logs >&2
		echo "Failed. The logs are in $work" >&2
	fi
	exit $status
}
trap stop EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# What the servers of the check have said. In CI nobody can look into the directory.
show_logs() {
	local log
	for log in "$work"/*-server.log; do
		[ -s "$log" ] || continue
		echo "--- $(basename "$log")"
		tail -40 "$log"
	done
}

# Asks a process to stop, and makes it after two seconds.
end() {
	kill "$1" 2>/dev/null || return 0
	for _ in $(seq 20); do
		kill -0 "$1" 2>/dev/null || break
		sleep 0.1
	done
	kill -KILL "$1" 2>/dev/null || true
	wait "$1" 2>/dev/null || true
}

end_all() {
	local pid container
	for pid in $pids; do end "$pid"; done
	pids=''
	for container in $containers; do docker rm -f "$container" >/dev/null 2>&1 || true; done
	containers=''
}

# Runs a command for at most so many seconds, and shows what it says. What a command that
# failed has said goes to the errors, because the caller can keep the output for itself.
within() {
	local seconds=$1 pid status=0
	shift
	"$@" >"$work/command.log" 2>&1 &
	pid=$!
	pids="$pids $pid"
	for _ in $(seq $((seconds * 5))); do
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.2
	done
	if kill -0 "$pid" 2>/dev/null; then
		tail -60 "$work/command.log" >&2
		echo "Stopped after $seconds seconds: $*" >&2
		return 1
	fi
	wait "$pid" || status=$?
	if [ $status -ne 0 ]; then
		tail -60 "$work/command.log" >&2
		echo "Failed with status $status: $*" >&2
		return 1
	fi
	cat "$work/command.log"
}

# Starts a server and waits until it says where it listens. Sets server_pid, and echo,
# modes, plain and tls from a line such as "listening echo=1 modes=2,3".
serve() {
	local log=$work/$1-server.log line='' pair
	shift
	echo='' modes='' plain='' tls=''
	"$@" >"$log" 2>&1 &
	server_pid=$!
	pids="$pids $server_pid"
	for _ in $(seq 600); do
		line=$(sed -n 's/^listening //p' "$log")
		[ -z "$line" ] || break
		kill -0 "$server_pid" 2>/dev/null || break
		sleep 0.1
	done
	if [ -z "$line" ]; then
		cat "$log" >&2
		echo "The server does not listen: $*" >&2
		return 1
	fi
	for pair in $line; do
		case $pair in
			echo=*) echo=${pair#echo=} ;;
			modes=*) modes=${pair#modes=} ;;
			plain=*) plain=${pair#plain=} ;;
			tls=*) tls=${pair#tls=} ;;
		esac
	done
}

# A server that has ended on its own is a failure too.
serves_still() {
	kill -0 "$server_pid" 2>/dev/null || {
		echo "The server has ended on its own" >&2
		return 1
	}
}

# --- What it needs

prepare_pharo() {
	mkdir "$work/image"
	if [ -n "${WEBSOCKET_IMAGE:-}" ]; then
		vm=${WEBSOCKET_VM:?WEBSOCKET_VM is the VM for WEBSOCKET_IMAGE}
		vm=$(cd "$(dirname "$vm")" && pwd)/$(basename "$vm")
		cp "$WEBSOCKET_IMAGE" "$work/image/pharo.image"
		cp "${WEBSOCKET_IMAGE%.image}.changes" "$work/image/pharo.changes"
		cp "$(dirname "$WEBSOCKET_IMAGE")"/*.sources "$work/image/"
	else
		curl -fsSL --retry 3 -o "$work/image.zip" "https://files.pharo.org/image/$pharo/latest-64.zip"
		curl -fsSL --retry 3 -o "$work/vm.zip" \
			"https://files.pharo.org/get-files/$pharo/pharo-vm-$(uname -s)-$(uname -m)-stable.zip"
		unzip -q "$work/image.zip" -d "$work/image"
		unzip -q "$work/vm.zip" -d "$work/vm"
		mv "$work"/image/*.image "$work/image/pharo.image"
		mv "$work"/image/*.changes "$work/image/pharo.changes"
		case $(uname -s) in
			Darwin) vm=$work/vm/Pharo.app/Contents/MacOS/Pharo ;;
			*) vm=$work/vm/pharo ;;
		esac
	fi
	# An eval that ends with --save would keep what the image does at that moment.
	within 600 "$vm" --headless "$work/image/pharo.image" eval --save "Metacello new
		baseline: 'WebSocket';
		repository: 'tonel://$checkout/src';
		onConflictUseIncoming;
		load: 'all'.
		SystemVersion current asString" >"$work/load.log" || {
		tail -60 "$work/load.log" >&2
		return 1
	}
	echo "Loaded into $(tail -1 "$work/load.log" | tr -d "'")"
}

# The client and the server are two processes. Each has a copy of the image.
image_for() {
	[ -d "$work/$1" ] || cp -R "$work/image" "$work/$1"
	echo "$work/$1/pharo.image"
}

# Runs an expression for at most so many seconds, and shows what it answers. An error in
# it is a failure.
client() {
	within "$1" "$vm" --headless "$(image_for client)" eval "($2) asString trimBoth" | sed "s/^'//; s/'\$//"
}

serve_pharo() {
	serve pharo "$vm" --headless "$(image_for server)" eval "WebSocketCheckServer ${1:-run}"
}

python() {
	uv run --quiet --script "$here/$1" "${@:2}"
}

# Only for the background: it takes the place of the shell that runs it.
python_alone() {
	exec uv run --quiet --script "$here/$1" "${@:2}"
}

prepare_node() {
	[ ! -d "$work/node" ] || return 0
	mkdir "$work/node"
	cp "$here/package.json" "$here/package-lock.json" "$here/exchanges.mjs" "$work/node/"
	(cd "$work/node" && npm ci --silent --no-audit --no-fund)
}

# --- The checks

# Autobahn keeps everything that it has sent and received for its report. That is some
# gigabytes for a group of cases, so each group gets an Autobahn of its own.
for_each_group() {
	local check=$1 group groups='' of_12='12.1.* 12.2.* 12.3.* 12.4.* 12.5.*'
	local of_13='13.1.* 13.2.* 13.3.* 13.4.* 13.5.* 13.6.* 13.7.*'
	set -f
	for group in $cases; do
		case $group in
			'*') groups="$groups 1.* 2.* 3.* 4.* 5.* 6.* 7.* 9.* 10.* $of_12 $of_13" ;;
			'12.*') groups="$groups $of_12" ;;
			'13.*') groups="$groups $of_13" ;;
			*) groups="$groups $group" ;;
		esac
	done
	for group in $groups; do
		set +f
		"$check" "$group"
	done
	set +f
}

# The fuzzing server is the judge of our client.
check_autobahn-client() {
	for_each_group judge_client
}

judge_client() {
	local reports=$work/autobahn-client/${1//[*]/all} port container='' address=0.0.0.0 directory=/work judge=''
	mkdir -p "$reports"
	# Autobahn refuses a request for another port than its own, so both sides of the container
	# have the same.
	port=$(uv run --quiet --no-project python -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
	# In a container it has to listen on every address. Without one, on this machine only.
	[ -z "${WSTEST:-}" ] || address=127.0.0.1 directory=$reports
	cat >"$reports/server.json" <<-END
		{"url": "ws://$address:$port", "outdir": "$directory/reports",
		"cases": ["$1"], "exclude-cases": [], "exclude-agent-cases": {}}
	END
	if [ -n "${WSTEST:-}" ]; then
		"$WSTEST" -m fuzzingserver -s "$reports/server.json" -u 0 >"$work/autobahn-server.log" 2>&1 &
		judge=$!
		pids="$pids $judge"
	else
		container=$(docker run -d --user "$(id -u):$(id -g)" -p "127.0.0.1:$port:$port" -v "$reports:/work" "$AUTOBAHN" \
			wstest -m fuzzingserver -s /work/server.json -u 0)
		containers="$containers $container"
	fi
	wait_for_http "$port"
	client 7200 "(WebSocketAutobahnClient to: 'ws://127.0.0.1:$port') run asString , ' cases done by the client'"
	[ -z "$judge" ] || end "$judge"
	[ -z "$container" ] || docker rm -f "$container" >/dev/null
	python autobahn.py "$reports/reports/index.json" "$1"
}

wait_for_http() {
	for _ in $(seq 300); do
		# A server of WebSockets refuses a request without an upgrade, but answers.
		[ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$1/")" = 000 ] || return 0
		sleep 0.2
	done
	echo "Nobody answers on port $1" >&2
	return 1
}

# The fuzzing client is the judge of our server.
check_autobahn-server() {
	serve_pharo
	for_each_group judge_server
}

judge_server() {
	local reports=$work/autobahn-server/${1//[*]/all} host=127.0.0.1 directory=/work network=''
	mkdir -p "$reports"
	if [ -n "${WSTEST:-}" ]; then
		directory=$reports
	elif [ "$(uname -s)" = Linux ]; then
		network='--network host'
	else
		host=host.docker.internal
	fi
	cat >"$reports/client.json" <<-END
		{"outdir": "$directory/reports", "servers": [{"agent": "WebSocket", "url": "ws://$host:$echo/echo"}],
		"cases": ["$1"], "exclude-cases": [], "exclude-agent-cases": {}}
	END
	if [ -n "${WSTEST:-}" ]; then
		within 7200 "$WSTEST" -m fuzzingclient -s "$reports/client.json" >"$work/autobahn.log"
	else
		# shellcheck disable=SC2086
		within 7200 docker run --rm --user "$(id -u):$(id -g)" $network -v "$reports:/work" "$AUTOBAHN" \
			wstest -m fuzzingclient -s /work/client.json >"$work/autobahn.log"
	fi
	serves_still
	python autobahn.py "$reports/reports/index.json" "$1"
}

# A quarter of the exchanges for each other library in each role.
check_exchanges() {
	local quarter=$((exchanges / 4))
	prepare_node
	serve_pharo
	within 3600 node "$work/node/exchanges.mjs" client "$seed" 0 $((quarter - 1)) "$modes"
	within 3600 python_alone exchanges.py client "$seed" $quarter $((2 * quarter - 1)) "$modes"
	serves_still
	serve ws node "$work/node/exchanges.mjs" server
	client 3600 "'With ws as the server: ' , ((WebSocketExchangeRun ports: #( ${modes//,/ } ) seed: $seed) runFrom: $((2 * quarter)) to: $((3 * quarter - 1)))"
	serve websockets uv run --quiet --script "$here/exchanges.py" server
	client 3600 "'With websockets as the server: ' , ((WebSocketExchangeRun ports: #( ${modes//,/ } ) seed: $seed) runFrom: $((3 * quarter)) to: $((4 * quarter - 1)))"
}

check_hostile() {
	serve_pharo
	within 900 python_alone hostile.py clients "$echo" "$server_pid"
	serves_still
	serve hostile uv run --quiet --script "$here/hostile.py" server
	client 900 "(WebSocketHostileServers to: 'ws://127.0.0.1:$plain') run"
}

check_connections() {
	ulimit -n $((connections * 4 + 1000)) 2>/dev/null || true
	serve_pharo
	within $((seconds + 600)) python_alone connections.py "$echo" "$connections" "$seconds" "$server_pid"
	serves_still
}

# An image that is saved, copied while a connection is open, started again and closed.
check_session() {
	serve peer uv run --quiet --script "$here/session.py"
	client 60 "WebSocketSessionCheck saveAndQuitWith: 'ws://127.0.0.1:$plain'"
	client 60 "WebSocketSessionCheck afterStart"
	within 30 python_alone session.py seen "$plain"
}

# Pharo takes the certificate of a server from a file on Linux only. On macOS it is in
# the keychain, which no check should change.
check_tls() {
	local certificate=$work/certificate
	mkdir "$certificate"
	openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=localhost \
		-addext 'subjectAltName=DNS:localhost' \
		-keyout "$certificate/server.key" -out "$certificate/server.pem" 2>"$work/openssl.log"
	cat "$certificate/server.pem" "$certificate/server.key" >"$certificate/both.pem"
	if [ "$(uname -s)" = Linux ]; then
		serve_pharo "runWithCertificate: '$certificate/both.pem'"
		within 120 python_alone tls.py client "$tls" "$certificate/server.pem"
		serves_still
	fi
	serve tls uv run --quiet --script "$here/tls.py" server "$certificate/both.pem"
	client 120 "WebSocketTlsCheck refuses: 'wss://localhost:$tls'"
	if [ "$(uname -s)" = Linux ]; then
		export SSL_CERT_FILE=$certificate/server.pem
		client 120 "WebSocketTlsCheck echoes: 'wss://localhost:$tls'"
		unset SSL_CERT_FILE
	fi
}

check_faults() {
	image=$(image_for client)
	cd "$(dirname "$image")"
	"$vm" --headless "$image" eval "$(cat "$here/hang.txt")" >out.log 2>&1 &
	pid=$!
	pids="$pids $pid"
	for _ in $(seq 300); do
		kill -0 $pid 2>/dev/null || break
		sleep 5
		if [ -n "$(find trace.log -mmin +2 2>/dev/null)" ]; then
			echo "NO PROGRESS"; kill -USR1 $pid; sleep 5; break
		fi
	done
	cat hang.log; tail -5 trace.log; tail -c 60000 out.log; cat crash.dmp 2>/dev/null | tail -c 60000
	return 0
}

prepare_pharo
cd "$work" # Pharo writes PharoDebug.log where it is started.
for check in $checks; do
	echo
	echo "== $check"
	"check_$check"
	end_all
done
