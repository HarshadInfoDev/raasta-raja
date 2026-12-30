#!/bin/bash
# Are the data files in an APK the same as in the project? Godot 4.8 once dropped lists on the way.
#   tools/check_export.sh <file.apk> <imported project copy>
set -eu
APK=$(realpath "$1"); COPY=$(realpath "$2"); HERE=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
(cd "$T" && unzip -q "$APK" 'assets/*')
(cd "$COPY" && find . \( -name "*.tres" -o -name "*.tscn" \) | grep -v "/tests/\|/tools/\|_demo\|test_track" | sed 's#^\./#res://#' | sort) > "$T/list"
for d in "$COPY" "$T/assets"; do
  XDG_DATA_HOME="$T/x" godot --headless --path "$d" -s "$HERE/check_export.gd" -- "$T/$(basename "$d").txt" "$T/list" > /dev/null 2>&1
done
if diff "$T/$(basename "$COPY").txt" "$T/assets.txt" | cut -c1-200 | head -20 | grep .; then echo "DIFFERENT"; exit 1; fi
echo "same: $(wc -l < "$T/list") files, $(wc -l < "$T/assets.txt") values"
