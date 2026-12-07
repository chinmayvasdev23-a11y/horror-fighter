#!/usr/bin/env bash
# Renders screenshots of capture scenarios with software graphics, so changes
# can be checked by eye without a GPU (about 10 FPS; fine for stills).
#   tools/ci/capture.sh                          every scenario
#   tools/ci/capture.sh --scenario=crawl         one scenario (repeatable)
#   tools/ci/capture.sh --scenario=fight_giant   one bot fight (S3.16)
# Images go to tests/output/shots/<scenario>_<n>_<label>.png, and one labelled
# sheet per scenario to tests/output/sheets/<scenario>.png (not committed).
# Bot fights (scenarios named fight_<boss>) also write
# tests/output/fights/<boss_id>.json. They run in their own Godot launch with
# --fixed-fps 60, which advances exactly one 60 Hz step per rendered frame, so
# slow software rendering does not skip game time; the other scenarios run
# without it, as before.
# Needs tools/ci/setup_workspace.sh first; set GODOT or it is found in ~/godot.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-$HOME/godot/Godot_v4.7.2-stable_linux.x86_64}"
rm -rf "$ROOT/tests/output/shots" "$ROOT/tests/output/sheets" "$ROOT/tests/output/fights"
mkdir -p "$ROOT/tests/output/shots"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1

# run_capture <extra godot engine args> -- <scenario args...>
run_capture() {
	local engine=()
	while [ "$1" != "--" ]; do engine+=("$1"); shift; done
	shift
	VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" \
		"$GODOT" --path "$ROOT" --resolution 1280x720 --audio-driver Dummy "${engine[@]}" res://tools/ci/capture.tscn -- "$@" 2>&1 \
		| grep -E "capture|SCRIPT ERROR|ERROR:" || true
}

if [ $# -eq 0 ]; then
	run_capture -- --skip-prefix=fight_
	run_capture --fixed-fps 60 -- --only-prefix=fight_
else
	plain=()
	fights=()
	for arg in "$@"; do
		case "$arg" in
			--scenario=fight_*) fights+=("$arg") ;;
			*) plain+=("$arg") ;;
		esac
	done
	if [ ${#plain[@]} -gt 0 ]; then run_capture -- "${plain[@]}"; fi
	if [ ${#fights[@]} -gt 0 ]; then run_capture --fixed-fps 60 -- "${fights[@]}"; fi
fi
python3 "$ROOT/tools/ci/contact_sheet.py"
