# Data

What the saved files hold and what crosses the wire. Each kind of data has one home.

## Layers

- Seed: `Data/Seed.lua` (`ns.seed`), shipped, and made from the game client by `tools/seed.lua` for each game build.
- Options: `RecipeVacuumDB`, for the whole account: `sourceLevel`, `selfFound`, `alertLevel`, `openMap`.
  - A character with "Character Specific Settings" on (`characterSettings`) keeps its own in `RecipeVacuumCharDB.settings`.
  - Read and write them through `ns.options`, which goes to the set in use, never through `ns.db`.
- Panel state: `RecipeVacuumCharDB`, per character (`ns.character`): `panelClosed`, `listFilters`.
- `panelClosed` is `true` while the player keeps the panel closed; unset is open, so it needs no schema step.
- `listFilters` holds the filter arrow's boxes set away from their default, by key (`List.lua`, `LIST_FILTERS`): `available`, `unavailable`, `learned`, a source kind, `unknown`; unset is every default, so it needs no schema step.
- Found: `RecipeVacuumDB.found`: what this account saw in play.
- Shared: `ns.db.shared`: finds from friends, guild and group.
  - Make it again at each login from the texts they came in, which the toolkit saves in `exchange`.
  - Drop it at logout, so the save holds friends' finds once.
- Links: `RecipeVacuumDB.itemRecipe`, `recipeItems`: recipe item links the seed lacks, dropped at load once the seed covers them.
- Facts: `RecipeVacuumDB.recipeFacts`: a tooltip cache, read again on a new game build.
- Log: `RecipeVacuumDB.log`, one text a session, and `logLevel`, the kind of build that wrote it. Every build keeps one (toolkit rules, "Working build").
- Development tables, written by the working build alone:
  - `devFinds`: what only building the addon needs of a visit ("Gathered").
  - `devScan`: `/recipevacuum scan`'s recipe items, laid over the seed for the session. `tools/seed.lua` reads them. Also `faction` and `spec` by recipe, for the professions scanned, with the `locale` the specialization's line is in. A recipe the client did not answer is left out.
  - `devLayout`: the layout records, one per view (`LayoutViews.lua`) and one per profession and recipe typed (`/recipevacuum layout`), read by `tools/layout-diff.lua`.
  - `devItems`: `/recipevacuum item`'s tooltip lines for an item.
- Every `RecipeVacuumDB` key is the account's.
- A new character uses the account's options, and its own panel open and unfiltered.
- A saved variable that is not a table, or whose schema is below 26, starts fresh as a first run does. The account and the character are judged apart (toolkit `LoadSaved`).
- A save from a newer version is left as it is: the addon runs on empty copies that are not saved or shared.
- The export holds Found only, with what a working build gathered of it.

## Observations

- Found and Shared share one layout: `recipes[recipeID]` and `items[recipe itemID]`, each a list of observations.
- An observation is `{ kind, one identifying field, faction, seen, rev, details }`.
- A shared one holds only what a friend is told ("Sharing"). It has no time.
- `trainer`: by `npc`, with the detail `skill`.
- `vendor`: by `npc`. `limited`: whether the vendor held a set number of it when last seen, never sent.
- `quest`: by `quest`, with details `npc` (giver), `finisher` and `map`.
  - A quest with no `npc` takes its faction and its sent place from its `finisher`.
- `drop`: by one of `npc`, `object`, `container` (item ID), `fishing` (map ID), `zone` (map ID, a group roll), `instance` (instance ID, a group roll inside), with details `map`, `x`, `y` and `area`.
- `faction`: the faction of the first character who saw it. A shared find has it only when the finder read no faction of the NPC.
- `seen`: server time.
- `rev`: the number friends know the find by, in Found only.
- Send a find again only when a sighting changes what friends are told of it ("When a find is sent").
- A later sighting updates details and never deletes.

### NPCs and objects

- Store each once: `npcs[npcID]` and `objects[objectID]` hold `name` and `positions[mapID] = { x, y, seen }`, and an NPC also its `faction`.
- An NPC's `event` is the ID of the seasonal event a vendor comes with (docs/design.md, "Event vendors"), or `false` once met with none on or near. Unset is not known.
- `unverified` on a position, and `factionUnverified` and `eventUnverified` on an NPC, mark what another player gave.
- Show what is unverified and never send it.
- A reading here replaces it and clears the mark. What a friend says later replaces it and keeps the mark.
- Drop it at logout (`ns.DropTold`), with each NPC and object that only friends told of. One stays when an own find or rank names it, or when it has a name.
- Never hide a find this faction's own character made because of a peer's faction for its NPC.
- Send a find again when its NPC's place or faction is first read here. A later reading a step away sends nothing.
- Save an NPC only when a source names it.
- A name is this client's own reading, saved with the `locale` it was read in, and never crosses between players.
- A name with no `locale` counts as read here.
- `fight`: `"held"` for an encounter's name saved but not shown, `"shown"` once the creature's lookups end with no name.
- `ns.NameStanding` gives `own`, `held`, `fallback`, `other_locale` or `none`.
- Show a name only when it is `own` or `fallback` (`ns.NameShown`).
- A name read here replaces a fallback and clears `fight`. A fallback never replaces a name read here.

## Gathered

- `RecipeVacuumDB.devFinds` holds what only building the addon needs, apart from the finds (`Gather.lua`).
- Only a working build writes it. A player's save has none of it.
- Nothing here is shown or sent. An export from a working build adds some of it ("Export").
- `sources[source][recipe or recipe item]`: what the last sighting of an own find read.
  - The key names the source as `ns.FindSource` tells it apart: kind, field and ID, and a drop's map, area and instance.
  - `cost` at a trainer, `price` and `stock` at a vendor, `choice` at a quest. `stock` is the number left, -1 for no limit.
  - `count`: the loot windows and rolls a drop was seen in.
  - `missed`: the time of the last whole read of the vendor without it, kept once it is seen again. It tells stock that comes and goes.
  - `build`, `interface` and `version`: the game's build and Interface number and the addon's version at that sighting.
  - `finderClass`, `finderRace`, `finderLevel` and `finderSkills` (`164:210,185:75`): who found it first, as what they were, never who.
- `reads[npcID][filter]`: `{ seen, build, version }` of the last visit that read every row of a vendor's window under that filter (`GetMerchantFilter`).
  - A filter can hide stock. Take a recipe as out of stock only from a read whose filter hides none.
- `base.items[itemID][build]` and `base.recipes[recipeID][build]`: the highest price seen on that game build. A reputation discount only lowers it. A trainer's cost from before schema 32 is in `sources` alone, as its build is not certain.
- `required[spellID]`: the `skill` a trainer asks for a recipe or a rank, and a rank's `level`.
- `looted[npcID]`: `bodies` looted of a creature known to drop a recipe, and `held[itemID]`, how many of them held it.
  - A body opened twice counts once a session.
  - The window that first showed the creature drops one is left out.
  - A body with no loot opens no window, so a rate from these reads high.

## Recipe items

- A recipe item links to its recipe by ID, from the seed (`ns.seed.taught[itemID]`), a scan this session (`ns.scanned`), or the item's tooltip, and only the tooltip's link is saved.
- The way back, from a recipe to its items, is made as the saves load, behind the loading screen. It takes 2.2 to 2.7 ms (Deck, 71619), which a session's first new source paid in play.
- `pendingItems[itemID]` holds a recipe item whose data has not loaded.

## Reputation

- `ns.seed.reputation[itemID]`: the faction's ID times 10, plus the standing a recipe item asks for, 1 Hated to 8 Exalted as `C_Reputation` counts it.
- Add 1 to the client table's standing, which counts from 0. Timbermaw Hold's 13484 holds 4 and asks for Friendly, Argent Dawn's 13482 holds 5 and asks for Honored (71091).
- Seed no character level: no item that asks for a profession skill asks for one above 1 (71091 and 71619).
- Save nothing: read the character's standing when it is needed.

## Facts

- `recipeFacts` keeps what tooltips say for one game build, stamped with the build.
- `faction[recipeID]`: `"Alliance"`, `"Horde"` or `false`.
- `again[recipeID]`: a recipe whose facts are from an older build, `true` when its specialization is read too. Read them again 5 s after login, 4 a frame, out of combat. It goes once none is left.
- `spec[recipeID]`: `true` when the made item needs a specialization, and such recipes are read again each session.

## Come across

- `RecipeVacuumDB.met.recipes[recipeID]` and `met.items[recipe itemID]` hold a level for each recipe seen without its source.
- Keep nothing else: not who, not which channel, not when.
- A nearer level, the lower number, replaces a farther one.
- `met` is local: never sent.

## Event names

- `eventNames[event ID]` holds a seasonal event's `name` as the calendar gave it, with the `locale` it was read in.
- Read it again in another language. Local, never sent.

## Characters

- Finds, sightings and trainer reads keep no character.
- `RecipeVacuum.lua`, the file a player sends, holds no character GUID, and a spec fails if one is saved.
- A friend's text holds only what `Write` puts in it, and an export only `ExportRow`'s fields (`Finds.lua`).

## Ranks

- `ranks[skill line][cap]`: a rank and its sources (trainer, book or quest), the cap it raises from; a trainer's rank whose spell the seed names is kept on the seed's line at its band's cap; `spell`, and from a trainer offering it `level` (above 1) and `skill` (above 0), what it requires. Saves without them read as unknown.
- Kept per account and never sent.

## Trainer spells

- `RecipeVacuumDB.trainerSpells[service name][skill] = spellID`: the spell a service teaches, from its tooltip. `skill` is what it requires, 0 for none.
- One entry serves every trainer: 946 entries held 315 names, and no name had two spells.
- Kept account-wide as a cache, not a source. Nothing clears it.
- The name is only the key, in the client's language.

## Learned reads

- `RecipeVacuumDB.learnedReads[npcID] = true`: a trainer whose whole list was read, learned services too, or shown to a character without the profession. One with a service type hidden, or a service that gave no name or spell, is read again next session.
- Never read a finished trainer again: 13 repeat reads found nothing (Deck, 2026-12-21).
- Local, never sent.

## Auctioneers

- `auctioneers[npcID]` holds each auction house the player opened: `faction`, the game's reading or `false` when it gives none, then `map`, `x`, `y`, `area` and `seen`.
- They stay on this account and are never sent: the text friends get has no kind for one yet.
- Only one whose `faction` is not the player's names a town on the other faction's recipes.

## Sharing

- Send hidden addon messages only.
- The toolkit's share carries them, asks for what is missing and saves what comes ([docs/sharing.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/sharing.md)).
- `Finds.lua` writes a find as text, reads a friend's, and counts what is new.
- The prefix is `RecipeVacuum3h`: format 3 of the text, then the toolkit's letter. No release with another one hears it.
- Raise `format` when what a text means changes.
- Saved in `exchange`: `format`, this account's `id` and `last` number, and `players`, each with their `last` number, `heard`, `size` and texts.

### The text of a find

`<kind><id>.<map>.<place>.<side>.<more>.<dungeon>:<recipe>[.<skill>],<recipe>[.<skill>]`

- Every number is in base 36. Leave out the empty fields at the end.
- Send IDs only, never a name. Each client reads names itself, in its own language.
- `v6y5.13p.czbf.h:rt` is vendor 9005 of the Horde, on map 1429 at 60.5, 3.8, with recipe item 1001.

| Letter | The ID is | After the colon |
|---|---|---|
| `t` | a trainer | recipes, each with the skill it needs |
| `v` | a vendor | recipe items |
| `q` | a quest | recipe items |
| `e` | a quest known only by who finishes it | recipe items |
| `d`, `o`, `c` | a creature, an object, a container item | recipe items |
| `f` | the map fished in | recipe items |
| `z` | the map of a group roll | recipe items |
| `i` | the dungeon of a group roll | recipe items |

| Field | Holds |
|---|---|
| map | Where the NPC stands, or where the drop was. Never for `f` and `z`, whose ID it is |
| place | `x * 1001 + y`, both in thousandths of the map |
| side | `a`, `h` or `n`, the NPC's own faction as the finder read it. Else `A` or `H`, the finder's |
| more | A quest's giver, `e`'s finisher, a drop's subzone area, or the event a vendor comes with |
| dungeon | The instance a drop was in. Never for `i`, whose ID it is |

- `e` comes back as `finisher`, with no `npc` and no `map`: the finisher's place is not where the quest is given.
- Send an NPC's place and faction only when read here, never what another friend said of it.

### When a find is sent

- Send a find when it is new.
- Send it again when its text changes:
  - a trainer's skill
  - a quest's giver, or its finisher while no giver is known
  - a drop's map, place, area or dungeon
  - the first place read of its NPC on a map, or a new faction or event read of it
- Send nothing for a new time, or for anything gathered.

### Reading a friend's text

- Never run a text as code.
- Check every field before use. A source with a bad, missing or extra field is refused whole.
- Refuse a vendor's event that is not on the seed's `events`. Beta 11 and older refuse any event, and read the saved text again once updated.
- Refuse a map this client does not have, and a place off the map or with no map.
- Refuse a recipe or item the client does not know as one. Refuse it alone, and take the rest of its source.
- Take a trainer's recipe from a saved text at login without that check: the client may not know every recipe yet, and one it never knows is never listed.
- Take details a held find lacks, and the newer of two that differ. Keep what the newer text leaves out.
- Take the player read last as the newer. At login that is the player heard from last.
- A text heard again changes nothing and draws nothing.
- Log the first refusal of each reason a session (`shared find refused`, with `source`, `find` or `sources_capped`).

### Limits and privacy

- A recipe keeps at most 64 shared sources (`MAX_SHARED_SOURCES`). Drop a new one past that.
- Why: a friend's finds cannot be checked against the game, and the most on one recipe in own finds was 8 (Mac save, 2026-11-27).
- One ID for the account goes out with every message, so players running the addon can tell two characters are one player.
- A friend's save links that ID to where the account found what.
- A drop or fishing find carries where the player stood.
- Own finds are always sent and friends' always taken in. The level sets what shows (toolkit decision 0126).
- The player's own copy of a source is the one shown. A quest it knows only by its finisher shows a friend's giver, and the saved find stays as it was read.
- A message says up to when its finds go, as their numbers follow the server's clock.
- Not sent: what is gathered, `met`, ranks, trainer spells, learned reads, names.

## Export

- `/recipevacuum export` holds every own find with its time.
- It says whether a vendor's stock is limited.
- A working build adds the price, choice, build, version, count and finder it gathered.
- It names fields by the short keys of `ExportRow`, with `x` and `y` as parts of the map.

## Schema

- `RecipeVacuumDB.schema` is the saved layout's version, and `RecipeVacuumCharDB.schema` follows it.
- `Core.lua` runs the migrations in order.
- The oldest save read is schema 26, beta 9's (`OLDEST`). An older one starts fresh.

| Schema | Change |
|---|---|
| 27 | `auctioneers` added: the auction houses this player opened, kept on this account only |
| 28 | Nothing: a working build's step, taken up by 29 |
| 29 | `levelPicked` removed and every character moves to Friends as its own table comes up to 29; the account's `newCharacter.sourceLevel` removed |
| 30 | `trainerSpells` kept by service name and skill, so emptied; `learnedReads` emptied, its entries `true` from now on; `unsourcedKnown` removed |
| 31 | Options move to the account from the first character that logs in, or from `newCharacter` when that character is new, and `newCharacter` is removed; a level saved before 29 becomes Friends; each character's own copies are removed as its table comes up to 31 |
| 32 | `shared` is no longer saved, and every friend's find in it goes; `reports`, `at` and `factionSeen` removed; places and factions only friends gave removed, with the NPCs and objects only they told of; the toolkit drops the old `exchange` and numbers own finds again; what only building the addon needs leaves the finds and vendors, into `devFinds` in a working build; `spellID` and `giverItem` removed |
| 33 | Class spell books, such as a warlock's grimoires, leave `found.items`, `met.items` and `pendingItems`: they were taken for recipe items |
| 34 | Finds at a vendor a player placed, such as a repair bot, leave `found.items`, and the vendor leaves `npcs` |
