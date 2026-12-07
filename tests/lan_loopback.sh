#!/usr/bin/env sh
set -eu

cd "$(dirname "$0")/.."
logs="$(mktemp -d)"
host_pid=
cleanup() {
	if [ -n "$host_pid" ]; then kill "$host_pid" 2>/dev/null || true; fi
	rm -rf "$logs"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

engine="${GODOT:-godot}"
# Keep the default below the Windows dynamic port range.
port="${1:-$((30000 + $$ % 10000))}"
"$engine" --headless --path . --script tests/lan_session.gd -- host "$port" >"$logs/host" 2>&1 &
host_pid=$!
# A cold start on a busy machine can take a minute or more before the host listens.
attempts=0
until grep -q "LAN host listening" "$logs/host"; do
	attempts=$((attempts + 1))
	if [ "$attempts" -gt 600 ] || ! kill -0 "$host_pid" 2>/dev/null; then
		cat "$logs/host"
		exit 1
	fi
	sleep 0.05
done

client_status=0
"$engine" --headless --path . --script tests/lan_session.gd -- client "$port" >"$logs/client" 2>&1 || client_status=$?
host_status=0
wait "$host_pid" || host_status=$?
host_pid=
cat "$logs/host" "$logs/client"
test "$client_status" -eq 0 && test "$host_status" -eq 0
