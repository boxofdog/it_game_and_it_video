#!/usr/bin/env bash
# Live check (the live-check skill): run the game on a virtual screen of the
# given size, grab what the screen really shows and check the game's pixels
# are even blocks. Needs xvfb-run, ImageMagick and Python's Pillow.
#   tools/capture/live_check.sh 2560x1440 [out.png]
set -eu
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
size=$1 out=${2:-reports/live_${1}.png}
mkdir -p "$(dirname "$out")"
line=$(xvfb-run -a -s "-screen 0 ${size}x24" "$GODOT" --path . --rendering-driver opengl3 --resolution "$size" \
	-s res://tools/capture/screen_grab.gd -- "$(realpath -m "$out")" 2>&1 | grep "pixel size")
echo "$line"
python3 tools/capture/pixel_runs.py "$out" "$(echo "$line" | awk '{print $3}' | tr -d ,)"
