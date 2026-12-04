#!/usr/bin/env bash
# Runs the test suite headless (D-23).
#   tools/run_tests.sh                 run everything
#   tools/run_tests.sh --filter=meter  run tests whose file:method contains "meter"
# Set GODOT to the editor binary if it is not on PATH, for example:
#   GODOT=~/bin/Godot_v4.7.2-stable_linux.x86_64 tools/run_tests.sh
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$(mktemp)"

echo "== Importing project (first run can take a while)"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1

echo "== Running tests"
"$GODOT" --headless --path "$ROOT" res://tests/test_runner.tscn -- "$@" 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}

if grep -E "SCRIPT ERROR|Parse Error|Failed to load script|Compile Error" "$LOG" >/dev/null; then
	echo ""
	echo "Script errors were printed during the run (see above). Failing."
	status=1
fi

echo ""
echo "== Validating content"
"$GODOT" --headless --path "$ROOT" -s res://tools/headless/validate_content.gd 2>&1 | tee -a "$LOG"
content_status=${PIPESTATUS[0]}
if [ "$content_status" -ne 0 ]; then
	status=1
fi

rm -f "$LOG"
exit $status
