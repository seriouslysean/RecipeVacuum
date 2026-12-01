# Design

This addon's rules and choices, each with the test or measurement behind it.

- What the game does: the kit's [client-notes.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/client-notes.md).
- Layout numbers: see `ns.layout` in `List.lua`.

## Departs from Blizzard

Build on a departure only once approved; until then it is pending.

| Blizzard's form | Ours | Evidence | Returns if | Approval |
|---|---|---|---|---|
| ScrollBox and data provider | `ScrollFrameTemplate` at full height, Buttons only near the view | An addon-made ScrollBox is refused at selection (Deck, 71139, 2026-11-30) | An own ScrollBox navigates with no taint | Pending; works on the Deck from 02037ad |
| Defer once, one pass | Slices: reads 2 then 3 ms, fills 4 ms (`BUILD_BUDGET_MS`) | The 5 ms frame bar; a frame made in a shown list cost up to 11.5 ms | Each read fits the bar in one pass | Pending |
| Zero-delay deferral | Fixed waits (`LEARNED_SETTLE`, `SCAN_DELAY`, `ROLL_SETTLE`, `DEFERRED_WAIT`, `REFRESH_DELAY`, `WAIT_SECONDS`) | Each waits for data the client sends later | An event ends the wait | Review approved 2026-11-30: a measured reason or an event each; not done |

- Not departures: frame pools, item waits (`ContinueOnItemLoad`, `ITEM_DATA_LOAD_RESULT`), the addon-menu entry.

## Gamepad

- Write nothing into Blizzard's frames, lists, menus or panels: its secure code refuses what an addon wrote (kit client-notes, "Gamepad").
- Never add rows or marks to its recipe list, lines to its recipe pane, a filter-menu section, a help tip, or a call refreshing its list.
- Never use a menu or dropdown: `MenuUtil.CreateContextMenu` and `Menu.ModifyMenu` entries taint; `DropdownButton` sets one up.
- Taint seen from inserted rows (Deck): the d-pad stopped (`Navigate`, `SelectButton`, `EnsureIsSecure`); `ADDON_ACTION_FORBIDDEN` for `SetPreferredGamepadInteractTarget`; the radial's character window failed on a tainted "secret number".
- Open the map only by Map Pin: from addon code it taints, as do moving an open map and `/run` in a secure macro (kit decision 0068, Deck, 2026-11-27).
- Map Pin runs the game's `/mappin` from a secure button: clean (Deck, 91a2101).
- Raise the secure button to `FULLSCREEN_DIALOG` under the mouse: the window's raised level covered it (Deck, 3300b40).
- Hide the secure buttons on `PLAYER_REGEN_DISABLED`, place them on `PLAYER_REGEN_ENABLED`: protected frames cannot move in combat.
- Step the panel aside while the profession window leaves the left slot: the map pushed it off screen (kit decision 0077).
- Move a position saved on a continent to its zone, also at `PLAYER_LOGIN`: Odd Child was saved on map 1415, 1 of 83.
- Set jump overrides only out of combat; clear them on `PLAYER_REGEN_DISABLED`: a stale one shows the blocked-action message in combat.
- Mark, clear or refresh nothing in combat: `SecureHelper.lua:25-27` refuses overrides and `RefreshButtonGroups`.
- Seen clean (Deck, 71139, 2026-11-30): 43 presses down 64 rows; over a hundred moves; 25 entries; 35 round trips.

### Window of frames

- Keep the scroll child at full height; make Buttons only in view plus `WINDOW_BUFFER`: SmartNavigation scrolls a plain ScrollFrame by engine calls only.
- Never reassign a frame in range or release the cursor's: the cursor's recipe must not change as the list scrolls.
- Walk up and down by jump overrides in item order: left alone, down leaves the list for the nearer details.
- Make frames under a hidden holder: in the shown list a pass cost 15.6 to 19.5 ms, under the holder 0.16 ms a frame (Deck, 71139, 2026-11-30).
- Current (Deck, d624277): window fill 1.1 ms average, worst 2.3; navigation sync 0.5, worst 3.2; first fill 16 ms over 3 passes.

### Entering the panel

- Anchor the cursor at a row's left edge (`Nav:Prepare`), as `Blizzard_CategoryList.lua` does: small controls beat a wide row's centre (Deck, 71139, 2026-11-30).
- While outside, mark ignored every list frame but the return row: each round trip landed four rows lower (Deck, 16929c4).
- Open headings to entry only when no row shows: with every band closed, right stayed on the made item (Deck, 89cf20e).
- Set no direction cone: a 10 degree cone sent every row to the output icon (24 of 24).

### Focus scroll

- Scroll a row into view only on `OnSmartNavSelect`, never on hover: a hover after the wheel scrolled the list (Mac, 71139, 2026-11-30).

### Focus glow

- Show the panel's `FrameGlow` while the window's shows, by read-only `HookScript`: in step (Deck, 474192a).
- Point the right stick at our list through `SetScrollFrameForFrame`, restoring the old value on leaving: clean (Deck, 474192a, 385a52f).
- Trace a craft started from the panel: the X prompt crafts the window's selected recipe.

## Panel

- Make the panel a `PortraitFrameTemplate` child of `ProfessionsFrame`: the Gamepad UI treats it as part of the window.
- Use the window's sizes: list column 304 px, its own (`Camelot/Blizzard_ProfessionsCrafting.lua`, `RecipeList:SetWidth(304)`).
- Show it only with the crafting page, on its `Init` and `OnShow`: it showed beside the overview, then went missing after tab switches (Deck, 2026-11-29).
- Always show a ready list, saying why when empty: hiding it left the cursor on nothing (Deck, beta build).

### List

- List a recipe only once found within the chosen level: the client holds 518 Blacksmithing recipes of later expansions.
- Read unlearned recipes from `GetAllRecipeIDs()`: `GetFilteredRecipeIDs()` omits them even with Show Unlearned on.
- Order by required skill, else `maxTrivialLevel`: the client has no learn-at skill.
- Show the skill-up arrow from `relativeDifficulty` and `canSkillUp`: both are real for unlearned recipes (Alchemy 206; Deck, 2026-11-27).
- Ignore Have Materials and Show Unlearned: the latter emptied the panel (Deck, 2026-11-26).
- Read in slices of 2 ms, then 3 ms: at 2 ms Enchanting took 78 frames; at 4 ms slices reached 6.1 ms (Deck, beta build).
- Refresh rows in place on an equal layout signature: otherwise 22 rows rebuilt every 2 to 30 s with no input (Deck).
- Never blank a shown list for its own profession: each craft blanked it 0.25 s (Deck, 2026-11-27).
- Place rows in 4 ms turns behind a transparent list: the prototype froze the window 6 s on 518 rows.

### Tooltips

- Add sources in `TooltipDataProcessor.AddTooltipPostCall`: lines added after the first build vanished on an uncached item (Mac, 71139, 2026-12-01).

### Details

- Fix the split from the window's geometry: a box of varying size covered the cursor.
- Draw the box as `common-insideframe` sliced at 53 over the list's background: the profession art showed a seam or lost its fade at 266 px (Deck, 71139).
- Draw the box's line at level 499, under the gold's 500: at 599 the flourish drew over the gold (Deck, 71139).
- Put a dark disc behind the hanging icon: the list showed through the ring (Mac, 2026-11-27).
- Dress our own Button as the Filter button for several places: the dropdown template would taint.

### Frame pool

- Make the details' frames ahead, one a frame, under a hidden holder: in the first draw they took 21.57 ms (Deck, a47e445).

### Discovery bar

- Draw the skill bar's art at 158 px: the rank bar template distorted at this width.

### Rank mark

- Make it our own Button under `UIParent`, never marked ignored: the d-pad reaches it (Deck, 2026-11-26).

## Addon menu

- Open only our own page: the menu runs our function tainted by design (`forceinsecure()`); under the Gamepad UI say where the page is (kit `docs/clean-paths.md` D14).

## Requirements

- Read the other faction's version from the tooltip's `Faction` requirement line.
- Treat a specialization as picked once any made item meets one: the line carries no ID.
- Test unmet as the tooltip's red `ffff2020`, not `RED_FONT_COLOR`.
- Cache tooltip facts per game build: without it a cold build took 29.7 ms against 8.9 (71091, 2026-11-25).

## First choice

- Draw two preset cards, Friends first and starred; leave Solo Self Found off: a third control read as three choices.
- Dropped on the Deck (2026-11-29): glow at part or full strength, the rectangular focus glow, a halo on Friends, side-by-side cards.
- After a pick, set the cursor on the list, then clear the target: the game left it drawn where the card was (Deck, 2026-11-29).

## Trainers

- Never hold a filter change across frames: `TRAINER_UPDATE` rebuilds the list, and it flickered (Deck, 2026-11-27).
- Read learned services in one-frame passes, "used" on and off in the same frame, once a visit.
- Size a pass by tooltip time (`LEARNED_PASS_MS`): by whole-pass time, 18 services took 18 passes; now two (Deck, 0697d24).
- Accept a pass over the 5 ms bar: its two filter calls take 19 to 24 ms (Deck, 2026-11-29).
- Read again on an empty list: otherwise no learned recipe got its trainer (Deck, 2026-11-29).
- Also read where the scan saved a recipe: `IsTradeskillTrainer()` is false for some teachers (Odd Child).

## Loot, quests and vendors

- Read `LOOT_READY` and `LOOT_OPENED`, each window once: `LOOT_OPENED` alone missed auto loot.
- Name an object by the opening cast's target within 6 s: no call names an object by ID.
- Keep a group roll by zone, or by instance inside; a roll of an item looted in the last 120 s is that loot.
- Treat another player's loot line as a sighting: it names no source.
- Name an unnamed dungeon creature by ID once outside; else hold a won encounter's name whose loot event names the item within 5 s.
- Ignore encounter 0: it came for an ordinary creature's rare item (Stockade, Deck, 2026-11-29).
- Ask a lookup eight times over 127 s, never inside an instance or in combat; then every 30 s while shown.
- Remove each measurement log in `Troubleshooting.lua` once a log answers it.

## Chat alerts

- Switch every voiced line with Show Chat Alerts; set how much with Alert Me About: Sources, Sightings, Everything.
- Hold counts to the next transition: a window closing, a new zone, a loading screen, a group change.
- Credit a sighting to the latest open window, else the bags; count only the character's professions.
- Skip a recipe whose source was just recorded: a bought recipe landed in the bags right after (2026-11-28).

## Sources

- Offer Self Found and Friends; Public once shipped finds exist; keep Solo Self Found's marks, not the choice.
- Whisper only an online friend; for Battle.net, one in this game, realm and faction.

### Drops

- Label one creature "Drop", 2 or more in one place "Zone Drop", 3 or more zones "World Drop": the thresholds are our own.
- List a dungeon-only drop only when none of the same recipe names its creature there.

## Known gaps

Gap; who reaches it; what makes it real.

- The made item's ring overlaps rows by 6 px; every player; the owner's choice of fix.
- Trainer learned read: cursor one row off, a collapsed category opened, two list rebuilds a pass; players at a trainer; a report or trace.
- Taint if `TRAINER_UPDATE` runs inside our calls and combat starts between them; a player fighting at a trainer; a taint log.
- Trainer cache: one name is one spell, a changed spell keeps its old ID, it grows with trainers; every player; one seen.
- A specialization lock can be stale until a skill change or reload; specialized crafters; a report.
- A roll's source cannot be read; every group; an API.
- Boss loot cannot be read: the dungeon journal does not load (71091); every player; it loading.
- A shared object has no name until found; every player; an API.
- A linked recipe item the seed lacks is recorded, not counted; any player; a report.
- A character whose saved file alone is deleted loses its Solo marks; that player; Solo Self Found offered.
- Alts' lists grow account-wide; multi-character players; a report.
- Friends' drop counts do not add across layers; Friends level; a report.
- The drop evidence line cannot be reordered; translators; a translation.
- AceComm buffers a multipart message before our checks; anyone sending to our prefixes; a measured cost.
- Options rows on Blizzard's pooled list may leave hidden buttons; switching kit pages; measured growth.
- A blocked-action popup learning from the bags (`cairn:h57tf`); seen once; it recurring.
- Ranks are not shared; everyone; a decision to share.
- The Ace3 copies' revision is unrecorded; maintainers; the next update.

## Not seen or measured

- Each read in one pass; the read at 3 ms; a 54.46 ms peak's cause.
- A search's item load time; an event ending each fixed wait.
- The addon menu: its entry, the Gamepad UI, a press without a blocked line; the icon after a restart.
- The box line's offset; the portrait corner's overlap; the flourish ends.
- Either crafting-page show fix; Professions in the center slot.
- `professionID` as the child line; `skillLevel` and `maxSkillLevel` as skill and cap.
- `GetLeft` after anchoring costing the square of the list (read from code).
- A fill pass per profession; 30 frames in a first fill; the first window with frames made ahead; a first open against 5 ms.
- Post-call sources on an uncached item; beside another addon's tooltip hook.
- The discovery count after learning.
- The heading entry fix; down from the made item; A on a heading; the right-stick hints.
- The 266 px floor; many reagents; the ring over the box; reagent text at 28 inset; the page atlas' left share.
- Frame levels as reported; the glow over the box's line.
- The Map Pin row's right end, baselines and step from Create under the Gamepad UI.
- The place list's look, drop and flip; B reaching its Escape.
- The wheel after 33c24e0; empty-list and first-choice views after the window of frames; the d-pad through the cards.
- Combat with the window open; an update over a beta.2 save; sharing between two players.
- A specialized character's lines met; the event on picking one (71037).
- The 14 px marks.
- The trainer flicker's cause; a trainer window updating before its list.
- `softinteract` GUID and name at a loot window.
- A group roll; the 1 s roll wait; loot methods.
- Group loot formats; `UNIT_DIED` in a dungeon; a container in either line.
- In a dungeon: a roll, others' loot, a boss, a chest.
- The 127 s window; the lookup outside a dungeon, its language; `TOOLTIP_DATA_UPDATE` for a made-up link.
- `UnitFactionGroup("npc")` for neutral NPCs.
- The rank-book guide claims; the 5 s rank window; an outgrown trainer; a quest rank.
- The three group events; `GUILDBANKBAGSLOTS_CHANGED`; the six window events.
- The 3 s close wait; `IsAnyBagOpen()` after `OnHide`; the bag frame names.
- The Alert Me About child slider; our line's map link, clickable and clean.
- Drops limited to characters with the profession.
- The profession link format; `recipeInfo.learned` in a linked view (71037).
