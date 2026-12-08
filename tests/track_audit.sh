#!/usr/bin/env sh
set -eu

cd "$(dirname "$0")/.."
engine="${GODOT:-godot}"
seed="${TRACK_SEED:-42}"
cc="${TRACK_CC:-150}"
output="${TRACK_REPORT_DIR:-$PWD/build/qa/track-audit}"
mkdir -p "$output"
output="$(cd "$output" && pwd)"

godot_run() {
	if command -v timeout >/dev/null 2>&1; then
		timeout "${TRACK_TIMEOUT:-60m}" "$engine" "$@"
	else
		"$engine" "$@"
	fi
}

run() {
	name="$1"
	shift
	printf '\n%s\n' "Running $name ($output/$name.log)"
	if godot_run --headless --audio-driver Dummy --path . "$@" >"$output/$name.log" 2>&1; then
		cat "$output/$name.log"
		if ! grep -Eq '^SCRIPT ERROR:|^SHADER ERROR:' "$output/$name.log"; then
			return 0
		fi
	else
		cat "$output/$name.log"
	fi
	return 1
}

status=0
if [ "${TRACK_SKIP_IMPORT:-0}" != 1 ]; then
	run import --editor --import --quit || status=1
fi
rm -f "$output/report.json"
run tracks --script tests/track_audit.gd -- "$output/report.json" "$seed" "$cc" || status=1
if [ ! -s "$output/report.json" ]; then
	printf '%s\n' "Track audit did not produce report.json" >&2
	status=1
fi
run engine-classes --script tests/engine_classes.gd || status=1
run course-features --script tests/course_features.gd || status=1
run full-speed-corners --script tests/full_speed_corners.gd || status=1
run launch-boost --script tests/launch_boost.gd || status=1
run coins --script tests/race_coins.gd || status=1
run battle --script tests/battle_flow.gd || status=1
printf '\n%s\n' "Audit logs and report: $output"
exit "$status"
