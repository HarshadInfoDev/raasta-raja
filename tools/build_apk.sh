#!/bin/bash
# Builds a debug-signed test APK. Usage: tools/build_apk.sh <out.apk>
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd); C=/home/claude/run/apk; mkdir -p "$C"
rsync -a --delete --exclude .godot "$ROOT/game/" "$C/"
godot --headless --path "$C" --import > /home/claude/run/apk.import.log 2>&1 || true
godot --headless --path "$C" --export-debug Android "$1" 2>&1 | grep -E 'ERROR|Unable' || true
ls -la "$1"; apksigner verify "$1" && aapt dump badging "$1" 2>/dev/null | grep -E '^package|targetSdk|native-code'; aapt dump permissions "$1" 2>/dev/null
