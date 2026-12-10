## Toolkit

This is a module of Jig Boltgrip's Toolkit.

- Follow the toolkit's [rules](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/rules.md).
- Meet its [quality bar](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/rules.md#part-4-quality-bar) before a release.
- Add only this module's own rules below.
- Never change `Libs/JigBoltgripToolkit` here. Change it in the toolkit repository.

Check.

- Run `scripts/check` before every push. It runs everything CI runs.
- Turn the hook on once per clone with `git config core.hooksPath .githooks`.
- Never skip the hook.
- Set `git config core.fileMode false` in a clone symlinked into the game's `AddOns` folder.
- Give a new script its bit with `git update-index --chmod=+x`.

Build.

- Find Blizzard's form for a job first, from its source.
- Get a measured reason and the owner's approval before a departure.
- Record a departure in `docs/design.md`, "Departs from Blizzard".
- Check mouse and keyboard and gamepad in game before a release.
- Read saved data and the game's data before stating a game fact or asking for one.
- Put decisions in the toolkit's [docs/decisions](https://github.com/seriouslysean/JigBoltgripToolkit/tree/main/docs/decisions).

Write.

- Write short imperative lines.
- Give each line one idea.
- Use plain, everyday words.
- State the fact. Cut filler, history and inline reasons.
- Never join clauses with a colon or semicolon.
- Keep exact names and numbers.
- Write only what was asked.
- Say why or a measurement in a comment. Never history.

Answer.

- Restate a missed point in one line. Wait for a yes.
- Answer why with the effect seen in game and one example.
- Write the rule the first time a correction costs a round.

Test in game.

- Write steps for one module at a time.
- Give each step one named action.
- Use buttons and menu actions only.
- Ask for no Reload UI or settings change unless it is the test.

Skills are in `~/Developer/JigBoltgripToolkit/.claude/skills/<name>/SKILL.md`.

- Build with `module-build`.
- Review every committed batch, release and Deck copy with `module-review`.
- Debug, profile or measure in game with `module-profile`. Ask one question per run.
- Audit every client update with `client-audit`.
