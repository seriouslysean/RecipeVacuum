# Data

What the saved files hold and what crosses the wire. Each kind of data has one home.

## Layers

- Seed: `Data/Seed.lua` (`ns.seed`), shipped, and made from the game client by `tools/seed.lua` for each game build.
- Options: `RecipeVacuumCharDB`, per character (`ns.options`): `sourceLevel`, `selfFound`, `alertLevel`, `openMap`, `panelClosed`, `listFilters`.
- `panelClosed` is `true` while the player keeps the panel closed; unset is open, so it needs no schema step.
- `listFilters` holds the filter arrow's boxes set away from their default, by key (`List.lua`, `LIST_FILTERS`): `available`, `unavailable`, `learned`, a source kind, `unknown`; unset is every default, so it needs no schema step.
- Found: `RecipeVacuumDB.found`: what this account saw in play.
- Shared: `RecipeVacuumDB.shared`: finds from friends, guild and group.
- Links: `RecipeVacuumDB.itemRecipe`, `recipeItems`: recipe item links the seed lacks, dropped at load once the seed covers them.
- Facts: `RecipeVacuumDB.recipeFacts`: a tooltip cache, rebuilt on a new game build.
- Development tables, from the debug blocks:
  - `devLog`, `devLogRun`, `devLogKind`, `watch`: the toolkit's log, its run's first line, the kind of build that wrote it and whether a run is open; written by the working build and a tester build.
  - `devScan`: `/recipevacuum scan`'s recipe items, laid over the seed for the session; `tools/seed.lua` reads it.
  - `devLayout`: the layout records, one per view (`LayoutViews.lua`) and one per profession and recipe typed (`/recipevacuum layout`), read by `tools/layout-diff.lua`.
  - `devItems`: `/recipevacuum item`'s tooltip lines for an item.
  - The rest are the working build's alone: a tester build has no development commands and records no layout.
- Every `RecipeVacuumDB` key is the account's.
- A character with no saved options starts from `RecipeVacuumDB.newCharacter`, then from the defaults.
- A saved variable that is not a table is replaced by a fresh one that loads as a first run, holding the old value under `setAside` when it is a number, true or false, or a string, cut to the kit's limit (kit `LoadSaved`).
- A save from a newer version is left as it is: the addon runs on empty copies that are not saved or shared.
- The export holds Found only.

## Observations

- Found and Shared share one layout: `recipes[recipeID]` and `items[recipe itemID]`, each a list of observations.
- An observation is `{ kind, one identifying field, faction, seen, build, rev, details }`.
- `trainer`: by `npc`, with details `skill` and `cost`.
- `vendor`: by `npc`, with details `price`, `limited` and `spellID`.
- `quest`: by `quest`, with details `npc` (giver), `finisher`, `giverItem`, `choice` and `map`.
  - A quest with no `npc` takes its faction and its sent place from its `finisher`.
- `drop`: by one of `npc`, `object`, `container` (item ID), `fishing` (map ID), `zone` (map ID, a group roll), `instance` (instance ID, a group roll inside), with details `map`, `x`, `y`, `area` and `count`. Nothing shows `count` yet. It is kept for a drop rate.
- `faction`: the faction of the character who saw it.
- `seen`: server time.
- `rev`: the account's revision counter, in Found only.
- `interface` and `version`: the game's Interface number and the addon's version at the last sighting, in Found only. A find saved before schema 25 has neither until it is seen again.
- Send a find again when a sighting changes it, or is the first under a newer Interface or addon version.
- A later sighting updates details and never deletes.
- A shared observation keeps the time each field was learned (`at`, by field name), so reports merge alike in any order.
- A tie keeps the value that sorts higher. `at` is never sent.

### Reports

- `reports[collection ID]` on a shared observation keeps what each player reported apart: `{ friend, seen, build, version, price, cost }`.
- A player's newer report replaces their older one. An older one is dropped.
- `friend` is whether the sender was on the friends list as a report arrived. Keep it once true.
- A shared find with no `reports` was received before schema 25, and who reported it is unknown.
- Nothing on screen reads them. Never send, export or log them, and leave them out of data built from saves.

### NPCs and objects

- Store each once: `npcs[npcID]` and `objects[objectID]` hold `name` and `positions[mapID] = { x, y, seen }`, and an NPC also its `faction`.
- `unverified` on a position and `factionUnverified` on an NPC mark what another player gave, or may have in an old save.
- Show what is unverified and never send it.
- A reading here replaces it and clears the mark. A peer's newer position or faction replaces it and keeps the mark.
- `factionSeen` on an NPC: the time of the peer's sighting its faction came with. At equal times the higher value wins.
- Never hide a find this faction's own character made because of a peer's faction for its NPC.
- Send a find again when its NPC's place or faction is first read here. A later reading a step away sends nothing.
- Save an NPC only when a source names it.
- `reads[filter]` on a vendor: `{ seen, build, version }` of the last visit that read every row of its window under that filter (`GetMerchantFilter`). A recipe of that vendor last seen before it was not listed.
- A filter can hide stock. Take a recipe as out of stock only from a read whose filter hides none.
- `missed` on an own vendor source: the time of the last such read without it, kept once it is seen again. It tells stock that comes and goes.
- All local, never sent.
- A name is this client's own reading, saved with the `locale` it was read in, and never crosses between players.
- A name with no `locale` counts as read here.
- `fight`: `"held"` for an encounter's name saved but not shown, `"shown"` once the creature's lookups end with no name.
- `ns.NameStanding` gives `own`, `held`, `fallback`, `other_locale` or `none`.
- Show a name only when it is `own` or `fallback` (`ns.NameShown`).
- A name read here replaces a fallback and clears `fight`. A fallback never replaces a name read here.

## Recipe items

- A recipe item links to its recipe by ID, from the seed (`ns.seed.taught[itemID]`), a scan this session (`ns.scanned`), or the item's tooltip, and only the tooltip's link is saved.
- `pendingItems[itemID]` holds a recipe item whose data has not loaded.

## Facts

- `recipeFacts` keeps what tooltips say for one game build, stamped with the build.
- `faction[recipeID]`: `"Alliance"`, `"Horde"` or `false`.
- `spec[recipeID]`: `true` when the made item needs a specialization, and such recipes are read again each session.

## Come across

- `RecipeVacuumDB.met.recipes[recipeID]` and `met.items[recipe itemID]` hold a level for each recipe seen without its source.
- Keep nothing else: not who, not which channel, not when.
- A nearer level, the lower number, replaces a farther one.
- `met` is local: never sent.

## Characters

- A character's number keys `unsourcedKnown` and `learnedReads`; finds and sightings keep no character.
- The number is the kit's `Character`, kept in `RecipeVacuumCharDB.character`, and the account keeps only the count (`characters`).
- `RecipeVacuum.lua`, the file a player sends, holds no character GUID, and a spec fails if one is saved.
- The number is never sent or exported: a shared row carries only `WireRow`'s fields (`Finds.lua`), and an export the same with place and finder unpacked.

## Finder

- A find records who found it first as what they were, never who: class and race IDs, level, and each profession's skill line and rank (the kit's `CharacterFacts`).
- Saved as `finderClass`, `finderRace`, `finderLevel` and `finderSkills` (`164:210,185:75`), and the first three are sent as one number, `w`. The professions are not sent: they took most of each message and nothing reads them.
- Set when the source is first recorded, and merged whole: a newer peer sighting replaces all four.

## Ranks

- `ranks[skill line][cap]`: a rank and its sources (trainer, book or quest), the cap it raises from; a trainer's rank whose spell the seed names is kept on the seed's line at its band's cap; `spell`, and from a trainer offering it `level` (above 1) and `skill` (above 0), what it requires. Saves without them read as unknown.
- Kept per account and never sent.

## Trainer spells

- `RecipeVacuumDB.trainerSpells[npcID][service name] = spellID`: the spell a service teaches, from its tooltip.
- Kept account-wide as a cache, not a source. Nothing clears it.
- The name is only the key, in the client's language.

## Learned reads

- `RecipeVacuumDB.learnedReads[npcID] = { line = skill line, revs = { [character number] = n } }`: a trainer whose learned services were read to the end.
- `RecipeVacuumDB.unsourcedKnown[character number][skill line] = { rev = n, ids = { [recipeID] = true } }`: known recipes with no trainer source.
- Read a finished trainer again for a character only when that character's `rev` for the skill line is above its entry in `revs`.
- Both are local, never sent.

## Auctioneers

- `auctioneers[npcID]` holds each auction house the player opened: `faction`, the game's reading or `false` when it gives none, then `map`, `x`, `y`, `area` and `seen`.
- They stay on this account and are never sent (`cairn:y6259`).
- Only one whose `faction` is not the player's names a town on the other faction's recipes.

## Sharing

- Send hidden addon messages only.
- The transport is the toolkit's share ([docs/sharing.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/sharing.md)).
- This addon supplies the row shape in `Finds.lua`.
- Prefixes `RecipeVacuum2g` and `RecipeVacuum2gD`: protocol 2, then the kit's transport version `g`, so no release before it hears them. `RecipeVacuum2gT` carries only the working build's share test (`/recipevacuum sharetest`), a whisper to yourself.
- Saved in `exchange`:
  - `id`, `revision`: the collection and its newest revision.
  - `received`, `receivedGeneration`: each peer's cursor and the generation it was taken under.
  - `generation`: this session's, 16 characters; `exposed` once a message carried it.
  - `ledger`: earlier sessions' generations peers heard, each with its tip, at most 4096.
  - `reread`: `1` once a cursor saved before it was emptied.
  - `delivery`: `"group"` only where a working build switched it (`shareway`).

1. A probe (collection ID, generation, revision) goes out on joining a guild or group, reconnecting, and a friend coming online.
2. A peer that is behind whispers a request for everything after its revision.
3. The owner replies with one message of at most 255 bytes, the most rows that fit (64 at most), and the receiver asks again, up to 64 replies.
4. The rest follows at the next probe (toolkit decision 0087).

### Received rows

- Parse and check field by field, and never run a row as code: `loadstring` would let any sender run code in the receiver's game.
- Drop a row that fails alone, skip a batch that cannot be read, and move the cursor past either.
- A field that must be absent is absent only as nil: `false` is refused.
- Rows carry IDs, no names: each client reads names itself.
- Builds 0.1.0-beta.1 to beta.3 send `nm` and `on` (names), which are checked, then unused.
- A drop row whose only source is `di` is refused by 0.1.0-beta.3 and earlier, which keep the rest of the batch.

### Wire keys

| Key | Field |
|---|---|
| `k`, `r`, `i` | kind, recipe, item |
| `n`, `o`, `ci`, `fi`, `z`, `q` | source: npc, object, container, fishing zone, roll zone, quest |
| `nf` | NPC faction |
| `m`, `h` | place: the map, and `x` and `y` in thousandths as one number, `x * 10000 + y` |
| `a` | drops only: subzone area ID |
| `di` | drops only: instance ID (the source itself when the row has no other) |
| `cn` | drops only: times seen |
| `f`, `s`, `b`, `v` | faction, seen, build, addon version |
| `sk`, `c`, `p`, `l`, `sp`, `ch`, `fn`, `gi` | details |
| `w` | finder ("Finder"): `class * 1000000 + race * 1000 + level` |
| `x`, `y`, `wc`, `wr`, `wl`, `wp` | place and finder as builds to 0.1.0-beta.7 send them: read, never sent |

### Limits and privacy

- A recipe keeps at most 64 shared sources (`MAX_SHARED_SOURCES`), and a new one past that is dropped and logged (`sources capped`).
- Why: a peer's rows cannot be checked against the game (toolkit decision 0087), and the most on one recipe in own finds was 8 (Mac save, 2026-11-27).
- Shared beyond what the game shows: one collection ID per account, so peers running the addon can tell two characters are one player.
- A peer's save links that ID to what the account found, where and when ("Reports").
- A drop or fishing find carries where the player stood and when.
- Own finds are always sent and friends' always taken in. The level sets what shows (kit decision 0126).
- Not sent: `reports`, a vendor's `reads`, `missed`, `interface`, `met`, ranks, trainer spells, learned reads, names.

## Schema

- `RecipeVacuumDB.schema` is the saved layout's version, and `RecipeVacuumCharDB.schema` follows it.
- `Core.lua` runs the migrations in order.

| Schema | Change |
|---|---|
| 2, 3 | Sources split into found and shared layers; NPCs stored once |
| 4 | Name-keyed trainer entries dropped |
| 5 | NPCs and objects no source names removed |
| 6 | Recipe item links made again from the tooltip's ID |
| 7 | Full Color Source Icons option removed |
| 8 | Two source modes become three levels (`sourceLevel`) |
| 9 | Nothing |
| 10 | Trainer rank records dropped, to be recorded with the skill-step check |
| 11 | Options of the old recipe-list rows and `levelTipSeen` removed |
| 12 | `panelStep` removed |
| 13 | `trainerSpells` added |
| 14 | `learnedReads` and `unsourcedKnown` added |
| 15 | Options move to `RecipeVacuumCharDB`; the account's values kept as `newCharacter` |
| 16 | Per-character data keyed by number, not GUID; `unsourcedKnown`, `learnedReads`, `metBy` emptied, `by` dropped |
| 17 | Unmarked finds and sightings get `0` (removed by 22) |
| 18 | Nothing |
| 19 | Every peer's cursor (`exchange.received`) emptied, so each is asked again from the start |
| 20 | Names a peer sent dropped; a name is this client's own reading from here on |
| 21 | Rank records whose spell the seed names moved to its line and band, merged with the record there; book and quest credits at cap 0 dropped |
| 22 | `by` on finds and `metBy` removed, and the map on a peer's trainer and vendor rows; a character's `fromBefore` is removed as its own table comes up to 22 |
| 23 | `announceNewFinds` folded into `alertLevel`: alerts turned off become `ns.ALERT.OFF`, in `newCharacter` and in each character's table as it comes up to 23 |
| 24 | Positions without the time of an own find, and factions of NPCs a peer's row names, marked unverified |
| 25 | Every peer's cursor emptied again, so finds already held get their `reports` |
| 26 | `learnedReads` emptied, so every trainer is read once more for a known rank |
| 27 | `auctioneers` added: the auction houses this player opened, kept on this account only |
| 28 | Nothing: a working build's step, taken up by 29 |
| 29 | `levelPicked` removed and every character moves to Friends as its own table comes up to 29; the account's `newCharacter.sourceLevel` removed |
