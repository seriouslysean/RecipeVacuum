# Design

Rules and choices, each with its test or measurement.

- What the game does: the toolkit's [game.md](https://github.com/seriouslysean/JigBoltgripToolkit/blob/main/docs/game.md).

## Departs from Blizzard

Build on a departure only once approved.

| Blizzard's form | Ours | Evidence | Returns if | Approval |
|---|---|---|---|---|
| ScrollBox and data provider | `ScrollFrameTemplate` at full height, Buttons only near the view | An addon-made ScrollBox is refused at selection (Deck, 71139, 2026-11-30) | An own ScrollBox navigates with no taint | Approved 2026-12-01 |
| Defer once, one pass | Slices: reads 2 then 3 ms, fills 4 ms (`BUILD_BUDGET_MS`) | The 5 ms frame bar; a frame made in a shown list cost up to 11.5 ms | Each read fits the bar in one pass | Pending the one-pass test on the Deck |
| Category header: title, collapse button and rank bar, no count (`ProfessionsRecipeListCategoryMixin:Init`) | A closed band's heading shows its recipe count after the title, `[%d]` in `GameFontDisableSmall` | A closed band hides how many recipes it holds | Players read the count as craftable, the recipe row's ` [%d] ` (`SetCraftableCount`) | Approved 2026-12-08 |
| Zero-delay deferral | Fixed waits (`LEARNED_SETTLE`, `SCAN_DELAY`, `ROLL_SETTLE`, `DEFERRED_WAIT`, `REFRESH_DELAY`, `WAIT_SECONDS`) | Each waits for data the client sends later | An event ends the wait | Review approved 2026-11-30: a measured reason or an event each; not done |
| The trainer pins the next profession rank above its list and leaves it out of the list (`Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:462-468`) | A rank row, first under its band in the list ("Ranks") | The panel is one list the cursor walks; a pinned row would be a second place to look | The panel gains a place above the list for it | Approved 2026-12-08 |
| The Sources filter is a submenu with Check All and Uncheck All, listing only sources the profession has recipes from (`Blizzard_ProfessionsTemplates/Blizzard_Professions.lua:1255-1272`) | A flat section under a divider and the `SOURCES` title, always all six boxes ("Filter arrow") | Our own list has no submenus, and Unknown has no source index | The list takes submenus | Approved 2026-12-08 |
| Filter reset only by the reset mark, which the gamepad cannot reach: the filter button is `smartNavigationIgnored` and opens by a bound button (`Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml:32-35`; `Blizzard_Professions/Blizzard_ProfessionsFrame.lua:1032`) | A `CONTEXT_ACTION_LABEL_RESET_FILTERS` entry last in the filter list, after a divider, shown only while a box is away from its default, so the cursor can reset ("Filter arrow") | Blizzard's reset mark has no gamepad path, and ours is no cursor stop as Blizzard's is not | Blizzard gives its reset a gamepad path | Approved 2026-12-08 |
| A service's requirement line puts the level first, then the skill (`Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:626-644`, `TRAINER_REQ_LEVEL` then `TRAINER_REQ_SKILL_RANK`) | A rank's details put the skill first, in a recipe's own form (`ITEM_MIN_SKILL`), then the trainer's level ("Ranks") | The line matches the recipe panel's details, which read the skill first | The recipe details' order is no longer the reference | Approved 2026-12-09 |
| Entering the recipe list moves the cursor to the selected recipe: each `Professions.RecipeSelected` selects its row (`Blizzard_Professions/Blizzard_ProfessionsFrame.lua:703-720`, `1089-1094`), and a panel re-entered selects its last button (`Blizzard_GamepadSmartNavigation/SmartNavigation.lua:949-952`, `SelectFirstButton`). Which of the two is seen is unverified | Enter on the row last on, else the chosen recipe's, if in view; else on a heading ("Entering the panel"; `Navigation.lua`, `ReturnFrame`) | Blizzard's own list goes back to the last selected recipe on entry, the jump ours was built to stop (Deck, 71346, 2026-12-11) | Blizzard's list enters as ours does. Check it on the Deck at every client update, and read the cited lines again when the client audit flags them | Approved 2026-12-11 |

- Not departures: frame pools, item waits (`ContinueOnItemLoad`, `ITEM_DATA_LOAD_RESULT`), the addon-menu entry.

## Gamepad

- Write nothing into Blizzard's frames, lists, menus or panels: its secure code refuses what an addon wrote (toolkit `docs/game.md`, "Gamepad").
- Never add rows or marks to its recipe list, lines to its recipe pane, a filter-menu section, a help tip or a list refresh.
- Never use a menu or dropdown: `MenuUtil.CreateContextMenu` and `Menu.ModifyMenu` entries taint, and `DropdownButton` sets one up.
- Rows the addon inserted stopped the d-pad (`Navigate`, `SelectButton`, `EnsureIsSecure`), forbade `SetPreferredGamepadInteractTarget` and broke the radial's character window on a tainted "secret number" (Deck).
- Open the map only by Map Pin, the game's `/mappin` on a secure button, clean (Deck, 91a2101): from addon code the map taints, as do moving it open and `/run` in a secure macro (toolkit decision 0068, Deck, 2026-11-27).
- Raise the secure button to `FULLSCREEN_DIALOG` under the mouse: the window's raised level covered it (Deck, 3300b40).
- Hide the secure buttons and take their action away as a fight starts, and place them once it ends. Protected frames cannot move or change in combat.
- Never turn a button on or off while the cursor is on it. Blizzard then makes the window's button prompts and their bindings again in the run that turned it (`SmartNavigation.lua`, `TrackButtonEnabledState`, and `PromptedBindingFooter.lua`, `RefreshBindingGroup`), and in ours they would be an addon's. 1.60.2 refuses an addon's bindings in a fight (`Blizzard_GamepadInputStack/InputBindingManager.lua:192-212`). Step the cursor to the close button, turn the button, and step back (`Nav:Turn`). Read in Blizzard's source, not seen in game.
- Step the panel aside while the profession window leaves the left slot: the map pushed it off screen (toolkit decision 0077).
- Move a position saved on a continent to its zone as it is read: Odd Child was saved on map 1415, 1 of 83.
- Set jump overrides only out of combat and clear them as a fight starts: a stale one shows the blocked-action message in combat.
- Mark, clear or refresh nothing in combat: `SecureHelper.lua:25-27` refuses overrides and `RefreshButtonGroups`.
- Make no frame under `ProfessionsFrame` in combat: Blizzard's post-hook on `CreateFrame` refreshes the navigated window the given parent leads up to, shown or not (`Blizzard_GamepadSmartNavigation/SmartNavigation.lua:260-262`, `GetParentPanelInfo` at :1032, `UpdateParent` at :1799), and combat refuses the refresh with the blocked-action message (`SecureHelper.lua:182`), seen from another addon's frame on the loot window. Make the panel and its toggle at `PLAYER_REGEN_ENABLED`, the panel away until then.
- Make what combat can need (list rows, the details' frames, the stick's hint) under `UIParent` or the list's hidden holder, then move it in: the hook reads only the parent given, nothing hooks `SetParent`, and `GamepadScrollBarHintMixin:SetOwner` moves the game's own hint the same way (`ScrollBarHint.lua`). Have Blizzard read the window's buttons again after a move, out of combat.
- Ask for that read once the panel's frames are all made, not after each move: one read takes 4 to 11 ms (Deck, 71346, 2026-12-12).
- Seen clean (Deck, 71139, 2026-11-30): 43 presses down 64 rows, over a hundred moves, 25 entries, 35 round trips.
- Hand an open list of ours (Map Pin's places, the filter arrow's boxes) to Blizzard's frame manager as a popup, as Blizzard's menus are its frames (`Blizzard_GamepadSharedUtility/FrameControlsManager.lua:248-283`), by its entry points for other frames, `HandlePopupShown` and `HandlePopupHide`, behind its taint barrier (`:563-589`, `Blizzard_GamepadSmartNavigation/SecureHelper.lua:162-190`). B runs the list's own `SmartNavigationCloseHandler` (`SmartNavigation.lua:1661-1668`), so it closes the list and not the Professions window: before, the window had the focus, had no close handler, and B pressed its close button. Closed, focus goes back to the window and the cursor to the window's last button, the control that opened the list (`FrameControlsManager.lua:489-503`). While open the list keeps the cursor, as a menu does: the cursor lands on its first entry (`SmartNavigation.lua:949-958`), a place's on its secure button, and no jump of ours leads in or out. Opened by the mouse with the gamepad's focus off the windows it is no popup: nothing would come back to.
- The triggers move focus to the next window and leave a list open behind it (`FrameControlsManager.lua:183-184`, `:309-332`); Blizzard's menus are kept from it by suspending the window they open from (`:229-247`), which writes into that window. The list closes once focus leaves it for another window or the gamepad's focus leaves the windows, a frame later, so the manager has finished handing focus on. It sets no `dismissOnUnfocus` as a menu does (`:254-260`): the manager reads that field outside its taint barrier (`:672`, and `Blizzard_Gamepad/UI/Radials/GamepadRadial.lua:540-543`, which then calls the close handler directly), and our value would taint the rest of its unfocus (`DisableNavigation`). Every other read of ours on the popup goes through `SecureHelper.SecureCallOptionalFunction` (`SmartNavigationCloseHandler` at `SmartNavigation.lua:1665` and `FrameControlsManager.lua:673`; `UnfocusGamepad` at `:47`, `:688`), or reads a field the addon never sets.
- The manager refuses an addon's calls while the combat restriction is active (`SecureHelper.lua:25-28`), and nothing says whether it is already active at `PLAYER_REGEN_DISABLED`. So close an open list on `ADDON_RESTRICTION_STATE_CHANGED` for the combat restriction's start, sent before it is enforced, with `IsAddOnRestrictionActive` false meanwhile (`Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua:55-60`, `:96-106`), and on `PLAYER_REGEN_DISABLED` as before. A list hidden while it holds is let go at its end or at `PLAYER_REGEN_ENABLED`. Neither list opens under it.
- Let a list go once it is not seen, not once its own flag clears: hidden with the panel, by the window or the page, it keeps its flag, and the panel's hide then hides it unseen, which runs no `OnHide`. The panel's hide clears the flag, so the list does not come back with the window.

### Window of frames

- Keep the scroll child at full height and make Buttons only in view plus `WINDOW_BUFFER`: SmartNavigation scrolls a plain ScrollFrame by engine calls only.
- Never reassign a frame in range or release the cursor's: its recipe must not change as the list scrolls.
- Walk up and down by jump overrides in item order: left alone, down leaves the list for the nearer details.
- Make frames under a hidden holder: in the shown list a pass cost 15.6 to 19.5 ms, under it 0.16 ms a frame (Deck, 71139, 2026-11-30).
- Measured (Deck, d624277): window fill 1.1 ms average, worst 2.3, navigation sync 0.5, worst 3.2, first fill 16 ms over 3 passes.

### Entering the panel

- Anchor the cursor at a row's left edge (`Nav:Prepare`), as `Blizzard_CategoryList.lua` does: small controls beat a wide row's centre (Deck, 71139, 2026-11-30).
- While the cursor is outside, mark ignored every list frame but the return row: each round trip landed four rows lower (Deck, 16929c4).
- Until the cursor has been on a row of the profession's list, enter on a heading instead: the heading last on if in view, else every heading in view, each row marked ignored; with none in view, enter as above. A recipe the panel chose by itself reads as a pick the player never made. A pick of this session, restored when the profession comes back, is a row to return to.
- Expect the list to move on a heading entry, from the source: `HandleScroll` centres the button an entry lands on in a `ScrollFrame`, within the scroll range (`SmartNavigation.lua:1087-1109`). While the heading last on stays in view, the next entry lands on it, already centred, and scrolls nothing; after a rebuild forgets it (a search, a band toggled), the nearest heading in view is centred once more.
- Anchor a heading's cursor at its title (`HeadingMixin:Setup`): the nearest search takes a scrolled button only with its cursor point strictly inside the scroll frame (`SmartNavigation.lua:1231-1238`, `IsButtonValid`), and a heading's left is the list's left. A jump override, which walks up and down the list, passes no scroll frame and skips that test (`:1522`).
- Allow entry on a heading only when no row shows: with every band closed, right stayed on the made item (Deck, 89cf20e).
- Set no direction cone: a 10 degree cone sent every row to the output icon (24 of 24).

### Focus scroll

- Scroll a row into view only on `OnSmartNavSelect`, never on hover: a hover after the wheel scrolled the list (Mac, 71139, 2026-11-30).

### Focus glow

- Show the panel's `FrameGlow` while the window's shows, by read-only `HookScript`: in step (Deck, 474192a).
- Point the right stick at our list through `SetScrollFrameForFrame`, restoring the old value on leaving: clean (Deck, 474192a, 385a52f).
- Trace a craft started from the panel: the X prompt crafts the window's selected recipe.
- Clear the template's `buttonContext` on our rows, which gives a button the window's Y menu (`Blizzard_ProfessionsFrame.lua`, `GetRecipeMoreOptions`). Its Share, Favorite and Track act on the recipe selected in the window's own list: Share on a row of ours put that one in chat (Deck, 71619, 2026-12-28). The menu cannot be pointed at our recipe without writing in the window's list.

## Panel

- Make the panel a `PortraitFrameTemplate` child of `ProfessionsFrame`: the Gamepad UI treats it as part of the window.
- Use the window's sizes, such as its 304 px list column (`Camelot/Blizzard_ProfessionsCrafting.lua`, `RecipeList:SetWidth(304)`).
- Show it only with the crafting page, on its `Init` and `OnShow`: it showed beside the overview, then went missing after tab switches (Deck, 2026-11-29).
- Always show a ready list, saying why when empty: hiding it left the cursor on nothing (Deck, beta build). Move the cursor to the filter arrow when the row or heading under it goes with the list: Blizzard's press skips only a disabled button, never a hidden one (`Blizzard_GamepadSmartNavigation/Utility.lua:215`).
- Answer no press or hover while another profession's list is held back: its rows are unseen, and still there.
- Show the template's close button with an `onCloseCallback` that returns false, as the window's output log does (`ScrollingFlatPanel.lua`): `HideUIPanel` never runs.
- Keep the panel closed for the character once closed, and read no list while closed.
- Bring a closed panel back by the toggle alone: it shows with the crafting page, so it is there whenever the panel can be.
- Lead up from the list's first frame to the filter arrow and on to the panel's close button.

### Toggle

- Show and hide the panel by one Button right of the window's link button, drawn in the link button's form (`Blizzard_ProfessionsCrafting.xml:356-382`, `LinkButton`; `Blizzard_ProfessionsCrafting.lua:31-51`, `ProfessionsLinkButtonMixin:OnButtonStateChanged`): 23 px, a `Background` on `BACKGROUND` set by state to `common-button-tertiary-square-normal`, `-hover` while the mouse or the gamepad cursor is on it (the cursor runs `OnEnter`, `SmartNavigation.lua:747-751`) and `-pressed` while pressed, held down with the pointer moved off included, in a dropdown's order (`Blizzard_Menu/Mainline/MenuTemplates.lua:2-17`, `GetWowStyle1ArrowButtonState`), the square filling the button in every state as the link button's unanchored `Background` does, and the icon centred on `ARTWORK`. The square's atlases are 34 px: sized to its atlas, the square drew 34 beside the link button's 23 (Deck layout record, f367229, 2026-12-11).
- Sit the toggle 3 px after the link button (`TOGGLE_GAP`), so its square is as far from the link button's as the link button's is from the rank bar's art. From the client's art at alpha over half (`UiTextureAtlasMember`, build 71346; textures 4417031 and 5534021): `Professions-skillbar-frame` is clear 5 px at its right, drawn at its 451 px; `common-button-tertiary-square-normal` is clear 3 of its 34 texels at each side, 2 px drawn at 23. The link button's frame starts at the bar art's right edge (layout record: bar art left 110, width 451, link button left 561), so its square is 5 + 2 = 7 px from the bar's art, and the toggle's 2 + 3 + 2. Where the Gamepad UI hides the link button, sit the toggle in its place, x -2 and y -4 from the bar's right: its 2 px under the HIGH strata bar are clear in both arts, so its square is 7 px from the bar's art in both modes.
- Hold the square's `-pressed` while the panel is open, from the saved choice, under `-hover` while the mouse or the cursor is on it, as the link button always shows its hover, as a micro button stays pushed while its window is open (`Blizzard_MicroMenu/Mainline/MainMenuBarMicroButtons.lua:482`, `SetButtonState("PUSHED", true)`); the square family has no `-selected` of its own. Tried and not kept: the checked glow of a square icon CheckButton (`Interface\Buttons\CheckButtonHilight`; Deck, 60c09e8, 2026-12-08: a bright, thick frame), no state at all (Deck, d6f0eb4, 2026-12-09) and the `-hover` square, as the concentration toggle checks with its highlight art (`Blizzard_ProfessionsTemplates.xml:362-363`; Deck, 06cad83, 2026-12-09: the border barely changes). Seen again and kept: open reads as pressed (Deck, 78edde6, 2026-12-09).
- Draw the panel's portrait icon cut as an item icon (`ItemButtonTemplate.xml`, 0.078125 a side), at three quarters of the square rounded to odd (17 px in the 23 px button), centred on `ARTWORK` as the chat-link icon. It is the largest square icon that leaves the square's 1 px border seen on all four sides and keeps its corners inside the square's cut corners, by eye in screen pixels on a Deck capture (Deck, 80c02dc, 2026-12-08): the art about 28 across, its border about 13 from the middle, its corners cut about 3 (10.5 + 10.5 under 13 + 13 - 3); the button is 23 units. The square family has no mask Blizzard uses to clip an icon to its cut corners, so the icon is sized, not masked. Odd, so by arithmetic it centres on whole pixels in the 23 unit button, where 20 would centre on half a pixel; neither is seen. The stock icon stays: the flat glyphs Blizzard draws on small buttons were looked at and not used (2026-12-08). 15 px drew small and dim (Deck, 80c02dc, 2026-12-08). At frame level 510 as the character window's side-pane toggle (`Camelot/CharacterFrame.xml`), with a tooltip at its right that a press refreshes.
- Title the tooltip with the addon's name over `SHOW` or `HIDE`: the character window's `CHARACTER_FRAME_SHOW_DETAILS_TOOLTIP` and `CHARACTER_FRAME_HIDE_DETAILS_TOOLTIP` are not in the toolkit's list of this client's global strings.
- Read and write only `panelClosed`, as the X does.
- Make it a child of `ProfessionsFrame` with the panel, never of `UIParent` or the panel: Blizzard's navigation looks for buttons only among the open window's descendants (`Blizzard_GamepadSmartNavigation/Utility.lua`, `FindButtons`), and a closed panel hides its own. Have Blizzard read the window's buttons again once it is made, the panel closed or not.
- Give the toggle the cursor when the panel hides under it, by its X or by stepping aside, as Blizzard's menus give focus back to the control that opened them; hidden in a fight, once the fight ends. Leave the cursor where it is with the page or the window gone, or another window in focus.
- Show it while this character's crafting page shows, with the panel open, closed or stepped aside.
- Take the link button's place on the rank bar when the Gamepad UI hides it (`Blizzard_ProfessionsFrame.lua`, `InitializeGamepad`), 4 px below the bar's middle as it is, but 4 px past the bar's end instead of its 2 px over it: the bar is `HIGH` strata (`Blizzard_ProfessionsCrafting.xml`, `RankBar`) and covered the toggle's left edge (Deck, 2026-12-07).
- Set no jump to it from Blizzard's controls: the d-pad's own nearest-button search is the way to it.

### List

- List a recipe only once found within the chosen level: the client holds 518 Blacksmithing recipes of later expansions.
- Read unlearned recipes from `GetAllRecipeIDs()`: `GetFilteredRecipeIDs()` omits them even with Show Unlearned on.
- Order by required skill, else `maxTrivialLevel`: the client has no learn-at skill.
- Show the skill-up arrow from `relativeDifficulty` and `canSkillUp`: both are real for unlearned recipes (Alchemy 206, Deck, 2026-11-27).
- Ignore Have Materials and Show Unlearned: the latter emptied the panel (Deck, 2026-11-26).
- Read in slices: at 2 ms Enchanting took 78 frames, and at 4 ms slices reached 6.1 ms (Deck, beta build).
- Read a recipe's faction and specialization tooltips only when the list would show it. On the Deck, 71619, the client held 259 unlearned Engineering recipes for 113 rows.
- Read the tooltip facts again after a game update, soon after login: a profession's first open waited for them, 1.95 s for Tailoring against 0.21 to 0.37 s with them kept (Deck, 71619 and 71542).
- Announce each row drawn on `EventRegistry` as `RecipeVacuum.RowShown`, with the row and the item its recipe makes, or nil. An addon that marks items can draw in the gap left of the skill-up arrow. The row makes no room for it, so nothing in it moves.
- Refresh rows in place on an equal layout signature: otherwise 22 rows rebuilt every 2 to 30 s with no input (Deck).
- Never blank a shown list for its own profession: each craft blanked it 0.25 s (Deck, 2026-11-27).
- Place rows in 4 ms turns behind a transparent list: the prototype froze the window 6 s on 518 rows.
- Draw the list, make spare rows and have Blizzard read the window's buttons in frames of their own: two of them in one frame took 10.3 to 12.0 ms while professions changed (Deck, 71619).
- Stop drawing a list while the next profession loads: hidden, it still took 4 to 8 ms a frame (Deck, 0ce4a4a). Draw it from the start when its page comes back.
- Color a row's name by its state, a rank row's too: learned in `PROFESSION_RECIPE_COLOR` and out of reach in `DISABLED_FONT_COLOR`, the colors Blizzard's recipe list gives a learned and an unlearned recipe (`Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua:249-250`, `GetLabelColor`); in reach, learnable now, in `HIGHLIGHT_FONT_COLOR` white, set apart from grey as the mount journal's one-line rows set what can be used apart from what cannot (`Blizzard_Collections/Mainline/Blizzard_MountCollection.lua:302-321`). Not the journal's gold: tried and taken out, as gold rows under the recipe list's gold headings read as one (Deck, 46e4c79, 2026-12-09). White under the cursor, as the recipe list's (`Blizzard_ProfessionsRecipeList.lua:384`, `HIGHLIGHT_FONT_COLOR`). A rank row is in reach only while it is the next rank (`ns.NextBand` of the cap), a rank being learned only after the one before it, and the skill and level a trainer recorded for it are met, or nothing is recorded; a rank past the next is out of reach whatever is recorded. The filter list's reach labels keep the trainer's green, red and grey.
- Mark a known row, a reached rank's too, with the Professions tracker's check for a met reagent (`Blizzard_ObjectiveTracker/Blizzard_ProfessionsRecipeTracker.lua:193`, `ui-questtracker-tracker-check`, loaded on this client), at the SkillUps slot's 15 px height and where the slot's arrow sits (`Blizzard_ProfessionsRecipeList.xml`, the SkillUps Icon's anchor): `PROFESSION_RECIPE_COLOR` and white read the same. A known row trades its skill-up arrow for the check: the panel is about what to learn, and the Professions window shows a known recipe's skill-ups. Unlearned rows keep their arrows. Seen reading at 15 px where the arrows sit, beside an unlearned row with an arrow (Deck, d6f0eb4, 2026-12-09).

- Link a recipe, the made item and a material by Shift with a chat box open, through the game's own `ChatFrameUtil.TryInsertChatLink`, as the window's list and icons do (`Blizzard_ProfessionsRecipeList.lua`, `Initializer`). With no chat box open the press selects, as before. Leave out the window's other two uses of a held key: the dressing room and Track Recipe open or change the game's own windows from our code. A rank has no recipe link.

### Tooltips

- Add sources in `TooltipDataProcessor.AddTooltipPostCall`: lines added after the first build vanished on an uncached item (Mac, 71139, 2026-12-01).
- Give each source one double line, as Blizzard's appearance tooltip lists its sources (`Blizzard_FrameXMLUtil/CollectionsUtil.lua:327,354`).
- Draw every source line as key, value and note: the key in gold with `HEADER_COLON`, the value in white, the note on the right in white (`ns.AddSourceLine`).
- Use the kind as the key and the source's name as the value. Use one place name as the note.
- Put a colon after the key when a name or a list follows it. Put none when the value sits on the right, as an item's slot line.
- Use the same lines in Map Pin's tooltip and list of places.
- Title Map Pin's tooltip with the recipe's name, as Blizzard's appearance tooltip puts its name over its sources (`CollectionsUtil.lua:217`): the game draws a tooltip's first line larger, so a source there looks like a title (Deck, c871c2c).
- Set no marks or indents in these lines. Blizzard's tooltips use none. Keep marks on the list rows and the filter list.
- Show no coordinates. Map Pin holds the exact spot.
- Name a place by one name: the dungeon, else the explored area, else the zone (`ns.PlaceName`). The area is the town or subzone the player knows.
- Give the creature drops one keyed line ("Drops").
- Put a source's extras on a gray line under it, as the quest giver's name.
- Show no skill requirement. The details' requirement line shows it.
- Keep the quest giver's name on a gray line under its quest.
- Ask for a quest's title when the client has none (`C_QuestLog.RequestLoadQuestByID`). Show `UNKNOWN` until it arrives.
- Show a specialization lock as the disabled line alone.
- Show no cost. It changes with the player's reputation.
- Say "Limited stock" on a gray line under a vendor whose stock is limited, from the player's own visit. Blizzard's strings have no word for it.
- Name the event a vendor comes with on a gray line under it. Once the event is over, gray the vendor's line and say `ITEM_REQ_SKILL` ("Requires %s") with the event's name in red, as a requirement not met.

### Details

- Split list and details by the window's geometry: a box of varying size covered the cursor.
- Draw the box as `common-insideframe` sliced at 53 over the list's background: the profession art showed a seam or lost its fade at 266 px (Deck, 71139).
- Draw the box's line at level 499, under the gold's 500: at 599 the flourish drew over the gold (Deck, 71139).
- Put a dark disc behind the hanging icon: the list showed through the ring (Mac, 2026-11-27).
- Dress our own Button as the Filter button for several places: the dropdown template would taint.

### Map Pin's list of places

- Show at most 8 places, then scroll: the extent of the Menu guide's "Scrolling Menus" example (`11_0_0_MenuImplementationGuide.lua`), passed to `SetScrollMode` by `Blizzard_CurrencyTransfer.lua`, `Blizzard_HousingHouseFinder.lua`, `Blizzard_HousingDashboardHouseDropdown.lua` and `Blizzard_HousingHouseSettings.lua`. Five places reached the Deck's bottom edge; eight is the most seen.
- Name each place as its kind and its name, "Vendor: Name", with where it is at the right, as the source tooltip has it. One of a drop's several spots, and a town, leave out the kind.
- Put the player's own zone first (`ns.SortPlaces`), and draw again when the zone changes: the window stays open while the player moves.
- Make the list as wide as its longest name and place with the gap between, and at least as wide as Map Pin.
- Never past the screen where it opens, in whole places; the smaller limit wins. One place shows even when neither side has room for it, at an extreme UI scale, and then reaches past the screen.
- Open below Map Pin, or above when below is short and above has more room. The room test is this addon's: Blizzard flips a menu that overflows the screen, without comparing the room on either side (`Menu.lua`, `FlipPositionIfOffscreen`).
- Scroll in a `ScrollFrameTemplate` ("Departs from Blizzard": no ScrollBox), its bar shown only while the list scrolls, 10 px from the places (`MenuProxyMixin:InitScrollLayout`); a wheel step is one place.
- Cut each place's secure button to the part of the place in view: it is `UIParent`'s, so the list's clip does not reach it.
- Pass the cursor's select from a secure button to its control, which scrolls the place into view ("Focus scroll"); point the right stick at the list while the cursor is in it.
- Keep the cursor on its secure button while the right stick scrolls the list (`SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll`): Blizzard otherwise reselects among the scroll frame's own buttons, the plain places, whose press pins without opening the map (`SmartNavigation.lua`, `UpdateScrollSelection`). Marking the places ignored instead leaves that reselection nothing to pick, and it clears the cursor; answering that reselection on every scrolled frame made the cursor hop.
- Move the cursor once its place's middle leaves the view, as Blizzard's `IsButtonValid` counts a button out of it, from the list's own scroll callback, once per crossing: to the nearest place wholly in view, else the nearest with its middle in view (the one-place floor), else the nearest other place partly in view (at that floor, half way, each middle sits on an edge), the upper of two as near, onto its secure button, by `SetTargetButtonForFrame` as the recipe list moves it. A whole place first: a cut one's select scrolls it into view, against the stick. The kept-button mark only stops Blizzard's reselection, so the two never meet. Move it the same way off a place the list stops showing while open: a find, a friend's shared one included, can turn a creature's drop into a zone drop, which has no one place to pin.
- Take a place's secure button's action away while the place is wholly out of view. A presses the cursor's button by `MouseDown` and `MouseUp`, shown or not and past its hit rect (`SmartNavigation.lua`, `Click`), and a secure button with no action type does nothing (`Blizzard_FrameXML/SecureTemplates.lua`, `PerformAction`). It is never disabled for that, as the cursor may be on it ("Gamepad"). It stays shown, so a d-pad jump still lands on it and scrolls it in. Every hidden secure button has no action either, so none is pressable in combat.
- Send the cursor back to Map Pin when the list closes under it, onto Map Pin's secure button when it has one, as Blizzard's menus give focus back to the control that opened them: by B, Escape, a pick, a press outside, a find that leaves one place or none, or the event before combat, otherwise it rests on a hidden button. Under the Gamepad UI the frame manager does it ("Gamepad"); ours runs when the list was no popup. With the panel gone Map Pin is hidden too, and the cursor goes to the toggle ("Toggle"). A press that opens the map is taken to move the cursor to the map first (`SetActiveFrame`), and then nothing of ours moves it: unseen.
- Move the cursor from Map Pin's secure button to Map Pin as a fight starts, and back once it ends. The hidden secure button has no place, and the next press from it goes to the window's top left (`SmartNavigation.lua`, `Navigate`).
- Run the fight's start on whichever comes first of `PLAYER_REGEN_DISABLED` and the combat restriction's `Activating`, the last moments Blizzard's navigation takes our call. Turn Map Pin off, move the cursor onto it, then hide the secure button.
- Run the fight's end once neither the lockdown nor the restriction holds. Place the secure button, move the cursor onto it, turn Map Pin on, then set the jumps, which skip a Map Pin that is off. `IsAddOnRestrictionActive` is false while the event that ends it is sent (`RestrictedActionsDocumentation.lua:58`).
- Without secure buttons (Open Map With Pin off) the cursor follows the scroll, as in the recipe list.

### Filter arrow

- Draw the spell book's settings arrow (`Blizzard_PlayerSpells/Camelot/SpellBook/Blizzard_SpellBookTemplates.xml:63`, `SpellBookSettingsDropdownTemplate`) on our own Button, never a `DropdownButton` ("Gamepad"): 15 by 16, `common-dropdown-a-button` at its atlas size, the same atlas as an `ADD` highlight at 0.4 (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:2336`, `UIPanelArrowDropdownButtonTemplate`), the icon nudged 1, -1 while pressed (`UIPanelIconDropdownButtonMixin`).
- Sit it right of the discovery bar, 5 px off as the spell book's search box sits left of its arrow (`Blizzard_SpellBookTemplates.xml:74`), its middle 4 px under the bar frame's middle as the link button sits beside the window's rank bar (`Blizzard_ProfessionsCrafting.xml:356-360`): the bar's visible body spans about 17.5 px with its middle 13 px under the frame's top, not the fill's middle at 12, and the toggle on the link button's offsets sits centred on the window's bar (Deck, 80c02dc, 2026-12-08). Draw the arrow art 2 px under its button's middle: its visible box sits 2 px above the texture's middle, its shadow below (same screenshot), as Blizzard draws the shadowed arrow 2 px low (`Blizzard_Menu/Mainline/MenuTemplates.xml:41-52`, `WowStyle1ArrowDropdownTemplate`). The spell book's 4 px drop against the frame showed the arrow off the bar's line (Mac, 82bee3c, 2026-12-08), and the fill's middle showed its visible box 3 px above the bar's visible middle (Deck, 80c02dc, 2026-12-08). Under the close button.
- Open the boxes under the arrow, its top left at the arrow's bottom left, as a `DropdownButton` anchors its menu (`Blizzard_Menu/DropdownButton.xml`), clamped to the screen as Blizzard's menus are (`Blizzard_Menu/Menu.lua:1567`), with the dropdown's open and close sounds (`DropdownButton.lua:315,321`). Map Pin's list draws, scrolls and closes it ("Map Pin's list of places"): one list at a time, closed by Escape, a press outside, the arrow again, a recipe picked, the panel hidden, and the event before combat. In combat the arrow opens nothing.
- Size the list to its widest label's whole text, measured unbounded (`GetUnboundedStringWidth`): a label laid out in a narrower entry reports only the part it shows. A list that scrolls adds the bar and its gap. No wider than the screen, so the clamp holds it on screen.
- Draw each box in the loaded family's menu checkbox (`Blizzard_Menu/Mainline/MenuVariants.lua:11`, a tick over the square; `Cata/MenuVariants.lua:16-18`, one texture swapped), read from the same state constants as the list's art.
- List, each ticked to show: Available, Unavailable and Already Known in the trainer's filter words and colors (`Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:263-265`, `AVAILABLE`, `UNAVAILABLE`, `USED`), in its order. Then a section of Blizzard's menus, a divider and the `SOURCES` title (`Blizzard_Menu/MenuVariants.lua:22-29`, `CreateDivider`; `MenuTemplates.lua:294-303`, `CreateTitle`), neither a cursor stop, and the sources in the order the Professions window's Sources filter lists them, by source index (`Blizzard_ProfessionsTemplates/Blizzard_Professions.lua:1255-1272`, `BATTLE_PET_SOURCE_1` to `_4`): Drop, Quest, Vendor, then Trainer where Profession stands, then the other faction's name (`FACTION_HORDE` or `FACTION_ALLIANCE`) for a recipe only its vendors sell, then `UNKNOWN` for a recipe with no source. Taking Profession's place for Trainer is our mapping: no source index names a trainer. All start ticked but Already Known, as the trainer's filter starts with used services hidden. Set no 8-entry cap on this list: Blizzard's filter menus set no scroll mode, so it scrolls only when the screen has no room.
- Show each source box's row mark (`ns.sourceTypes`) at full strength at the entry's right, centred in one column as wide as the widest mark, so marks of different widths share a centre line, and every label at the checkbox's usual place, as the minimap's tracking menu draws a checkbox's icon beside entries without one (`Blizzard_Minimap/Mainline/Minimap.lua:784-818`, `CreateCheckboxWithIcon`; the label's right at the icon's left). The reach boxes and Unknown have no mark, so their labels line up with the source boxes' by sharing that place. The list's width adds the column and an 8 px gap, set by eye, to a marked label.
- Count a recipe available when the row draws it in reach: not disabled, not locked to another specialization, its skill met and the reputation its recipe item asks for reached (`InReach` in `List.lua`, the row's color and arrow too).
- Read each listed recipe's specialization lock in the sliced read (`Unlearned.lua`, `Summarize`), where its cost, a schematic and the made item's tooltip for a recipe with a specialization line, falls within the read's slices. Filter on the lock read last and read none: the filters run for every recipe in one call, and a skill event clears the read locks, so reading there would put a tooltip read per such recipe in one frame. The one exception is a recipe whose made item loaded but whose tooltip came back without lines: no load is left to answer it, so the filters ask it again at each draw until it answers.
- A lock whose made item loads later moves its recipe to its reach box: the load asks the panel to draw again while one reach box alone is ticked, once on the next frame however many items load in this one (`ns.LocksRead`).
- Show a recipe when any of its source types is ticked; one with none follows Unknown. Rank rows ignore every box but Already Known, which adds the ranks reached ("Ranks"): they are no recipe.
- Work out again only the recipes a find names (`ns.Touch`, `ns.RedoTouched`). An option, or an item whose recipe is not linked yet, works out every recipe.
- Keep the summaries through a skill change. It moves only each recipe's difficulty.
- Ask for a recipe's difficulty again when its row draws. Ask for every recipe's only while Skill Up is on.
- Keep the last difficulty while the client has no answer. The next redraw asks again.
- Read every listed lock again after a skill change, 3 ms a frame, since a picked specialization shows only then.
- Stop a redraw whose inputs are the last draw's (`InputsMoved` in `Panel.lua`). A part whose data has not loaded, or a change that is no input, calls `AskAgain`.
- Move only the counts on a bag change, as Blizzard's page redraws only its reagents (`Blizzard_ProfessionsCrafting.lua:314`).
- Read learned recipes only while Already Known is ticked, and draw them in `PROFESSION_RECIPE_COLOR`, the color Blizzard's recipe list gives a learned one (`Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua:249-250`, `GetLabelColor`), in their skill's band.
- Rebuild the list only when a box changes; the discovery bar counts every unlearned recipe whatever is ticked.
- With every recipe filtered out, keep the panel and say `PROFESSIONS_NO_JOURNAL_ENTRIES`, the window's sentence for its filters.
- While any box is away from its default, show the filter button's reset mark on the arrow: our own Button with `UIResetButtonTemplate`'s art (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:867-871`, `auctionhouse-ui-filter-redx`, the same atlas added at 0.4 as the highlight). Its 23 px and its middle 3 in from the top right corner are scaled by the arrow's height over the 22 px of a dropdown button that carries it (`SharedUIPanelTemplates.xml:879-880`, `UIResettableDropdownButtonTemplate`; `SharedUIPanelTemplates.lua:973-974`): 17 px, 2 in, so it covers the arrow's corner as Blizzard's covers the button's and the arrow stays seen. At 23 it covered the arrow (Deck, 60c09e8, 2026-12-08), shown as `ValidateResetState` does (`MenuTemplates.lua:945-949`). A press sets every box back to its default, saves that, rebuilds the list once and closes the open list, with the reset's sound (`MenuTemplates.lua:913-924`); not in combat, as the arrow. Gamepad: Blizzard's filter button and its reset mark are no cursor stops (`Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml:32-35`, `smartNavigationIgnored`; the filter opens by a bound key, `Blizzard_Professions/Blizzard_ProfessionsFrame.lua:1032`), and no binding resets it. So the mark is no stop here either, and the open list ends, after a divider, with a `CONTEXT_ACTION_LABEL_RESET_FILTERS` entry doing the same, shown only while a box is away from its default. It is last so the boxes above never move under the cursor when it comes or goes; Blizzard puts a menu's apply-default button first and always shown (`Blizzard_EventTrace/Blizzard_EventTrace.lua:466-473`). It takes presses only up to the arrow's centre lines (`SetHitRectInsets`, from the mark's and the arrow's sizes and the mark's offset), so the arrow's middle and its lower and left parts stay the arrow's and a stray press there resets nothing.
- Save only boxes set away from their default, per character (docs/data.md).
- Mark the arrow ignored while the cursor is outside the panel, as the made item: it sits nearer the window than the list's top, and entry lands where "Entering the panel" says.
- Under the Gamepad UI the arrow is one stop: up from it to the close button, and back to it when the list closes under the cursor, as Map Pin's list gives the cursor back. The open list keeps the cursor and Blizzard's search walks it ("Gamepad"). Closed, down from it goes back into the list: to the list stop the cursor left for the arrow if it still shows the same row in view, else the first in view, read as the cursor enters the arrow and at each sync while it is there; left to the search, down looked from the panel's right edge and found the details' made item before any row (Deck, 60c09e8, 2026-12-08). With no list stop in view the search finds the details or the empty list's reason. Right from it stays: nothing lies right of the panel.

### Frame pool

- Make the details' frames ahead, one a frame, under a hidden holder: in the first draw they took 21.57 ms (Deck, a47e445).

### Discovery bar

- Draw the skill bar's art at the bar's width, the panel's width less the portrait's room on each side (`BAR_WIDTH` in `Panel.lua`), not the template's 453: the rank bar template distorted at our width. End the fill 5 px inside the art on each side, as the template's 441 px fill sits in its 451 px art, and size the mask's share over the fill, so a full share ends where the fill does (the template's spans its frame, `GetMaskWidth`).
- Draw the background and frame atlases as their left and right halves at the atlas's own size, one texel to a pixel as the template draws them (`Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRankBar.xml`, `Background` and `Border`), meeting past the 3 px clipped corners where the art is even (Deck). The frame snaps its texels as the template's `Border` does (`texelSnappingBias="1.0"`); the background sets nothing, as the template's. With a stretched middle slice and no texel snapping the frame showed darker and softer than the window's rank bar (Mac, 82bee3c, 2026-12-08); which of the two caused it is not proven.

### Ranks

- Record each rank's sources (trainers, rank books, quest turn-ins).
- File a rank book under its rank once its data names it (`ns.FileRankBook`), by the answer the vendor check uses (`ns.BookRank`), wherever it was seen and used or not. The band's cap keys it, as a trainer's rank.
- Read a book's sources from the item's own finds (`ns.GetItemSources`), by a recipe's rules for Self Found, Friends and faction. One only heard of, or bought at an auction house, adds none.
- Ask once more about an item an older save holds as teaching nothing: a rank book seen before this is filed too, with no schema step. The three books were the only such items in a save with 455 recipe items (Deck, 2026-12-28).
- File a trainer's rank by its spell where the seed names it (`ns.SeededRank`, the seed's `rankSpell`): on the seed's line, at the cap its band is learned from (`ns.BandCap`). File a child line's rank under its parent (`ns.EffectiveLine`, `C_TradeSkillUI.GetProfessionInfoBySkillLineID`), the line the window and the list read (`Professions.GetEffectiveSkillLineID`, `Blizzard_ProfessionsTemplates/Blizzard_Professions.lua:1678-1681`; `ns.RankLine`): the seed's lines 2851, 2933-2948 and 2988 hold rank spells of their own, and 2946 is Mining's child, given with parent 186 (71091). The crafting page shows the parent's ID (171 for Alchemy in the layout records), and every trainer record in the saves names a classic rank spell of a parent line, none a child line's. The client gave Journeyman Mining's line as child line 2946 with no parent, whose cap the caps lack, and it was filed at `ranks[2946][0]` (a saved account); a purchase restarts the scan on the next rank, which the caps may not have risen for. A spell the seed does not name is filed on the client's line at the cap read, and not where that cap already holds another spell: one cap learns one rank.
- Record a trainer's already-known step only where the seed names its spell. A trainer shows that step when the character has outgrown it, and it is the whole list of one whose only rank is known (Shadowglen's trainers, 1.60.1.71427). Read it in the learned read, while learned services show. The caps are past it, so an unnamed one has no band.
- Credit no cap rise of a line the last caps lacked: its cap before is not known. A save held Mining's first rank credited to an unrelated quest at cap 0.
- Show each rank the character's cap has not reached as a row of the list, the first under its band's heading: a rank is a spell learned as a recipe is, and the trainer draws the profession's next rank on a service button of the list rows' own template, pinned first (`Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:462-468`, the step left out of the list; `:500-512`, drawn on `skillStepButton`; `:545-547`, selected by the same index map as the list's rows; `Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.xml:265`, `ClassTrainerSkillButtonTemplate`). The trainer pins it above its whole list; ours sits under the band the rank opens. Not a mark beside the link button or an icon on a band heading: both were tried and removed.
- With Already Known ticked, show the ranks the cap has reached too, the same way, first under their bands, Apprentice's included when the seed or the records know it, drawn as learned recipes are (`PROFESSION_RECIPE_COLOR`) and chosen with their sources and Map Pin as the others. With it off, build and read only the ranks not reached.
- Take the rank a cap learns next as that of the first band whose top the cap has not reached (`ns.NextBand`): cap 75 learns band 2's, Journeyman, and a cap of 90 or 165 still names band 2's or band 3's. A band is reached once the cap reaches its top. File each record, kept by the cap when it was made (docs/data.md, "Ranks"), under the band that cap learns next, so no saved key needs to be a multiple of 75. Such a cap is not known to occur: this client shows a skill bonus apart from the cap (`Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRankBar.lua`, `GenerateRankText`).
- Read the cap from the client's caps for the rank line, the parent line where the page gives one (`ns.RankLine`), else from the page's own `maxSkillLevel`, in one place (`ns.RankCap`); with neither, list no rank. Read the rank spells for headings and rows from one place (`ns.RankSpells`): the rank line's, else the page's own line's.
- List the bands the seed's rank spells or the records know, so no band past the profession's last rank gets one.
- Show a band with a rank row even when it holds no recipe, and hide the row with its band when closed. The closed band's count is of its recipes only. A picked rank stays picked, its details up, while its band is closed, as a picked recipe does.
- Name the row as the trainer names a service: the rank spell's name, its rank in parentheses after it (`Blizzard_TrainerUI.lua:683-686`, `PARENS_TEMPLATE`); the band's title until the spell's data loads, while the spell gives no rank, or with no rank spell known.
- Draw it as a recipe row: its marks are the types of what was recorded for the rank (a trainer, a rank book's own sources, which are its vendors when sold, a quest), the other faction's left out, else none. No skill-up arrow, craftable count or lock: a rank is no craft.
- Make it a stop like any row, for the mouse and the gamepad, kept as the last pick and the way back, by the key `-band`: recipe IDs are spell IDs, all positive, so the key never equals one, and a profession has one rank a band.
- Never open the list on it while it holds a recipe; with only rank rows, choose the first not reached, and a reached one only when no other shows. The trainer chooses its step first when it can be learned (`Blizzard_TrainerUI.lua:402-404`); here the recipe is the default, so a band's first row does not take the pick from the recipes under it.
- Fill its details with no made item and no reagents: the rank's spell icon, its name, and its sources on Map Pin as a recipe's, its combat rules included. Under the requirement line, where a recipe's reagents start, show the rank spell's description (`C_Spell.GetSpellDescription`) once its data loads, in white as Blizzard adds a spell's description to a tooltip (`Blizzard_PVPUI/Mainline/Blizzard_PVPUI.lua:2624`), as a trainer's details put a service's description under its requirements. The requirement line says `ITEM_SPELL_KNOWN` for a reached rank, as the trainer does for a used service (`Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:673-678`). For one not reached it shows what the rank requires, as the trainer's line does (`Blizzard_TrainerUI.lua:618-645`): the skill in a recipe's own form (`ITEM_MIN_SKILL`, white or red as a recipe's), then the trainer's level (`TRAINER_REQ_LEVEL`, `TRAINER_REQ_LEVEL_RED` while the character is below it) after `PLAYER_LIST_DELIMITER`, or after `REQUIRES_LABEL` with no skill. The skill and level are kept from a trainer that offered the rank (`GetTrainerServiceSkillReq`, the level from `GetTrainerServiceInfo`); with no trainer level, the level is the rank spell's own (`C_Spell.GetSpellLevelLearned`, `Blizzard_APIDocumentationGenerated/SpellDocumentation.lua:433`) when above 1. No client call gives the skill without a trainer open, and the seed's tables carry neither, so a rank no trainer offered shows the level alone, or nothing. Add no line for a rank with no source. The details list no sources: they are on Map Pin and the row's marks.
- Show it with an empty search or one its name matches. Pass it through Skill Up and First Craft: both read a recipe's difficulty and first craft, which a rank has not.
- Leave it out of the discovery bar's count, the chat lines and the finds: it is not a recipe, and ranks are not shared.
- Read a profession's rank rows when the list is laid out and keep them apart for Already Known on and off, each with the cap it was built from, until that cap no longer holds (a page cap moves no cap of the skill event's), a cap changes, a rank is recorded, a source or an NPC's faction changes, or a rank's spell loads (`ns.RanksChanged`); a skill point alone keeps them.

## Addon menu

- Open only our own page through the toolkit's menu functions. The menu runs them tainted by design (`forceinsecure()`).
- Under the Gamepad UI, say where the page is (toolkit `docs/game.md`, trap D14).

## Requirements

- Read the other faction's version from the tooltip's `Faction` requirement line.
- Treat a specialization as picked once any made item meets one: the line carries no ID.
- Test unmet against the tooltip's red, `ffff2020`, not `RED_FONT_COLOR`.
- Say the reputation a recipe item asks for under the skill in the details, in the item tooltip's words (`ITEM_REQ_REPUTATION`), red while short.
- Ask for no reputation where a trainer teaches the recipe or one of its items asks for none. Of several items, name the one met, else the one that asks for the lowest standing.
- Read standings again on `UPDATE_FACTION`, as the reputation window does (`Blizzard_UIPanels_Game/Camelot/ReputationFrame.lua:97,149`).
- Cache tooltip facts per game build: without it a cold build took 29.7 ms against 8.9 (71091, 2026-11-25).

## Trainers

- Never hold a filter change across frames: `TRAINER_UPDATE` rebuilds the list, and it flickered (Deck, 2026-11-27).
- Read learned services once for the account, in one-frame passes, "used" on and off in the same frame.
- Skip that read when the character lacks the trainer's profession: it can find nothing, and cost 28 to 36 ms (Deck, 3552ced). Count that visit as the read when every service was kept: nothing on the list is learned yet, and 12 reads after such a visit found nothing new (Deck, 2026-12-15 to 2026-12-26).
- Read every learned service in one pass unless their tooltips take over 20 ms (`LEARNED_PASS_MS`). At 4 ms, 18 services took three passes and 120 ms, 10 of it tooltips (Deck, 2026-12-12).
- Accept a pass over the 5 ms bar: Blizzard's window rebuilds its list at each of its two filter calls, 12 to 51 ms together, where the rest of the pass averages 1.7 ms (73 passes, Deck, 2026-12-08 to 2026-12-27). It rebuilds even while hidden (`Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:280-287`), so no moment is free of it. A trainer is read once for the account.
- Read again on an empty list: otherwise no learned recipe got its trainer (Deck, 2026-11-29).
- Also read where the scan saved a recipe: `IsTradeskillTrainer()` is false for some teachers (Odd Child).

## Loot, quests and vendors

- Read `LOOT_READY` and `LOOT_OPENED`, each window once: `LOOT_OPENED` alone missed auto loot.
- Name an object by the opening cast's target within 6 s: no call names an object by ID.
- Keep a roll with no area as it was read, and one with its area beside it: a friend may hold the first already.
- Keep a group roll by zone, or by instance inside, and treat a roll of an item looted in the last 120 s as that loot.
- Treat another player's loot line as a sighting: it names no source.
- Name an unnamed dungeon creature by ID once outside, else by a won encounter whose loot event names the item within 5 s.
- Ignore encounter 0: it came for an ordinary creature's rare item (Stockade, Deck, 2026-11-29).
- Ask a name lookup 8 times over 127 s, never inside an instance or in combat, then every 30 s while shown.
- Remove each measurement log in `Troubleshooting.lua` once answered.

## Chat alerts

- Switch every voiced line, and how much, with Chat Alerts: None, Sources, Sightings, Everything.
- Hold counts to the next transition: a window closing, a new zone, a loading screen, a group change.
- Credit a sighting to the latest open window, else the bags, and count only the character's professions.
- Skip a recipe whose source was just recorded: a bought recipe landed in the bags right after (2026-11-28).
- Count in "Signal received!" every source friends' finds add to the shared layer, whatever the profession: counting only the character's professions said "1 source" for 311 finds. Sources only for other professions say the line too.

## Sources

- Offer Self Found and Friends, and Public once shipped finds exist.
- Start on Friends. Switch to Self Found in the options to avoid spoilers.
- Keep one answer to each option for the whole account (toolkit decision 0139), unless a character turns on "Character Specific Settings" (toolkit decision 0144).
- Offer no Solo Self Found, and keep no mark of which character found or came across a recipe.
- Show a place or faction only a friend read only while friends' finds show.
- Take no class spell's book for a recipe item. Grimoires, tomes and codices share the recipe item class. 38 of a demon trainer's grimoires were saved and told as sources (Deck, 71619, 2026-12-25).
- Tell them by the item's subclass, Book, and by the seed. Of 900 books, 11 teach a spell that asks for a skill, and only those can teach a craft, such as "Blueprint: Rock Garden" (`Item` and `ItemSparse`, 71619). Every rank book is filed under its profession.
- Take no vendor a player places for a source. "Repair Bot" (NPC 254695, Stranglethorn Vale) sold recipe item 21219 and stood as one (Deck, 2026-12-27).
- Tell them by the seed's `placed`, the creatures a player's item or learned spell summons. It names four bots: Field Repair Bot 74A (14337), Reagent Bot (242498), Repair Bot (254695) and Portable Repair Bot (277849). Of 381 vendors and trainers met, only the Repair Bot is on it (`SpellEffect`, 71091 and 71619).
- Record nothing at one, refuse a friend's find of one, and drop the finds already saved.
- Ask it of vendors only. A creature an item summons can still drop a recipe.
- Whisper only an online friend, on Battle.net one in this game, realm and faction.

### Event vendors

- Take a vendor who comes with a seasonal event for a source, named with the event.
- Tell them by their goods. Wulmort Jinglepocket (13433) sold 2 items of the Holiday subclass and Macey (13434) 1, their like in Stormwind (13435, 13436) the same, and 13 all-year vendors none (Deck, 71619, 2026-12-28). The menu option's number tells a vendor, not an event: the two gave 96488 and 96889.
- Take the event from the calendar. It gives nothing until `C_Calendar.OpenCalendar` asks for it, which shows no window, and then the event's ID in the same second.
- Read it the frame after asking too. After a reload the client still has it and sends no answer (Deck, 71619, 2026-12-28).
- Ask once a session, when a vendor of such goods sells a recipe or a source with an event is shown.
- Count only the seed's `events`, the nine seasonal ones of the `Holidays` table. The Darkmoon Faire, battleground weeks and the fishing contest are filed as other kinds.
- Save the event only when it is the one seasonal event on. With two on, nothing says which.
- Take it off when the player meets the vendor with no seasonal event on or within seven days. An event's NPC (Mirvyna Jinglepocket, 14961) stood there two days before the calendar's date (Deck, 2026-12-13).
- Conclude nothing from a calendar that has not answered, whose Holidays filter the player turned off, that keeps an entry back, or that holds no holiday at all. A battleground's holiday comes every week.
- With the battlegrounds' holidays hidden an empty calendar can be whole, so show what is over, and take no event off.
- Show a vendor as there, whatever the calendar says, once the player had its window open this session.
- Give no Map Pin to a vendor whose event is over.
- Keep the recipe's row as it is. The event does not stop a character learning it, and a copy can come from another player.
- Name the event from the seed, in the client's language, else in English. The calendar named no event further off than the next month: a year read on 2026-12-28 held none from February on, not the Lunar Festival of 2027-02-02 (Deck, 71619). A friend told of a vendor in summer would have no name.

### Known recipes at a vendor

- Put a green check on each recipe this character knows in a vendor's list, and a yellow one on each it holds in its bags or bank and has yet to learn. Hide, gray, move and block nothing (toolkit decision 0151).
- Ask the game: a recipe is known when its tooltip at the vendor has a usage requirement of the type `NotAlreadyKnown`. Keep no list of items.
- Mark a rank book as a recipe. Expert Cookbook (16072), Expert Fishing (16083) and Expert First Aid (16084) are filed under their profession, and the game called the fishing book known with Fishing's cap at 225 (71091).
- Call a rank book known when its tooltip or the profession's cap says so. A rank takes the place of the one below it (`SupercedesSpell` in `SkillLineAbility`, 71619), and what the lower one's book says then is not seen.
- Find a book's rank by its own spell (`C_Item.GetItemSpell`) and the seed's `rankTeach` (`ns.BookRank`). No call says which rank a spell teaches.
- Leave out pets, mounts and class spell books: `ns.IsRecipeItem` turns them away.
- Count copies with `C_Item.GetItemCount` and its bank flag, as a recipe's reagents are counted. Leave out the mail, the guild bank and other characters.
- Use Blizzard's `activities-icon-checkmark-small-yellow` for the yellow check.
- Read each recipe's tooltip once a visit, and count its copies on each redraw, as buying one changes the count. A tooltip took 0.4 to 1.3 ms to read, and Blizzard redrew the window 26 times in a visit of 38 seconds (Deck, 2026-12-26 and 2026-12-27, build 71619).
- Read the page again when a recipe or a rank is learned with the window open (`NEW_RECIPE_LEARNED`, `SKILL_LINES_CHANGED`), and mark an item that loads late as Blizzard draws its border.
- Mark nothing on Buyback.

### The other faction's vendors and quests

- Count an NPC of the other faction as no source in the list, the chat counts and the ranks.
- Keep their vendor or quest when the recipe has no other source and its item can be traded, as a copy can still come from another player. Never keep their trainer: the player's own faction mostly teaches the same.
- Leave out an item bound when picked up, bound to a quest or an account, or not in the seed.
- Never list the vendor or the quest.
- Mark the row with the faction's crest, under its own filter box, not as a vendor's or a quest's. The auction house may hold any tradable recipe, so it is no source of its own.
- Show one source line in its place. Its key is "Auction House" (`BUTTON_LAG_AUCTIONHOUSE`), with `FACTION_NEUTRAL` on the right, where other lines put the place. The game shows no name for a house.
- Put no crest in the line.
- Record each auctioneer the player opens (`AUCTION_HOUSE_SHOW`), with the faction the game reads for it. Keep them on this account only.
- Put each zone with an auctioneer of neither player faction on Map Pin's list of places, named by its town, never as a source line. Pin that zone's lowest NPC ID. The lowest ID gives the same auctioneer whatever the order of visits.
- Read a Blackwater auctioneer's faction as none: Booty Bay's gave no faction, Stormwind's gave Alliance (Mac, 1.60.1.71427, c694513, 2026-12-16). No API names the open house.
- Show no Auction House line for a self-found character (`C_PlayerInfo.IsSelfFoundActive`). The game keeps them out of auction houses.
- Show a recipe with no source as one source line when the seed names its item tradable. Its key is `BUTTON_LAG_AUCTIONHOUSE`, with `CLUB_FINDER_ANY_FLAG` on the right, where other lines put the place. A copy that does not bind on pickup may be on any auction house.
- Show no mark, town, pin or coin with it.
- Show no source line for any other recipe with no source.
- Pin only its auctioneer, never the vendor or the quest giver. Announce no find of it. A friend's counts in "Signal received!" with the rest.
- Drop it once the player has a source of their own.

### Drops

- Key the line "Drop:". Use the creature's name as the value, "Several" for 2 to 4 creature types, "Many" for 5 or more. The thresholds are our own.
- Put the narrowest place that holds every sighting on the right: the area or dungeon, the zone, the continent, else `WORLD`.
- Add a gray note once the place widens: "Seen in 3 areas", "Seen in 4 zones", "Seen in 6 zones on 2 continents".
- Put each spot a drop was seen at on Map Pin's list. One spot is the drop line's own pin.
- Keep fishing and container drops on lines of their own.
- List a dungeon-only drop only when none of the same recipe names its creature there.
- List a roll kept by zone only when none of the same recipe names its creature on that map, in the roll's area or, with no area read, in any.

## Known gaps

Each gap: what is missing, who meets it, and what would make it matter.

- A craft's book the seed does not hold is not recorded: a player meets it when a game update adds one, until the seed is read again.
- A profession first opened in combat shows neither the panel nor its toggle until the fight ends: a player who opens it mid-fight after a login or reload meets it. Making both off the window and moving them in showed them, and in the next fight the game refused 386 of its own gamepad and action bar calls, naming Recipe Vacuum (Deck, 71346, 2026-12-12, reverted in aaa4a62). The step that taints is not known: it is the only one of 1,153 logged fights with a refused call of ours, and the only one in which the cursor entered the panel during the fight, so the log cannot tell the making from the walk. Blizzard's own reads of a selected button go through its taint barrier (`SmartNavigation.lua:680-710`). It matters once a test character can try each step apart.
- A faction the client does not answer for reads as "Reputation" and counts as short: whether it answers for one the character has not met is not measured, and it matters if a recipe in reach shows as Unavailable.
- A rank's skill requirement shows only after a trainer offering that rank is visited: no client call or seed table gives it. Every character meets it for a rank no trainer has offered yet; its level still shows from the rank spell's data where that gives one above 1. A client call or a table of the client's that names it would close it.
- The made item's ring covers the rows below it by 6 px: every player meets it, and it waits on a choice to hang the ring from the line or start rows right of it.
- At a trainer the learned read can leave the cursor one row off, open a collapsed category and rebuild the list twice a pass: players at a trainer meet it, and it matters on a report or a trace. The two rebuilds are Blizzard's own answer to the filter (`Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:280-287`) and take 18 to 31 ms of one frame, once a trainer for the account (Deck, 6 reads, 2026-12-20 to 12-23); split over two frames the list would flicker.
- If `TRAINER_UPDATE` runs inside our calls and combat starts between them, it can taint: a player who fights at a trainer meets it, and it matters once a taint log shows it.
- The trainer cache maps one service name to one spell, so it keeps an old spell ID after a trainer changes it and grows with each trainer: every player has it, and it matters once either is seen.
- A recipe's specialization lock still loading counts as in reach for the filter arrow's Available and Unavailable until its made item loads; a failed load leaves it there until the summaries are next read, and one whose tooltip came back empty until a later draw of the panel reads it again: specialized crafters who filter by reach meet it, and it matters on a report.
- A specialization lock can stay stale until the next skill change or reload, and a specialization picked while none is held locks nothing until a recipe it meets is read again (a listed one after the next skill change, a learned one after a learned recipe or a reload): specialized crafters meet it, and it matters on a report.
- A friend's faction for a rank's trainer or quest giver hides it when this client never read that NPC's faction, since a rank record keeps no faction of its own: a player whose client gave none meets it, and it matters on a report.
- A group roll's source cannot be read: every group meets it, and it matters if an API gives it.
- Boss loot cannot be read, since the dungeon journal does not load (71091): every player meets it, and it matters if the journal loads.
- A quest given by an object is named by its title in chat: players who take one meet it, and it matters once the working build's `quest giver` line shows a GameObject type.
- A shared object has no name until the player finds it: every player meets it, and it matters if an API names objects by ID.
- A linked recipe item the seed lacks is recorded but not counted: any player can meet it, and it matters on a report.
- A save with no schema number starts fresh, whatever it holds. Every save the addon writes carries its number. Only a hand-edited or damaged save meets it, and it matters once a report shows one.
- A character last played before beta 9 starts its own table fresh without a word, and the account's finds stay. It matters once a report shows one.
- Alts' lists and counts grow account-wide: players with several characters meet it, and it matters on a report.
- Options rows on Blizzard's pooled settings list may leave hidden buttons: switching between toolkit pages many times reaches it, and it matters on measured growth.
- A chat alert waiting for the next transition is dropped by a reload or logout: any player can meet it, and it matters on a report of a missed line.
- A friend's find the client cannot check is refused until the next login, when its saved text is read again: a player whose client learns the recipe later in the session meets it, and it matters on a report of a missing source.
- A creature's drop is sent again at each new spot it is looted, since its place is part of the text: friends of a player who farms one recipe meet it, and it matters on a save whose texts reach the toolkit's limit.
- A friend's quest giver with a map but no spot is not pinned while its name is unknown here, so a quest the player handed in keeps its turn-in: a player whose friend took the quest where the client gives no position meets it, and it matters on a report.
- A shared quest names one of its two NPCs, the giver when known: a friend never sees the finisher of a quest whose giver is known, and it matters if the panel shows both.
- Ranks are not shared: everyone meets it, and it matters on a decision to share them.
- A profession's first rank granted by a quest is not credited to the quest: a rise of a line the last caps lacked is never credited, as a first learn cannot be told from a profession an incomplete read missed. No book teaches a first rank (`ItemEffect`, 71091: only Expert and Artisan Cooking, First Aid and Fishing books teach a rank), but Mining, Herbalism and Skinning have grant spells (1265947, 1265953, 1265955) that no item or spell in the client's data casts. A player given one of those professions by a quest meets it, and it matters once a quest is seen to grant one.
- The next rank with no trainer record reads as in reach, white, though its skill may not be met: no client call gives the skill without a trainer open. Its level follows `C_Spell.GetSpellLevelLearned` when that is above 1 (`MakeRank`, `Ranks.lua`), so a level not met greys it. Every character meets it until a trainer offering the rank is visited, and it matters on a report of a white rank that cannot be learned.
- A rank record already filed on a child line is not read until it is re-filed under the parent: beta builds before schema 26 filed a record whose spell is a child line's own seeded rank spell (the seed's lines 2851, 2933-2948, 2988) on that child line. It becomes real with a trainer that teaches a child line's own rank spell; none is seen in the saves measured. The call that gives a child line its parent answers away from the Professions window: `C_TradeSkillUI.GetProfessionInfoBySkillLineID(2946)` gave `parentProfessionID` 186 with the window closed (Deck, 78edde6, build 71346, 2026-12-09).
- Where two rank spells share a line's step, the seed keeps the lower ID (`tools/seed.lua`, three steps on 71091): a trainer offering the higher one files it by the line and cap the client reads, guarded only by one cap holding one spell, and the row is named by the lower: a player at a trainer that teaches it meets it, and it matters once a trainer record names such a spell.
- A vendor that a quest or a placed object brings is not on the seed's `placed`: the client's tables name no such vendor. None is known, and it matters once one is seen with a recipe.
- An event's vendor met only while two seasonal events are on is not named with either, so it stays a source all year. Love is in the Air falls whole within the Lunar Festival in 2027 (`Holidays`, 71619). No recipe is known from its vendors, and it matters once one is.
- An event's vendor whose window the player had open before this version has no event until met again while the event is on.
- An event taken off a vendor is not taken off at friends, as a text says only what is known. It ends when the friend meets the vendor.
- A Map Pin already on screen when an event ends stays until the panel is next drawn.
- The Darkmoon Faire's vendors are named with no event: whether they sell a recipe or goods of the Holiday subclass is not known.
- The Ace3 copies' revision is not recorded: maintainers meet it, so record it at the next update.

## Not seen or measured

Each line: what to do in game, and what it settles. Remove a line once it is seen.

### Gamepad and blocked actions

- On a controller, stop on a row of ours: is Y gone from the button prompts, and does it come back on the window's own list?
- With a chat box open, press Shift and click a row not learned yet, the made item and a material: does each link show in the box, and does the message send?
- With every band closed, press right from the window's pane: does the cursor land on a heading?
- On the Deck, open a profession and press right from the window's pane: does the cursor land on a heading, drawn at its title, and after a row, leave and come back, on that row? Does the list move only on the first landing, and not on later entries while that heading stays in view? Pick a recipe, open another profession and come back: does right land on the pick, the list unmoved?
- On the Deck under the Gamepad UI, open each list with A and press B: does only the list close, the window staying open, with the cursor back on Map Pin or the arrow? Does up from the first entry stay in the list? Open one, press a trigger: does the list close as focus moves? Open one by touch with the gamepad's focus off the windows: does B do what it does with no list open?
- On the Deck under the Gamepad UI, open each list and open the character window by its key so it takes the Professions window's place, then come back: does the Professions window come back with no list, and does the cursor move through the windows as before?
- On the Deck under the Gamepad UI, open each list and leave the windows' focus (the Gamepad UI's toggle), then open the game menu's radial with a list open: does the list close with no blocked-action message, and does focus come back to the window?
- Start a fight with a list open under the Gamepad UI: does it close with no blocked-action message, and after the fight does a list open and B close it again?
- On the Deck, open Map Pin's list with more than 8 places: does down past the last shown place bring the next into view, does the right stick scroll the list, does B close it, and does a pressed place pin its own spot? With Open Map With Pin on, scroll by the right stick and press A: does the map open, and once its place has scrolled out of view, does the cursor move to the nearest place in view without a hop, drawn inside the list, does A there open the map at that place, does the stick's scroll continue unbroken across the move, with navigation left clean, and does down onto a place wholly out of view still scroll it in and open the map on A?
- On the Deck, with Open Map With Pin on, put the cursor on a place and close the list by B, by a pick of another recipe with the mouse, and by starting a fight: does the cursor land on Map Pin, drawn there, with the d-pad and A working from it, and does no press reach a hidden place? Press a place to open the map, then close the map: where is the cursor?
- On the Mac, open the same list: does the wheel scroll it over a place and over its edges, does a click just above or below the list pin nothing, and does a place cut by the view pin only from its shown part?
- On the Mac and the Deck, take a screenshot of the discovery bar beside the window's rank bar: is its frame the same light grey and as thin and sharp?
- On the Mac, click the filter arrow, tick and untick each box, then close the list by Escape, a click outside and the arrow: does the list open under the arrow in Blizzard's menu art, each box's tick drawn as a filter dropdown's, the list hidden or shown as its box says, with the open and close sounds? Take a screenshot of the open list: do the source boxes' marks match the rows' and sit in one column, clear of their labels, with every label in line? Take a screenshot of the arrow beside the discovery bar: is its middle level with the bar's visible middle, clear of the X?
- On the Deck under the Gamepad UI, move up from the list's first row: does the cursor reach the arrow, then the X? Press A on the arrow, walk the boxes, press A on one, then close the list by B, by the arrow and by starting a fight: does the cursor land on the arrow each time, with no blocked-action message?
- On the Mac, set a box away from its default and take a screenshot of the arrow: does the 17 px reset mark leave the arrow seen? Click the mark, then the arrow's middle and its lower left: does only the mark reset the boxes?
- On the Deck under the Gamepad UI, with the list open, untick a box and tick it again: does the Reset Filters entry come at the list's end and go, the cursor staying on the box? Walk the list: does the cursor pass over the divider and the Sources title without stopping?
- On the Deck under the Gamepad UI, press A on a lower row, walk up to the arrow and press down: does the cursor land on the row it left, or on the first row in view after a scroll or a filter change, never in the details?
- Start a fight with the window open under the Gamepad UI, and watch for a blocked-action message (clean with the mouse on the Mac, ffeda45).
- Under the Gamepad UI, in combat: open a profession for the first time this session and pick a recipe with more than 8 reagents. Does any show a blocked-action message, does the panel come once combat ends, and do the reagents moved in during combat reach the d-pad after it?
- Press Recipe Vacuum's entry in the addon menu with the mouse: does the options page open with no blocked-action line?
- Click the map link in one of our chat lines, with the mouse and under the Gamepad UI: does the map open with navigation left clean?
- With the mouse, click the toggle right of the link button twice, then the X and the toggle: does the panel hide and show with the window left open, the toggle's square following hover and press and its pressed look held while the panel is open?
- On the Deck, take a screenshot of the toggle with the panel open and closed, the cursor away: does the open square's pressed look tell open from closed at a glance, and with the cursor on it is the cursor's own mark enough to tell it is there?
- On the Mac and the Deck, take a screenshot of the toggle beside the link button, panel open and closed, hovered and not: is it whole with a gap after the rank bar or the link button, level with them, does it match the link button's square, does the 17 px icon sit centred inside the square's border and cut corners, with the border seen on all four sides, and read as Recipe Vacuum's?
- Under the Gamepad UI with the panel closed, move the d-pad from the window's search box and filter: does the cursor reach the toggle, and does A open the panel with no blocked-action message? With the panel open, does the toggle leave the press that enters the panel alone?
- On the Deck under the Gamepad UI, put the cursor on a recipe's Map Pin, start a fight, and press the d-pad once: does the cursor move on from Map Pin, not to the window's top left? After the fight, does A on Map Pin open the map? Then press A on the panel's X: does the cursor land on the toggle, and does A there open the panel, with no blocked-action message?
- Close the panel and reload: does it stay closed, until the toggle opens it?
- On the Deck under the Gamepad UI, with a rank not reached (`/recipevacuum mockranks` adds some): does the d-pad stop on the rank row like a recipe row, scroll it into view, lead right to the details and back to it, and does entering the panel after a pick of it land on it? Close its band and open it again: does the cursor stay clean, with no blocked-action message?
- On the Deck, take a screenshot of a band with a rank row, and of one holding only its rank row: does the row read as a list row under its heading, its mark in line with the recipe rows' marks?
- On the Mac, hover and click a rank row: does its tooltip show the rank spell with its sources, and do its details show the rank's icon, name and sources with Map Pin setting the pin? With nothing recorded, does it show no source line and no mark? Does the rank spell's description show under it, and wrap inside the details? Visit a trainer offering the next rank, then open the profession: does the rank's line read as the trainer's, skill and level, in red while unmet? Before any visit, does `C_Spell.GetSpellLevelLearned` give the rank's level (a level line alone), or nothing?
- On the Mac, tick Already Known: do the ranks reached show first under their bands in the learned recipes' color, Apprentice's included, with their sources in the details and on Map Pin, and go again with the box off?
- Open a profession with a rank row before any pick: does the list open on its first recipe? Reload with the window open: does the rank's name show, not the skill range, once its spell loads?

### Professions and ranks

- Open every profession, Cooking and Fishing included: does any show gear slots? Computed from the XML, `Prof0Gear1Slot` starts near x 619 of the page.
- Pick a recipe sold for a reputation the character lacks: do the details say the faction and standing in red, and does the row go when Unavailable is unticked?
- On a specialized character, see whether its own specialization's requirement lines come back met, in white (71037).
- Open a profession another player links: does the `shown profession` line's `learned` count match what that player knows?
- Open a profession below its Expert rank whose book the save holds a vendor of, such as Expert Cookbook's: does the Expert row show the vendor's mark, and do its details and Map Pin show the vendor and its place?
- Use a rank book, to see whether the cap rises within 5 s and the rank is recorded.
- Visit a trainer the character has outgrown, and note which rank it records.
- At a profession trainer, buy the next rank and stay: does the rank after it show under its own band, its trainer's skill and level with it, and the bought one stay under its band?
- Turn in a rank quest, such as Nat Pagle's Artisan Fishing (6607): is the rank recorded?

### Loot and names

- Open a repair bot's window, and read `player_controlled`, `minion` and `owner_state` on the `vendor` line, to see whether the client tells a vendor a player placed. The spawn time in its GUID does not: it read 58 days for one just met (Deck, 2026-12-27).
- Look at an event's vendor's line in Map Pin's tooltip while the event is on, and again once it is over.
- Open a vendor who sells recipes all year, and read `holiday_items` on the `vendor` line. Two such vendors read 0, and the Feast of Winter Veil's read 1 and 2 (Deck, 71619, 2026-12-28).
- Open the Darkmoon Faire's vendors (2027-01-04 to 01-11, Elwynn Forest), and read `holiday_items` and `costs` on the same line. Gelvas Grimegate (14828) is said to sell item 22729 for currency 515, and nothing sold there is of the Holiday subclass.
- Open a vendor with a known and an unknown recipe on one page, turn the page and come back, and see the check on the known one alone.
- Learn a recipe with the vendor's window open, and see its check turn green.
- Open a vendor with a rank book, and read `rank_books` on the `known recipes` line: what its tooltip and the profession's cap said. With the cap at 300, it shows whether the lower rank's book still says known.
- Buy a recipe the character can't learn yet, and see its yellow check at once. Put it in the bank, open the vendor away from the bank, and see the check still there.
- Roll on a recipe in a group, in a dungeon and out, and read in `roll read` whether it records once, by instance or zone.
- Win a recipe on a group roll and loot it: does it record once?
- Watch another player loot a recipe, in a dungeon and out: does the `group loot` line name its `format`, or say `reason=format`?
- Loot a recipe from a dungeon chest, and read what `drop kept` records.
- Leave a dungeon with an unnamed drop: does a `creature name` line with `route=lookup` say `result=named` within 127 s?
- Set the game to another language and leave a dungeon the same way, to see whether the name comes in that language for a creature never seen.
- Read the `name lookups` line's `updates_matched`, to see whether `TOOLTIP_DATA_UPDATE` comes for a made-up creature link and can replace the timer ("Departs from Blizzard").

### Tooltips and windows

- Hover a recipe with another tooltip addon on: do its sources show, once?
- Hover a recipe only the other faction sells: does the one line read "Auction House" with Neutral on the right, and does Map Pin list each neutral town visited?
- Open the guild bank, to see whether a `guild bank read` line follows when its items arrive.
- Hover a new recipe in the auction house, bank, trade, mail and bags, then close each: does each give a `window closed` line?

### Saves, sharing and speed

- Talk to a neutral vendor, such as one in Booty Bay, and note what `UnitFactionGroup("npc")` gives.
- Install this build over a beta.2 save, and see how it loads.
- Share finds between two players, and see what arrives: a trainer's skill, a vendor's pin, a quest and a drop.
- Reload with a friend's finds saved: does the list show them, drawn once, with no "Signal received!" line?
- Log in, wait 15 s, then open a profession: the `closed read` line says whether a list can be read before its profession opens, which would take away the rest of a first open's wait.
- On the Deck, time the recipe, trainer and bank reads in one pass each: if each fits the 5 ms bar, the slices in "Departs from Blizzard" go.
