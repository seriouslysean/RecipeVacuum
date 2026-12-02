# Design

Rules and choices, each with its test or measurement.

- What the game does: the kit's [game.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/game.md).

## Departs from Blizzard

Build on a departure only once approved.

| Blizzard's form | Ours | Evidence | Returns if | Approval |
|---|---|---|---|---|
| ScrollBox and data provider | `ScrollFrameTemplate` at full height, Buttons only near the view | An addon-made ScrollBox is refused at selection (Deck, 71139, 2026-11-30) | An own ScrollBox navigates with no taint | Approved 2026-12-01 |
| Defer once, one pass | Slices: reads 2 then 3 ms, fills 4 ms (`BUILD_BUDGET_MS`) | The 5 ms frame bar; a frame made in a shown list cost up to 11.5 ms | Each read fits the bar in one pass | Pending the one-pass test on the Deck |
| Zero-delay deferral | Fixed waits (`LEARNED_SETTLE`, `SCAN_DELAY`, `ROLL_SETTLE`, `DEFERRED_WAIT`, `REFRESH_DELAY`, `WAIT_SECONDS`) | Each waits for data the client sends later | An event ends the wait | Review approved 2026-11-30: a measured reason or an event each; not done |

- Not departures: frame pools, item waits (`ContinueOnItemLoad`, `ITEM_DATA_LOAD_RESULT`), the addon-menu entry.

## Gamepad

- Write nothing into Blizzard's frames, lists, menus or panels: its secure code refuses what an addon wrote (kit `docs/game.md`, "Gamepad").
- Never add rows or marks to its recipe list, lines to its recipe pane, a filter-menu section, a help tip or a list refresh.
- Never use a menu or dropdown: `MenuUtil.CreateContextMenu` and `Menu.ModifyMenu` entries taint, and `DropdownButton` sets one up.
- Rows we inserted stopped the d-pad (`Navigate`, `SelectButton`, `EnsureIsSecure`), forbade `SetPreferredGamepadInteractTarget` and broke the radial's character window on a tainted "secret number" (Deck).
- Open the map only by Map Pin, the game's `/mappin` on a secure button, clean (Deck, 91a2101): from addon code the map taints, as do moving it open and `/run` in a secure macro (kit decision 0068, Deck, 2026-11-27).
- Raise the secure button to `FULLSCREEN_DIALOG` under the mouse: the window's raised level covered it (Deck, 3300b40).
- Hide the secure buttons on `PLAYER_REGEN_DISABLED`, place them on `PLAYER_REGEN_ENABLED`: protected frames cannot move in combat.
- Step the panel aside while the profession window leaves the left slot: the map pushed it off screen (kit decision 0077).
- Move a position saved on a continent to its zone, also at `PLAYER_LOGIN`: Odd Child was saved on map 1415, 1 of 83.
- Set jump overrides only out of combat and clear them on `PLAYER_REGEN_DISABLED`: a stale one shows the blocked-action message in combat.
- Mark, clear or refresh nothing in combat: `SecureHelper.lua:25-27` refuses overrides and `RefreshButtonGroups`.
- Seen clean (Deck, 71139, 2026-11-30): 43 presses down 64 rows, over a hundred moves, 25 entries, 35 round trips.

### Window of frames

- Keep the scroll child at full height and make Buttons only in view plus `WINDOW_BUFFER`: SmartNavigation scrolls a plain ScrollFrame by engine calls only.
- Never reassign a frame in range or release the cursor's: its recipe must not change as the list scrolls.
- Walk up and down by jump overrides in item order: left alone, down leaves the list for the nearer details.
- Make frames under a hidden holder: in the shown list a pass cost 15.6 to 19.5 ms, under it 0.16 ms a frame (Deck, 71139, 2026-11-30).
- Measured (Deck, d624277): window fill 1.1 ms average, worst 2.3, navigation sync 0.5, worst 3.2, first fill 16 ms over 3 passes.

### Entering the panel

- Anchor the cursor at a row's left edge (`Nav:Prepare`), as `Blizzard_CategoryList.lua` does: small controls beat a wide row's centre (Deck, 71139, 2026-11-30).
- While the cursor is outside, mark ignored every list frame but the return row: each round trip landed four rows lower (Deck, 16929c4).
- Allow entry on a heading only when no row shows: with every band closed, right stayed on the made item (Deck, 89cf20e).
- Set no direction cone: a 10 degree cone sent every row to the output icon (24 of 24).

### Focus scroll

- Scroll a row into view only on `OnSmartNavSelect`, never on hover: a hover after the wheel scrolled the list (Mac, 71139, 2026-11-30).

### Focus glow

- Show the panel's `FrameGlow` while the window's shows, by read-only `HookScript`: in step (Deck, 474192a).
- Point the right stick at our list through `SetScrollFrameForFrame`, restoring the old value on leaving: clean (Deck, 474192a, 385a52f).
- Trace a craft started from the panel: the X prompt crafts the window's selected recipe.

## Panel

- Make the panel a `PortraitFrameTemplate` child of `ProfessionsFrame`: the Gamepad UI treats it as part of the window.
- Use the window's sizes, such as its 304 px list column (`Camelot/Blizzard_ProfessionsCrafting.lua`, `RecipeList:SetWidth(304)`).
- Show it only with the crafting page, on its `Init` and `OnShow`: it showed beside the overview, then went missing after tab switches (Deck, 2026-11-29).
- Always show a ready list, saying why when empty: hiding it left the cursor on nothing (Deck, beta build).

### List

- List a recipe only once found within the chosen level: the client holds 518 Blacksmithing recipes of later expansions.
- Read unlearned recipes from `GetAllRecipeIDs()`: `GetFilteredRecipeIDs()` omits them even with Show Unlearned on.
- Order by required skill, else `maxTrivialLevel`: the client has no learn-at skill.
- Show the skill-up arrow from `relativeDifficulty` and `canSkillUp`: both are real for unlearned recipes (Alchemy 206, Deck, 2026-11-27).
- Ignore Have Materials and Show Unlearned: the latter emptied the panel (Deck, 2026-11-26).
- Read in slices: at 2 ms Enchanting took 78 frames, and at 4 ms slices reached 6.1 ms (Deck, beta build).
- Refresh rows in place on an equal layout signature: otherwise 22 rows rebuilt every 2 to 30 s with no input (Deck).
- Never blank a shown list for its own profession: each craft blanked it 0.25 s (Deck, 2026-11-27).
- Place rows in 4 ms turns behind a transparent list: the prototype froze the window 6 s on 518 rows.

### Tooltips

- Add sources in `TooltipDataProcessor.AddTooltipPostCall`: lines added after the first build vanished on an uncached item (Mac, 71139, 2026-12-01).

### Details

- Split list and details by the window's geometry: a box of varying size covered the cursor.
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

- Open only our own page: the menu runs our function tainted by design (`forceinsecure()`).
- Under the Gamepad UI, say where the page is (kit `docs/game.md`, trap D14).

## Requirements

- Read the other faction's version from the tooltip's `Faction` requirement line.
- Treat a specialization as picked once any made item meets one: the line carries no ID.
- Test unmet against the tooltip's red, `ffff2020`, not `RED_FONT_COLOR`.
- Cache tooltip facts per game build: without it a cold build took 29.7 ms against 8.9 (71091, 2026-11-25).

## First choice

- Draw two preset cards, Friends first and starred, Solo Self Found left off: a third control read as three choices.
- Draw no glow at part or full strength, no rectangular focus glow, no halo on Friends and no side-by-side cards (Deck, 2026-11-29).
- After a pick, set the cursor on the list, then clear the target: the game left it drawn where the card was (Deck, 2026-11-29).

## Trainers

- Never hold a filter change across frames: `TRAINER_UPDATE` rebuilds the list, and it flickered (Deck, 2026-11-27).
- Read learned services once a visit, in one-frame passes, "used" on and off in the same frame.
- Size a pass by tooltip time (`LEARNED_PASS_MS`): by whole-pass time, 18 services took 18 passes, now two (Deck, 0697d24).
- Accept a pass over the 5 ms bar: its two filter calls take 19 to 24 ms (Deck, 2026-11-29).
- Read again on an empty list: otherwise no learned recipe got its trainer (Deck, 2026-11-29).
- Also read where the scan saved a recipe: `IsTradeskillTrainer()` is false for some teachers (Odd Child).

## Loot, quests and vendors

- Read `LOOT_READY` and `LOOT_OPENED`, each window once: `LOOT_OPENED` alone missed auto loot.
- Name an object by the opening cast's target within 6 s: no call names an object by ID.
- Keep a group roll by zone, or by instance inside, and treat a roll of an item looted in the last 120 s as that loot.
- Treat another player's loot line as a sighting: it names no source.
- Name an unnamed dungeon creature by ID once outside, else by a won encounter whose loot event names the item within 5 s.
- Ignore encounter 0: it came for an ordinary creature's rare item (Stockade, Deck, 2026-11-29).
- Ask a name lookup 8 times over 127 s, never inside an instance or in combat, then every 30 s while shown.
- Remove each measurement log in `Troubleshooting.lua` once answered.

## Chat alerts

- Switch every voiced line with Show Chat Alerts, and how much with Alert Me About: Sources, Sightings, Everything.
- Hold counts to the next transition: a window closing, a new zone, a loading screen, a group change.
- Credit a sighting to the latest open window, else the bags, and count only the character's professions.
- Skip a recipe whose source was just recorded: a bought recipe landed in the bags right after (2026-11-28).

## Sources

- Offer Self Found and Friends, and Public once shipped finds exist.
- Keep Solo Self Found's marks, not the choice.
- Whisper only an online friend, on Battle.net one in this game, realm and faction.

### Drops

- Label one creature "Drop", 2 or more in one place "Zone Drop", 3 or more zones "World Drop": the thresholds are our own.
- List a dungeon-only drop only when none of the same recipe names its creature there.

## Known gaps

Each gap: what is missing, who meets it, and what would make it matter.

- The made item's ring covers the rows below it by 6 px. Every player sees it. It waits on a choice: hang the ring from the line, or start rows right of it.
- At a trainer, the learned read can leave the cursor one row off, open a collapsed category and rebuild the list twice a pass. Players at a trainer meet it. It matters on a report or a trace.
- If `TRAINER_UPDATE` runs inside our calls and combat starts between them, it can taint. A player who fights at a trainer meets it. It matters once a taint log shows it.
- The trainer cache maps one service name to one spell. It keeps an old spell ID after a trainer changes it, and grows with each trainer. Every player has it. It matters once one of these is seen.
- A specialization lock can stay stale until the next skill change or reload. Specialized crafters meet it. It matters on a report.
- A group roll's source cannot be read. Every group meets it. It matters if an API gives it.
- Boss loot cannot be read: the dungeon journal does not load (71091). Every player meets it. It matters if the journal loads.
- A shared object has no name until the player finds it. Every player meets it. It matters if an API names objects by ID.
- A linked recipe item the seed lacks is recorded but not counted. Any player can meet it. It matters on a report.
- A character whose own saved file alone is deleted loses its Solo marks. Only that player meets it. It matters once Solo Self Found is offered.
- Alts' lists and counts grow account-wide. Players with several characters meet it. It matters on a report.
- Friends' drop counts do not add up across layers: the first layer's count shows. Players at the Friends level meet it. It matters on a report.
- Translators cannot reorder the drop evidence line's three counts. It matters once a translation needs it.
- AceComm buffers a multipart message before our checks. Anyone who sends to our prefixes can reach it. It matters on a measured cost.
- Options rows on Blizzard's pooled settings list may leave hidden buttons. Switching between toolkit pages many times reaches it. It matters on measured growth.
- Learning a recipe from the bags showed a blocked-action popup once (`cairn:h57tf`). It matters if it comes back: the log then names the function.
- Ranks are not shared. Everyone meets it. It matters on a decision to share them.
- The Ace3 copies' revision is not recorded. Maintainers meet it. Record it at the next update.

## Not seen or measured

### Panel

- Open a profession. The panel shows beside it.
- Switch to another tab. The panel hides.
- Switch tabs quickly, then go back to the recipes. The panel shows again.
- See whether Professions ever sits in the center slot. The code ignores that case.
- Measure the box line's offset against the window's portrait (`LINE_IN_TOP`).
- Measure the portrait corner's vertical overlap. The corner atlas size is not in the source.
- Measure where the box's flourishes end, to the pixel.
- Open the window at its usual 594 px. The details box sits at its 266 px floor.
- Choose a recipe with many reagents. Look at the details' height.
- Look at the made item's ring where it hangs over the box.
- Check reagent text fits at the 28 px inset.
- Look at the panel's dark page, the left share of `Profession-Background-Template2`.
- Read the layout record's `levels`. The box's line is at 499 and the ring at 600.
- Check the focus glow draws over the box's line.
- Learn a listed recipe. The count on the bar goes down by one.
- Look at the book, coin, dice and padlock marks at 14 px. They match the magnifier's height.

### Map Pin

- Under the Gamepad UI, measure where the Map Pin row's right end sits.
- Measure the Create and Map Pin rows' baselines side by side.
- Under the Gamepad UI, step the d-pad from Create to Map Pin. It moves level.
- Open the place list. Look at it.
- Check the place list drops from its button.
- Open the place list near the screen's bottom. It flips above the button.
- Press B in the place list. It closes, as Escape does.

### Gamepad

- Close every band, then press right from the window's pane. The cursor lands on a heading.
- Press down on the made item. The cursor goes to the first reagent, or to Map Pin when none shows.
- Press A on a heading. See what happens.
- Look at the right-stick hints. They show on the scroll frame the stick points at.
- Turn the mouse wheel over the list, on a build from 33c24e0 on. See how it scrolls.
- Open a profession with nothing to list. The panel says why.
- Open a profession on a new character. The first choice shows in the panel.
- Walk the d-pad through the two first-choice cards. See the path it takes.
- Start a fight with the profession window open. No blocked-action message shows.

### Addon menu

- Open the addon menu. Recipe Vacuum has an entry.
- Under the Gamepad UI, see whether the addon menu shows and the pad reaches it.
- Press the entry. The options page opens with no blocked-action line.
- Restart the game. The AddOns list shows the module's icon.

### Tooltips

- Hover a recipe the game has not loaded yet. Its sources still show.
- Do the same with another tooltip addon on.

### Professions

- Check `professionID` is the open expansion's child skill line.
- Check `skillLevel` and `maxSkillLevel` are the character's skill and the rank's cap.
- On a specialized character, check its own requirement lines come back met, in white (71037).
- Pick a specialization. See which event fires (71037).
- Check the profession link format is `|Htrade:<GUID>:` (71037).
- Open another player's profession. Check `recipeInfo.learned` means that player knows the recipe (71037).
- Talk to a neutral NPC. Read what `UnitFactionGroup("npc")` gives.

### Timing

- Time the recipe read at 3 ms a slice. See whether it stays under the 5 ms bar.
- Find the 54.46 ms peak's cause. A trainer scan and the unlearned read in one frame make about 55 ms.
- Time how long a search's items take to load.
- Measure whether reading `GetLeft` after anchoring makes a build grow with the square of the list. The claim is read from code.
- Time one fill pass for each profession.
- Count the frames a session's first fill makes. Expect about 30.
- Time the first window with the details' frames made ahead.
- Time a first open of the final build against the 5 ms bar.

### Trainers and ranks

- Measure the trainer flicker's cause. The source says `SetTrainerServiceTypeFilter` fires `TRAINER_UPDATE`, which rebuilds the list.
- Visit a trainer whose window updates before its list arrives. See what the learned read finds.
- Check Ainethil trains Artisan Alchemy, as guides say.
- Check the Expert books are sold by the vendors guides name.
- Check Artisan Cooking, First Aid and Fishing come from quests, as guides say (Triage for First Aid).
- Check manuals teach a gathering profession without a trainer, as guides say.
- Use a rank book. The cap rises within the 5 s window and the rank is recorded.
- Visit a trainer the character has outgrown. See what rank it records.
- Turn in a rank quest (Nat Pagle). The rank is recorded.

### Loot and dungeons

- Open a loot window. Check `UnitGUID("softinteract")` matches the loot source's GUID.
- Check `UnitName("softinteract")` can be read then, inside a dungeon too.
- Roll on a recipe in a group. Read what is recorded.
- Check the 1 s roll wait puts the player's own loot of the item first.
- See which loot methods the client offers, and which a dungeon group uses.
- Watch another player loot a recipe. Check the loot line matches the game's formats.
- Check `UNIT_DIED` fires in a dungeon.
- Watch a container opened in a group. See whether either loot line shows it.
- Roll on a recipe in a dungeon. Read what is recorded.
- Watch another player loot a recipe in a dungeon. Read what is recorded.
- Loot a recipe from a dungeon boss. Read what is recorded.
- Loot a recipe from a dungeon chest. Read what is recorded.
- Leave a dungeon with an unnamed drop. See whether its name comes within the 127 s window.
- Run the creature name lookup outside a dungeon. See whether it names the creature.
- Check the lookup answers in the client's language for a creature never seen.
- Check `TOOLTIP_DATA_UPDATE` comes for a made-up creature link. If it does, it can replace the timer.
- Find out whether a recipe drops only for characters with its profession. The `drop kept` log lines carry the looter's level and skills.

### Chat alerts and bags

- Join, change and leave a group. Check `GROUP_JOINED`, `GROUP_ROSTER_UPDATE` and `GROUP_LEFT` fire.
- Open the guild bank. Check `GUILDBANKBAGSLOTS_CHANGED` fires when its items arrive.
- Open and close the auction house, bank, trade and mail. Check the six window events fire as documented.
- Close a window while a recipe item still loads. Time the closing line's wait, up to 3 s.
- Close the bags. Check `IsAnyBagOpen()` is false by the next frame after `OnHide`.
- Check the bag frame names, the combined bag frame and `ContainerFrame1` onward, are the client's.
- On the Deck, turn Show Chat Alerts off. Alert Me About greys out under it.
- Click the map link in one of our chat lines. The map opens.
- Click it under the Gamepad UI. Navigation stays clean.

### Sharing and saves

- Install this build over a beta.2 save. See how the save loads.
- Share finds between two players. See what arrives.
