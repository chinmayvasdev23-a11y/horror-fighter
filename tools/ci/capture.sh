#!/usr/bin/env bash
# Renders screenshots of capture scenarios with software graphics, so changes
# can be checked by eye without a GPU (about 10 FPS; fine for stills).
#   tools/ci/capture.sh                      every scenario
#   tools/ci/capture.sh --scenario=crawl     one scenario (repeatable)
# Images go to tests/output/shots/<scenario>_<n>_<label>.png, and one labelled
# sheet per scenario to tests/output/sheets/<scenario>.png (not committed).
# Needs tools/ci/setup_workspace.sh first; set GODOT or it is found in ~/godot.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-$HOME/godot/Godot_v4.7.2-stable_linux.x86_64}"
rm -rf "$ROOT/tests/output/shots" "$ROOT/tests/output/sheets"
mkdir -p "$ROOT/tests/output/shots"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1
VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" \
	"$GODOT" --path "$ROOT" --resolution 1280x720 --audio-driver Dummy res://tools/ci/capture.tscn -- "$@" 2>&1 \
	| grep -E "capture|SCRIPT ERROR|ERROR:" || true
python3 "$ROOT/tools/ci/contact_sheet.py"
