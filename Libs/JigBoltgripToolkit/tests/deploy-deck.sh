#!/usr/bin/env bash
# Copies a module's working build to the Steam Deck for in-game testing, shared so every module copies and labels
# builds the same way. A module's scripts/deploy-deck runs it from the module's root:
#   exec Libs/JigBoltgripToolkit/tests/deploy-deck.sh "$@"
# It runs the module's checks first, copies only what the game loads, and stamps the copied TOC's version (below): the
# corner line shows its first word, the session log all of it (docs/rules.md, "Working build"). The release
# packager fills the version from the tag instead; the repository's TOC keeps its token.
#   scripts/deploy-deck [ssh-host]
# The Deck is named outside the repository: JBT_DECK_HOST (its ssh host) and JBT_DECK_ADDONS (its AddOns folder), from the
# environment or from the file JBT_DECK_CONFIG names (default ~/.config/jig-boltgrip-toolkit/deck.env).
set -euo pipefail

config=${JBT_DECK_CONFIG:-$HOME/.config/jig-boltgrip-toolkit/deck.env}
# shellcheck source=/dev/null
[[ -f $config ]] && . "$config"
host=${1:-${JBT_DECK_HOST:-}}
addons=${JBT_DECK_ADDONS:-}
[[ -n $host && -n $addons ]] || {
	echo "Set JBT_DECK_HOST and JBT_DECK_ADDONS (docs/rules.md, \"Working build\")." >&2
	exit 2
}
# The addon's name is its TOC's, not the folder's: a worktree's folder has another name.
tocs=(*.toc)
[[ ${#tocs[@]} -eq 1 && -f ${tocs[0]} ]] || {
	echo "Run from a module's root, with one .toc in it." >&2
	exit 2
}
name=${tocs[0]%.toc}
scripts/check
# The copy names its code by commit, so a log line traces to the code that ran: "a81c4ef@08", or "7bd31fa+@42" when it carries
# uncommitted work. That work is kept as a snapshot commit (parent HEAD, the working tree's files) under refs/deck/, so the
# hash always resolves to the code that ran; an identical tree reuses its snapshot. @SS is the copy's second.
full=$(git rev-parse HEAD)
mark=""
if [ -n "$(git status --porcelain)" ]; then
	index=$(mktemp)
	GIT_INDEX_FILE=$index git read-tree HEAD
	GIT_INDEX_FILE=$index git add -A
	tree=$(GIT_INDEX_FILE=$index git write-tree)
	rm -f "$index"
	full=$(git for-each-ref refs/deck --format='%(objectname) %(tree) %(parent)' | awk -v t="$tree" -v p="$(git rev-parse HEAD)" '$2 == t && $3 == p { print $1; exit }')
	if [ -z "$full" ]; then
		full=$(git commit-tree "$tree" -p HEAD -m "deck snapshot of uncommitted work")
		git update-ref "refs/deck/$full" "$full"
	fi
	mark="+"
fi
second=$(date +%S)
# Two copies in the same second would read alike: the second one gets tenths.
now=$(date +%Y%m%d%H%M%S)
marker="$(git rev-parse --git-dir)/deck-last"
last=$(cat "$marker" 2>/dev/null || true)
if [ "$last" = "$now" ]; then second="$second.$(python3 -c 'import time; print(int(time.time() * 10) % 10)')"; fi
echo "$now" >"$marker"
stamp="$(git rev-parse --short=7 "$full")$mark@$second $full $(date -u +%Y-%m-%dT%H:%M:%SZ)"
rsync -a --delete --exclude='.*' --exclude=AGENTS.md --exclude=CLAUDE.md --exclude=HANDOFF.md --exclude=docs \
	--exclude=tests --exclude=tools --exclude=scripts --exclude=research_notes --exclude=reports \
	--exclude='Libs/JigBoltgripToolkit/tests' -e "ssh -o BatchMode=yes -o ConnectTimeout=8" ./ "$host:$addons/$name/"
ssh -o BatchMode=yes "$host" "sed -i 's/^## Version: .*/## Version: $stamp/' \"$addons/$name/$name.toc\""
echo "deployed $name $stamp to $host"
