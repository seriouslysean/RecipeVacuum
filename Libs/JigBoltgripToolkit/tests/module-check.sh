#!/usr/bin/env bash
# Every check a toolkit module runs, shared so the modules cannot drift apart. A module's scripts/check
# exports what its specs read, then runs this from the module's root:
#   exec Libs/JigBoltgripToolkit/tests/module-check.sh
# One line per step with its seconds; a failed step shows its output; the exit is nonzero if any failed.
# The step runner calls each check function by name.
# shellcheck disable=SC2329
# shellcheck source=tests/check-steps.sh
source Libs/JigBoltgripToolkit/tests/check-steps.sh

# The module's own Lua and the kit's files; other embedded libraries are checked by their authors.
ours() {
	git ls-files '*.lua' | grep -v '^Libs/' || true
	echo Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua
	echo Libs/JigBoltgripToolkit/Work.lua
	echo Libs/JigBoltgripToolkit/Share.lua
}

# The classes the module's own code names, each a run of its page and commands as that class. The class given to NewModule
# is the addon's color. The plain run is a warrior.
classes() {
	git ls-files '*.lua' | grep -v '^Libs/\|^tests/' | tr '\n' '\0' | xargs -0 sed -e 's/--.*//' -e '/NewModule(/d' |
		grep -oE '"(DRUID|HUNTER|MAGE|PALADIN|PRIEST|ROGUE|SHAMAN|WARLOCK)"' | tr -d '"' | sort -u
}

syntax() { ours | tr '\n' '\0' | xargs -0 "$luac" -p; }

shell() { git ls-files -z scripts | xargs -0 shellcheck && git ls-files -z scripts | xargs -0 shfmt -d; }
# The client reads Bindings.xml by name, outside the TOC, so no other step parses it.
xml() {
	local files
	files=$(git ls-files '*.xml' | grep -v '^Libs/' || true)
	[[ -z $files ]] && return 0
	# shellcheck disable=SC2086 # one path per word
	xmllint --noout $files
}
# A new module may have no specs yet; its line says so rather than passing quietly.
specs() {
	if compgen -G "tests/*_spec.lua" >/dev/null; then busted --lua="$lua"; else echo "no specs yet"; fi
}

step "syntax (Lua 5.1)" syntax
step "shell (ShellCheck, shfmt)" shell
step "XML well-formed" xml
step "file modes" modes
# Worktrees inside the clone (.claude/worktrees) are other checkouts, checked in their own.
step "luacheck" luacheck . -q --exclude-files '.claude/**'
step "conformance" env -u JBT_CLASS -u JBT_BUILD "$lua" Libs/JigBoltgripToolkit/tests/conformance.lua .
for class in $(classes); do
	step "conformance as a $class" env JBT_CLASS="$class" "$lua" Libs/JigBoltgripToolkit/tests/conformance.lua .
done
# As the packager ships a tag: without the TOC's debug block, at a beta's version and at a release's.
for build in beta release; do
	step "conformance as a $build" env -u JBT_CLASS JBT_BUILD="$build" "$lua" Libs/JigBoltgripToolkit/tests/conformance.lua .
done
step "specs" specs

exit $failed
