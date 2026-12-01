# Client notes

What WoW Forever's client does where the addon depends on it.

- Measured in game on build 1.60.1.71037 unless a build is named.
- Blizzard's UI source for this client: [Gethe/wow-ui-source, `forever` branch](https://github.com/Gethe/wow-ui-source/tree/forever).
- Log lines are logfmt, written by the kit from `toolkit:Trace(ns.module, "event", "key", value, ...)` (kit `docs/standards.md`, "Working build"; kit decision 0067).
- Measurements quoted from logs before 2026-11-27 keep the older prose form:

| Older prose form | Logfmt form |
|---|---|
| `UI panel shown with …` | `list shown id=… rows=… groups=… ms=… frames=…` |
| `UNLEARNED profession N: … known recipes marked met` | `known id=N found=… new=… no_trainer=…` |
| `TRAINER scan of N services …` | `trainer scan services=N steps=… ms=…` |
| `TRAINER learned pass …` | `trainer pass n=… npc=… used=…` |
| `SEEN …` | `window …`, `recipe seen …`, `shown profession …` |
| `LAYOUT …` | only from the Window Layout [Record] row |

## Departs from Blizzard

- Each row is a job where the addon does not use Blizzard's form (kit `docs/standards.md`, Part 1 rule 8 and Part 3, "Blizzard's form").
- Build on a departure only once approved; until then it is pending, and the row says what would settle it.

| # | Blizzard's form | What the addon does | Reason and measurement | Would return to Blizzard's form if | Approval |
|---|---|---|---|---|---|
| 1 | A list is a data provider and a ScrollBox, which makes only the rows in view | A plain `ScrollFrameTemplate` at the list's full height; own Buttons only for items near the view, at their true tops, moved as the list scrolls (`List.lua`; "Window of frames") | Rows inserted into Blizzard's recipe list stopped the d-pad (`EnsureIsSecure`; "Gamepad", Deck). SmartNavigation scrolls a plain scroll frame with `SetVerticalScroll`. A pool of one screenful of relabelled rows stuck the d-pad at the last row shown (Deck, 2026-11-26; kit standards, "Gamepad UI"). An addon-made ScrollBox is refused at selection (Deck, 2026-11-30, "A ScrollBox of our own under the Gamepad UI"). The window never reassigns a frame while it is in the window | a ScrollBox of our own, filled only with our data, navigates by d-pad on the Deck with no taint | pending: works on the Deck with a gamepad on builds 02037ad onward (Deck, build 71139, 2026-11-30: no refusal); release asked for 2026-11-30; no other approval recorded |
| 2 | Frames are reused through `CreateUnsecuredFramePool`, made when needed | The same: two pools, rows and headings, made when the view needs a frame ("Window of frames"). The details' frames are made ahead, one a frame ("Frame pool") | Not a departure for the list. The details' frames follow a measured 21.6 ms first draw | nothing to return to | closed |
| 3 | Work is deferred once and done in one pass | The recipe, trainer and bank reads run in slices under a time budget (2 and 3 ms in `Unlearned.lua`; `Record.lua`, `Heard.lua`). A list's first fill places the view in turns of 4 ms (`BUILD_BUDGET_MS`) | The kit's 5 ms frame bar (kit standards, "Performance"). A cold row's recipe and tooltip reads, and a frame made while the window works, cost up to 11.5 ms ("Window of frames"). Not measured: each read in one pass on the Deck | each read measures under the frame bar in one pass | pending |
| 4 | Item data is waited for with `Item:ContinueOnItemLoad`, or asked with `C_Item.RequestLoadItemDataByID` and answered by `ITEM_DATA_LOAD_RESULT` (`Blizzard_APIDocumentationGenerated/ItemDocumentation.lua`) | Both, each where it fits: `ContinueOnItemLoad` for one item a draw waits on (`Sources.lua` `ns.ReadSpecialization`, `Details.lua` reagent names); the request and event where many items answer one handler (`Sources.lua` `ns.GetTaughtRecipe`, `Heard.lua`); `GET_ITEM_INFO_RECEIVED` for a vendor's stock (`Record.lua`) | Not a departure: every wait is one of Blizzard's two documented forms (read 2026-11-30). Each `ContinueOnItemLoad` site keeps a table so an item is asked once however often drawn | nothing to return to | closed 2026-11-30: no change |
| 5 | A burst is coalesced with a zero-delay deferral | Fixed waits: 0.5 s for our own `TRAINER_UPDATE`s (`LEARNED_SETTLE`), 0.2 s for late service names (`SCAN_DELAY`), 1 s before a roll is read (`ROLL_SETTLE`), up to 3 s for a window's items (`DEFERRED_WAIT`), 1 s after a burst of new recipes (`REFRESH_DELAY`), up to 1 s for names and factions (`WAIT_SECONDS`) | Each waits for data the client sends later; the reason is at the constant. Not measured: how long a search's items take to load; whether an event marks the end of each wait | an event is found that ends the wait | review approved 2026-11-30: each gets a measured reason or an event; not done |
| 6 | An addon declares `AddonCompartmentFunc` in its TOC for the game's addon menu | The same: three TOC fields name three globals in `Settings.lua`; a press opens our options page by the kit's `OpenOptions` out of combat; hover shows the title in `GameTooltip`. No minimap icon ("Addon menu") | Not a departure. Not measured in game: the addon menu under the Gamepad UI | nothing to return to | approved 2026-11-30: addon-menu entry, no minimap icon; built, awaiting its game check |

The gamepad pieces below use Blizzard's own markers and templates on our frames, or set a value Blizzard's windows also set. None writes a field on a Blizzard frame.

| Piece | Departure? | Form and source |
|---|---|---|
| Ignore marks on the made item, headings and other rows while the cursor is outside the panel (`Nav:ApplyIgnore`) | No: Blizzard's marker on our frames | `SmartNavigation_MarkFrameIgnored` (`Blizzard_GamepadSmartNavigation/Utility.lua:46`), as Blizzard marks its own frames (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:1382`) |
| Left-edge cursor anchor on rows and headings (`Nav:Prepare`) | No: Blizzard's form for wide rows | `SmartNavigation_SetCustomCursorAnchorPointForFrame` (`Utility.lua:169`), as `Blizzard_Settings_Shared/Blizzard_CategoryList.lua:105-106` does for its list rows |
| Right-stick hand-over (`Nav:StickFor`) | Not in form, but the one place we change shared gamepad state | `SmartNavigation:SetScrollFrameForFrame` on the Professions window's record through its wrapped call (`SmartNavigation.lua:1017-1030`), as `Blizzard_WorldMap.lua:603` and `:624` do for their own window. It writes a value the window also sets (`Blizzard_ProfessionsFrame.lua:704`); the value read first is put back when the cursor leaves |
| Focus glow (`Nav:Glow`) | No: our frame's own `FrameGlow` from the template, with a read-only `HookScript` on the window's glow | `SharedUIPanelTemplates.xml:599`, `Blizzard_SharedXMLBase/FocusEffects.lua:108-125` |
| Right-stick hint (`Nav:Hints`) | No: our own instances of Blizzard's virtual template | `Blizzard_GamepadSharedUtility/InputPrompts/ScrollBarHint.xml` |

## Gamepad

Under the Gamepad UI (Steam Deck), Blizzard's code refuses to run on anything an addon wrote. So write nothing into Blizzard's frames, lists, menus or panels, and open none of its windows, for every input method.

### Measured taint

- `SmartNavigation.lua` `EnsureIsSecure` stops on anything addon code wrote: rows inserted into the profession recipe list stopped the d-pad (stack: `Navigate`, `SelectButton`, `EnsureIsSecure`).
- `ADDON_ACTION_FORBIDDEN` named Recipe Vacuum for `SetPreferredGamepadInteractTarget`.
- Opening the character window from the gamepad radial failed: "attempt to compare a secret number value (execution tainted by 'RecipeVacuum')".
- `MenuUtil.CreateContextMenu` and `Menu.ModifyMenu` entries from addon code taint.
- Opening the world map from addon code under the Gamepad UI taints; so does moving an open map to another zone, and a `/run` line in a secure macro (kit decision 0068, Deck, 2026-11-27).

### Never add

- Unlearned rows in Blizzard's recipe list; source marks on its rows.
- A source line, item row or map button in Blizzard's recipe pane.
- A Recipe Vacuum section in Blizzard's filter menu.
- A first-run help tip.
- Any call that refreshes Blizzard's list.
- Unlearned recipes live in Recipe Vacuum's own panel beside the window, fed by `ns.GetUnlearnedRecipes`.

### Map Pin opens the map

- Map Pin opens the map out of combat through a secure button over our control; its macro is the game's own `/mappin <map> <x> <y>`.
- Blizzard's handler sets the waypoint and opens the map on its zone (`WaypointLocationDataProvider.lua:213-229`); clean on the Deck (build 91a2101).
- The press then reaches our control, which super-tracks the pin and says so.
- The profession window is toplevel (`Blizzard_ProfessionsFrameBase.xml:5`); its raised level (10 or 11) puts our control over the secure button (raised level 0; `Raise()` did not change it; Deck, Gamepad UI off).
- So the secure button takes the `FULLSCREEN_DIALOG` strata while the mouse is on it (Deck, build 3300b40, the map opened).
- Blizzard closes the profession window as the map opens, under the Gamepad UI and on a screen too narrow for both; our control's part then runs on the press.
- After that the mouse gets no release; the gamepad does, and that release pins nothing (Deck, build 4d61d0a).
- Protected frames cannot be hidden or moved in combat: hide and unanchor the secure buttons on `PLAYER_REGEN_DISABLED`, place them again on `PLAYER_REGEN_ENABLED`.
- In combat Map Pin and the place list are greyed out; the tooltip gives the game's `ERR_NOT_IN_COMBAT`.
- Once a session, if the profession window is open when combat starts, the Vacuum says why (docs/voice.md). One behaviour, no combat fallback.
- The map takes the left panel slot and pushes the profession window to the center, which ran our panel off screen.
- So the panel steps aside whenever the profession window is not in the left slot, as when Looking For Group takes the center (kit decision 0077).

### Positions on a continent

- `C_Map.GetBestMapForUnit("player")` can give a continent: Odd Child was saved on map 1415 (Eastern Kingdoms), 1 of 83 saved positions, cause unknown.
- `ns.ZonePosition` moves such a position to the zone under it when saved (our visits and a peer's rows, through `ns.NoteNPC`).
- A pass at `PLAYER_LOGIN`, when map data is there, moves any saved NPC or object position (trace `positions repaired moved=N`).
- No drop spot was saved on a continent (Deck and Mac saves, 2026-11-27).
- The read still converts, so a `zone position` trace after that pass means a position the pass missed (kit decision 0078).
- Not a schema migration: that would run at load, possibly before map data, and never again.

### A ScrollBox of our own under the Gamepad UI

Seen: Steam Deck, Gamepad UI, build 1.60.1.71139, 2026-11-30, working builds 9a87f0b and 9e7b93d, twice (15:14:02 and 15:19:20).

- Steps: replace the plain scroll frame with a `WowScrollBoxList` and `MinimalScrollBar`, a `CreateScrollBoxListLinearView` with `ProfessionsRecipeListRecipeTemplate` rows and a 12-row data provider, made by addon code as a child of the list area.
- Then `SmartNavigation:RefreshButtonGroups()` out of combat (log: `scrollbox test shown=true rows=12 frames=11 refreshed=true`).
- Open Alchemy, move the cursor right to the made item, then up toward the rows.
- Result: the cursor reaches the details, never a row.
- The move is refused with "Interface action failed because of an AddOn", from `EnsureIsSecure` (`Blizzard_GamepadSmartNavigation/SmartNavigation.lua:74-84`) via `SelectButton` (`:652`) from `Navigate` (`:1575`).
- The rows are found (11 frames after the refresh): the refusal is at selection, not discovery.
- Reading: selecting a button in a ScrollBox runs the ScrollBox's Lua methods and the row's `GetElementData` (`HandleScroll`, `:1087-1178`), addon-written on an addon frame.
- A plain ScrollFrame is scrolled with engine methods only, which is why the panel's list navigates.
- Blizzard guards only discovery of such a frame (`Utility.lua:292-295`).
- Retest on a new build with the same steps; working build 9e7b93d has the `scrollbox` command that ran it.

## Addon menu

Read from source 2026-11-30 (`Blizzard_Minimap` and `Blizzard_AddOnList`, `forever` branch).

- The AddOns list (`Blizzard_AddOnList/AddonList.lua:390-402`) reads `IconTexture`, then `IconAtlas`, drawn as `CreateSimpleTextureMarkup(path, 20, 20)` before the title; with neither, `INV_Misc_QuestionMark`.
- The addon menu (`Blizzard_Minimap/Mainline/AddonCompartment.lua:102-150`) lists each enabled addon whose TOC has `AddonCompartmentFunc`, with title and `IconTexture` or `IconAtlas` at 16 by 16 on the right (lines 31-42).
- The Camelot file only wraps `OnLoad` and the button's look.
- `AddonCompartmentFuncOnEnter` and `AddonCompartmentFuncOnLeave` are optional.
- The fields name globals: a press calls `_G[name](addonName, buttonName)`; hover and leave call `_G[name](addonName, menuButton)` (lines 113-141).
- Each call runs `forceinsecure()` first (line 121), so the function runs tainted by design; ours opens only our own page.
- A press does what `/recipevacuum` does: the kit's `OpenOptions` selects our category; under the Gamepad UI, where selecting is blocked (kit `docs/clean-paths.md` D14), it says where the page is.
- In combat a press does nothing.
- TOC `IconTexture`: `Interface\AddOns\RecipeVacuum\Art\Icon`, the module's logo, drawn by the AddOns list and the addon menu.
- The panel's portrait is the stock `INV_Gizmo_01` (`PORTRAIT_ICON`, `Panel.lua`).
- Both surfaces draw the icon at 16 to 20 px, where the logo's fine lines soften on its blue sheet.
- The sheet has no frame, so its dark edge sits level with the game's icons beside it (AddOns list, Mac, build 71139, 2026-12-01; toolkit `docs/logos.md`, "In-game icon").

Not seen in game:

- The icon in the AddOns list after a restart on the final file.
- The addon-menu entry itself.
- Whether the Gamepad UI shows the addon menu or reaches it with the pad (no gamepad branch in source).
- Whether the press opens the page without a blocked-action line.

## Panel

- `Panel.lua`, with `Navigation.lua`, `List.lua` and `Details.lua`, draws the character's found and unlearned recipes beside the Professions window.
- Seen on the Deck (2026-11-26): the d-pad reaches the panel and scrolls to the bottom; nothing is blocked.

### Placement and frame

- A child of `ProfessionsFrame`: shows and hides with the window; the Gamepad UI treats it as part of it.
- Anchors to `ProfessionsOverviewTab`'s top right, 60 px up to the window's top (Camelot `Blizzard_ProfessionsFrame.xml`; all tabs share one x).
- Takes the window's height whenever it shows.
- About 230 px are free right of the tab column at 1280x800 before the quest tracker.
- 314 wide (`PANEL_WIDTH`: 276 list, 8 left inset, 20 scroll bar column, 2 x 5; layout record, build 71139, 2026-11-30); may overlap the tracker a little.
- A `PortraitFrameTemplate` (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:658`), as the window is (`Blizzard_ProfessionsFrameBase.xml:5`): the window's outline, alternate heading art, a top-left icon.
- `SetTitle`: the name and the version in a dim color escape, one string; "dev" in a working build, the copy's short commit and second in a Deck copy.
- `SetTitleOffsets(nil, -5)`: the close button is hidden; the panel follows the window.
- `SetPortraitToAsset` with `INV_Gizmo_01` (`PORTRAIT_ICON`): a round portrait crops the square logo, which the TOC's `IconTexture` keeps for the AddOns list and menu.
- Art is the window's own under Camelot, which hides the list's inset border (`Camelot/Blizzard_ProfessionsFrame.lua:136-141`) and the schematic form's inset frame (`Camelot/Blizzard_ProfessionsCrafting.lua:18`).
- The frame's `Bg` is `Profession-Background-Overview` with its top streaks hidden.
- The dark page and title band: the left share of `Profession-Background-Template2` (665 x 570, drawn at 3, -21, `Blizzard_ProfessionsFrame.xml:71`).
- That atlas has no pane borders (decoded atlas file from wago.tools, build 1.60.1.71139).
- The list area is only the `Professions-background-summarylist` atlas, no border.
- The list area sits 5 px in from the frame's left, right and bottom, as the window's list does (`Blizzard_ProfessionsCrafting.xml:138-139`).
- The recipe column is 304, Forever's width for the window's own (`Camelot/Blizzard_ProfessionsCrafting.lua:25`, `RecipeList:SetWidth(304)`).
- 304 = 276 list + 8 left inset + 20 scroll bar column + 2 x 5; the window's `ScrollBox` runs from x 8 to right -20 (`Blizzard_ProfessionsRecipeList.xml:76-79`).

#### List clip

- Rows end at the details' frame line: `DETAIL_GAP` is minus the 5 px bottom inset, so the clip edge is the box's top.
- Blizzard (record, build 71139, 2026-11-30, Deck, px from the window's top-left): rows' clip 584, list art 589, window bg 592, frame 594.
- The visible line under Blizzard's rows is the list art's brown band, 584 to 589; the last row is cut at its top edge (zoomed screenshot), so the clip ends 0 px above the line.
- Sources: `Blizzard_ProfessionsRecipeList.xml:76-79` (the `ScrollBox` 5 above its list); `Camelot/Blizzard_ProfessionsFrame.lua:140` hides the list inset.
- Ours: the details' top is 290 and its line starts there (screenshot: 289 to 290 from the panel's top), so the clip ends at 290.
- View pad 5 top and bottom (`Blizzard_ProfessionsRecipeList.lua:15-20`; ours `LIST_PAD`): the last row scrolls 5 px clear of the edge.
- The made item's ring is drawn from 284, so rows pass behind it for 6 px (284 to 290) over x 13 to 52.
- Open decision: hang the ring from the line (`RING_RISE` 0), or start rows right of the ring; neither applied without the owner's choice.
- Not measured: the line's exact offset in the box (`LINE_IN_TOP`, against the window's portrait).

#### Top and corner

- The portrait corner stands 13 px outside the frame (`NineSliceLayouts.lua:20`); tabs begin 60 px below the window's top.
- So the panel keeps 2 + 13 from the tab column, and no corner covers a tab.
- Not measured: the vertical overlap (the corner atlas size is not in the source).
- Content starts 40 px below the frame's top (`CONTENT_TOP`): the window's `RankBar` is at y -40 (`Blizzard_ProfessionsCrafting.xml:199`).
- The top edge art is taller than the 21 px where the background starts (`SharedUIPanelTemplates.xml:629`); a line placed higher was clipped (Deck, 2026-11-26).
- The discovery bar sits there.
- The list area starts at the top of the crafting page's `RecipeList`, read when shown (72 px below the window's top, `Blizzard_ProfessionsCrafting.xml:157`), so our header matches the window's.
- No separate count line.
- The list's background is drawn at the page list's full height and clipped at the list's end: the list reads as a closed box, as the window's does.
- The gap the details' ring hangs into shows the page; a background run into the gap read as a stray bar (Deck, 2026-11-27).

#### When it shows

- The crafting page's `Init` wants the panel only while the crafting page is shown; the page's `OnShow` asks again.
- Why: the window runs `Init` while the overview is up; the panel showed beside the overview, listing the last profession (Deck, 2026-11-29, 09:54 and 12:47).
- Why `OnShow` too: the page's `OnHide` clears what the panel wants, and can come after the next profession's `Init`, so the page shows with no `Init` (read from code; seen as the panel missing after quick tab switches, Deck, 2026-11-29).
- Not seen in game: either fix on the Deck.
- Other windows: a post-hook on `UpdateUIPanelPositions` reads `GetUIPanel("center")`; the panel hides while another window holds it.
- Not seen in game: whether Professions itself ever sits in the center slot (the code ignores that case).

#### Rank mark

- `Ranks.lua` augments Blizzard's rank bar; it never replaces it.
- Our Button under `UIParent`, strata HIGH, so it draws over the window.
- Shown and hidden with the crafting page by hooks on its `OnShow` and `OnHide`.
- Anchored to the window's link button or rank bar only to read their position: nothing is written into a Blizzard frame.
- Not a child of the page (the Gamepad rule) nor of our panel (which hides when it has nothing to list).
- It is how a player finds the next rank's trainer, so it must stay reachable by d-pad.
- Never marked ignored for navigation; no jump override.
- The d-pad reaches it as the nearest button between the window and the panel (Deck, 2026-11-26).

### List

- Which recipes: the show rule and rank bands in `docs/data.md` ("Show rule", "Required skill").
- The skill line is the page's `professionInfo.professionID`.
- Not seen in game: that this is the open expansion's child line on Forever.
- Not seen in game: that `skillLevel` and `maxSkillLevel` on the page's `professionInfo` are the character's skill and the rank's cap.
- Order: ascending required skill, then name.
- No known requirement: use `maxTrivialLevel`, the nearest threshold `TradeSkillRecipeInfo` gives (`TradeSkillUITypesDocumentation.lua`; `ns.SkillOf`).
- The client has no field for the skill a recipe is learned at.

#### Scroll frame

- A plain `ScrollFrameTemplate` with Blizzard's `MinimalScrollBar` (the recipe list's bar), thumb sized to the share in view.
- While the list fits, the bar stays with arrows off and no thumb, as the window's recipe list shows its own (Mac, build 71139, 2026-12-01).
- Own Buttons only for items near the view ("Window of frames"): SmartNavigation only calls `SetVerticalScroll` on a plain scroll frame.
- The bar's 20 px column is always reserved, so rows keep one width.
- The details' bar hides while they fit; its column is reserved only while it shows.

#### Rows

- `ProfessionsRecipeListRecipeTemplate` Buttons (`Blizzard_ProfessionsRecipeList.xml:134`), made with `CreateFrame` and filled directly.
- The template needs no ScrollBox or data until `Init`, which is never called.
- 20 high, 1 px between (`Blizzard_ProfessionsRecipeList.lua:16-20`), indented 10 under the heading, 5 px list padding.
- `GameFontHighlight_NoShadow`, the template's hover (`Professions_Recipe_Hover`) and selected looks, no icon.
- Our `OnEnter` and `OnLeave` replace the template's: theirs read a ScrollBox element.
- Blizzard's skill-up slot (26 x 15, 9 px left of the row) holds the arrow or stays empty; the name starts 4 px after it.
- No skill number on a row, matching the vanilla look; the required skill is in the details.
- Marks (source types) stack from the right edge.
- Name white when the skill can learn it now.
- Name grey (`DISABLED_FONT_COLOR`) when the required skill is higher, or the recipe is `disabled` or locked by a specialization; white under the cursor.
- Skill-up arrow: Blizzard's `Professions-Icon-Skill-High`, `-Medium`, `-Low` for Optimal, Medium, Easy (`Blizzard_ProfessionsRecipeList.lua`, `SetRecipeInfo`), when `canSkillUp` is true and the name is not dim. Trivial shows none.
- For unlearned recipes the client's `relativeDifficulty` and `canSkillUp` are real (Deck, 2026-11-27; docs/data.md, "Skill-up arrows").
- Alchemy at 206: 0 x29, 1 x3, 2 x2, 3 x9, `canSkillUp` true. At a rank cap (First Aid and Cooking 150/150) `canSkillUp` false for every recipe.
- A bracketed count after the name: how many the bags and bank could make (`Blizzard_ProfessionsRecipeList.lua:228`, `SetCraftableCount`).
- The client counts only learned recipes, so count an unlearned one from its basic reagents, read once per recipe.
- A schematic not loaded yet counts 0 and is asked again on the next redraw.
- `BAG_UPDATE_DELAYED` refreshes the counts; a bank slot change only clears the held counts, and the next redraw reads them.

#### Headings

- `ProfessionsRecipeListCategoryTemplate` Buttons (`Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml:122`, a `ListHeaderVisualTemplate` from `Blizzard_SharedXML/ListTemplates.xml:22`).
- 25 high, `Game15Font_Shadow` title in `NORMAL_FONT_COLOR`, the plus or minus `CollapseButton` at the right, the progress bar hidden.
- One heading per rank band with recipes (bands of 75 by required skill).
- Text: the rank spell's subtext ("Journeyman", `C_Spell.GetSpellSubtext`, `ns.BandTitle`; `docs/data.md`, "Rank spells"); the spell's name is only the profession's.
- With no rank spell known: "Skill 76 to 150".
- Unlearned rank spells load only when asked, so the heading draws again when the spell's data arrives.
- Collapsed, a heading shows the found count as a smaller dim "[n]" (`GameFontDisableSmall`, a second font string after the title's width).
- A click, or A on the gamepad, toggles a band with our own `OnClick`; the list's would toggle a ScrollBox node.
- No menu or dropdown: they taint ("Gamepad").
- Every band starts open, as Blizzard's categories do; one the player closes stays closed for the session (`Blizzard_ProfessionsTemplates.lua`, `collapses`).

#### Spacing

- Follows Blizzard's tree: a category holds a 1 px `topPadding` element above its recipes and a 10 px `bottomPadding` one below (`Blizzard_Professions.lua:960-974`; extents `Blizzard_ProfessionsRecipeList.lua:127-133`).
- Each is followed by the view's 1 px spacing, so an open category ends 12 px after its last row.
- Headings are 20 + 5 (`:108-132`).
- A collapsed band has no children, so none of that.

#### Empty lists

- A ready list always shows.
- Why: hiding an empty panel left the gamepad cursor on nothing after the first choice, and the panel came back only when a recipe was linked in chat (Deck, beta build).
- An empty list says why, as the game's own windows do.
- Nothing found yet: a gold heading and a line on what to do (as the quest log's "No quests available", the profession book's "First Profession" over "Visit a profession trainer...").
- A search or filter matching nothing: the window's own `PROFESSIONS_NO_JOURNAL_ENTRIES`, in its place and size (`Blizzard_ProfessionsRecipeList.xml:13-17`: `GameFontNormal`, 200 wide, 60 down).
- Cost: a character who learned everything found sees an empty panel beside the window.

#### Filters

- Read from `C_TradeSkillUI` as `Blizzard_Professions.lua` reads them (`GetCurrentFilterSet`).
- The search box text, folded with `CaseAccentInsensitiveParse`; `HookScript` on the recipe list's `SearchBox` `OnTextChanged`.
- `GetOnlyShowSkillUpRecipes`: hides recipes whose `relativeDifficulty` is trivial.
- `GetOnlyShowFirstCraftRecipes`: `firstCraft`.
- Not followed: "Have materials" (nothing unlearned is makeable).
- Not followed: "Show unlearned"; Forever turns it off by default, and it emptied the panel on the Deck (2026-11-26).
- Not applied: inventory slot, category and source filters; they have getters for the state but none that places a recipe in a slot or category.

#### Reading in slices

- The unlearned recipes are read in slices: 2 ms in the first frame, 3 ms a frame after (`wait_ms` in the `recipes read` line is ask to list).
- At 2 ms throughout: a new character's Enchanting took 78 frames for 174 ms of work, over a second before the list showed (Deck, beta build).
- At 4 ms: 28 frames; most slices 4.0 to 4.4 ms, some 5.6 and 6.1 ms, over the 5 ms bar by one recipe's cost (Deck, beta build). So 3 ms.
- Not measured: the read at 3 ms.
- Slices of 8 to 17 ms appear at every setting: one client call that cannot be split.
- The read also runs while the first choice is up, so a pick waits only for the summaries (18 to 69 ms).
- `ns.GetUnlearnedRecipes` is a coroutine per profession. In one frame the cold read took 26.5 ms on the Deck, the panel update 44.5 ms.
- Kept in two stages per profession.
- Stage one, the client's answer: the unlearned candidates and the categories its learned recipes establish. A recipe learned clears it.
- A rank or cap change, found by comparing `GetProfessionInfo` before and after, only reads each candidate's difficulty again.
- `SKILL_LINES_CHANGED` fires for every skill line, three times at each login.
- Stage two, ours: source summaries, categories, the list. A found source clears only it, so a find costs no client read.
- `ns.LinkPending` yields after each item; one item's tooltip is the indivisible part, logged `item linked id=N ms=X` from 1 ms.
- The finish trace names each stage's ms and the worst slice's stage.
- The panel holds back while the read runs and draws when it ends (`ns.RequestPanel`).
- Window opens and `TRADE_SKILL_DATA_SOURCE_CHANGED` do not clear it.
- Working-build timings: "unlearned slice", "panel update list", "layout", "details"; trace "recipes read id=N slices=S".

#### Refresh and rebuild

- Refresh events: the page's `Init`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`, `NEW_RECIPE_LEARNED`, `SKILL_LINES_CHANGED`, `BAG_UPDATE_DELAYED`.
- A filter change makes the client send `TRADE_SKILL_LIST_UPDATE`, which rebuilds the page.
- Every trigger only asks for a rebuild on the next frame: one build runs however many asks.
- The panel lays out its items and a signature: profession, search text, each band with its open state and count, the recipe IDs of open bands in order.
- An equal signature changes only the text, colors and marks of the rows already there, refreshed in place.
- So a skill rise, a refreshed cache or the window's repeated list events never move a row under the gamepad cursor.
- Without it the Deck log showed 22 rows rebuilt every 2 to 30 s with no input.
- A shown list never blanks for its own profession.
- Why: each finished craft redrew the list and it vanished for about 0.25 s (Deck video, 2026-11-27 12:57).
- A craft's skill rise fires `SKILL_LINES_CHANGED`; a rank or cap change clears the summaries (`Unlearned.lua`, `ForgetSummaries("a rank or cap change")`), so the next `GetListedRecipes` is a fresh sliced read and returns nil for a frame.
- Nil for the profession already shown keeps the list up (`list kept id=N reason=reread`); the read's end, with the same content, refreshes in place.
- A real content change of a shown list (a search, a new find) relabels its rows while the list stays up (`list build id=P rows=N shown=kept`).
- Only a new profession is hidden until its view is placed.
- Seen (Steam Deck, build 3cefaa4, 2026-11-27): a skill-up from smelting and one from an enchant (Strange Dust) refreshed counts with no blank redraw.

#### Build cost

- Filter the list before any row exists.
- Place rows in steps of at most 4 ms (`BUILD_BUDGET_MS`); the budget ends a frame whatever the work, with at least one item advancing.
- Keep the list transparent until every item in the view and one view below is placed (`Reveal`, trace `list visible rows=N ms=X`).
- Build the rest behind it in the same steps; set the child's full height up front so the scroll bar is right.
- Set the navigation jumps again at the reveal and at the end; rows past the built ones appear as built if the player scrolls ahead.
- A build with enough frames is one fill pass, visible at once.
- When names or factions are still loading, the first show waits up to 1 s (`WAIT_SECONDS`), then one retry.
- Compute a row's label width from the row's known width, the marks' sizes (`ns.MarkWidth`) and cached text widths. Never read it back with `GetLeft` after anchoring: that forces a layout pass over every anchored row, so a build grows with the square of the list (read from code, not measured).
- A row writes only what changed; the in-place refresh (bags, counts, colors) runs in budgeted steps.
- A reagent's held count is read once until `BAG_UPDATE_DELAYED` or a bank slot change (`craftable.held`).
- `list shown` and the `panel build` timing cover only the build steps; the list read, details, reveal and jumps are outside (`panel update` and the worst-frame figures name them).
- The build's end line gives frames used, the worst frame and the most items in one frame.
- Judge a row change by `window moved` (`ms`, `place_ms`) and `worst_frame_ms` of `list shown`.
- Not measured: the per-profession cost of one fill pass.

Measurements behind the budget:

| Run | Result |
|---|---|
| Prototype, first Deck run | profession window froze about 6 s: 518 rows (every unlearned Blacksmithing recipe, later expansions included) built three times in one second |
| Whole build before the reveal, Deck, first window of a session | about 4.5 s while rows were created |
| Deck, build 1126.1644 | 133 rows in 1023.7 ms over 136 frames |
| Same | 151 rows under 4 bands in 1208.1 ms over 154 frames; row creation 1128.7 ms (about 7.5 ms a `ProfessionsRecipeListRecipeTemplate` row, one a frame under the 4 ms budget); everything else under 50 ms; a fixed pool of 60 was too small |
| Deck, build 1126.1713 | 58 rows in 24.6 ms over 1 frame (count 9.1, lock 8.5, show 1.9, marks 1.1); 60 rows in 23.6 ms over 1 frame; the same 60 warm 7.8 to 8.0 ms |
| Same session, game's own figures | peak 54.46 ms; 74 frames over 5 ms, 39 over 10 ms; earlier sessions peaked at 1.5 to 4.2 ms |
| Row cost | cold 0.1 to 0.2 ms (the schematic for reagents, the item's tooltip for its lock); warm under 0.07 ms |
| A cold 60-row list now | about 6 frames of 4 ms plus one row |

- Not measured: the cause of the 54.46 ms peak. The saved timings show `trainer scan` at 16.5 to 21.3 ms average, 24 to 30 ms slowest, and `unlearned recipes` at 31.2 ms slowest; together about 55 ms if a trainer visit lands both in one frame.
- The working build times `heard <event>` for every `Heard.lua` event and `panel update` (the whole redraw), so a Deck session's PERF lines name it.

#### Tooltips

- A row shows the game's own tooltip for the made item (`GetRecipeSchematic`, `outputItemID`, `GameTooltip:SetItemByID`), or the recipe's spell when it makes none.
- So hooks registered through `TooltipDataProcessor.AddTooltipPostCall` (`Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua:199`) still add their lines; our source lines follow.
- The game rebuilds an item's tooltip when its data arrives (`TOOLTIP_DATA_UPDATE`) and drops lines added after the first build.
- So add the sources in a tooltip post call (item and spell), only when the tooltip's owner is one of our rows.
- Why: an uncached made item showed its tooltip with no sources, a cached one with them (Mac, build 71139, 2026-12-01).
- Not seen in game: the post call's sources on an uncached item.
- Not seen in game: beside another addon's tooltip hook.
- The panel sits at the screen's right edge, where `ANCHOR_RIGHT` clamps a tooltip back over it.
- So `ns.OwnTooltip` hangs the tooltip off the panel's left edge, level with the owner, when less than a tooltip's width is free on the right (Map Pin list entries included).
- The rank mark sits over the window, so it keeps `ANCHOR_RIGHT`.

### Discovery bar

- The skill bar's own art, 18 px high like the window's `RankBar` (`Blizzard_ProfessionsCrafting.xml:197-199`; picked in game, `80c4ebf`).
- Centered on the panel under the title, as the window centers its skill bar, on the rank bar's line.
- 158 px wide: what clears the portrait ring (2026-11-26).
- A plain frame with a mouse tooltip, so the gamepad cursor does not land on it; the panel's own `Number12FontOutline` text.
- Art: `Professions-skillbar-bg` and `Professions-skillbar-frame`, placed as `Blizzard_ProfessionsRankBar.xml` places them.
- Cut into two 16 px ends and a stretched middle by the atlas's own texture coordinates: engine slice margins clipped the ends (3 px clipped corners; `de7582e`).
- Fill: the reputation bar's Friendly green (`UI-HUD-ExperienceBar-Fill-Reputation-Faction-Green`, `ReputationBar.lua`; picked in game, `f60c985`).
- Under the skill bar's mask (`Professions-skillbar-mask`) set as `Blizzard_ProfessionsRankBar.xml` sets it: 5 in, 3 down, 12 narrower than the bar; the mask's width is the share shown.
- Not the profession rank bar's fill: each profession's own animated art, recolored by its code.
- Not the rank bar template: its 453 px of art distorted at this width (2026-11-26).
- Text: "%d Unlearned", the count of listed recipes, the word from `PROFESSIONS_CATEGORY_UNLEARNED` (`Blizzard_ProfessionsRecipeList.xml`).
- Fill: learned over learned plus listed, at every source level (`docs/data.md`, "Discovery").
- `ns.GetListedRecipes` gives the list (ignoring search and filters) and the learned count.
- Changes when the setting does (`ns.SourcesChanged` asks the panel to update); ignores the window's skill events.
- Seen on the Deck (build 71139, 2026-11-30, builds 26d6831 onward): "64 Unlearned" over a green fill.
- Not seen in game: the count changing after a recipe is learned.

### Window of frames

- `List.lua` keeps the scroll child at the list's full height, computed from the items (heading 25, row 20, the 1 px and 10 px elements, the 1 px spacing; "List").
- Makes a Button only for the items in view plus `WINDOW_BUFFER` (6) past each edge.
- Why: SmartNavigation scrolls a plain `ScrollFrame` with engine calls only (`SmartNavigation.lua:1087-1178`, `HandleScroll`: `GetVerticalScroll`, `GetVerticalScrollRange`, `SetVerticalScroll`), which keeps `EnsureIsSecure` quiet.
- An addon-made ScrollBox is refused ("A ScrollBox of our own under the Gamepad UI").
- A full-height child keeps the thumb, `SetVerticalScroll`'s clamping and the centring as with every row present.

#### Pools and passes

- Two `CreateUnsecuredFramePool` pools (`Blizzard_SharedXMLBase/Pools.lua`), rows and headings; the reset hides and unanchors a frame on release.
- A frame is set up once, in the reset's `new` branch (`InitRow`, `InitHeading`); the count made is the trace's `frames`.
- A pass (`ListMixin:Fill`) reads the scroll offset and view height, takes the intersecting items plus the buffer, releases frames past that range, and places frames for the items it lacks, the view first.
- A frame still in range is never touched, so the cursor's recipe does not change as the list scrolls.
- The cursor's frame (`SmartNavigation.currentButton`) is never released, however far from the view: a released frame has no anchors, and `GetButtonInfoInDirection` reads the current button's rect.
- A pass runs on the scroll frame's `OnVerticalScroll` and `OnSizeChanged`: the wheel, the bar, the d-pad's scroll (`HandleScroll`'s `SetVerticalScroll`) and `ScrollIntoView` all move the window.
- A pass also runs on a rebuild or an in-place refresh.

#### A d-pad press down

1. `Navigate` (`SmartNavigation.lua:1491-1575`) takes our jump override, a frame the window holds (the next item).
2. `SelectButton` selects it, runs its `OnEnter`, then `OnSmartNavSelect`, which scrolls the row into view (`ScrollIntoView`).
3. `OnVerticalScroll` fires and the window moves about one item.

- The target and the item after it are inside the buffer before and after; the frame the cursor leaves is kept until the next pass.
- Without an override (in combat), `Navigate` picks the nearest button in the view, `HandleScroll` centres it (up to half a view) and the same hook moves the window; the target was in view, so it is never released.

#### Jumps and Blizzard's button list

- `Nav:Collect` walks the window's frames in item order and links neighbours with consecutive indexes.
- The first frame of a window that does not start the list leads up to itself; the last that does not end it leads down to itself. The cursor never leaves the list at a window edge (the buffer keeps it from reaching one in view).
- Right from every row leads to the details.
- A pass that changed frames calls `Nav:Sync`, which sets only what changed.
- Blizzard's button list (`panelInfo.buttonGroups`, `SmartNavigation.lua:1773`) is asked to look again (`RefreshButtonGroups`, out of combat, from `Nav:Sync`) only after a frame is made.
- A released frame shown again for another item is the same frame, which `Utility.FindButtons` already holds under the scroll frame.
- `IsButtonValid` skips a frame not shown or with no rect; the stick's `UpdateScrollSelection` skips one with no rect.
- `SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll` is not set: the cursor should follow the stick's scroll to a frame that exists; the flag is for a cursor outside the scrolled content.
- `RefreshButtonGroups` is asked at most once a frame.

#### Return, selection, rebuild

- The way back from the details is the item index last highlighted (`lastFocused`), not a frame: that item's frame, else the nearest shown frame, else the first row.
- Selection is the recipe's ID (`selected`): a frame placed for it is drawn chosen by `RowMixin:ShowRecipe`; a tap marks the frames in the window.
- A rebuild (search, filter, band toggled, another profession) sends every frame back to the pools in one go, except the cursor's.
- That one stays hidden with its anchors until the cursor is put on the same item of the new list (`SetTargetButtonForFrame`, then cleared, as `Finish` does for the first-choice cards), then goes back (`orphan` on the list).
- The offset stays where the engine clamps it; a new profession starts at the chosen recipe (`ListMixin:PickOffset`).

#### Combat

- SmartNavigation honours an addon override only out of combat (`SmartNavigation.lua:1503-1520`); `SecureHelper` refuses overrides and `RefreshButtonGroups` in combat.
- The window keeps moving in combat (showing, hiding and anchoring our own frames is allowed), so the view is never blank.
- `Nav:Sync` waits for `PLAYER_REGEN_ENABLED` (`Nav.pending`), then refreshes Blizzard's list if frames were made and puts a kept cursor on its item.
- In combat the d-pad uses the game's own search over the view, as with the overrides cleared on `PLAYER_REGEN_DISABLED`.

#### First fill and frame making

- Place the view first, in turns of `BUILD_BUDGET_MS`, the list transparent until complete (`Reveal`); fill the buffer behind it in the same turns.
- Once shown, place items in view whatever the time: a blank row in view is worse than a long frame.
- Make frames under a hidden holder (`holder` on the list), the pools' parent; move a frame into the list's child when first placed or warmed (`ListMixin:Adopt`).
- `Adopt` asks Blizzard's button list to look again once: a frame newly under the panel is not in it.
- Idle frames never under the panel are not walked by `FindButtons`.
- `ListMixin:Warm` runs right after the first fill, out of combat: acquires and releases rows for a whole window (view, both buffers, `WARM_MARGIN`) and `WARM_HEADINGS` headings in turns of `BUILD_BUDGET_MS`, then asks Blizzard's list to look again once.
- The first fill's view frames cannot be made earlier: the templates load with the first window.
- Fix the warm target once from the panel's height (the list is never taller); recomputing it per list grew frames from 31 to 46.
- The trace times a new frame's making (`make_ms`, the `Acquire`) apart from its template setup (`init_ms`) in `window moved` and `window warm`.
- Not done unless needed: wait for a quiet second after the window's events before warming.
- Not measured: the first window of a session makes about 30 frames in the first fill.

| Measurement (Deck, build 71139, 2026-11-30) | Result |
|---|---|
| Alchemy, 64 rows, d-pad walk | 43 presses clean, no blocked action, at most 24 frames |
| Pass reusing a frame | 0.9 to 1.4 ms |
| Pass making a frame in the shown list | 15.6 to 19.5 ms |
| First fill, frames made in the shown list | 156.1 ms over 15 passes, worst frame 12.0 ms; profiler `over_10ms` 1 to 14 |
| Build 6d86742, moves after the first fill | `made=0` at 0.9 to 1.9 ms |
| Build 6d86742, one frame made in the shown list | 5.9 to 9.5 ms wherever it ran; first fill 111.4 ms, worst frame 14.2 ms; session `over_5ms=53` |
| Frames made under the hidden holder | 25 in 4.5 ms; 10 in 3.1 ms; about 0.16 ms each at rest |
| Build d624277, window fill | 1.1 ms average, worst 2.3 |
| Build d624277, navigation sync | 0.5 ms average, worst 3.2 |
| First fill, gamepad, frames under the hidden holder | about 16 ms over 3 passes; moves 1 to 2 ms |
| Mac, mouse, build d624277 | slowest list move 2.3 ms |

- The cost is where a frame is made, not when: the 6.6 to 11.5 ms read "while the window worked" were frames made in a shown hierarchy, not the window's work or garbage collection (kit standards, "Performance").

#### Traces

- `list visible frames=N ms=X`.
- `list shown ... passes=P made=M frames=N active=A`: made in all, in use.
- `window moved offset first last of placed made released missing moves frames ms place_ms sync_ms refresh_ms`.
- `window warm made frames ms more`, at most one a quarter second.
- `cursor on item index recipe band of first last frames`, when the d-pad or a press puts the cursor on a list frame.
- `cursor kept index moved`, when a rebuild put the cursor back.
- `action blocked index recipe frames first last`, when the game refuses an action while the cursor is on our frame.

#### Deck test

1. Open a profession with a long list (Leatherworking, 100+ rows).
2. Hold the d-pad down from the first row to the last and back up.
3. Press right and left between the list and the details at the top, the middle and the end.
4. Scroll with the wheel or the stick, then press the d-pad.
5. Toggle a band and search while the cursor is on a row.

- Pass: no "Interface action failed", no `action blocked`; `cursor on item` `index` rises by one a press and reaches `of`; `frames` stays near 30; the cursor's recipe does not change as the list scrolls.
- Fail: `action blocked`; a press that leaves `index` unchanged before the last item; `frames` growing with the list.

### Frame pool

- Only the details' frames are made ahead (`Resume` on the details frame, `Details.lua`): eight reagent rows and the two Map Pin buttons.
- One a frame once the panel exists, out of combat, hidden on a holder until the details adopt them.
- Why: the first details draw of a session made them in its own frame: 21.57 ms slowest, 27.73 ms for the whole update (Deck, build a47e445).
- Made under the hidden holder: 0.1 to 0.3 ms a frame (Deck, 2026-11-30: 10 frames in 3.1 ms). So no wait for the window's own work.
- Not measured: the first window's cost with them.

### Entering the panel

- The game's own search decides; nothing of ours moves the cursor after it lands.
- With no override on a Blizzard frame (we write none), `GetButtonInfoInDirection` (`SmartNavigation.lua:1226-1330`) takes the nearest valid button within 45 degrees of the direction.
- `IsButtonValid` (`:1207`) takes a candidate's position from its scaled-rect centre unless it has a custom cursor anchor (`Utility.lua:169-205`); a source's position the same (`:1226`).
- A row is about 270 px wide, so its centre lies about 135 px right of the small controls at the panel's left edge; those won even when farther below (Deck, build 71139, 2026-11-30).
- A heading is a way in only when no row is shown: with every band closed there is nothing else to land on.
- Why: right from the window's pane stayed on its made item with every band closed (Deck, build 89cf20e, 2026-12-01).
- Not seen in game: the heading fix.

#### Anchor and ignore marks

- Rows and headings have a custom cursor anchor at their left edge: `CreateAnchor("RIGHT", frame, "LEFT", SmartNavigation.cursorOffsetX)` (`Nav:Prepare`).
- That is where the game draws the cursor by default (`:794-806`), so the picture does not change; the search measures a row from its left edge, level with where Blizzard's pane ends.
- Blizzard sets the same on its wide list rows (`Blizzard_Settings_Shared/Blizzard_CategoryList.lua:105-106`).
- `IsFrameIgnored` (`Utility.lua:59`) is true for a frame marked `smartNavigationIgnored` and every frame under it; `dontPropagate` marks only the frame.
- `IsButtonValid`, so the search and the override check (`:1522`), skip an ignored frame.
- A row's `SkillUps` and `LockedIcon` are marked once, when the row is made, so a row is one stop.
- The heading's `CollapseButton` is marked by Blizzard's template.
- The made item, reagents and Map Pin have no Button children.
- While the cursor is outside, only the made item and the headings are marked ignored (`Nav:ApplyIgnore`); entry lands on a recipe row, a reagent or Map Pin, whichever the search finds nearest.
- Inside, nothing is marked.
- The zone is read a frame after a frame of ours is left (`OnSmartNavDeselect`) and set when one is selected (`OnSmartNavSelect`, `SelectButton` `:674` on).

#### Return row

- While the cursor is outside, list frames other than the return row are marked ignored (`Nav:ReturnFrame`, `Nav:ApplyIgnore`; `dontPropagate`, since a row's children carry their own marks), so the search can only land on it.
- Why: each round trip, row to Blizzard's pane and back, landed about four rows lower (`leave at index=8 -> enter to=12`, then 16, 20, ... 64). The search lands on the row level with the icon, the top of the view; `HandleScroll` (`SmartNavigation.lua:1087-1110`) then centres it, moving the list half a view a trip. At the very top it was stable (`2 -> 2`). (Deck, build 16929c4, 71139, 2026-11-30.)
- Measured on 16929c4 (scaled coordinates): Blizzard's `SchematicForm.OutputIcon` x 396 y 586; row anchors x 784; made item x 785 y 404; first reagent x 812 y 295. Every entry from the icon landed on a row in one move.
- The return row: the one last on, else the chosen recipe's, if its middle is in the view; else none and every row is open.
- It was centred when the cursor left, so nothing scrolls.
- Each pass that changes frames recomputes the marks (`Nav:Sync`).
- A frame released while marked is cleared or kept by the next pass before any input.
- A return row that loses its frame or leaves the view falls back to every row.
- Reagents and Map Pin are never marked.
- From Blizzard's middle and bottom a row may lie outside the cone; the search then takes a reagent or Map Pin.

#### Moves inside

- Right from a recipe or a heading leads to the made item.
- From the made item, right and down both lead to the first reagent, or to Map Pin when none shows.
- Down walks the reagents to Map Pin; up walks back.
- Left leads to the row last on.
- Right from a reagent or Map Pin stays: nothing lies right of the panel, the rightmost window.
- Not seen in game: down from the made item (no press recorded).

#### Combat

- Nothing is marked or cleared in combat (`SecureHelper.lua:25-27`).
- The marks are taken off at `PLAYER_REGEN_DISABLED`, while the lockdown still allows it; they return after `PLAYER_REGEN_ENABLED`.
- Entry in combat has every row, the made item and the headings open to the search.
- Frames made in combat are prepared, and a due mark set, after `PLAYER_REGEN_ENABLED` (`Nav.pending`).
- Overrides are cleared before combat, so the cursor moves by the game's search over the view.

#### Gap

- A Blizzard control more than its horizontal distance from the panel above or below every row, reagent and Map Pin is outside the 45 degree cone of all of them.
- A direction threshold on our frames does not apply to an incoming search (read from the source button, `:1289`), so none is set.
- The trace shows whether any such control exists.

#### Traces

- `panel left return=<index|none> marked=<n> ms=<t>` when the cursor goes outside.
- `panel entered from=outside to=<item index|made|reagent|pin> landed=<same> by=search`, once per entry from outside.
- `made left dir=<RIGHT|DOWN|LEFT|UP|other> to=<reagent|pin|item index|none>` when the cursor leaves the made item (working build). A d-pad move names its direction; any other (the stick following its scroll, `UpdateScrollSelection`) is `other`.

#### Deck test

1. Open Alchemy. Cursor on any Blizzard control at the top, right: `panel entered ... to=<number>` and a recipe row under the cursor, one move.
2. On a row, left to the pane, right again: the same row.
3. On a heading, right: `pad move` to the made item.
4. On the made item, right: `made left dir=RIGHT to=reagent`; down the same; down again to the next reagent, then `to=pin`; up back.
5. Cursor on Blizzard's bottom button row, right: `to=pin`.
6. A row, left: no stop on `...SkillUps`.

### Right stick

- The right stick scrolls the window's current scroll frame by engine calls, `activeInfo.currentScrollFrame` (`SmartNavigation.lua:486-500`).
- `UpdateScrollSelection` (`:62-72`) then selects the button of that frame's group nearest its middle, so the cursor follows the scroll.
- Unless the frame is marked `SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll` (`Utility.lua:207`).
- Blizzard never sets the value from `SelectButton` or `Navigate` (only `:1020-1022` writes it).
- Each window sets it as its focus changes through the wrapped `SetScrollFrameForFrame` (`:1017-1030`).
- The professions window points it at its recipe list when the recipe page takes focus (`Blizzard_ProfessionsFrame.lua:704`).
- The world map switches it between quests and details (`Blizzard_WorldMap.lua:603`, `:624`).
- Our panel shares the Professions window's record; with nothing set, the stick scrolled Blizzard's list (or nothing) while the cursor was on our rows.
- `Nav:StickFor` points the record at our list while the cursor is on a list frame, and at the details' scroll in the details.
- It puts back the value it read first when the cursor leaves, if the record still holds one of ours.
- The cursor follows the scroll, as in Blizzard's recipe list (no maintain flag there).
- The windowed frames keep up through `OnVerticalScroll`; the frame under the cursor is never released.
- In combat nothing is called; `Nav:Sync` catches up after, so the stick keeps scrolling whatever it pointed at when combat began.
- `SetScrollFrameForFrame(ProfessionsFrame, ours)` writes `currentScrollFrame` in SmartNavigation's own record for that panel (`GetPanelInfo`, `:826`) and may call `SetRightStickScrollingEnabled`.
- Both go through `SecureHelper:WrapFunction`, which exists so addon code can call them out of combat. No field is written on a Blizzard frame.
- Trace: `stick scroll frame=<list|details|restored> ok=<bool>`.
- Seen (Deck, build 71139, 2026-11-30, builds 474192a and 385a52f): `stick scroll frame=list|details|restored ok=true` throughout; Blizzard's list scrolled by the stick and moved by the d-pad afterwards; no blocked action.
- Deck test: on a row, push the right stick: our list scrolls, the cursor stays near the middle, `frame=list ok=true`. In the details, `frame=details`. Back on Blizzard's list, `frame=restored` and the stick scrolls Blizzard's list. No `action blocked`.

### Focus glow

- A `PortraitFrameTemplate` window has a hidden child `FrameGlow` (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:599`, `FrameGlowTemplate`, `Blizzard_SharedXMLBase/FocusEffectTemplates.xml:11`).
- `FrameControlsManager` calls `StartFocus` and `EndFocus` on the window in gamepad focus (`Blizzard_GamepadSharedUtility/FrameControlsManager.lua:47-48`, `:107`), which show and hide it (`FocusEffects.lua:108-125`).
- Atlas for `PortraitFrameTemplate`: `gamepad-uiframemetal-largeportrait-focus`, anchored to the frame's `NineSlice` with margins 20, 24, 14 and 14.
- Its colour and opacity follow the CVars `GamepadFocusStateColor` and `GamepadFocusStateOpacity` (`FocusEffects.lua:8`, `:47-91`).
- Our panel already has the same `FrameGlow`, hidden, positioned and coloured as the window's; it sits outside the window's `NineSlice` and so outside its glow.
- `Nav:Glow` shows the panel's `FrameGlow` exactly while the Professions window's is shown and the panel is; hides it otherwise.
- It follows by `HookScript` on the window's `FrameGlow` `OnShow` and `OnHide` (read only, replaces no method) and by the panel's own `OnShow`.
- The panel stays a child of the window, never registered as a gamepad window of its own.
- The glow wraps the whole panel with Blizzard's art and margins.
- Where the made item hangs off the panel, the glow runs straight behind it.
- No focus art fits a round icon mid-height on the left edge: the focus atlases are the window frames (`gamepad-uiframemetal-focus`, `-largeportrait-focus`, `-smallportrait-focus`, `gamepad-uiframediamondmetal-focus-large` and `-small`), `gamepad-menuproxy-focus-prototype`, the action bar's `gamepad-actionbar-focus-bg-circ`, `-section`, `-square` (a flat slot backing, not the metal glow) and the button prompts.
- The portrait's bulge is drawn into the window atlas (`FocusEffects.lua:8`) for a corner portrait only.
- The glow is a plain Frame: no mouse, not focusable, not protected, so showing it in combat is allowed.
- With no Gamepad UI the window's glow never shows, so ours never does.
- Trace: `glow shown=<bool> by=<OnShow|OnHide|panel shown>`, on change only.
- Seen (Deck, build 71139, 2026-11-30, build 474192a): `glow shown=true`, and by eye in step with the window's, as one window in focus.

#### Right-stick hint

- `GamepadScrollBarHint` is one global frame, an instance of the virtual `GamepadScrollBarHintTemplate` (`Blizzard_GamepadSharedUtility/InputPrompts/ScrollBarHint.xml`).
- Blizzard repoints it at its list's thumb with `SetOwner(thumb, "CENTER")` (`Blizzard_ProfessionsFrame.lua:706`).
- Ours are instances of the same template on our scroll bars' thumbs (`Nav:Hints`).
- Shown on the scroll frame the stick points at (`stick scroll frame=list|details`) while our glow is shown; hidden otherwise.
- The global is never touched.
- Not seen in game: the hints by eye (deployed in builds 216fcde and 385a52f).

#### Craft prompt hazard

- The craft prompt (X) has no button context: X may craft the window's selected recipe while the cursor is on our rows.
- `TRADE_SKILL_CRAFT_BEGIN` is read without touching a Blizzard frame.
- Trace: `craft started cursor=panel zone=<list|details>` when it fires with the cursor in our panel.

### Details

#### Selection and split

- A tap on a row (A or a click) selects it and fills the details, as `Blizzard_ProfessionsRecipeList.lua:46-62` selects.
- The selection stays until another row is tapped, the profession changes, or the recipe leaves the list (a filter or search).
- Moving the cursor or hovering changes only the tooltip; a second tap does not close it.
- A recipe is always chosen while the list has one, as Blizzard's window opens on one: the last chosen in that profession this session, else the first.
- With no recipe found the box is hidden and the list runs to the bottom.
- Fixed split: a box of variable size covered the cursor while navigating and broke scroll-with-cursor on A.
- A pinned container, half size, with Map Pin pinned at the bottom; the list scrolls normally.
- The Map Pin strip is always reserved: 38 px above the window's bottom (`STRIP_HEIGHT`), the pane's 594 less its 72 top and 484 height (`Blizzard_ProfessionsCrafting.xml:157`, `Blizzard_ProfessionsRecipeSchematicForm.xml:5`).
- The box takes half the room between the list's top and the strip; the list the rest.
- All set in `PlaceList` from the window's geometry only: choosing a recipe moves and resizes nothing outside the box's content; nothing scrolls under the cursor.
- The box is never less than `DETAIL_FIT_HEIGHT`, 266 px: the header to the first reagent icon, three reagents (pitch 45, icon 39) and `DETAIL_BOTTOM` 20.
- At the window's usual 594 px, half the room is under that, so the floor decides (computed from the constants, not measured on the Deck).

#### Box

- The box is the recipe pane drawn as the window draws it.
- Background: the list's `Professions-background-summarylist`, drawn whole as the window's list draws it (`Blizzard_ProfessionsRecipeList.xml:10`; "Box edges"), with and without a recipe.
- Border: `common-insideframe` (107 px, `Blizzard_ProfessionsRecipeSchematicForm.xml:8`), sliced with margins 53 on every side (`UiTextureAtlasElementSliceData`, build 1.60.1.71139).
- Slicing: `Texture:SetTextureSliceMargins` and `SetTextureSliceMode` (`SimpleTextureBaseAPIDocumentation.lua`, `Enum.UITextureSliceMode.Stretched`), on a plain frame (Camelot removes the `InsetFrameTemplate` from the pane).
- The margins are the client's own slice data, so the corners are Blizzard's at natural size; only the straight runs differ from the 493 x 484 pane, which draws the atlas whole (`Camelot/Blizzard_ProfessionsRecipeSchematicForm.xml:8`).
- Other Blizzard panes stretch it the same way (`Blizzard_StableUI.xml:120`, `WhoList.xml:117`).
- The pane's bottom is 38 px above the frame's bottom in both windows (form top 72 plus 484 high in a 594 frame, `Blizzard_ProfessionsCrafting.xml:157`).
- A disabled Map Pin is the template's own (`ThreeSliceButtonMixin:UpdateButton`, the `-Disabled` atlas and `GameFontDisable`).
- The several-places button takes `WowStyle1FilterDropdownStateDisabled` (`MenuTemplates.lua:1037`).
- The box stands the ring's rise plus 2 px under the list, so the ring hangs into the gap and never over a row.

#### Box edges

Record (Deck, build 71139, 2026-11-30; px from each window's top-left): border atlas 107, slice 53, background atlas 360 x 484, our box 304 x 266, Blizzard's form 360 x 484.

- The gold border is the same template in both windows.
- The window bg stands 2 px inside the frame at left and right in both (2 to 671 of 673; 2 to 312 of 314).
- NineSlice pieces' inner edges sit the same distance from the frame's edge in Blizzard's window: 93 right, 82 left, 79 top, 502 bottom.
- Blizzard's pane and art end at 671, 2 inside the frame, flush with the bg.
- Ours end at 312 (`DETAIL_RIGHT_INSET` 2).
- Left and bottom match: the list's left is 5 in both; the pane bottom is 556 in both, 3 px under the button row.
- The top has no counterpart: Blizzard's pane is a column of its own beside the list.
- The corner flourishes are drawn inside the art, 7 px in from its right edge in both windows (screenshot), and at its left edge.
- The list stays 5 to 309, as the window's list does (their list and pane are separate columns).
- The name wraps at 225, as Blizzard's: 307 - 56.5 - 5 - 20 = 225.5, capped at 225.
- Not measured: the flourish ends to the pixel (the record has no rect for decoration inside the art).

Why the list's background, not the profession's art (Steam Deck, build 71139, 2026-11-30):

- The window's recipe pane shows the profession's 360 x 484 art (`Professions.GetProfessionBackgroundAtlas`), made for a 484 px pane; ours is 304 x 266.
- One crop shows only one of the top fade and the bottom shadow.
- Slice margins nearly filling the drawn size (24, 241, 24, 24 on the 307 x 266 pane, `Stretched`) did not collapse the middle: the art drew whole and compressed, the emblem about half height, though the margins read back as set.
- Two crops joined 24 px above the bottom show a visible seam.
- Blizzard's emblem-free `Professions-Recipe-Background` is a lighter brown with no dark top (body about 29 against 21, lightening over its first 70 rows).
- The list's background has no emblem and no fade to cut, so it fits a pane of any height.
- The window's pane, measured (screenshot, Alchemy, luminance 0 to 255, medians over text-free columns): top fades 11 at row 0 to 20 by row 22, then 20 to 21 to row 250.
- Emblem faint (26 to 30), x 110 to 330, rows 265 to 455.
- Bottom shadow 26 at row 457 to 7 at row 471; sides fall from 20 to 3 over 16 to 20 px.

#### Draw order

Blizzard (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml`):

| Piece | Frame level |
|---|---|
| `NineSlicePanelTemplate`, absolute (`:381`); `PortraitFrameBaseTemplate`'s `NineSlice` (`:573`) | 500 |
| `PortraitContainer` (`:574`) | 400 |
| `FrameGlow` (`:599`) | 505 |
| `TitleContainer` (`:600`) | 510 |
| Jump hints | 515 |
| Crafting page and schematic form (`Blizzard_ProfessionsCrafting.xml:143`, no level set) | a level or so above the window's |

- So the gold draws over the recipe pane's art, which reaches 2 px from the window's edge; only the part inside the gold shows.
- `NineSlice.lua` sets no level or strata, only each piece's draw layer (`:163-170`).
- The portrait's ring is a NineSlice corner piece: level 500, not 400.
- Ours: the pane's frame line at 499 (`LINE_LEVEL`), above the list's tree (default levels) and under the gold.
- The pane's background is a texture on the pane's frame at a default level, as the window's page.
- The made item's ring at 600, over the gold on purpose.
- Map Pin, the list and the reagent rows at default levels, under the gold.
- The secure shield: the button's level plus 5, on its own frame, with no art.
- Why: the line at 599 drew the pane's top-right flourish and background over the panel's gold (Deck, build 71139, 2026-11-30).
- Not seen in game: the levels as the client reports them (the layout record's `levels`, recorded by the working build).
- Not seen in game: whether the glow now draws over the pane's line as intended.

#### Header

- The made item: a `ProfessionsOutputButtonTemplate` with the pane's own brown ring (`Professions.SetupOutputIconCommon`).
- The ring hangs off the pane's frame line as the window's portrait hangs off the window (corner offsets `NineSliceLayouts.lua:20`, portrait `SharedUIPanelTemplates.xml:581-594`; measured against the window's portrait on the Deck).
- Frame level 600: over the list's tree and both borders; carries the item's tooltip.
- A dark disc (56 px, masked round with `TempPortraitAlphaMask`, Blizzard's icon circle, `ItemButtonTemplate.xml:32`) sits behind the icon at BACKGROUND, inside the 58 px ring.
- Why: the list showed through between the round icon and its ring (Mac, 2026-11-27). The window's own output icon sits on its pane and needs none.
- Name: `GameFontHighlightMed2`, 27.5 under the box's top, 14 right of the icon.
- "Requires Engineering (75)" (`ITEM_MIN_SKILL`, `GameFontNormal`, the pane's requirement font as measured), 5 under the name.
- `RED_FONT_COLOR` while the skill is below the requirement; `HIGHLIGHT_FONT_COLOR` once met (Deck, 2026-11-26).
- Name and requirement wrap at the pane's own limit, 225 px (`GetOutputItemMaxWidth`, `Camelot/Blizzard_ProfessionsRecipeSchematicFormOverride.lua:19-21`).
- They always stop a scroll bar's width (20) short of the box's inner right edge, so a long name ("Greater Discolored Healing Potion") never runs under the bar (Mac, 2026-11-27: the heading touched the window's side).

#### Reagents

- Label: `PROFESSIONS_REAGENT_CONTAINER_LABEL`, `GameFontNormalSmall`, 20 high, 33 px below the end of our header.
- The window's label is 33 below its own header (icon ends 75, label 108). Ours is not at 108: our icon hangs above the box, so the header is shorter.
- Fixed: it never moves from recipe to recipe.
- Slots follow the pane: icons 25.5 under the label, 28 in, 45 apart (`Blizzard_ProfessionsRecipeSchematicForm.lua:1280-1300`, `Blizzard_ProfessionsRecipeReagentSlotBase.xml:7`).
- Icon: `ProfessionsButtonTemplate` (39, `Blizzard_ProfessionsTemplates.xml:42`).
- Text: "have/need name" (`TRADESKILL_REAGENT_COUNT`, `C_Item.GetItemCount`, red when short, `GameFontHighlight_NoShadow`), 46 from the slot's left in a 108 x 36 box, so long names wrap as the pane's do (`Blizzard_ProfessionsRecipeReagentSlotBase.xml:20`).
- Content ends 20 above the box's bottom, clear of the border's corner art.

#### Scroll

- Everything under the hanging icon scrolls as one: name, requirement, "Reagents:" and the reagents.
- One slim scroll frame (`ns.CreateSlimScroll`, `List.lua`; thumb sized to the share, hidden while all fit); its view starts at the box's frame line (`DETAIL_SCROLL_TOP`).
- Scrolls back to the top for a new recipe; the d-pad reaching the made item scrolls it to the top too.
- The header scrolls with the reagents, as the quest log's details scroll their title (`QuestMapFrame.xml:801`, `QuestMapDetailsScrollFrame`); the profession window's pane never scrolls.
- The icon stays on the box: a scroll frame clips and the ring hangs outside it, as the window's portrait stays put (toolkit decision 0066).
- A reagent name not loaded is asked for (`Item:ContinueOnItemLoad`); the details draw again when it arrives.
- One wait per item however often the details draw; the answers draw once a frame (`DetailsMixin:Redraw`, `Details.lua`).
- `GET_ITEM_INFO_RECEIVED` is not used here.

#### Map Pin

- Sources are not drawn as text: a name on top of the button reads badly.
- They are the tooltip of one `SharedButtonSmallTemplate` (the window's Create button under Camelot, `Camelot/Blizzard_ProfessionsCrafting.lua:30`; 28 tall, `ThreeSliceButtonTemplate.xml:88`); one button, not one per source.
- Label `MAP_PIN`, "Map Pin", the game's name for what it places.
- Not `SHOW_MAP`: in the game that opens the map, as the quest log's button does.
- The Create button's size (28 high, measured); left flush with the pane; right ending on the pane's decoration, 7 inside the pane's right ("Map Pin row").
- 7 above the panel's bottom, as Create is above its page's (`Blizzard_ProfessionsCrafting.lua:1036`).
- With no recipe: hidden, as Create is (`Blizzard_ProfessionsCrafting.lua:812`).
- With a recipe and no place to pin (no source, or none with a position): shown disabled, as Create is with its reason as the tooltip (`Blizzard_ProfessionsCrafting.lua:628`, `:793-807`); a button that just goes missing confuses.
- With no source the tooltip is the source line's own "Source: Unknown".
- The game has no "no pin" string: `MAP_PIN_INVALID_MAP` ("You can't place a pin on this map.") is about the map, not the source.
- On the Deck the d-pad does not land on the disabled button, so that tooltip is mouse only (accepted).
- `SetMotionScriptsWhileDisabled(true)` lets it run `OnEnter` and `OnLeave`, so the tooltip still shows.
- Tooltip: one line per source, "who, type" left, its place right (none for a source with no place).
- Places first, the player's zone first among them (`ns.SortTargets`); with one place it ends with the press hint.
- A source's place is in the tooltip, not the label, to keep the button one line.

#### Map Pin row

Record: build 71139, 2026-11-30, layout record on the Deck, Gamepad UI on, 1280x800 screenshot at 1.0 px per unit.

- The button row matches the window's Create row: height 28, 7 above the frame's bottom (`Blizzard_ProfessionsCrafting.lua:1036`, Camelot template), 3 under the pane (559 - 556), equal in both windows.
- Sideways the row spans the pane's decoration, not its rect.
- The pane art's flourishes start at the rect's left (screenshot x 364 against the pane's 365; Create All's left 311 = the pane's 311).
- They end 7 to 8 px inside its right (flourish end 716.5 against the rect's 725; ours 1099 against 1106).
- That is where the mouse-mode Create ends: 9 from the page's right, 664 = 671 - 7 (`Camelot/Blizzard_ProfessionsCrafting.lua:34` anchors Create All at -362).
- Under the Gamepad UI the right end is the "Set Amount" prompt (anchored `BOTTOMRIGHT` +10), no button, its label ending about 10 px short; the row's right end is not measured there.
- Ours: Map Pin from the box's left to `DECORATION_RIGHT` (7) inside its right.
- The secure shield takes the button's rect when it shows (`Place`), set out of combat only, so a size change needs nothing more.
- Not measured: the rows' baselines side by side.
- Not measured: the gamepad's step from Create to Map Pin (same height and bottom, so level).

#### Place list

- One place: the button pins it (`ns.ShowOnMap`, `ns.SourceRows` in `RecipePanel.lua`).
- Several: the button is a Button of ours dressed as the window's Filter button.
- State atlases `WowStyle1FilterDropdownState*` (`Blizzard_Menu/Classic/MenuConstants.lua:1-6` or `MenuConstants.lua:1-6`, whichever family loaded; the arrow is in that art).
- On a background that bleeds 2 (Classic) or 4 (Mainline) px as `WowStyle1FilterDropdownTemplate` draws it, in the Filter button's gold text.
- Never the template itself: its `DropdownButton` mixin would set up a menu ("Gamepad").
- A press opens a floating list dropping from the button as the Filter menu does (`menuRelativePoint` BOTTOMLEFT, 6 and 2, `MenuTemplates.xml`), on DIALOG strata.
- The menu style's art: `MenuStyle2Mixin:Generate` and `GetInset` (`Classic/MenuTemplates.lua:80-110`); `MenuStyle1Mixin` (`Mainline/MenuTemplates.lua:51-75`).
- Entries 20 high with the menu's hover (`MenuVariants.lua:41-50`).
- It never changes the details' layout or height.
- When its bottom is below the screen it opens above the button, as `MenuMixin:FlipPositionIfOffscreen` flips (`Menu.lua:1626`).
- One own Button per place, "who, type", the place as its tooltip; picking one pins it and closes the list.
- Closes on: the button again, Escape (the list takes the key and passes no other on), a press anywhere else (`GLOBAL_MOUSE_DOWN`), another recipe, the panel hiding.

#### Seen and not seen

- Seen on the Deck (build 71139, 2026-11-30, builds 5cfee87 and 9947b9a): the list's bottom edge, the Map Pin row, the pane's right edge under the gold, the list's background on the details pane.
- Seen in the layout record (build 26d6831): the automatic record, 99 measures in 7.6 ms.
- Not seen in game: the details' height with many reagents.
- Not seen in game: the page atlas' left share.
- Not seen in game: the ring over the box.
- Not seen in game: the reagent text width at 28 inset.
- Not seen in game: the floating list's look, drop and flip (a list longer than the screen is not scrolled).
- Not seen in game: whether the gamepad's B reaches the list's Escape.

### Gamepad navigation

- SmartNavigation honours an addon override only out of combat; `SecureHelper` refuses one in combat (`SmartNavigation.lua:1503-1520`).
- Overrides come from `SmartNavigation_AddJumpNavigationOverride` and `SmartNavigation_ClearJumpNavigationOverridesInDirection` (`Blizzard_GamepadSmartNavigation/Utility.lua:414-486`), guarded when absent.
- Trace: `nav set`.
- Up and down walk the window's frames in item order, headings included.
- Why: left alone the d-pad goes to the nearest button on screen; a row scrolled out of view is farther than the details below, so down would leave the list. Jump overrides do not scroll to an out-of-view row.
- Down from the window's last frame stays in the list ("Window of frames").
- Right from a row enters the details at the made item.
- Down and up there walk the made item, the reagents and Map Pin in order: a reagent out of view is farther than something on screen.
- Right from any control in the details stays on it: left alone it would reach up and right into the list.
- In the open place list, down from its button enters the first entry; up and down walk the entries.
- Left from a row or heading is the game's own search: the nearest button within 45 degrees of left (`SmartNavigation.lua:9`, `:1250-1300`), nothing of ours narrowing it.
- Seen (Deck, build 71139, 2026-11-30, build 385a52f): 25 entries all by the search onto the return row; left from a row landed on the crafting page's output icon 22 times and a Blizzard reagent button twice; no loop onto the made item; no blocked action.
- No direction cone: a 10 degree cone with `SmartNavigation_SetDirectionBufferThreshold` (as `Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua:1317-1318` narrows two buttons) sent every row to the crafting page's output icon whatever its height (24 of 24).
- Back target: left from any control in the details, and up from the made item, lead to the list row or heading last highlighted (`Nav:NoteListFocus`, by item index).
- If that frame went back to its pool: the nearest with a frame, else the first row.
- A recipe row's right and the back target are set again whenever the selection, the rows or the details change.

#### Focus scroll

- A row, heading or reagent the d-pad reaches is scrolled into view on select (`NavStopMixin:OnSmartNavSelect` calls `ScrollIntoView` on the frame's `scrollFrame`): jump overrides do not scroll.
- `SelectButton` runs the frame's `OnEnter` (`FocusEnter`, `SmartNavigation.lua:749`), then `OnSmartNavSelect`; a pointer gets `OnEnter` only, so a hover never scrolls.
- Hover only lights the row and notes it as the way back.
- Why: a wheel scroll put a partly cut row under the resting pointer; its `OnEnter` scrolled it whole, shifting rows after the wheel stopped (Mac, mouse, build 71139, 2026-11-30).
- When the details open and shorten the list, the selected row is brought into view once the frames have their new size.

#### Combat

- Clear overrides on `PLAYER_REGEN_DISABLED`, just before the lockdown, while they still can be; set them again on `PLAYER_REGEN_ENABLED`.
- A change during combat waits for its end.
- A row's right override left from before combat would show the blocked-action message instead of moving.
- Also clear them when the list rebuilds (rows are reused; the build's end sets them again) and when the panel hides; set again when it shows.
- Seen (Deck, build 71139, 2026-11-30, builds 02037ad to 385a52f): the jumps, the walk and the scroll on the gamepad, over a hundred cursor moves, no blocked action.
- Not seen in game: A on a heading.

### Working-build measurement

- The working build records Blizzard's profession window against this panel by itself (`docs/development.md`, "Working build").
- Each element's position and size from its pane's top-left, text facts and atlases, kept by profession, recipe and time in `RecipeVacuumDB.devLayout`.
- It is how the pixel values above were matched, not a player feature.
- Deck check: the d-pad reaches the panel and back, scrolls; no "Interface action failed" or `ADDON_ACTION_FORBIDDEN`; no stall when the window opens.
- Seen (Deck, build 71139, 2026-11-30): entering the panel, leaving and returning to the row, 25 round trips on build 385a52f and 10 on d624277, no blocked action.
- Seen: the right stick on the list and the details and its hand-back, and the focus glow (build 474192a; d624277 for the stick).
- Not seen in game: the mouse wheel after build 33c24e0.
- Not seen in game: the empty-list and first-choice views after the window-of-frames restructure.
- Not seen in game: combat with the window open.
- Not seen in game: an update over a beta.2 save.
- Not seen in game: sharing between two players.

### Performance record

- The kit's quality bar holds a first open to a frame budget (`docs/quality-bar.md`, "No frame of ours over 5 ms").
- First fill's worst frame: 12.0 ms (build 71139, Alchemy, 64 rows) and 14.2 ms (build 6d86742), both with frames made in the shown list ("Window of frames").
- Build d624277: window fill 1.1 ms average (worst 2.3); navigation sync 0.5 ms average (worst 3.2).
- Not measured: a first open of the final build against the 5 ms bar (no `perf-deck` table for it).

## Profession window

- The client leaves unlearned recipes out of `C_TradeSkillUI.GetFilteredRecipeIDs()` even with Show Unlearned on, so work them out from `C_TradeSkillUI.GetAllRecipeIDs()`.
- Blizzard's source line (`RecipeSourceButton`) is never filled: `C_TradeSkillUI.GetRecipeSourceText` returns nothing.
- The client carries recipe categories nobody can be shown to have learned or found, such as fifteen Alchemy recipes under "Season of Discovery".

## Recipe items

- `C_Item.GetItemSpell` on a recipe item returns a generic "Learning" spell (402265), not the recipe.
- The item's tooltip data has an `ItemSpellTriggerLearn` line ("Use: Teaches you how to...") whose `spellID` is the recipe.
- Every loaded recipe item of every profession carries it, except items named Deprecated.
- The tooltip is complete only once the item's data is cached.
- Walking item IDs with `C_Item.GetItemInfoInstant` reads the client's own data and asks the server nothing.

| Item walk | Count |
|---|---|
| IDs walked | 342,000 |
| Items | 31,013 |
| Recipe class | 2,974 |
| Name a recipe | 2,478 |
| Teach nothing | 253 |
| Never answer a data request | 243 |
| Work | about 150 ms |

## Requirements

- The other faction's version of a recipe is marked only in its tooltip data: a `UsageRequirement` line of the `Faction` type.
- A specialization ("Requires Goblin Engineer") is a requirement of the made item, not the recipe; the recipe's tooltip shows it only once that item has loaded.
- That line carries no ID for the specialization.
- Its fields on build 71037 (item 18984, Dimensional Ripper - Everlook): `leftText`, `requirementType` (Skill), `type` (UsageRequirement), `usable` (`false` when unmet).
- A specialization is picked when the character meets a specialization requirement on any made item of the profession; no list of specializations is used.
- Before that every such line is unmet and nothing locks.
- Not measured on build 71037: that a specialized character's own lines come back met (white).
- Not measured on build 71037: which event fires on picking one; a lock can be stale after picking until the next skill change or reload.
- A skill requirement with a rank ("Requires Engineering (300)", `ITEM_MIN_SKILL`) has a number; one without ("Requires Goblin Engineer", `ITEM_REQ_SKILL`) does not.
- A met requirement is white (`ffffffff`); an unmet one red (`ffff2020`), which is not `RED_FONT_COLOR`.

### Row marks

Picked 2026-11-24 from in-game previews; all exist on build 71037.

| Mark | Art | Drawn at |
|---|---|---|
| padlock | `AdventureMapIcon-Lock` (28 by 37) | 14 |
| trainer | `Class` (book) | 14 |
| vendor | `Auctioneer` (coin stack) | 14 |
| quest | `Interface\GossipFrame\AvailableQuestIcon` | 16 |
| drop | `lootroll-icon-need` (dice) | 14 |
| unknown | `common-search-magnifyingglass` | 11 |

- Atlas marks keep the art's own shape, read from `C_Texture.GetAtlasInfo`.
- Sizes aim at the magnifier's visible height. Measured from screenshots at about 1.16 UI scale: magnifier at 11 shows 13 px; padlock at 13 showed 12; quest mark at 16 shows 16; book and coin stack at 16 showed 14 to 15.
- Not measured: the 14 for book, coin stack, dice and padlock, predicted from those.

## First choice

### Cards

- Two of the game's choice cards, one above the other: the card for a gameplay ruleset or experience preset at character select (`Blizzard_GlueXML/Mainline/SuperDistrict.xml:4-49`, `ExperiencePreset.xml:20-70`).
- Each has the card art, the name at the top, a round icon in the ring, a line under it, and what else belongs to the choice at the foot; the card is the button.
- Friends, recommended, has that screen's glow art under its plain card at 0.14: only the glow past the edge shows, a light outline in the card's shape.
- The cursor's card has no glow: its thin line is lit, still and sharp, by the card's art added over itself in the game's gold, with a soft light over its face (the game mode buttons' `glues-gameMode-glw-top` and `-bottom`).
- Friends is marked as the game marks a favourite: the star (`PetJournal-FavoritesIcon`) by "Recommended".
- The card's frame never differs between the two: a different frame is the game's way to show the picked one.
- Solo Self Found is not on the cards (docs/data.md, "Levels").

### Art

- Atlas table, wago.tools, wowf 1.60.1.71139: `Preset-Selection-Card-Regular` 520 x 530 and its `-yellow-glow`.
- The ruleset's own `Mode-Selection-Card-Regular` is 260 x 530: too tall for two in the panel.
- `Mode-Selection-Ring` 80 x 80 round an icon under `CircleMask`.
- The art keeps clear space round the card for its glow, so the two frames overlap by that margin.
- Drawn at one scale in its own shape; the game's fonts at their own size.
- Login-screen art draws in the game world (Deck, 2026-11-29, `glues-gameMode-glw-top`).

### Dropped on the Deck (2026-11-29)

- Glow art over the card at part strength: ghosted its edges.
- The same art in full on the cursor's card: a heavy double line beside the game's thin tab borders.
- The window focus glow (`gamepad-uiframemetal-focus`, `Blizzard_SharedXMLBase/FocusEffects.lua`): a rectangle that ignores the card's cut corners.
- A spread light or icon halo at rest on Friends: read as Friends picked, or wrong.
- For Self Found's Solo option: a tick at the card's foot (two presses in order), the game's panel button there (read as part of the card), a slim third card.
- Rows (the Legacy Challenges card at 60%).
- The Progress Track's reward cards: sharp but silver.
- The profession book's blank card in nine pieces.
- A dark fill under thin borders (`common-insideframe`, `InsetFrameTemplate`, the tooltip's): never stood off the panel.
- The Legacy Challenges brown: read as a wood panel.
- The game mode buttons' light on a dark card.
- One card on brighter art with an additive copy behind: blurry, and read as the picked one.
- Two cards side by side: each too narrow.

### Seen

- Seen on the Deck (2026-11-29): the card art at this scale; the d-pad moving between the two cards.

### Cursor after a pick

- The game leaves the gamepad's cursor drawn where its button was when that button hides (Deck, 2026-11-29, beta build).
- `SmartNavigation`'s wrapped methods run for any caller out of combat (`Blizzard_GamepadSmartNavigation/SecureHelper.lua:162-190`).
- Measured with no blocked action and no taint: `SelectTopLeftButton()` moved it to the profession window's first button; `SetTargetButtonForFrame(activeInfo.frame, button)` moved it to a button of ours.
- The panel sends it to the list's first item, or with an empty list to the shown button nearest the card (`Nav:Nearest` reads `activeInfo.buttonGroups`; it landed on a profession tab).
- Then it clears the target so the window does not open on it.
- Trace: `cursor moved to=list|nearest|none`.

## Trainers

- Trainers list recipes up to their own rank.
- The trainer window is `Blizzard_TrainerUI` (`Mainline/Blizzard_TrainerUI.lua`, with `Blizzard_TrainerUI_Camelot.lua` overrides).
- It listens to `TRAINER_UPDATE` and rebuilds its whole list in `ClassTrainerFrame_Update` on each one; `SetTrainerServiceTypeFilter` fires it.
- So never hold a filter change across frames: the player sees the list change and change back (Deck, 2026-11-27: the engineering trainer flickered; cause read from source, not measured).

| Measured on the Deck | Cost |
|---|---|
| The learned read's two filter calls | about 19 ms |
| One service tooltip | 0.4 ms |
| A trainer's first read | about 1.5 ms a service, 23 to 33 ms in all |
| A rewrite of about 200 navigation jumps | 10 ms |

### Main scan

- Never sets a filter. Reads the services the window shows under the player's own filters (`GetNumTrainerServices` counts only those).
- Steps of 3 ms a frame: a service tooltip is about 1.5 ms, so a step stays under the kit's 5 ms bar.
- Takes each service's spell ID from `C_TooltipInfo.GetTrainerService(index)`: a `Spell` tooltip's `id`, the getter behind `SetTrainerService` (`Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua:583`).
- Services of a type the player's filter hides are not read; their number is unknown without changing the filter, so the trace names the hidden types (`trainer filters off=used`).
- `TRAINER_UPDATE` (a player's filter change, a purchase), or a late service name (`TRAINER_SERVICE_INFO_NAME_UPDATE`), during a scan rereads from the top, at most 5 times; services already asked cost no tooltip.
- One after a scan ends starts a scan again.
- A scan cut short (window closed, another trainer, the restart cap) still reports what it saved.
- No creature GUID at the show (the client hides it): ask again on the next update.
- The closing work is one step a frame (`trainer scan rank`, `visit`, `finish`): with a filter restore it took 12.6 ms in one frame (Deck, 2026-11-26).
- Trace: `TRAINER scan of N services read in S steps, X ms (T ms of tooltips, worst step W ms), closed in C ms and finished in F ms; R recipes, K new; skipped: reason n, ...; filters off: ...; restarts n`.
- Skip reasons: header, rank step, no category, no spell, not a profession, no name yet.
- Working-build timings: "trainer scan step", "rank", "visit", "finish", "tooltips".

### Spell cache

- The ID is saved per account by trainer NPC and service name (`RecipeVacuumDB.trainerSpells[npcID][name]`, docs/data.md, "Trainer spells"): a trainer's tooltips are read once, on any character, ever.
- The name is only a key into what the tooltip said.
- The recipe is matched by spell ID (`GetTradeSkillLineForRecipe`, or any service of a profession trainer), never by name.
- A client in another language reads its own names once more and finds the same IDs.

### Learned read

The learned read (`cairn:mq5g8`): tooltip IDs, with the query throttled.

- Learned ("used") services are listed only while the "used" filter is on, and the tooltip needs the service's index, so the read must set the filter.
- A series of atomic one-frame passes, each starting and ending with "used" hidden: the window never holds the change across a frame.
- One pass, in one frame:
  1. `SetTrainerServiceTypeFilter("used", true)` (booleans, as Forever's `TrainerUI` passes them).
  2. Walk the rows by name.
  3. For the next "used" services not in the spell cache, read the spell ID from the tooltip.
  4. `SetTrainerServiceTypeFilter("used", false)` inside a `pcall`, and read the filter back.
  5. Save the pass.
- The next pass runs the next frame.
- Runs at a profession trainer (`IsTradeskillTrainer()`, or one where the scan saved a recipe), out of combat, still at that trainer, only when the player hides "used".
- Starts the frame after the visible scan's finish frame, at most once a visit (each `TRAINER_SHOW`), so a rescan in the same visit (a purchase, a filter change) does not toggle again.
- A window showing 0 services starts no read: the read waits for a finished scan.
- Measured (Deck, 2026-11-27, npc 1241, a Blacksmithing trainer, character without Blacksmithing): 3 passes over 2 visits, 26 to 32 ms each, 13 to 17 ms per filter toggle, 0 learned rows each time (correct).

#### Done and read again

- Done is kept for the account (`RecipeVacuumDB.learnedReads`, docs/data.md, "Learned reads"): every character sees the same services.
- A read is done when a pass completes with nothing left: 0 learned rows is an answer, not a gap.
- Read a trainer again only when the visiting character knows a recipe of its profession with no trainer source recorded since the trainer's last read on that character (`ns.NoteUnsourced`, fed by the profession window's read of known recipes).
- That covers recipes learned before install or with the addon off.
- No profession gate: the read also runs at trainers of professions the character lacks, for the data and for a player looking before switching; it happens once anyway.
- Traces: "not read: done, and this character knows no recipe of skill line L without a trainer source since", "read again: this character knows N more recipes ...", "not read again this visit".
- The working build has a Learned Services [Read] button that forces one read at the open trainer.

#### Empty list

- A character that knows all a trainer teaches and hides learned services sees an empty list (`GetNumTrainerServices()` 0).
- Once the window has had its own update this visit and the list is still empty, run the learned read with no scan (trace `trainer list empty`).
- Why: with no scan to start on, no learned recipe got its trainer (Deck, 2026-11-29: Alchemy 206, npc 5499 and 5500, nothing until "used" was shown by hand).
- Such a read has no proof the list arrived: one finding no row at all is not kept as done and is asked again on a later visit.
- Seen on the Deck three times at two trainers (builds e86bf20 and 0697d24): the read found the learned rows each time.
- Not seen in game: a window whose update comes before its list.

#### Throttle

- A pass reads services until its tooltips have had `LEARNED_PASS_MS` (4 ms), always at least one: a slow machine finishes later and never starves.
- The two filter calls are the cost, not the tooltips: a pass was 19 to 24 ms with one 0.4 ms tooltip (filter on 10.4 to 13.8 ms, off 7.5 to 9.7; Deck, 2026-11-29, npc 5499 and 5500).
- Sizing a batch from the whole pass kept it at one tooltip a pass: 18 passes, 359.8 ms and 36 window rebuilds for 18 services.
- With tooltip time: 8 services in one pass of 30.3 ms; 18 in two passes, 50.8 ms (13 tooltips in 4.2 ms, then 5) (Deck, build 0697d24, the same two trainers).
- Services already cached cost no tooltip and are saved in the same pass.
- Progress is kept by service name in the job and the saved cache: the next pass, a closed window and the next visit continue where it stopped.
- Blizzard hides cost and skill on a "used" row: save them only when above 0, else keep the saved value (`Save` skips a missing field). The main scan does the same.
- The named atomic exception to the 5 ms bar: a pass whose two filter calls alone exceed it, which on the Deck is every pass. Trace `atomic=true`; the finish line counts them.
- The filter calls cannot be split across frames without showing the change. Nothing else here is exempt.

#### Ending a read

- Our filter calls fire `TRAINER_UPDATE`, not the player's: counted, not acted on, for the read and 0.5 s after it.
- Counts inside the two calls (dispatched synchronously) and between passes (deferred) are separate.
- A player's change shows as a different service count at a pass's start, counted as a list change; the next pass walks the new list by name, so nothing restarts.
- Five changes (`TRAINER_MAX_RESTARTS`) end the read, keeping what it saved.
- The read also ends, keeping progress, on: combat, the window closing, another trainer opening, the player showing "used", an error, the pass cap (`LEARNED_MAX_PASSES`, 300).
- The restore is in a `pcall`; a filter found still on ends the job and is traced as a mismatch.
- An unfinished read is asked again on a later visit (at most `MAX_ITEM_ATTEMPTS` reads a session) only when a "used" row had no name yet or a service gave no spell.

#### Traces

- Per pass: `TRAINER learned pass N of npc X`: rows, services to read, spells from tooltips and from the cache, left; filter on, tooltips, filter off, whole filter window and pass ms (batch, next); `TRAINER_UPDATE` inside the calls and since the last pass; filter used back.
- Also per pass, before and after: selection (`GetTrainerSelectionIndex`, the window's `selectedService`, `isFocused`, the focused button's `displayIndex`).
- Per trainer, a finish line: passes, services seen, tooltips read and their ms, cache hits, saved, new, skipped, total and worst pass ms, atomic exceptions, list changes, `TRAINER_UPDATE` counts, attempt and state.
- `trainer updates npc=…` gives the total when the window closes; "after the window settled" the selection once more.
- Working-build timing: `trainer learned pass`.

#### Known gaps

None measured on the Deck yet.

- With categories on, `ClassTrainerFrame_Update` restores gamepad focus by data index (`UpdateGamepadFocus`, `GetGamepadSelection`): after a filter change the cursor can land one row off. The per-pass selection trace shows it.
- A collapsed category the selection falls in is expanded by that update (`SetCollapsed(false)`).
- Each pass makes two rebuilds of the window's list; batch sizing keeps passes few.
- A taint path exists only if `TRAINER_UPDATE` is dispatched synchronously inside our calls and the player enters combat with the window open (combat is checked at each pass's start, not between the calls).
- A player's change that keeps the service count is not seen as a change; free, since every pass walks by name.
- The cache key is the service name: two services of one trainer with one name are taken to teach one spell.
- A trainer that changes a service's spell under the same name keeps the old ID until the cache is cleared (not seen).
- The service cache grows with trainers visited (a spell ID and name per service).

### Trainer API facts

- `IsTradeskillTrainer()` is false for some NPCs that teach recipes (Westfall's Odd Child, six Alchemy recipes).
- `C_TradeSkillUI.GetTradeSkillLineForRecipe(spellID)` returns a profession line for recipes and rank spells, nothing for class spells.
- `C_TradeSkillUI.GetRecipeInfo` is non-nil for rank spells too.
- `GetTrainerServiceInfo`'s sixth value is a category: recipes have one ("Elixirs", "Camping"); ranks ("Journeyman Herbalism") have none.
- Blizzard's trainer window groups by the same value.
- `GetTrainerServiceStepIndex` marks only the next rank.
- The service list can arrive a moment after `TRAINER_SHOW`; the window's filter hides known recipes.

## Loot, quests and vendors

### Loot sources

- `GetLootSourceInfo(slot)` works. Field 6 of a Creature or GameObject GUID is its ID.
- Fishing: `IsFishingLoot()` is true and the source is the bobber object, so fishing finds are kept by zone.
- A container opened from bags reports an Item GUID; `C_Item.GetItemIDByGUID` gives its item ID.
- An object (chest, node) is named only by the target of the player's opening cast within 6 s (`OPEN_CAST_SECONDS`, `Record.lua`); no call names an object by ID (docs/data.md, "Observations").
- The soft-interact unit may name the object being looted.
- Not measured: whether `UnitGUID("softinteract")` matches the loot source's GUID while the loot window is open.
- Not measured: whether `UnitName("softinteract")` is readable then, inside a dungeon too.
- Log, up to 30 object loots a session: `object name id=<object ID> loot_name=<readable|hidden|empty> soft_guid=<match|other|hidden|none> soft_name=<readable|hidden|empty> same=<bool|-> instance=<bool>`.
- Fields: the opening cast's name; the soft unit's GUID against the loot source's; its name; whether the two names are the same text (only when both are readable).
- It saves and shows nothing; it omits the opening cast's spell ID (no code reads it).
- Remove it once a log answers it (`Troubleshooting.lua`, question "object name").
- Read both `LOOT_READY` and `LOOT_OPENED`; read one window once (`lootRead`, `Record.lua`).
- `LOOT_OPENED` alone misses loot: auto loot is often done before the window opens (Mac working-build log, 2026-11-27: 23 lines count `LOOT_READY`, 6 `LOOT_OPENED`).
- Blizzard's loot window needs only the window, so it listens to `LOOT_OPENED` alone (`Blizzard_UIPanels_Game/Mainline/LootFrame.lua:59,128`).
- Three of those lines count `LOOT_READY` twice in one moment; the log does not tell one window from two.

### Group rolls

- `START_LOOT_ROLL` names the item, not what dropped it.
- Its loot handle is resolved by no documented function; Blizzard's roll window shows no source either.
- In a dungeon or raid, read the roll 1 s after the event (`ROLL_SETTLE`) and keep it by `GetInstanceInfo()`'s instance ID (docs/data.md, "Drops").
- Log per recipe roll: `roll read item=<id> instance=<id> recorded=<bool> reason=<instance|zone|looted|no_place>`.
- Not measured: a roll in a group on this client.
- Not measured: whether the 1 s wait puts the player's own loot of the item first.

### Other players' loot

- Another player's loot line (`CHAT_MSG_LOOT`) is a sighting only, inside a dungeon too.
- It reads the same for a corpse, a chest, a lockbox or a container opened from bags: it says nothing of the source.
- The client gives the text, built from a global string (`LOOT_ITEM`, `LOOT_ITEM_MULTIPLE`, `LOOT_ITEM_WHILE_PLAYER_INELIGIBLE`; pushed `LOOT_ITEM_PUSHED*`; bonus `LOOT_ITEM_BONUS_ROLL*`), and the looter's GUID (`Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua`).
- No source GUID, no position.
- None of these names the source (read from the documentation):

| API | Why not |
|---|---|
| `GetLootSourceInfo` (`LootDocumentation.lua`) | the player's own loot window only |
| `ENCOUNTER_LOOT_RECEIVED` (`LootDocumentation.lua`) | an encounter ID; 0 for an ordinary creature's rare item |
| `LOOT_ITEM_ROLL_WON`, `C_LootHistory` (`LootHistoryDocumentation.lua`) | rolls only |
| `UNIT_DIED`, `PARTY_KILL` (`UnitDocumentation.lua`) | say something died; GUIDs secret where unit identity is restricted |

- So only timing can hint at a corpse.
- Log per recipe line of another player in a known format: `group loot item=<id> instance=<id|-> in_instance=<bool> would_record=<bool> reason=<instance|not_instance|format|looter_unknown|rolled> format=<constant> looter=<Player|hidden|none|other> after_roll=<bool> roll_s=<s|-> after_encounter=<bool> encounter_s=<s|-> loot_open=<bool> loot_s=<s|-> death_s=<s|->`.
- Rolls and encounters within 120 s; `death_s` is the time since any `UNIT_DIED`.
- `group loot` is written for every other player's item loot line inside an instance: a recipe's always, others up to 150 a session.
- It carries `recipe`, the looter's last finished cast where the client lets the two be matched (`cast_of`, `cast_spell`, `cast_s`), and seconds since any opening line (`opening_s`).
- `opening seen readable= in_instance=` per `CHAT_MSG_OPENING`, up to 30 a session.
- Each `group loot` line carries the group's `method` and `threshold`: the loot rule decides whether a recipe is rolled at all.
- `loot rules method= threshold= offered=<Enum.LootMethod values>` once a session, at the first such line or recipe roll.
- Remove these once a log answers them (`Troubleshooting.lua`, the group loot section).
- Not measured: all of it, including whether the formats match on this client.
- Not measured: whether `UNIT_DIED` fires in a dungeon.
- Not measured: whether either line shows a container being opened.
- Not measured: which loot methods this client offers, and which a dungeon group runs on.

### Inside a dungeon

Deck, 2026-11-29, Stormwind Stockade, solo, build `401f8ef`:

- `C_Map.GetBestMapForUnit("player")` is nil (also Shadowfang Keep on the Mac, 2026-11-28, 153 loot windows).
- `GetSubZoneText()` is the dungeon's name.
- `GetInstanceInfo()` gives type `party`, ID 34 and the name; `GetRealZoneText(34)` gives the same name, so a drop saved with the instance ID is named.
- The zone text can differ from the name by ID (Deadmines, build 71139: "The Deadmines" against `GetRealZoneText(36)`'s "Deadmines").
- So a drop there with no creature name is said by the instance's name by ID, as its details are (`Here`, `Record.lua`).
- The target and the last cast's target are secret.
- A loot slot's source GUID is readable and carries the creature's ID (1707, 1708).
- The corpse's name by tooltip is secret, so a dungeon drop has a creature ID and no name.
- The player's own loot line in chat carries a readable looter GUID.
- `ENCOUNTER_LOOT_RECEIVED` came for a rare item from an ordinary creature with encounter 0: the event alone does not mean a boss.
- Not measured: a roll, another player's loot, a boss, a chest (no group).

### Boss names

- `ENCOUNTER_END` lists the bosses as `encounterUnitStatus`, each `{ creatureID, creatureName, remainingHealthPercent }` (`Blizzard_APIDocumentationGenerated/EncounterInfoDocumentation.lua`).
- `ENCOUNTER_START` and `C_LootHistory` name only the encounter.
- A looted creature whose ID an encounter named this session takes that name, saved as any NPC name (display only; the ID identifies it).
- A hidden, absent or empty name changes nothing; the documentation types the list as a table and each field non-nil, so nothing else is checked.
- Log per encounter end: `encounter names readable=<bool> count=<n> units=<n>`.
- Measured (Deadmines, solo, build 71139, 2026-12-01): the list was empty both times (`encounter names readable=false count=0 units=0`).
- The encounter's own name, `ENCOUNTER_END`'s second argument, was readable (`boss end encounter=2742 name=Sneed success=1`).
- `ENCOUNTER_LOOT_RECEIVED` named the recipe item with its encounter in the same second as, and just after, the loot window's drop of it from creature 643.
- So a recipe dropped by an unnamed dungeon creature holds the name of a won encounter (`success` 1) whose loot event names the same item within 5 s (`ENCOUNTER_LOOT_SECONDS`), in either order.
- Encounter 0 is ignored.
- An encounter with several bosses has one name for all (Sneed, encounter 2742, covers Sneed's Shredder 642 and Sneed 643).
- So the fight's name is a fallback, shown only if the creature's lookups outside find no name (docs/data.md, "Observations").
- The documentation names the loot event's fifth and sixth arguments `itemName` and `fileName`; Blizzard's boss banner (`BossBannerToast.lua`) reads them as the looter's name and class.
- So the event comes for every looter: pair only one whose looter is the player (the name, or the name before a realm suffix); a hidden looter pairs nothing.

### Creature lookup by ID

- Any other dungeon creature saved this session with no name is asked for by ID once the player is out of every party or raid instance (`PLAYER_ENTERING_WORLD`).
- The call: `C_TooltipInfo.GetHyperlink("unit:Creature-0-0-0-0-<id>-0000000000")`, first line's `leftText`.
- Taken only when readable, not empty, not `UNKNOWNOBJECT` and not the client's wait text (`RETRIEVING_DATA`, `RETRIEVING_ITEM_INFO`).
- The link is made up from the ID, so the call is guarded; a refusal ends lookups for the session with one `creature name ... result=error` line.
- An ask can come back empty while the client loads the creature.
- So ask at once, then after gaps doubling from 1 s: 1, 2, 4, 8, 16, 32, 64 s, eight asks over 127 s (`LOOKUP_FIRST_GAP`, `LOOKUP_ASKS`); then its window closes for the session.
- The window's length is chosen for the walk out of a dungeon, not measured.
- Asks run two a frame from one timer set for the queue's next due ask.
- Never inside a party or raid instance, never in combat: either pauses the queue without spending an ask or the window.
- `PLAYER_ENTERING_WORLD` or `PLAYER_REGEN_ENABLED` resumes it.
- After its window a creature is asked once more whenever a player is shown it (`ns.NPCName`), at most once every 30 s (`SHOWN_ASK_SECONDS`).
- A new unnamed drop of it in a dungeon opens a new window.
- Inside the dungeon the same lookup by the corpse's GUID was hidden 6 of 6 times (`loot name`).
- The same lookup names any creature whose saved name was not read by this client in its language (docs/data.md, "Observations").
- Not measured: the lookup outside a dungeon.
- Not measured: whether it answers in the client's language for a creature never seen.
- If it comes back hidden, empty or unknown, an unnamed creature keeps showing the place; a saved name shows only in this client's language (docs/data.md, "Observations").
- Not measured: whether `TOOLTIP_DATA_UPDATE` ("a sparse or cache lookup has resolved", `TooltipInfoDocumentation.lua`) comes for a made-up creature link; Blizzard's tooltip waits on it; if it comes it could replace the timer.

Lookup logs (all kept in a tester build):

- Each attempt: `creature name id=<id> route=<encounter|lookup|shown> result=<held|named|hidden|empty|unknown|retrieving|error|kept> attempt=<n> after_s=<seconds since its first ask> had=<none|own|held|fallback|other_locale> instance=<bool>`.
- A window closing on a held fight's name: `creature name ... route=fallback result=shown`.
- Once no creature that left a dungeon unnamed is still asked: `dungeon names instance=<id> named=<by lookup> fell_back=<showing the fight's name> unnamed=<n> sources=<its drop lines' sources a lookup named>`.
- The last count is the dungeon's "Analysis complete!" line (docs/voice.md), said by `ns.SayDungeonNames` at the next transition, with a `dungeon line` log line.
- While any window is open, `TOOLTIP_DATA_UPDATE` is counted; when the last closes: `name lookups updates=<events> updates_matched=<events naming an ask still waiting, by dataInstanceID> asked=<creatures> named=<n> unnamed=<n> longest_s=<longest wait to a name>`, until a log answers it.

### Quests and vendors

- Quest giver: `UnitGUID("questnpc")`.
- `GetQuestItemInfo` returns the item ID as its sixth value, before the name loads.
- A merchant row's details can arrive after the window opens.
- `UnitFactionGroup("npc")` reports "Alliance" for Alliance trainers and vendors.
- Not measured: neutral NPCs.

## Chat and names

- Forever writes player names in brackets ("[Name] says:") and has surnames; the full name with a space is a valid whisper target.
- The game's chat colors are in `ChatTypeInfo` and follow the player's settings.
- Whispers do not reach a Battle.net friend's character on another realm.
- Forever tags its own loot lines "[Loot]:" (`LOOT_ROLL_ALL_PASSED`).

## Timing

Recorded by the working build on low-level characters:

| Piece | Time |
|---|---|
| Profession window, show to ready | 9 to 14 ms |
| Unlearned-recipe build with the old list insertion, first after a reload, before tooltip facts were kept | 34 ms (Tailoring, 417 unlearned), 42 ms (Blacksmithing, 501), 56 ms (Leatherworking, 585) |
| of which reading recipes and their tooltips | about two thirds |
| Same, later | 4 to 8 ms |
| Trainer read | 3 ms average; vendor read 0.06 ms |

## Places

- Subzones have IDs: `C_MapExplorationInfo.GetExploredAreaIDsAtPosition(mapID, position)` returned `{ 42 }` in Darkshire; `C_Map.GetAreaInfo(42)` returned "Darkshire" (build 71091, 2026-11-25).
- Being measured by a working-build capture (`RecipeVacuumDB.devAreas`): overlap, unexplored areas, dungeons.
- The dungeon journal does not load on Forever: `C_EncounterJournal and EJ_GetNumTiers` is nil (build 71091, 2026-11-25), so boss loot cannot be read from the client.

## Saved data size and the facts cache

Build 71091, 2026-11-25, one character, one run each (working-build timings):

| Run | Saved file | Saved variables load | Cold unlearned-recipe build | Of which reading recipes |
|---|---|---|---|---|
| With the old item scan | 219 KB | 2.7 ms | 13.0 ms | 1.5 ms |
| Scan cleared | 153 KB | 1.7 ms | 8.9 ms | 0.6 ms |
| Facts cache dropped | 153 KB | 1.7 ms | 29.7 ms | 17.9 ms |

- Size costs little: about 1 ms per 66 KB at load.
- The recipe facts cache saves about 20 ms on a profession's first unlearned-recipe build per game build, so it stays.

## Rank books

Build 71091, 2026-11-25:

- A rank book (Expert Fishing - The Bass and You, item 16083) is a recipe item whose item spell is the rank it teaches (`C_Item.GetItemSpell`: 19889, Expert Fishing).
- Not the trainer-style rank spell. `IsPlayerSpell` is the same check as `C_SpellBook.IsSpellKnown` (`Blizzard_DeprecatedSpellBook/Deprecated_SpellBook.lua`).
- Its recipe subclass names the profession; "Requires Fishing (125)" and "Already known" come as tooltip data.
- Books are sold by a few vendors across the world, not by trainers: recorded as vendor sources like any recipe item.
- Primary profession ranks come from trainers: services with a spell and no category (Apprentice Alchemist 2259, Journeyman Alchemist 3101, Expert Alchemist 3464), each shown once the one before is learned.
- The addon keeps the step (docs/data.md, "Ranks").
- A trainer lists ranks only up to the next one the character can learn, by the trainer's tier.
- Darnassus with Journeyman Alchemy: Milla Fairancora listed Apprentice only, Sylvanna Forestmoon up to Journeyman, Ainethil up to Expert.
- So a trainer's top rank is learned only by visiting with the rank below it.
- Guides list Ainethil as an Artisan trainer (WoW-Professions, "WoW Forever Alchemy Trainer Locations").
- Guides (Wowhead Forever profession overviews, Warcraft Tavern Forever trainer list) agree on the Expert book vendors.
- Per guides: Artisan Cooking, First Aid and Fishing come from quests (Triage for First Aid).
- Per guides: Forever adds manuals that teach a gathering profession without a trainer (Wowhead's Forever profession guides; Overgear, "WoW Forever professions changes").
- Not seen in game: any of the guide claims above.
