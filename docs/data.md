# Data

Where each kind of data lives and what the saved file holds. Each kind has one home; none is copied into another.

## Layers

| Layer | Where | Comes from | Changes when |
|---|---|---|---|
| Seed | `Data/Seed.lua` (`ns.seed`), shipped | The game client, through `tools/seed.lua` | A release regenerates it for a new game build |
| Included | `Data/Included.lua` (`ns.included`), shipped | Finds reviewed by the maintainer | A release adds reviewed finds |
| Options | `RecipeVacuumCharDB`, saved per character (`ns.options`) | The options page and the player's commands | The player changes one |
| Found | `RecipeVacuumDB.found`, saved | What this account saw in play | Play |
| Shared | `RecipeVacuumDB.shared`, saved | Friends, guild and group | Sharing |
| Links | `RecipeVacuumDB.itemRecipe`, `recipeItems`, saved | The tooltip of a recipe item the seed lacks | Play; dropped at load once the seed covers the item |
| Facts | `RecipeVacuumDB.recipeFacts`, saved | Recipe and item tooltips; a cache | Rebuilt on a new game build |
| Scan | `RecipeVacuumDB.devScan`, saved by the scan command | `/recipevacuum scan` | Each scan; a layer over the seed for the session |

- Per-character options: `sourceLevel`, `selfFound`, `announceNewFinds`.
- Share My Finds (`RecipeVacuumDB.shareFinds`) is the one account option: the finds are the account's (kit decision 0103).
- Every other `RecipeVacuumDB` key is the account's: sources, `met`, NPCs, ranks, trainer spells, learned reads, links.
- A character with no saved options starts from `RecipeVacuumDB.newCharacter` (the account's values when schema 15 ran), then from the defaults.
- Not built: a per-character choice to share or keep self found.
- Seed is what the game says about itself: which item teaches which recipe, the skill its item asks for.
- Found and Shared are what players saw: where things come from.
- The export holds Found only.

## Observations

Found, Shared and Included share one layout: `recipes[recipeID]` and `items[recipe itemID]`, each a list of observations.

An observation is `{ kind, one identifying field, faction, seen, build, rev, details }`:

| Kind | Identified by | Details |
|---|---|---|
| `trainer` | `npc` | `skill`, `cost` |
| `vendor` | `npc` | `price`, `limited`, `spellID` |
| `quest` | `quest` | `npc` (giver), `finisher`, `giverItem`, `choice`, `map` |
| `drop` | one of `npc`, `object`, `container` (item ID), `fishing` (map ID), `zone` (map ID, a group roll), `instance` (dungeon or raid instance ID, a group roll there) | `map`, `x`, `y` |

- `faction`: the faction of the character who saw it.
- `seen`: server time.
- `rev`: the account's revision counter (Found only).
- A later sighting updates details and never deletes.

### NPCs and objects

- Stored once: `npcs[npcID]` and `objects[objectID]` hold `name`, `positions[mapID] = { x, y, seen }`; an NPC also its own `faction`.
- An NPC is saved only when a source names it.
- A name is this client's own reading and never crosses between players, as the game's names never do.
- A name carries `locale`, the client language it was read in (`GetLocale()`).
- A name with no `locale` counts as read here.

| `ns.NameStanding` | Meaning |
|---|---|
| `own` | read here in this language, or unmarked |
| `held` | a fight's name, saved but not shown |
| `fallback` | a fight's name, shown |
| `other_locale` | read in another client language |
| `none` | no name |

- Show a name only when `own` or `fallback` (`ns.NameShown`).
- A source with no name to show reads "Unknown" (`UNKNOWN`) beside its place in the tooltip, the details and Map Pin; its place alone in a chat line.
- A creature whose name is not `own` is asked for by ID when a player is shown it (`ns.NPCName`: details' source rows, a tooltip, Map Pin, a vendor or trainer alert), outside any dungeon.
- Asks: eight over about two minutes, then once each time a player is shown it, at most every 30 s (docs/client-notes.md, "Loot, quests and vendors").
- The answer becomes the name; an `own` name is never replaced.
- Objects have no lookup by ID: a shared object has no name until the player finds it.
- Inside a dungeon a corpse's name is hidden. A boss's comes from the encounter's end when it lists the boss; any other's from a lookup by ID once outside (docs/client-notes.md, "Loot, quests and vendors").

### Fight's name fallback

- When only the fight's name is readable (the player's own loot event for the recipe), it can stand for a group of creatures, so it is a fallback.
- Saved as the creature's `name` and `locale` with `fight = "held"`; survives a reload or logout; never sent.
- Inside, it shows nothing: the source reads as any unnamed dungeon source.
- Outside, the creature is asked for by ID like any other. Its own name replaces the fallback and clears `fight` (`ns.NoteNPC`).
- Only when its asks end with no name does `fight` become `"shown"` and the fight's name show.
- A shown fallback is still asked for when shown, and replaced by the first name the client gives.
- A fallback read in another client language is never shown.
- A name this client read itself is never replaced by a fallback.
- Creatures saved with an encounter's name before the fallback existed carry no mark and stay as they are.

## Recipe items

A recipe item links to the recipe it teaches by ID, from three places kept apart:

1. The seed, `ns.seed.taught[itemID] = recipeID`.
2. A scan made this session in the working build (`ns.scanned`), ahead of the seed.
3. The item's own tooltip data, for an item newer than the seed. Only these links are saved.

- `pendingItems[itemID]` holds a recipe item whose data has not loaded yet.

## Facts

`recipeFacts` keeps what tooltips say that is fixed for a game build, stamped with the build:

- `faction[recipeID]`: `"Alliance"`, `"Horde"` or `false`.
- `spec[recipeID]`: `true` when the made item needs a specialization, `false` when not.
- Whether a specialization is met depends on the character: those recipes are read again each session.
- The unlearned-recipe build (`ns.GetUnlearnedRecipes`) reads every recipe of the profession, learned included.
- `spec[recipeID] == false` spares the read, so only a profession's first open on a game build reads them all.

## Sharing

- Hidden addon messages only.
- The transport (probes, requests, batches, limits, who is listened to, logging) is the toolkit's share: its [docs/sharing.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/sharing.md).
- This addon supplies the row shape in `Finds.lua`.
- Prefixes `RecipeVacuum2` and `RecipeVacuum2D`: protocol 2, so copies before and after the toolkit move hear each other.
- Saved collection: `exchange.id`, `revision`, `received`.

1. A probe (collection ID, revision) goes out on joining a guild or group, on reconnecting, and when a friend comes online. With Share My Finds off it carries no collection ID (`0-0`, revision 0).
2. A peer that is behind whispers a request for everything after its revision.
3. The owner replies with one batch, capped near 4 kB encoded; the receiver asks again until the tip, at most 64 replies; the rest follows at the owner's next probe (toolkit decision 0087).

### Received rows

- Parse and check field by field; never run as code: `loadstring` on received text would let any sender run code in the receiver's game.
- A row that fails its checks is dropped alone; the rest of the batch is kept.
- A batch that cannot be read at all is skipped.
- Either way the cursor moves past it: the same batch would fail the same way every time.
- A field that must be absent is absent only as nil: `false` is refused, not read as missing.
- Rows carry IDs and no names; each client reads item, recipe, quest, creature and object names itself ("Observations").
- Builds 0.1.0-beta.1 to beta.3 send NPC and object names (`nm`, `on`): still checked, so a bad one refuses its row, then unused.
- Those builds take a row without them: every name field is optional there (`ValidRow`, `Finds.lua` at those tags); such a source shows them no name.

| Key | Field |
|---|---|
| `k`, `r`, `i` | kind, recipe, item |
| `n`, `o`, `ci`, `fi`, `z`, `q` | source: npc, object, container, fishing zone, roll zone, quest |
| `nf` | NPC faction |
| `m`, `x`, `y` | place |
| `a` | drops only: subzone area ID |
| `di` | drops only: dungeon or raid instance ID (the source itself when the row has no other) |
| `cn` | drops only: times seen |
| `f`, `s`, `b` | faction, seen, build |
| `sk`, `c`, `p`, `l`, `sp`, `ch`, `fn`, `gi` | details |
| `wc`, `wr`, `wl`, `wp` | finder ("Finder") |

### Limits and privacy

- A recipe keeps at most 64 shared sources (`MAX_SHARED_SOURCES`, `Finds.lua`).
- A new source past that is dropped and logged (`sources capped`); a kept source still takes newer details.
- Why: a peer's rows cannot be checked against the game, so one peer could grow a recipe without end (toolkit decision 0087).
- Most sources on one recipe in own finds: 8, across 286 recipes (Mac save, 2026-11-27).
- Shared beyond what the game shows: one collection ID per account, so peers running the addon can tell two characters are one player.
- A drop or fishing find carries where the player stood and when.
- Share My Finds off stops both.

### Whispers

- Whisper only a friend who is online; for a Battle.net friend, a character in this game, on this realm, of this faction.
- Nothing is hidden from chat.
- A whisper that still fails prints "No player named '%s' is currently playing."; read that line and skip the name until it has been offline.

## Levels

The player chooses how far the addon listens (`sourceLevel`, `ns.LEVEL` in `Core.lua`). Each level includes the ones before it.

| Level | Shows | Sends |
|---|---|---|
| Solo Self Found (`ns.LEVEL_SOLO`, 0), not offered | Nothing: no code filters by it. It would show what this character found (`observation.by`) or came across (`metBy`) | What Share My Finds sends |
| Self Found (1) | Everything the player saw: own finds and every come-across signal below | What Share My Finds sends |
| Friends (2), the default | Also the shared layer: finds from party, raid, guild and friends' addons | What Share My Finds sends |
| Public (3), not offered while `ns.included` is empty (a saved Public loads as Friends; recipes met at Public stay saved) | Also the data shipped with the addon (`ns.included`), and only here (`VisibleLayers` in `Sources.lua`) | What Share My Finds sends |

- Solo Self Found is not offered: it is rare, and a third level made the choice harder for everyone.
- Who found what is still recorded (`observation.by`, `metBy`, "Characters"), so offering it again needs no migration.
- Offering it again needs: the kit's `solo` sentence in `Settings.lua`, and a filter by those marks in `Sources.lua` (`Listed`, `ns.MetLevel`).
- A character saved on Solo Self Found loads on Self Found (`Core.lua`).
- Self Found is knowing, with the details your own: seeing a recipe anywhere records only that it exists.
- Where it comes from (who sells, teaches or drops it, and where) is only ever what the player found in person.
- Other players' details arrive only through sharing, at Friends.
- Everything is recorded at every level, tagged with its arrival level; the level decides what shows and whether friends' finds are taken in.
- Sending is its own option, Share My Finds (`shareFinds`), on by default, separate from the source choice.
- One switch for the account: off, nothing found on any character is sent (kit decision 0103).
- A player who does not share offers revision 0, so no one asks for their finds.
- The options page sets the level.

## Chat alerts

- Show Chat Alerts (`announceNewFinds`) switches every voiced line.
- Alert Me About (`alertLevel`, `ns.ALERT`) sets how much is spoken; each level includes the ones before.

| Alert level | Adds |
|---|---|
| Sources | a source recorded; the default for a new install |
| Sightings | a window closing on recipes first met in it; what a character from before the levels keeps |
| Everything | recipes linked in chat |

- A recipe linked in chat counts for where it was heard (public channels, group, guild, whispers, nearby), never for an open window.
- Another player's profession counts as its own window.
- A window whose items had not all answered within `DEFERRED_WAIT` says the count it has.
- An item that answers later is kept without a line; the log has `item late after_s`, and at logout `items never answered`.
- Held counts use no timer: said at the player's next transition, one line for each kind.
- Transitions: any window closing, closing the profession window, a new zone (`ZONE_CHANGED_NEW_AREA`), a loading screen (`PLAYER_ENTERING_WORLD`), a group change (`GROUP_JOINED`, `GROUP_ROSTER_UPDATE`, `GROUP_LEFT`): a group can last for hours.
- Not seen in game: the three group events firing on Forever (the kit skips an event the client lacks).
- A dungeon's "Analysis complete!" (docs/voice.md) is held the same way, at the Sources level.
- Its count, per instance ID: the sources its drop lines counted (alerts on) from creatures the client would not name there, whose creature a lookup outside then named.
- Each recipe item of a loot window is credited once.
- Said at the first transition once none of that dungeon's creatures is still asked.
- Log: `dungeon line instance=<id> count=<n> result=<said|alerts_off|level|nothing_named>`.
- "entries traced" counts recipes come across with no own source that now have one.
- Known gap: a linked recipe item the seed lacks is recorded but not counted; its recipe is known only once its data loads.
- The Map Pin line and the combat line answer or explain a press: they follow the switch but not the level.
- Open Map With Pin (`openMap`) off leaves out the secure button: the press sets the pin; the line's link opens the map.
- Alert Me About is a child of Show Chat Alerts (`under`, kit MINOR 93), greyed while it is off.
- Not seen in game: the child slider on the Deck; the link in our line being clickable; clicking it leaving the Gamepad UI clean.

## First choice

- A new character on an account with no options to start from is on Self Found with `levelPicked` false.
- Its finds are recorded and sent (Share My Finds is on); nothing is taken in from other players.
- The first time it opens a profession, the panel asks in place of the list (`Choice.lua`): two cards, Friends first and marked recommended, then Self Found (`docs/client-notes.md`, "First choice").
- Solo Self Found is not asked there (a third control made a two-way choice read as three) nor in Options ("Levels").
- A press, or a change of Track Recipes From in Options, is the choice.
- The slider already reads Self Found while waiting, so keeping Self Found is chosen in the panel.
- A character with saved options, or an account's options to start from, is not asked.
- Picking Friends sends a hello asking peers for what they hold, so nothing is missed.
- Nothing but the title sits outside the cards.
- Seen on the Deck at 1280 wide (2026-11-29).
- Not seen in game: the d-pad's path through the two cards.

## Characters

- Every own find and Self Found sighting keeps the characters it came to: `observation.by[number]` on a found entry; `RecipeVacuumDB.metBy.recipes` and `.items` by recipe or item ID.
- The number is the kit's `Character`, kept in the character's own table (`RecipeVacuumCharDB.character`).
- The account's table keeps only how many were given (`characters`), so `RecipeVacuum.lua`, the file a player sends, holds no character GUID (a spec fails if one is saved).
- The per-character trainer reads (`unsourcedKnown`, `learnedReads[].revs`) use the same number.
- Finds and sightings from before marks carry `0` (`ns.BEFORE_MARKS`).
- `0` counts for a character that existed then (`RecipeVacuumCharDB.fromBefore`), so a one-character level would not empty on an upgrade; a later character starts with none.
- It over-credits: such a character also counts what an alt found before the marks.
- Nothing reads the marks to change what shows: they are kept so Solo Self Found can be offered later.
- Marks are for Solo Self Found only, marked again by another character's own find; never sent or exported (a shared row and an export carry only `WireRow`'s fields, `Finds.lua`).
- Finds with no mark show at Self Found and Friends only.
- Adding a character does not change a find's revision.
- Rank marks (`ranks`) and the recipes an alt knows stay account-wide; Solo Self Found counts only this character's known recipes.
- Known gap: a character whose own saved file alone is deleted gets a new number and loses its Solo marks.

## Finder

- A find says who found it first as what they were, not who: class and race IDs, level, and each profession's skill line with its rank (the kit's `CharacterFacts`).

| Saved | Sent | Example |
|---|---|---|
| `finderClass` | `wc` | |
| `finderRace` | `wr` | |
| `finderLevel` | `wl` | |
| `finderSkills` | `wp` | `164:210,185:75` |

- Set when the source is first recorded and sent with the find.
- Merged whole, as one person: a newer peer sighting replaces all four; two reports never mix.
- Purpose: answer whether a recipe drops only for characters with its profession. Unverified.
- One row holds one finder, so the answer comes from many rows and from the log, where every `drop kept` line carries the looter's level and skills.
- Only drops that happened are seen, never the ones that did not.

## Come across

- `RecipeVacuumDB.met` holds recipes come across without learning their source: `met.recipes[recipeID]` and `met.items[recipe itemID]` (an item with no linked recipe yet), each a level.
- Nothing else is kept: not who, not which channel, not when.
- A nearer sighting replaces a farther one.

| Signal | Level |
|---|---|
| A recipe item in the character's own bags, read when they change and on entering the world | Self Found |
| A recipe item in the character's bank, read when the bank opens and when its slots change (Deck, 2026-11-26: recipes left in the bank were not counted) | Self Found |
| A recipe item in the guild bank tab on screen, read when its items arrive (`GUILDBANKBAGSLOTS_CHANGED`; unmeasured on Forever) | Self Found |
| A recipe item listed in an auction house search, read as the results arrive (`AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` and `_ADDED`; Deck, 2026-11-26: searching and closing the auction house did not count) | Self Found |
| A recipe item on any item tooltip the player hovers (bags, bank, auction house, vendor, chat link, trade, comparison) | Self Found |
| A recipe item or recipe link in any chat: party, raid, instance, guild, officer, say, yell, a numbered channel, a whisper (Battle.net too) or a loot line | Self Found |
| A profession of another player the player opens: a linked one or a guild member's | Self Found |
| A recipe any character on the account knows, written when a profession's recipes are read (the unlearned-recipe pass) and on `NEW_RECIPE_LEARNED` | Self Found |

### Known recipes

- A known recipe is met account-wide (`met` is shared by every character), so an alt lists it with the source-unknown mark until a source is recorded.
- Not at Solo Self Found, which counts only this character's known recipes.
- Cost: one table write per known recipe (`ns.NoteKnown`), no login pass; adds nothing to a window's count or the refresh queue.
- `met` is local: nothing of it is sent (`Finds.lua` and the sharing layer read only `found`).
- Log: `known id=N found=n new=m no_trainer=…` per read; `recipe learned id=N` per new one.

### Bags, hovers and chat

- A recipe item in the bags counts as seen: kept at Self Found without where it came from.
- The bag scan reads item IDs only, each item once a session.
- An item whose data has not loaded is read again on the next bag event, at most three times a session (`ns.MAX_ITEM_ATTEMPTS`); a late answer to the last request is read once more.
- Hovering a recipe item counts the same: the player learns the recipe exists, nothing else.
- Hover hook: `TooltipDataProcessor.AddTooltipPostCall` for items (`Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua:199`); reads the item ID, uses the bag scan's lookup and its once-a-session memory, adds nothing to the tooltip.
- Chat in every channel counts at Self Found: anything the player sees, public chat included, is self found.
- Only addon sharing (`Finds.lua`) brings Friends-level finds.
- Opening another player's profession counts the same: the player saw it.

### Window counts

- Counts are per window (Deck, 2026-11-26: the auction house counted 150 recipes and said nothing while the bags it opened stayed open).
- A recipe first met at Self Found credits the most recently opened window, not the bags, still open (auction house, bank, guild bank, trade, mail); with none open, the bags.
- A window's close says its own line, naming the window (`Voice.lua`, `seenAuction` and the rest), whatever else is open; the bags say theirs when they close.
- Only a recipe of the character's professions counts: its skill line from `C_TradeSkillUI.GetTradeSkillLineForRecipe` (the parent for a child line) against `GetProfessions`.
- A recipe counts when `Note` adds it or lowers its level: one already seen is not counted again; nothing new says nothing.
- A recipe whose source the player recorded (the recipe for a trainer, one of its items for a vendor, drop or quest) is not counted: its source line already said it.
- Why: a recipe bought from a vendor lands in the bags right after (2026-11-28: "Intake complete!" then "1 recipe seen!" for the same recipe).
- Hovers and chat links with no window open stay silent.
- An item not loaded when a window shows it is answered later by `ITEM_DATA_LOAD_RESULT` and still counts for that window.
- That window's closing line waits up to 3 s for such items (unmeasured).
- A window reopened during that wait keeps its count for its next close.

### Bag state

- The bags have no open or close event; the Deck logged no `BAG_CLOSED` when the auction house closed.
- Ask `IsAnyBagOpen()` when a bag event or a close can have changed it; a sighting reads the open auction house, bank, trade or mail without asking.
- Also ask it when a window closes, on `BAG_CLOSED`, and the next frame after `OnShow` or `OnHide` of the combined bag frame and `ContainerFrame1` onward.
- Those are read-only `HookScript`s; names in `Blizzard_UIPanels_Game/Mainline/ContainerFrame.xml:298-313`.
- A working build logs (`window`, `recipe seen` lines) each window opening and closing, each recipe counted (and for which window) or skipped with the reason, and each close decision (counted, silent and why, or waiting for items).

| Window | Opens | Closes | Source in the Forever UI |
|---|---|---|---|
| Auction house | `AUCTION_HOUSE_SHOW` | `AUCTION_HOUSE_CLOSED` | `Blizzard_APIDocumentationGenerated/AuctionHouseDocumentation.lua:1159,1237` |
| Bank | `BANKFRAME_OPENED` | `BANKFRAME_CLOSED` | `BankDocumentation.lua:392,398` |
| Trade | `TRADE_SHOW` | `TRADE_CLOSED` | `TradeInfoDocumentation.lua:78,143` |
| Mail | `MAIL_SHOW` | `MAIL_CLOSED` | `MailInfoDocumentation.lua:95,148` |
| Bags | `IsAnyBagOpen()` | `IsAnyBagOpen()` asked again on `BAG_CLOSED`, the bag frames' `OnHide` and each window's close | `ContainerDocumentation.lua:613`, `Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua:2235` |

- Not seen in game: `IsAnyBagOpen()` false by the next frame after a bag frame's `OnHide`.
- Not seen in game: the frame names above being the Forever client's.
- Not seen in game: the six window events firing as documented on this build.
- A recipe with no known source counts as come across once seen within the chosen level (`recipeInfo.met`).

## Show rule

- The panel is self-found: a recipe appears only once discovered; the panel keeps no list of everything.
- A candidate is unlearned, in the open window's skill line (`C_TradeSkillUI.IsRecipeInSkillLine` with `professionInfo.professionID`, so never another expansion's) and not the other faction's (`Unlearned.lua`).
- An NPC of the other faction is no source for this character: left out wherever sources are read (`ns.GetSources`, `ns.IsOtherFactionNPC`): the panel, tooltips, Map Pin, the show rule.
- A candidate is found when it has a known source within the chosen level, or was come across within it (`ns.IsListed`).
- A recipe with neither is left out: that drops the later-expansion recipes the client holds (518 for Blacksmithing in one working log) with no list of them kept.
- Group found recipes by rank band of required skill (`ns.BandOf`, `Unlearned.lua`): bands of 75, the rank caps (1 to 75, 76 to 150, 151 to 225, 226 to 300).
- A recipe with no known requirement is placed by its trivial level (`ns.SkillOf`).
- Every band starts open, as Blizzard's categories do.
- A click on a heading toggles it for the session; nothing is saved.

## Discovery

- The discovery bar counts what is left to learn and fills with what is learned (`ns.GetListedRecipes`, `Unlearned.lua`).
- Text: the number the show rule lists, ignoring search and filters, with the game's word `PROFESSIONS_CATEGORY_UNLEARNED` (the window's own list category label).
- No game string counts them, so the locale's `"%d %s"` holds the order.
- Fill: learned over learned plus listed.
- Learned: the recipe chains the character knows in the open skill line, counted in the same read as the candidates (`learned`, `ReadClient`).
- A recipe learned clears the read (`NEW_RECIPE_LEARNED`).
- 40 learned and 10 listed: 80%. Full when nothing found is left to learn; empty with no fill at 0 and 0.
- Tooltip: "Recipes you have found and can still learn in this profession." at every level.
- The bar reveals no total of what exists: the listed count is what the source level already shows; candidates before the show rule are never counted.
- The bar changes when the setting does and when a recipe is learned.
- Known gap: alts' lists and counts grow account-wide, since any known recipe on the account is met at Self Found (`ns.NoteKnown`).

## Skill-up arrows

- A row shows no number.
- It shows Blizzard's skill-up arrow (`docs/client-notes.md`, "Panel") only when `C_TradeSkillUI.GetRecipeInfo(recipeID).canSkillUp` is true.
- The arrow follows `relativeDifficulty`: Optimal high, Medium medium, Easy low, Trivial none.
- A recipe above the character's skill keeps the dim name and no arrow; its required skill is in the details ("Requires Engineering (20)").
- The seed holds no thresholds: the client's answer is real for an unlearned recipe.
- Alchemy at 206: 43 unlearned, `relativeDifficulty` 0 x29, 1 x3, 2 x2, 3 x9, equal to the `SkillLineAbility` thresholds (Deck, 2026-11-27).
- Leatherworking at 150: 35 recipes with 0 to 3 (Deck, 2026-11-27).
- `canSkillUp` true at Alchemy 206; false for every recipe at a rank cap, First Aid and Cooking 150/150 (Deck, 2026-11-27).
- Difficulty depends on skill: the list is read again when `SKILL_LINES_CHANGED` clears the unlearned cache (`Unlearned.lua`).

## Rank spells

- A band heading is the rank named by the game's rank spell for the profession and step ("Journeyman", `ns.BandTitle`).
- Read the spell's subtext with `C_Spell.GetSpellSubtext`, so it is in the player's language; the spell's name is just the profession's ("Engineering"; Deck, 2026-11-26).
- Fallback where no rank spell is known: "Skill 76 to 150".
- `ns.seed.rankSpell[skillLine][step]` holds the spell IDs.
- `tools/seed.lua` reads them from wago.tools' `SpellEffect` table for the seed's build: `Effect` 118 (SKILL_STEP), skill line in `EffectMiscValue_0`, step in `EffectBasePointsF`.
- Checked: Blacksmithing (164) Apprentice 2018 is step 1, Journeyman 3100 step 2; Engineering (202) Apprentice 4036, Journeyman 4037.
- Build 71091: 106 skill line and step pairs.
- Tailoring 182, Leatherworking 186 and Engineering 202, step 1, have a second spell above ID 1,235,000 that Forever adds; keep the lower ID.
- Band n is step n, so bands past the fourth have no rank spell.

## Required skill

`recipeInfo.requiredSkill` (`ns.SummarizeSources`) is the lowest of:

- `ns.seed.learnSkill[recipeID]`: the lowest `RequiredSkillRank` of the recipe items that teach it, read by `tools/seed.lua` from Blizzard's `ItemSparse` (wago.tools DB2 CSV for the seed's build) for each item in `taught`. Rank 0 is no requirement and is left out. Build 71091: 1,814 of 2,114 taught recipes have one.
- A recorded trainer's `skill` (`GetTrainerServiceSkillReq`) in the visible layers; 0 or none is ignored.

- A recipe with neither has no required skill: placed and ordered by its trivial level.
- List order: skill-up order by required skill where known, else `maxTrivialLevel`.
- Where one recipe's items ask for different ranks, the lowest wins.
- Seeing an item a recipe makes is not coming across the recipe: it says nothing about where to learn it, and own loot would count. Crafted items are ignored.
- A shared observation keeps the time each field was learned (`at`, by field name), so reports merge to the same result in any order.
- Two values for one field with the same time: keep the one that sorts higher.
- `at` is saved with the shared layer and not sent.

## Drops

- Each drop is one creature (or object) in one place: the item, the creature, the zone, and either the subzone or the dungeon.
- Subzone: `area`, from `C_MapExplorationInfo.GetExploredAreaIDsAtPosition`, named by `C_Map.GetAreaInfo`.
- Dungeon or raid: `instance`, from `GetInstanceInfo`.
- Also the spot last killed there (`x`, `y`) and times seen (`count`).
- The same creature in another subzone is another sighting.

### Group rolls

- A group roll names the item, not what dropped it.
- Open world: kept by zone (`zone`, with the subzone at the roll).
- In a dungeon or raid there is no map: kept by the dungeon alone, `{ kind = "drop", instance = <instance ID>, count, ... }`, no creature, map or spot.
- Each roll there adds one to `count`.
- A roll of an item the player looted in the last 120 s (`ROLL_AFTER_LOOT`, `lootedAt`) is that loot and adds nothing.
- A roll with neither a map nor a dungeon is not recorded.
- One group drop is often saved twice: the opener saves creature and dungeon, every roller the dungeon alone; sharing brings both to everyone.
- Both stay saved and shared; nothing is rewritten.
- A player who rolls for one copy and later loots another in the same dungeon keeps both: two drops.
- Wherever sources are listed (`ns.GetSources`, `ns.GetItemSources`: the tooltip, details' source rows, list marks, Map Pin, the drop label and times seen), a dungeon-only drop is left out when a drop of the same recipe naming its creature or object in that dungeon is listed from any visible layer.
- That one says the same more exactly, and its own count shows. With only the dungeon-only drop known, it is listed.
- The export, sharing and the 64-source cap work on saved observations, so they still carry the dungeon-only one.
- A dungeon-only drop: tooltip "Unknown" with the dungeon's name; chat line says the dungeon's name; no map pin.
- Sharing it sends a drop row whose only source is `di`.
- Builds 0.1.0-beta.3 and earlier refuse that row as having no source (`SourceField`, `Finds.lua`) and keep the rest of the batch.
- An older build loading a save that holds one reads a drop with no creature: no name, the dungeon's name as its place, no pin.

### Drop label

A recipe's drop label comes from all its drop sightings, own and shared (`ns.DropScope`, `Sources.lua`):

| Sightings | Label | Map pin |
|---|---|---|
| One creature | Drop | Pinned where it was killed; the pin's label names the creature and its subzone |
| 2 or more creatures, one zone or dungeon | Zone Drop: <place> | No pin; the tooltip names the place |
| 3 or more zones or dungeons | World Drop | Nothing to show; the tooltip lists the zones |
| Anything else | Drop | Pins only fishing spots |

- The tooltip ends with the evidence: "Seen N times from N creatures in N zones".
- Fishing and container drops keep their own lines and do not count toward the label.
- The thresholds are our own choice: no source publishes one.
- "World Drop" and "Drop" are Blizzard's strings (`TRANSMOG_SOURCE_4`, `BATTLE_PET_SOURCE_1`); "Zone Drop" and the evidence line are English only.
- Times seen: one per loot window on the player's own client.
- Across layers the first layer's count is used, so friends' counts do not add up yet.

### Drop rules

- Place a drop by its own spot only, or none; never by the creature's latest position elsewhere.
- Merge a fishing spot's or a creature or object drop's position as one pair, so two reports never combine into a spot nobody stood at.
- One loot window is one sighting per recipe item and source, however many slots hold it.
- A world drop's tooltip summarizes the creature zones; fishing and containers keep their own lines.
- A dungeon zone drop is named by the dungeon.
- A source can be known in part: "Unknown" in the place column when its location is unknown (a roll in a zone, a peer's report without a position).
- A pin needs a position.
- Not measured on build 71037: the profession link format (`|Htrade:<GUID>:`).
- Not measured on build 71037: that `recipeInfo.learned` in a linked or guild view means the other player knows the recipe.

## Ranks

- Ranks come only from what the client shows; no rank list ships.
- A rank is a skill line plus the cap it raises from: `ranks[skill line][cap]`, with three kinds of source.

| Source | Recorded when |
|---|---|
| Trainer | The trainer window offers a next rank: its skill step (`GetTrainerServiceStepIndex`, which Blizzard's trainer window shows apart). The rank's skill line comes from the step's spell; the cap is the character's at the visit. |
| Book | A recipe item used from the bags is followed within 5 seconds by a cap rise. The book's vendors come from the items layer, as for any recipe item. |
| Quest | A turn-in is followed within 5 seconds by a cap rise. The NPC at the completion window is kept as the giver. |

- Title a rank with the game's own name for what is learned (a book, the trainer's rank, the quest), read at hover: item and quest names can arrive after the window opens.
- The mark sits right of the window's link button, our own Button under `UIParent` following the crafting page by hooks (docs/client-notes.md, "Panel").
- It shows when the open profession's cap has a source with a place; the other faction's are left out.
- Kept per account; not shared.
- Not seen in game: the 5-second window; a trainer the character has outgrown; a quest rank (Nat Pagle).

## Trainer spells

- `RecipeVacuumDB.trainerSpells[npcID][service name] = spellID`: the spell a service teaches, from its tooltip (`C_TooltipInfo.GetTrainerService`; docs/client-notes.md, "Trainers").
- Account-wide: a trainer is read once on any character.
- A cache, not a source: a trainer source is saved by recipe ID only after the ID matches a profession recipe.
- The name is only the key, the client's own text: another language reads its names again and finds the same IDs.
- Nothing clears it. A wrong entry needs a trainer to change a service's spell under the same name (not seen).

## Schema

- `RecipeVacuumDB.schema` is the saved layout's version; `RecipeVacuumCharDB.schema` follows it.
- `Core.lua` runs the migrations in order.

| Schema | Change |
|---|---|
| 2, 3 | Sources split into found and shared layers; NPCs stored once |
| 4 | Name-keyed trainer entries dropped |
| 5 | NPCs and objects no source names are removed |
| 6 | Recipe item links are made again from the ID in the item's tooltip data |
| 7 | The Full Color Source Icons option is removed |
| 8 | The two source modes become three levels (`sourceLevel`); an earlier Self Found choice is kept |
| 9 | Sending becomes its own option (`shareFinds`), off for anyone at Self Found |
| 10 | All trainer rank records are dropped, to be recorded again with the skill-step check (older ones could name a known rank under a child skill line and cannot be told apart); book and quest records stay; ranks left with no source are dropped |
| 11 | The options of the rows once added to Blizzard's recipe list (`showUnlearned`, `showUnavailable`, `sourceFilter`) and the first-run tip flag (`levelTipSeen`) are removed |
| 12 | The panel step (`panelStep`) is removed; the panel groups by rank band instead |
| 13 | `trainerSpells` is added ("Trainer spells"); nothing is converted |
| 14 | `learnedReads` and `unsourcedKnown` are added ("Learned reads"); nothing is converted |
| 15 | The options (`sourceLevel`, `shareFinds`, `selfFound`, `announceNewFinds`) move to `RecipeVacuumCharDB`; the account's values are kept as `newCharacter`, the start of each character's first load |
| 16 | Everything kept for one character is keyed by its number, not its GUID ("Characters"): `unsourcedKnown`, `learnedReads` and `metBy` are emptied and `by` marks dropped, so every trainer is read again once |
| 17 | Finds and sightings with no character mark get the mark `0`, "from before" ("Characters"); a character whose own table was saved before 17 is `fromBefore` and counts them as its own |
| 18 | Share My Finds is the account's: the start value schema 15 set aside for new characters (`newCharacter.shareFinds`) is taken back, off turning the account's off. A character's own older answer is taken by the kit at its next login, off winning |
| 19 | Every peer's cursor (`exchange.received`) is emptied, so each is asked again from the start: a build before 19 refused a drop placed by its dungeon alone and moved past it. The player's own collection and revision are kept; rows already held merge to nothing |
| 20 | Names a peer sent are dropped: the name of every creature or object that none of the player's own finds or rank sources refers to, and any marked as a peer's. A name is this client's own reading from here on ("Observations") |

## Learned reads

- `RecipeVacuumDB.learnedReads[npcID] = { line = skill line, revs = { [character number] = n } }` marks a trainer whose learned ("used") services were read to the end.
- Account-wide: every character sees the same services at a trainer.
- `RecipeVacuumDB.unsourcedKnown[character number][skill line] = { rev = n, ids = { [recipeID] = true } }` holds a character's known recipes with no trainer source when the profession window read them (`ns.NoteUnsourced`); `rev` counts them.
- A done trainer is read again on a character only when that character's `rev` for the skill line is above the one in `revs`.
- Both are local, never shared.
- Both grow with trainers visited and recipes known; only schema 16 cleared them.
