#!/usr/bin/env bash
# Prepares a fresh Claude workspace (or any Ubuntu machine) to build, test
# and render this project: Godot 4.7.2, the static check's parser, and
# software graphics (Mesa lavapipe + Xvfb) so screenshots work without a GPU.
# Safe to run again; it skips what is already there. Prints GODOT=<path>.
set -euo pipefail

VERSION="4.7.2-stable"
GODOT_DIR="${GODOT_DIR:-$HOME/godot}"
BIN="$GODOT_DIR/Godot_v${VERSION}_linux.x86_64"

if [ ! -x "$BIN" ]; then
	mkdir -p "$GODOT_DIR"
	curl -sSL -o "$GODOT_DIR/godot.zip" "https://github.com/godotengine/godot/releases/download/${VERSION}/Godot_v${VERSION}_linux.x86_64.zip"
	unzip -q -o "$GODOT_DIR/godot.zip" -d "$GODOT_DIR"
	chmod +x "$BIN"
fi

if ! python3 -c "import gdtoolkit, PIL" >/dev/null 2>&1; then
	pip install -q "gdtoolkit==4.*" pillow --break-system-packages >/dev/null 2>&1 || pip install -q "gdtoolkit==4.*" pillow
fi

if [ ! -f /usr/share/vulkan/icd.d/lvp_icd.json ] || ! command -v xvfb-run >/dev/null 2>&1; then
	SUDO=""
	if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi
	$SUDO apt-get update -qq >/dev/null
	$SUDO apt-get install -y -qq mesa-vulkan-drivers xvfb libgl1-mesa-dri >/dev/null
fi

"$BIN" --version >/dev/null
echo "GODOT=$BIN"
