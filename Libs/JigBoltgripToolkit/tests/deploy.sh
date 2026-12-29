#!/usr/bin/env bash
# Copies a module's working build into a game for in-game testing, shared so every module copies and labels builds the
# same way on every device. A module's scripts/deploy-deck and scripts/deploy-mac run it from the module's root:
#   exec bash Libs/JigBoltgripToolkit/tests/deploy.sh deck [ssh-host]
#   exec bash Libs/JigBoltgripToolkit/tests/deploy.sh mac
# --release after the target copies the build a release ships instead: the TOC without its debug block, as the packager
# drops it, at a release's version. No development line shows, so take page shots on it (docs/assets.md). --beta copies the
# same files at a beta's version, whose log keeps what a beta's does.
# It runs the module's checks first, copies only what the game loads, and stamps the copied TOC's version (below): the
# corner line shows its first word, the session log all of it (docs/setup.md, "Test copies"). The release
# packager fills the version from the tag instead; the repository's TOC keeps its token.
# The devices are named outside the repository, from the environment or from the file JBT_DECK_CONFIG names (default
# ~/.config/jig-boltgrip-toolkit/deck.env): JBT_DECK_HOST (the Deck's ssh host) and JBT_DECK_ADDONS (its AddOns folder);
# JBT_MAC_ADDONS (this Mac's AddOns folder, default the Forever client's).
set -euo pipefail

target=${1:-}
[[ $target == deck || $target == mac ]] || {
	echo "Name the target: deck or mac." >&2
	exit 2
}
shift
# The level may come before or after deck's host; anything else left over, a second level too, is a mistake, not a host.
level=
args=()
for arg in "$@"; do
	if [[ -z $level && ($arg == --release || $arg == --beta) ]]; then level=${arg#--}; else args+=("$arg"); fi
done
set -- "${args[@]+"${args[@]}"}"
most=0
[[ $target == deck ]] && most=1
if (($# > most)) || [[ ${1:-} == -* ]]; then
	echo "Unknown arguments: $*. Usage: deploy.sh deck|mac [--release|--beta] [ssh-host for deck]." >&2
	exit 2
fi
config=${JBT_DECK_CONFIG:-$HOME/.config/jig-boltgrip-toolkit/deck.env}
# shellcheck source=/dev/null
[[ -f $config ]] && . "$config"
# The addon's name is its TOC's, not the folder's: a worktree's folder has another name.
tocs=(*.toc)
[[ ${#tocs[@]} -eq 1 && -f ${tocs[0]} ]] || {
	echo "Run from a module's root, with one .toc in it." >&2
	exit 2
}
name=${tocs[0]%.toc}
if [[ $target == deck ]]; then
	host=${1:-${JBT_DECK_HOST:-}}
	addons=${JBT_DECK_ADDONS:-}
	[[ -n $host && -n $addons ]] || {
		echo "Set JBT_DECK_HOST and JBT_DECK_ADDONS (docs/setup.md, \"Test copies\")." >&2
		exit 2
	}
else
	addons=${JBT_MAC_ADDONS:-"/Applications/World of Warcraft/_forever_/Interface/AddOns"}
	[[ -d $addons ]] || {
		echo "No AddOns folder at $addons: set JBT_MAC_ADDONS (docs/setup.md, \"Test copies\")." >&2
		exit 2
	}
	# A copy through a link writes into whatever it points at, a checkout's own files (decision 0133).
	[[ -L $addons/$name ]] && {
		echo "$addons/$name is a link to $(readlink "$addons/$name"). Remove the link, then copy again." >&2
		exit 2
	}
fi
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
excludes=(--exclude='.*' --exclude=AGENTS.md --exclude=CLAUDE.md --exclude=HANDOFF.md --exclude=docs --exclude=tests
	--exclude=tools --exclude=scripts --exclude=research_notes --exclude=reports --exclude='Libs/JigBoltgripToolkit/tests')
# The version is what tells the kit the level (Work.lua, LevelOf): a commit is a working build, a number with
# "beta" in it a beta, any other number a release.
edit="s/^## Version: .*/## Version: $stamp/"
if [[ -n $level ]]; then
	[[ $level == beta ]] && stamp="beta-$stamp"
	stamp="0.0.0-$stamp"
	edit="s/^## Version: .*/## Version: $stamp/; /^#@debug@/,/^#@end-debug@/d"
fi
if [[ $target == deck ]]; then
	rsync -a --delete "${excludes[@]}" -e "ssh -o BatchMode=yes -o ConnectTimeout=8" ./ "$host:$addons/$name/"
	ssh -o BatchMode=yes "$host" "sed -i '$edit' \"$addons/$name/$name.toc\""
	echo "deployed $name $stamp to $host"
else
	rsync -a --delete "${excludes[@]}" ./ "$addons/$name/"
	toc="$addons/$name/$name.toc"
	sed "$edit" "$toc" >"$toc.new" && mv "$toc.new" "$toc"
	echo "deployed $name $stamp to $addons"
fi
