## Toolkit

A module of Jig Boltgrip's Toolkit. Every module follows the toolkit's shared [standards](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/standards.md) and meets its [quality bar](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/quality-bar.md) before a release; this file adds only what is specific to this module. `Libs/JigBoltgripToolkit` is the toolkit's own file: change it in the toolkit repository, never here.

- `scripts/check` runs everything CI runs. Turn on the pre-push hook once per clone with `git config core.hooksPath .githooks`, and never skip it. A clone symlinked into the game's `AddOns` folder also sets `git config core.fileMode false`; a new script gets its execute bit with `git update-index --chmod=+x`.
- Find Blizzard's form for a job first, from its source; a departure needs a measured reason, the owner's approval and an entry in the module's `docs/client-notes.md`, "Departs from Blizzard".
- Mouse and keyboard and gamepad are both first-class: nothing releases until both are checked in game.
- Comments say why, never history; measurements go in `docs/`, decisions in the toolkit's [docs/decisions](https://github.com/seriouslysean/JigBoltgripToolkit/tree/main/docs/decisions).
- Review each committed batch and each release or Deck copy with the toolkit's `module-review` skill (`~/Developer/JigBoltgripToolkit/.claude/skills/module-review/SKILL.md`).
