#!/usr/bin/env bash
# Runs the balance simulator (S3.11): the scripted player bot against the
# placeholder bosses, by boss and boss index, headless.
#   tools/balance_sim.sh                              every boss, indices 0 6 12 20 28, 3 seeds
#   tools/balance_sim.sh --bosses=duelist,giant --indices=0,12 --seeds=5
#   tools/balance_sim.sh --out=tests/output/balance.json
# See tools/headless/balance_sim.gd for every option. Set GODOT to the editor
# binary if it is not on PATH. Fails when the log has script errors.
set -uo pipefail

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$(mktemp)"

"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
"$GODOT" --headless --path "$ROOT" res://tools/headless/balance_sim.tscn -- "$@" 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}

if grep -E "SCRIPT ERROR|Parse Error|Failed to load script|Compile Error" "$LOG" >/dev/null; then
	echo ""
	echo "Script errors were printed during the run (see above). Failing."
	status=1
fi
rm -f "$LOG"
exit $status
