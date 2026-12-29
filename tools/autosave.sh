#!/bin/bash
# Saves the working tree to origin/wip/live without touching the index, the branch or any file others are editing.
# Usage: autosave.sh once | loop
R=$(cd "$(dirname "$0")/.." && pwd)
export GIT_INDEX_FILE=/home/claude/run/autosave.index
cd "$R" || exit 1
save() {
	cp .git/index "$GIT_INDEX_FILE"
	git add -A -- . ':!game/.godot' ':!*.apk' ':!*.keystore' ':!*.osm.pbf' 2>/dev/null
	# stop on files GitHub refuses, and on anything that looks like a secret
	big=$(git diff --cached --name-only --diff-filter=AM HEAD | while read -r f; do [ -f "$f" ] && [ "$(stat -c %s "$f")" -gt 95000000 ] && echo "$f"; done)
	[ -n "$big" ] && { echo "$(date +%T) too big, left out: $big"; echo "$big" | xargs -d '\n' git rm -q --cached; }
	if git diff --cached HEAD -- . ':!tools/autosave.sh' | grep -qE '^\+.*(ghp_[A-Za-z0-9]{30}|github_pat_|sk-ant-|BEGIN [A-Z ]*PRIVATE KEY)'; then echo "$(date +%T) STOP: looks like a secret"; return 1; fi
	tree=$(git write-tree) || return 1
	parent=$(cat /home/claude/run/autosave.last 2>/dev/null || git rev-parse HEAD)
	[ "$(git rev-parse "$parent^{tree}")" = "$tree" ] && { echo "$(date +%T) nothing new"; return 0; }
	c=$(git commit-tree "$tree" -p "$parent" -m "WIP snapshot $(TZ=Asia/Kolkata date '+%d %b %Y %H:%M IST'): unfinished, may not run") || return 1
	if git push -q origin "$c:refs/heads/wip/live"; then echo "$c" > /home/claude/run/autosave.last; echo "$(date +%T) saved $c"; else echo "$(date +%T) push failed"; return 1; fi
}
if [ "$1" = loop ]; then while true; do save; sleep 600; done; else save; fi
