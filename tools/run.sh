#!/bin/bash
# Runs Godot on a private copy, so several people can work at once.
#   tools/run.sh <who> test <area|all>
#   tools/run.sh <who> shot res://path.tscn /abs/out.png [frames] [WxH]
#   tools/run.sh <who> check            (imports and prints script errors)
set -u
WHO=$1; CMD=$2; shift 2
ROOT=$(cd "$(dirname "$0")/.." && pwd); C=/home/claude/run/$WHO; mkdir -p "$C"
rsync -a --delete --exclude .godot "$ROOT/game/" "$C/"
timeout 400 godot --headless --path "$C" --import > "$C/../$WHO.import.log" 2>&1
grep -E 'SCRIPT ERROR|Parse Error|ERROR: Failed' -A2 "$C/../$WHO.import.log" | head -40
# bring back import settings, ids and the textures Godot extracts from GLB files
rsync -a --include='*/' --include='*.import' --include='*.uid' --include='/assets/vehicles/*.png' --include='/assets/characters/*.png' --exclude='*' "$C/" "$ROOT/game/" 
case $CMD in
 check) echo "check done";;
 test) timeout 600 godot --headless --fixed-fps 60 --path "$C" res://tests/runner.tscn -- "${1:-all}" 2>&1 | grep -v -E '^Godot Engine|^$';;
 shot) VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json timeout 500 xvfb-run -a -s "-screen 0 1920x1080x24" godot --audio-driver Dummy --path "$C" --resolution "${4:-1280x576}" --fixed-fps 60 res://tools/shot.tscn -- "$1" "$2" "${3:-30}" 2>&1 | grep -E 'SHOT|ERROR|WARN|at:';;
esac
