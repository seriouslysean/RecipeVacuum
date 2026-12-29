# Development

## Setup

- Link the repository into the client and `/reload` after each change: `ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/RecipeVacuum"`.
- Run checks on PUC Lua 5.1, built by the toolkit's `tools/setup-lua.sh` (toolkit decision 0082).
- Run repository tools (`tools/*.lua`) on Homebrew's `luajit`.

## Checks

- Run `scripts/check [an old save] [a current save]`: the pre-push hook and CI run the same.
- Turn on the pre-push hook once per clone with `git config core.hooksPath .githooks`, unless the machine's own pre-push hook already runs `scripts/check`.
- The steps are the toolkit's `module-check.sh`: syntax, shell, XML, file modes, luacheck, conformance as each build, and the specs as a working build.
- `scripts/check` then runs the specs as a release (`RV_BUILD=release`).
- The saves reach the specs as `RV_OLD_SAVE` and `RV_SAVE`, and without them the specs use `tests/fixtures`. The old save is one below schema 26, and the current one is from 26 on.
- Keep real saves out of the repository.
- Add a global to `.luacheckrc` when the code first uses it.

## Testing on the Steam Deck

- Run `scripts/deploy-deck` to check and copy the working build to the Deck.
- It stamps the TOC version `<short>@<seconds> <hash> <UTC time>`.
- A `+` marks uncommitted work, kept under `refs/deck/`.
- The code in the bottom-left corner names every working build running, and `/boltgrip builds` prints the list.

## Embedded libraries

- Keep libraries under `Libs/`, loaded in TOC order: nothing is fetched at packaging.
- The Ace3 set is LibStub 2, ChatThrottleLib 32 and AceLocale MINOR 6, from commit 075bafb.
- Record the Ace3 release tag at the next update: these came from a checkout.
- `Libs/JigBoltgripToolkit`: change it in the toolkit, raise `MINOR`, then run the toolkit's `tools/sync-modules.sh`.
- LibStub runs the highest version installed, possibly another addon's copy.

## Working build

- The TOC's version says which log level runs: a tag with `alpha` or `beta` is a beta, any other tag is a release, and a checkout or test copy is a working build (toolkit rules, "Working build").
- Write each log line at the least build that keeps it: `log.release`, `log.beta` or `log.working`.
- Work out nothing for a line the build drops: test `log.WORKING` or `log.BETA` first.
- Only a working build loads `Gather.lua`, `LayoutViews.lua` and `Troubleshooting.lua`: they sit between `#@debug@` and `#@end-debug@` in the TOC, and `.pkgmeta` leaves them out.
- Test for anything those files define before calling it from another file.
- A working build adds `perf`, `scan`, `layout`, `item` and `mockranks`, writes timings at logout, and turns on `scriptErrors`.

### Layout records

- A working build records each named view once a session (`LayoutViews.lua`, `LAYOUT_VIEWS` in `Troubleshooting.lua`): `empty`, `details`, `places`.
- A working build takes a screenshot at each open step of the test page, by the rows given to `PictureWhen` in `Troubleshooting.lua` (toolkit decision 0150). Take a row out when its step passes.
- Records land in `RecipeVacuumDB.devLayout`, and `/recipevacuum layout` takes another on demand, replacing the last for that profession and recipe.
- Compare with `luajit tools/layout-diff.lua <SavedVariables/RecipeVacuum.lua> [view | --list]`: Blizzard, ours and the difference in px, flagged over 1 px.
- It cannot measure art inside a texture or anything that needs a click.

## Development commands

- `/recipevacuum help` lists them, and a beta or a release has none.
- `/boltgrip log` shows this session, `log all` adds the saved ones, and `log clear` empties them. The toolkit keeps the last 20 sessions, up to 2 MB.
- A working build's log records loot, quest, vendor and trainer sources and the toolkit's `share` lines (toolkit `docs/sharing.md`, "Log"), saved at `/reload` or logout.
- Log a vendor, trainer, gossip or auctioneer visit once per NPC a session.
- Log a window's close only when it counted a recipe, waited for one or was not open.
- `mockranks` adds rank sources for the session, over the recorded ones, so the list's rank rows and their details can be checked without a trainer: Expert Cooking and First Aid books with their vendors, Artisan Fishing's quest, and a trainer where the player stands for the open profession's next rank. A second run adds nothing more, and a reload drops them.

## Tools

- `tools/seed.lua`: builds `Data/Seed.lua` ("Seeding").
- `tools/layout-diff.lua`: compares layout records ("Layout records").
- `tools/report.py`: turns a saved file into tables with names removed, from free text only when the save names its characters: `tools/report.py SAVE OUT_DIR LABEL`.

## Seeding

For each new game build, before a release:

1. In a checkout build open any profession, run `/recipevacuum scan`, then `/reload`.
2. Run `luajit tools/seed.lua <SavedVariables/RecipeVacuum.lua> Data/Seed.lua`. It fetches `ItemSparse` (`learnSkill`, `tradable`, `reputation`) and `SpellEffect` (`rankSpell`, `rankTeach`, `placed`) from wago.tools, with `ItemEffect` and `ItemXItemEffect` for `rankTeach` and `placed`, `SkillLineAbility` for `placed`, and `Holidays` and `HolidayNames` for `events`.
3. New pairs are added. A removed or changed pair writes nothing and lists the difference: check it in game, then run with `--accept`.
4. Commit the file with the release.

- `rankSpell`: `SpellEffect` rows with `Effect` 118, skill line in `EffectMiscValue_0`, step in `EffectBasePointsF`. Keep the lower of two IDs.
- `rankTeach`: the spells an item casts whose `SpellEffect` row with `Effect` 36 teaches a rank spell, with that rank spell. They are the rank books' own.
- `learnSkill`: the lowest `RequiredSkillRank` of the items teaching a recipe. Rank 0 means none.
- `tradable`: the items teaching a recipe whose `Bonding` is none, on equip or on use.
- `reputation`: the items teaching a recipe with a `MinFactionID`, with their `MinReputation` (docs/data.md, "Reputation").
- `placed`: the creatures of `SpellEffect` rows with `Effect` 28, where an item casts the spell or a skill line teaches it, itself or through a spell that triggers it.
- `events`: the `Holidays` rows with `CalendarFilterType` 3, a name, and no flag that hides them from the calendar. Each has its name in every language `HolidayNames` has, but for one that reads as the English.
- Seed only game data, by ID.

## Translations

- Look up every player string in `Locales/enUS.lua` (AceLocale, keyed by the English text).
- Add a language as one more file in `Locales/`, listed in the TOC after `enUS.lua`, using Blizzard's own translated terms.
- Keep development lines English.

## Release

- Package with `.pkgmeta` (BigWigs packager), which leaves out the repository-only files.
