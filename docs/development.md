# Development

## Setup

Link the repository into the Forever client, then `/reload` after each change:

```sh
ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/RecipeVacuum"
```

The checks run on PUC Lua 5.1, the client's Lua and CI's; the toolkit's `tools/setup-lua.sh` builds it with CI's busted and luacheck (kit decision 0082). The repository's tools (`tools/*.lua`) run on `luajit` from Homebrew.

## Checks

One script runs every check; the pre-push hook and CI run it too. Turn the hook on once per clone with `git config core.hooksPath .githooks`.

```sh
scripts/check [an old save] [a current save]
```

The steps are the toolkit's shared module check (`Libs/JigBoltgripToolkit/tests/module-check.sh`), one line each with its seconds: Lua 5.1 syntax (Lua 5.1's own `luac -p`), ShellCheck and shfmt on `scripts/check`, that every tracked XML file is well formed, that only scripts carry the execute bit, `luacheck`, the toolkit's conformance check, that every file still compiles with the `--@debug@` blocks removed, then the specs (`busted`, `tests/*_spec.lua`, set up by `.busted`) on the source and on the stripped release build. A failed step shows its output, and any failure fails the run.

- The script passes its inputs to the specs as `RV_OLD_SAVE` and `RV_SAVE`; one spec alone runs with them set, for example `RV_SAVE=tests/fixtures/current.lua busted tests/simulate_spec.lua`.
- The upgrade and simulation specs run on the made-up saved files in `tests/fixtures` (schema 2 and the current schema). A real saved-variables file (`WTF/Account/<account>/SavedVariables/RecipeVacuum.lua`) can be given instead, to try the code on real data; real saves stay out of the repository.
- CI (`.github/workflows/ci.yml`) runs the same script through the toolkit's shared workflow on every pull request and push to `main`.
- `luacheck` reports any global the code reads that is not listed in `.luacheckrc` (`read_globals`), so a misspelled API name fails the check. Add a name there when the code starts using a new one.
- `.editorconfig` sets indentation and line endings for every editor.

## Testing on the Steam Deck

`scripts/deploy-deck` runs the checks, copies the working build to the Deck's AddOns folder over SSH and stamps the copied TOC's version with the copy's commit and second (`a81c4ef@08 <full hash> <UTC time>`, `+` after the short hash when it carries uncommitted work, kept as a snapshot under `refs/deck/` so the hash resolves to the code that ran; kit `docs/standards.md`, "Working build"). The panel title shows the first word, which changes on every copy and reads in a screenshot; the session log line has all of it. No counter is kept: a per-clone counter numbers copies, not code, and needs a ledger. The repository's TOC keeps `@project-version@`; the release packager fills it from the tag. A checkout loaded straight from the repository (the Mac's symlinked AddOns folder) shows "dev".

## Embedded libraries

Vendored copies under `Libs/`, loaded in TOC order; nothing is fetched at packaging time, so a release cannot pick up a different version by itself.

| Library | Version in the file | Upstream |
|---|---|---|
| LibStub | 2 | [Ace3](https://github.com/WoWUIDev/Ace3) |
| CallbackHandler-1.0 | MINOR 8 | Ace3 |
| ChatThrottleLib | 32 | Ace3 (with AceComm-3.0) |
| AceComm-3.0 | MINOR 14 | Ace3 (the toolkit's share sends through it) |
| AceLocale-3.0 | MINOR 6 | Ace3 commit 075bafb (master; newer than the last release tag, r981, so it is the copy that runs) |
| JigBoltgripToolkit-2.0 | the toolkit's `MINOR` (line 11 of the file) | the toolkit repository; change it there, raise MINOR, copy the two files and the shared files of its `tests/` folder, which conformance compares with the toolkit checkout |
| Work.lua | none: it loads into this addon's namespace and sets `ns.toolkit` | the toolkit repository, copied with the core |

The Ace3 copies came from a repository checkout, not a tagged release, and that revision was not recorded; record the release tag at the next update. At run time LibStub uses the highest version of each library among all installed addons, so another addon's newer copy can be the one that runs.

## Working build

Code between `--@debug@` and `--@end-debug@` exists in a checkout. The BigWigs packager strips it, so the release workflow renames the markers first: every tagged build keeps the blocks and is stamped a tester build (kit `docs/standards.md`, "Tester build"). A tester build changes no setting, says where a drop was (`testerFacts`), runs only the watch handlers in `testerWatch` and keeps only the log lines in `testerKeep` (`Troubleshooting.lua`; the kit does both). It runs no tooling that touches the game's navigation, hooks a Blizzard function or times a row: the made item's d-pad watch (`Nav:WatchMadeItem`), the action-blocked hook and the row timing laps check `ns.tester`, which `Troubleshooting.lua` sets after the other files load, so the gamepad path of a tester build is the release's. The kit logs blocked actions and the interface refusal for a tester itself. A checkout build:

- has the development commands `perf`, `scan`, `layout` and `sharetest` (a one-account check of sharing: every reply is built, decoded, merged into a scratch copy and whispered to the same character);
- times its own work all session (unlearned-recipe builds, loot, vendor, trainer and quest reads, tooltips, linking) and writes the table to the saved log at logout or `/reload`, as `PERF` lines in `RecipeVacuumDB.devLog`;
- turns on the game's Lua error display (`scriptErrors`) at load and leaves it on;
- uses a scan from the current game build ahead of the seed.

The working build records the layout by itself, once per session for each view `LayoutViews.lua` and the `LAYOUT_VIEWS` table in `Troubleshooting.lua` name: `choice` (the first-choice cards showing), `empty` (the list drawn with nothing to list), `details` (a recipe chosen, the details filled, every reagent's item data arrived, no menu over them) and `places` (the places menu open). Each is taken a frame after its condition first holds, so anchors have resolved, and never in combat; a view never opened is never recorded. It changes nothing the player sees: the hooks only read the panel's state after its own draws. It runs only where `ns.tester` is false, that is a checkout or a deployed development copy; a tester build (the TOC's `X-Toolkit-Build: tester`, which every tag gets) installs no hook, and a release build has no debug block at all (the checks' "release build compiles" and "specs, release build" drop it; `tests/views_spec.lua` asserts the recorder is absent there). A record is stored in `RecipeVacuumDB.devLayout["view / <name>"]`, so a later session replaces the earlier one: at most four automatic records exist. It writes one log line, `layout recorded view=<name> ms=<t> measures=<n>`, in place of the per-edge lines the typed command traces. The kit's rule that a development tool logs only when its button is pressed has this one exception (kit `docs/standards.md`, "Working build"): a record nobody had to ask for is what lets an edge be compared after the fact. `/recipevacuum layout` takes another on demand, keyed by profession and recipe, every one kept. It measures Blizzard's profession window against our panel so the layout is matched mechanically, never corrected by eye. A view whose record fails three times is left alone for the session and logged once as `layout gave up view= tries=`; combat is waited out and is not a try.

    luajit tools/layout-diff.lua <WTF/Account/<account>/SavedVariables/RecipeVacuum.lua>

prints the newest record of each view under its own heading (a view's name as a second argument prints that one; `--list` names every record) with each measure as Blizzard, ours and the difference in pixels, flagging over 1 px (`<<`) and any text fact that differs. Its `edge` block lists the pieces of each gold border, and its `inner` block gives the border's inner boundary on each side and how far the list, the recipe pane's border and art, the button and the scroll bar stand inside it. It cannot measure art drawn inside a texture (the portrait ring's own edge), a ScrollBox row that is scrolled out of view, or anything that needs a click to appear.

A file must still compile with the marked blocks removed.

## Development commands

They sit in the debug blocks and a checkout build has them; a tagged build, a tester build, has none, because the kit leaves out every command marked `troubleshooting`; `/recipevacuum help` lists them. `/boltgrip log` is the toolkit's, shared by every Boltgrip addon, and only the kit has it. The log is on from the start in a working build: it records where loot, quest rewards, vendor stock and trainer lists come from, and every sharing step, written by the toolkit (lines starting `SHARE`: probes sent and heard, finds asked for, batches sent and received with row counts, merged or rejected), with one chat line when recipes are involved. `/boltgrip log` shows each addon's current run in a window to copy from; `/boltgrip log all` shows the last 20,000 lines of each; `/boltgrip log clear` empties them. The log is written with the saved variables on `/reload` or logout.

## Seeding

`Data/Seed.lua` comes from the game, not from us. For each new game build, before a release:

1. In game on a checkout build, open any profession, run `/recipevacuum scan`, then `/reload`. This reads which recipe each recipe item teaches (`taught`).
2. `luajit tools/seed.lua <WTF/Account/<account>/SavedVariables/RecipeVacuum.lua> Data/Seed.lua`. The script also fetches Blizzard's `ItemSparse` table for the seed's build from wago.tools (needs the network) and writes `learnSkill[recipeID]`, the lowest `RequiredSkillRank` of the recipe items that teach it, and `rankSpell[skillLine][step]` from its `SpellEffect` table (docs/data.md, "Rank spells"). A saved file without a scan keeps `taught` and still refreshes `learnSkill` and `rankSpell`.
3. The script adds new pairs by itself. If a read would remove a pair or change one, it writes nothing and lists the differences; check them in game, then run it again with `--accept`.
4. Commit the file with the release.

A scan cut short loses pairs; the seed header's counts show how many items gave no answer.

The generated header in `Data/Seed.lua` is three lines: the generator, the taught note and the learnSkill note. `learnSkill[recipeID] = rank` is what each recipe's items ask for (docs/data.md, "Required skill"). The table is `taught[recipe itemID] = recipeID`: which recipe each recipe item teaches, as each recipe item's tooltip names it (read by `ns.GetTaughtRecipe` in `Sources.lua`). It is the game's data: nothing in the file comes from players and nothing in it is copied into saved variables. The table only grows unasked.

The file holds IDs only. Names are left out on purpose: they differ by language and change between builds.

## Translations

Every string a player reads is looked up in `Locales/enUS.lua` (AceLocale-3.0; the key is the English text), so the addon can be translated without touching code; English is the default. v0.1.0 ships English only. A language is one more file in `Locales/`, listed in the TOC after `enUS.lua`; translations will be made with Opus against Blizzard's own translated game terms. Working-build lines (watch, log, scan, perf) stay English in the code. Known gap: the drop evidence line joins three counted phrases, so a language with other word order cannot reorder them.

## Known gaps

Recorded from the review of 2026-11-25 (RecipeVacuum 71f5b09..2e8f755); none is fixed until what would make it real happens.

| Gap | Who can reach it today | What would make it worth fixing |
|---|---|---|
| AceComm buffers a multipart message before Recipe Vacuum checks the sender or its size; the 64 KiB expanded limit is checked after decompression | Any player who can send addon messages to our prefixes | A measured memory or frame cost from it, or a report |
| Options card rows on Blizzard's pooled settings list may leave hidden buttons when switching between toolkit pages | Switching between two toolkit addons' pages many times | A measured growth in game |
| Kit calls from versions between MINOR 19 and 29 are not kept | No one: those versions were never released | Not applicable; from the first release the toolkit's core keeps every call under `-2.0` (toolkit standards, "Versions") |
| The "blocked from an action" popup when learning a recipe from the bags (`cairn:h57tf`) | Seen once | It happening again: the log then names the function |
| Ranks are not shared with friends | Everyone | A decision to share them (older versions skip a new row kind, so adding one is safe) |

## Release

Packaging is `.pkgmeta` (BigWigs packager). Repository-only files and folders are excluded from the addon zip there.
