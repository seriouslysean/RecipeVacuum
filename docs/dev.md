# Development

## Setup

- Link the repository into the client and `/reload` after each change: `ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/RecipeVacuum"`.
- Run checks on PUC Lua 5.1, built by the toolkit's `tools/setup-lua.sh` (kit decision 0082).
- Run repository tools (`tools/*.lua`) on Homebrew's `luajit`.

## Checks

- Run `scripts/check [an old save] [a current save]`: the pre-push hook and CI run the same.
- Turn the hook on once per clone: `git config core.hooksPath .githooks`.
- The steps are the toolkit's `module-check.sh`: syntax, shell, XML, file modes, luacheck, conformance as each build, and the specs as a working build.
- `scripts/check` then runs the specs as a release (`RV_BUILD=release`).
- The saves reach the specs as `RV_OLD_SAVE` and `RV_SAVE`, and without them the specs use `tests/fixtures`. The old save is one below schema 26, and the current one is from 26 on.
- Keep real saves out of the repository.
- Add a global to `.luacheckrc` when the code first uses it.

## Testing on the Steam Deck

- Run `scripts/deploy-deck` to check and copy the working build to the Deck.
- It stamps the TOC version `<short>@<seconds> <hash> <UTC time>`.
- A `+` marks uncommitted work, kept under `refs/deck/`.
- The panel title shows the first word, and a checkout loaded from the repository shows "dev".

## Embedded libraries

- Keep libraries under `Libs/`, loaded in TOC order: nothing is fetched at packaging.
- The Ace3 set is LibStub 2, CallbackHandler MINOR 8, ChatThrottleLib 32, AceComm MINOR 14 and AceLocale MINOR 6, from commit 075bafb.
- Record the Ace3 release tag at the next update: these came from a checkout.
- `Libs/JigBoltgripToolkit`: change it in the toolkit, raise `MINOR`, copy the two files and the shared `tests/` files.
- LibStub runs the highest version installed, possibly another addon's copy.

## Working build

- The TOC's version says which log level runs: a tag with `alpha` or `beta` is a beta, any other tag is a release, and a checkout or test copy is a working build (toolkit rules, "Working build").
- Write each log line at the least build that keeps it: `log.release`, `log.beta` or `log.working`.
- Work out nothing for a line the build drops: test `log.WORKING` or `log.BETA` first.
- Only a working build loads `Troubleshooting.lua` and `LayoutViews.lua`: they sit between `#@debug@` and `#@end-debug@` in the TOC, and `.pkgmeta` leaves them out.
- Test for anything those two files define before calling it from another file.
- A working build adds `perf`, `scan`, `layout`, `item` and `mockranks`, and the kit's `sharetest` and `shareway`, writes timings at logout, and turns on `scriptErrors`.
- `sharetest` builds, checks and whispers every reply to the same character. It merges nothing.
- `shareway` shows how this account sends shared finds, and `shareway group` or `shareway whisper` switches it (kit `docs/sharing.md`, "Group delivery").

### Layout records

- A working build records each named view once a session (`LayoutViews.lua`, `LAYOUT_VIEWS` in `Troubleshooting.lua`): `empty`, `details`, `places`.
- Records land in `RecipeVacuumDB.devLayout`, and `/recipevacuum layout` takes another on demand, replacing the last for that profession and recipe.
- Compare with `luajit tools/layout-diff.lua <SavedVariables/RecipeVacuum.lua> [view | --list]`: Blizzard, ours and the difference in px, flagged over 1 px.
- It cannot measure art inside a texture or anything that needs a click.

## Development commands

- `/recipevacuum help` lists them, and a beta or a release has none.
- `/boltgrip log` shows this session, `log all` adds the saved ones, and `log clear` empties them. The kit keeps the last 20 sessions, up to 2 MB.
- A working build's log records loot, quest, vendor and trainer sources and every sharing step (`share` lines), saved at `/reload` or logout.
- Log a vendor, trainer, gossip or auctioneer visit once per NPC a session.
- Log a window's close only when it counted a recipe, waited for one or was not open.
- `mockranks` adds rank sources for the session, over the recorded ones, so the list's rank rows and their details can be checked without a trainer: Expert Cooking and First Aid books with their vendors, Artisan Fishing's quest, and a trainer where the player stands for the open profession's next rank. A second run adds nothing more, and a reload drops them.

## Tools

- `tools/seed.lua`: builds `Data/Seed.lua` ("Seeding").
- `tools/layout-diff.lua`: compares layout records ("Layout records").
- `tools/report.py`: turns a player's saved file into tables with names removed, from free text only when the save names its characters: `tools/report.py SAVE OUT_DIR LABEL`.

## Seeding

For each new game build, before a release:

1. In a checkout build open any profession, run `/recipevacuum scan`, then `/reload`.
2. Run `luajit tools/seed.lua <SavedVariables/RecipeVacuum.lua> Data/Seed.lua`. It fetches `ItemSparse` (`learnSkill`, `tradable`) and `SpellEffect` (`rankSpell`) from wago.tools.
3. New pairs are added. A removed or changed pair writes nothing and lists the difference: check it in game, then run with `--accept`.
4. Commit the file with the release.

- `rankSpell`: `SpellEffect` rows with `Effect` 118, skill line in `EffectMiscValue_0`, step in `EffectBasePointsF`. Keep the lower of two IDs.
- `learnSkill`: the lowest `RequiredSkillRank` of the items teaching a recipe. Rank 0 means none.
- `tradable`: the items teaching a recipe whose `Bonding` is none, on equip or on use.
- Seed only game data, by ID.

## Translations

- Look up every player string in `Locales/enUS.lua` (AceLocale, keyed by the English text).
- Add a language as one more file in `Locales/`, listed in the TOC after `enUS.lua`, using Blizzard's own translated terms.
- Keep development lines English.

## Release

- Package with `.pkgmeta` (BigWigs packager), which leaves out the repository-only files.
