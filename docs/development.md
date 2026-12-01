# Development

## Setup

Link the repository into the Forever client; `/reload` after each change:

```sh
ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/RecipeVacuum"
```

- Checks run on PUC Lua 5.1: the client's Lua and CI's.
- The toolkit's `tools/setup-lua.sh` builds it with CI's busted and luacheck (kit decision 0082).
- Repository tools (`tools/*.lua`) run on Homebrew's `luajit`.

## Checks

```sh
scripts/check [an old save] [a current save]
```

- One script runs every check; the pre-push hook and CI run it too.
- Turn the hook on once per clone: `git config core.hooksPath .githooks`.
- The steps are the toolkit's shared module check (`Libs/JigBoltgripToolkit/tests/module-check.sh`), one line each with its seconds.
- A failed step shows its output; any failure fails the run.

| Step | What |
|---|---|
| syntax | Lua 5.1's own `luac -p` |
| shell | ShellCheck and shfmt on `scripts/check` |
| XML | every tracked XML file well formed |
| file modes | only scripts carry the execute bit |
| luacheck | `luacheck` |
| conformance | the toolkit's conformance check |
| release build compiles | every file compiles with the `--@debug@` blocks removed |
| specs | `busted`, `tests/*_spec.lua`, set up by `.busted` |
| specs, release build | the same on the stripped build |

- The script passes its inputs to the specs as `RV_OLD_SAVE` and `RV_SAVE`.
- Run one spec with them set: `RV_SAVE=tests/fixtures/current.lua busted tests/simulate_spec.lua`.
- The upgrade and simulation specs default to made-up saves in `tests/fixtures` (schema 2 and current).
- Give a real save (`WTF/Account/<account>/SavedVariables/RecipeVacuum.lua`) to try real data; keep real saves out of the repository.
- CI (`.github/workflows/ci.yml`) runs the same script through the toolkit's shared workflow on every pull request and push to `main`.
- `luacheck` fails on any global not in `.luacheckrc` (`read_globals`), so a misspelled API fails. Add a name there when the code first uses it.
- `.editorconfig` sets indentation and line endings.

## Testing on the Steam Deck

- `scripts/deploy-deck` runs the checks and copies the working build to the Deck's AddOns folder over SSH.
- It stamps the copied TOC's version: `a81c4ef@08 <full hash> <UTC time>` (kit `docs/standards.md`, "Working build").
- `+` after the short hash marks uncommitted work; a snapshot under `refs/deck/` keeps the hash resolvable to the code that ran.
- The panel title shows the first word: it changes every copy and reads in a screenshot. The session log line has all of it.
- No copy counter: it would number copies, not code, and need a ledger.
- The repository's TOC keeps `@project-version@`; the release packager fills it from the tag.
- A checkout loaded straight from the repository (the Mac's symlinked AddOns folder) shows "dev".

## Embedded libraries

Vendored under `Libs/`, loaded in TOC order. Nothing is fetched at packaging, so a release cannot change a version by itself.

| Library | Version in the file | Upstream |
|---|---|---|
| LibStub | 2 | [Ace3](https://github.com/WoWUIDev/Ace3) |
| CallbackHandler-1.0 | MINOR 8 | Ace3 |
| ChatThrottleLib | 32 | Ace3 (with AceComm-3.0) |
| AceComm-3.0 | MINOR 14 | Ace3 (the toolkit's share sends through it) |
| AceLocale-3.0 | MINOR 6 | Ace3 commit 075bafb (master; newer than the last release tag, r981, so it is the copy that runs) |
| JigBoltgripToolkit-2.0 | the toolkit's `MINOR` (line 11 of the file) | the toolkit repository; change it there, raise MINOR, copy the two files and the shared files of its `tests/` folder, which conformance compares with the toolkit checkout |
| Work.lua | none: it loads into this addon's namespace and sets `ns.toolkit` | the toolkit repository, copied with the core |

- The Ace3 copies came from a checkout, not a tagged release; the revision is unrecorded. Record the release tag at the next update.
- At run time LibStub uses the highest version among all installed addons, so another addon's newer copy may be the one that runs.

## Working build

- Code between `--@debug@` and `--@end-debug@` exists in a checkout.
- The BigWigs packager strips it, so the release workflow renames the markers first.
- Every tagged build keeps the blocks and is stamped a tester build (kit `docs/standards.md`, "Tester build").
- A file must still compile with the marked blocks removed.

### Tester build

- Changes no setting.
- Says where a drop was (`testerFacts`).
- Runs only the watch handlers in `testerWatch`; keeps only the log lines in `testerKeep` (`Troubleshooting.lua`; the kit does both).
- Runs no tooling that touches the game's navigation, hooks a Blizzard function or times a row, so its gamepad path is the release's.
- Those tools check `ns.tester`, set by `Troubleshooting.lua` after the other files load: the made item's d-pad watch (`Nav:WatchMadeItem`), the action-blocked hook, the row timing laps.
- The kit logs blocked actions and the interface refusal for a tester itself.

### Checkout build

- Has the development commands `perf`, `scan`, `layout` and `sharetest`.
- `sharetest`: a one-account sharing check; every reply is built, decoded, merged into a scratch copy and whispered to the same character.
- Times its own work all session (unlearned-recipe builds, loot, vendor, trainer and quest reads, tooltips, linking).
- Writes that table as `PERF` lines to `RecipeVacuumDB.devLog` at logout or `/reload`.
- Turns on the game's Lua error display (`scriptErrors`) at load and leaves it on.
- Uses a scan from the current game build ahead of the seed.

### Layout records

- Records each view once per session by itself; `LayoutViews.lua` and `LAYOUT_VIEWS` in `Troubleshooting.lua` name the views.

| View | Condition |
|---|---|
| `choice` | the first-choice cards showing |
| `empty` | the list drawn with nothing to list |
| `details` | a recipe chosen, details filled, every reagent's item data arrived, no menu over them |
| `places` | the places menu open |

- Taken a frame after its condition first holds, so anchors have resolved; never in combat.
- A view never opened is never recorded.
- Changes nothing the player sees: the hooks only read the panel's state after its own draws.
- Runs only where `ns.tester` is false: a checkout or a deployed development copy.
- A tester build (TOC `X-Toolkit-Build: tester`, every tag) installs no hook.
- A release build has no debug block; "release build compiles" and "specs, release build" drop it; `tests/views_spec.lua` asserts the recorder is absent there.
- Stored in `RecipeVacuumDB.devLayout["view / <name>"]`; a later session replaces it, so at most four automatic records exist.
- Logs one line, `layout recorded view=<name> ms=<t> measures=<n>`, in place of the typed command's per-edge lines.
- The one exception to the kit's "log only when its button is pressed" (kit `docs/standards.md`, "Working build"): an unasked record lets an edge be compared after the fact.
- `/recipevacuum layout` takes another on demand, keyed by profession and recipe; every one is kept.
- Purpose: match the layout to Blizzard's profession window mechanically, never by eye.
- A view whose record fails three times is left for the session, logged once as `layout gave up view= tries=`. Combat is waited out, not a try.

```sh
luajit tools/layout-diff.lua <WTF/Account/<account>/SavedVariables/RecipeVacuum.lua>
```

- Prints the newest record of each view under its own heading; a view's name as a second argument prints that one; `--list` names every record.
- Each measure: Blizzard, ours, the difference in px; flags over 1 px (`<<`) and any differing text fact.
- `edge` block: the pieces of each gold border.
- `inner` block: the border's inner boundary per side, and how far the list, the recipe pane's border and art, the button and the scroll bar stand inside it.
- Cannot measure: art drawn inside a texture (the portrait ring's own edge), a ScrollBox row scrolled out of view, anything that needs a click to appear.

## Development commands

- They sit in the debug blocks; a checkout build has them.
- A tagged (tester) build has none: the kit leaves out every command marked `troubleshooting`.
- `/recipevacuum help` lists them.
- `/boltgrip log` is the kit's, shared by every Boltgrip addon.
- The log is on from the start in a working build. It records where loot, quest rewards, vendor stock and trainer lists come from.
- It records every sharing step, written by the toolkit as `SHARE` lines: probes sent and heard, finds asked for, batches sent and received with row counts, merged or rejected; one chat line when recipes are involved.
- `/boltgrip log`: each addon's current run in a copy window. `/boltgrip log all`: the last 20,000 lines of each. `/boltgrip log clear`: empties them.
- The log is written with the saved variables on `/reload` or logout.

## Seeding

`Data/Seed.lua` comes from the game, not from us. For each new game build, before a release:

1. In game on a checkout build, open any profession, run `/recipevacuum scan`, then `/reload`. This reads which recipe each recipe item teaches (`taught`).
2. Run `luajit tools/seed.lua <WTF/Account/<account>/SavedVariables/RecipeVacuum.lua> Data/Seed.lua`. It fetches the build's `ItemSparse` table from wago.tools (needs the network) for `learnSkill[recipeID]`, and its `SpellEffect` table for `rankSpell[skillLine][step]` (docs/data.md, "Rank spells"). A save without a scan keeps `taught` and still refreshes `learnSkill` and `rankSpell`.
3. New pairs are added by themselves. A read that would remove or change a pair writes nothing and lists the differences: check them in game, then run again with `--accept`.
4. Commit the file with the release.

- A scan cut short loses pairs; the seed header's counts show how many items gave no answer.
- The generated header is three lines: the generator, the taught note, the learnSkill note.
- `taught[recipe itemID] = recipeID`: which recipe each recipe item's tooltip names (read by `ns.GetTaughtRecipe` in `Sources.lua`).
- `learnSkill[recipeID] = rank`: the lowest `RequiredSkillRank` of the recipe items that teach it (docs/data.md, "Required skill").
- Game data only: nothing comes from players; nothing is copied into saved variables.
- The table only grows unasked.
- IDs only: names differ by language and change between builds.

## Translations

- Every player string is looked up in `Locales/enUS.lua` (AceLocale-3.0, keyed by the English text); English is the default.
- v0.1.0 ships English only.
- A language is one more file in `Locales/`, listed in the TOC after `enUS.lua`.
- Make translations with Opus against Blizzard's own translated game terms.
- Working-build lines (watch, log, scan, perf) stay English in the code.
- Known gap: the drop evidence line joins three counted phrases, so a language with another word order cannot reorder them.

## Known gaps

From the review of RecipeVacuum 71f5b09..2e8f755 (2026-11-25); none is fixed until what would make it real happens.

| Gap | Who can reach it today | What would make it worth fixing |
|---|---|---|
| AceComm buffers a multipart message before Recipe Vacuum checks the sender or its size; the 64 KiB expanded limit is checked after decompression | Any player who can send addon messages to our prefixes | A measured memory or frame cost from it, or a report |
| Options card rows on Blizzard's pooled settings list may leave hidden buttons when switching between toolkit pages | Switching between two toolkit addons' pages many times | A measured growth in game |
| Kit calls from versions between MINOR 19 and 29 are not kept | No one: those versions were never released | Not applicable; from the first release the toolkit's core keeps every call under `-2.0` (toolkit standards, "Versions") |
| The "blocked from an action" popup when learning a recipe from the bags (`cairn:h57tf`) | Seen once | It happening again: the log then names the function |
| Ranks are not shared with friends | Everyone | A decision to share them (older versions skip a new row kind, so adding one is safe) |

## Release

- Packaging is `.pkgmeta` (BigWigs packager).
- Repository-only files and folders are excluded from the addon zip there.
