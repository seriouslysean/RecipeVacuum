-- GPL-3.0 with additional terms under section 7: README.md, "License".

local addonName, ns = ...
local L = ns.L

-- The player-facing list of unlearned recipes: a panel of our own beside the Professions window, never a write into Blizzard's list (docs/client-notes.md, "Gamepad").
-- A Blizzard scroll frame holding the list's full height, with real Buttons only for the items near the view (docs/client-notes.md, "Window of frames").
-- Rows and headings are Blizzard's own recipe list templates, so they look as its list does (docs/client-notes.md, "Panel").

-- Blizzard_ProfessionsCrafting.xml:138-139: the window's recipe list sits 5 px in from its frame's left and bottom.
-- Here that inset is on both sides, so the portrait frame's border does not eat the list's width (docs/client-notes.md, "Panel").
local FRAME_INSET = 5
-- Blizzard_ProfessionsRecipeList.xml:61-66 (ProfessionsRecipeListTemplate.ScrollBox): the list's left inset, the
-- column right of it that the scroll bar fills and the gap below it.
local LIST_LEFT = 8
local SCROLLBAR_WIDTH = 20
-- The window's own recipe column is 304 wide (Camelot/Blizzard_ProfessionsCrafting.lua:25, RecipeList:SetWidth), its ScrollBox
-- from x 8 to right -20 (Blizzard_ProfessionsRecipeList.xml:76-79): the same 304 here, so names fit as the window's do.
local RECIPE_COLUMN_WIDTH = 304
local LIST_WIDTH = RECIPE_COLUMN_WIDTH - LIST_LEFT - SCROLLBAR_WIDTH -- usable width between the left inset and the scroll bar column
local LIST_BOTTOM_INSET = 5 -- also how far a scroll bar's arrows stand inside both ends of their box, as Blizzard's list's do
local PANEL_WIDTH = LIST_WIDTH + LIST_LEFT + SCROLLBAR_WIDTH + 2 * FRAME_INSET -- covers the quest tracker a little more on the Deck's 1280x800 (docs/client-notes.md, "Panel")
-- NineSliceLayouts.lua:20 (PortraitFrameTemplate): the top left and bottom left corners stand this far outside the frame, so
-- the panel keeps that much extra from the tab column and the corner never covers a tab.
local CORNER_OVERHANG = 13
local PANEL_GAP = 2 + CORNER_OVERHANG -- space between the tab column and the panel
-- The overview tab sits this far below the window's top (Blizzard_ProfessionsFrame.xml), so the panel lifts by the same.
local TAB_TOP_OFFSET = 60
-- Blizzard_ProfessionsCrafting.xml:199 (RankBar, TOPLEFT y=-40): where the window's own content starts below its title strip.
-- The frame's top edge art (NineSliceLayouts.lua:24, drawn over the frame's own layers) is taller than the 21 px at which the
-- background starts (SharedUIPanelTemplates.xml:629), so nothing sits higher than this.
local CONTENT_TOP = 40
-- Blizzard_ProfessionsCrafting.xml:157 (RecipeList TOPLEFT y=-72): where the window's list starts; read from the window when shown.
local LIST_TOP_DEFAULT = 72
-- Blizzard_ProfessionsRecipeList.lua: view spacing, indent and pad; the element extents (20 per recipe, 20 + 5 per category).
local ROW_HEIGHT = 20
local HEADING_HEIGHT = 25
local ROW_SPACING = 1
-- Blizzard_ProfessionsRecipeList.lua:127-133 and Blizzard_Professions.lua:960-974: an open category holds a 1 px element above
-- its recipes and a 10 px one below them, each followed by the list's spacing.
local TOP_PAD = 1
local BOTTOM_PAD = 10
local ROW_INDENT = 10
local LIST_PAD = 5 -- top, bottom and right pad of the list's view (:15, CreateScrollBoxListTreeListView)
local ROW_PAD = 4
-- Blizzard_SharedXML/ListTemplates.xml:35 (the title's left inset) and the gap the count keeps after it.
local HEADING_TEXT_LEFT = 8
local COUNT_GAP = 4
-- Blizzard_ProfessionsRecipeList.xml:140-145,167-172: a row's SkillUps slot (26 x 15, 9 left of the row) and the
-- label's 4 px gap after it. The slot holds the skill-up arrow or stays empty, so names line up as in Blizzard's list.
-- Blizzard_ProfessionsRecipeList.lua, SetRecipeInfo: the arrow's atlas by the skill-up's difficulty.
local SKILL_UP_ATLAS = {
	[Enum.TradeskillRelativeDifficulty.Optimal] = "Professions-Icon-Skill-High",
	[Enum.TradeskillRelativeDifficulty.Medium] = "Professions-Icon-Skill-Medium",
	[Enum.TradeskillRelativeDifficulty.Easy] = "Professions-Icon-Skill-Low",
}
local SKILL_WIDTH = 26
local SKILL_X = -9
local LABEL_GAP = 4
-- A row's label room, less the marks and the count: the row's width (the list's, less its indent and pad) after the label's left edge
-- and a pad at each end. Computed, not read back from the frames: GetLeft on a just-anchored row forces a layout pass over the whole list.
local LABEL_ROOM = LIST_WIDTH - ROW_INDENT - LIST_PAD - (SKILL_X + SKILL_WIDTH + LABEL_GAP) - 2 * ROW_PAD
-- Blizzard_ProfessionsRankBar.xml:21: the fill is 12 px narrower than the bar's art.
local BAR_CAP = 16 -- each end of the skill bar art kept at its own size: past its 3 px clipped corners, where the art is even
local BAR_FILL_LEFT, BAR_FILL_TOP, BAR_FILL_INSET = 5, 3, 12 -- Blizzard_ProfessionsRankBar.xml: the fill at 5, -3, 441 of 453
local RANK_BAR_HEIGHT = 18 -- the window's rank bar, whose line ours keeps
-- SharedUIPanelTemplates.xml:581-585: the window's 62 px portrait hangs 5 left of and 7 above its frame's corner. The icon's ring
-- takes the same share of its size.
local PORTRAIT_SIZE, PORTRAIT_LEFT = 62, 5
-- The discovery bar is centered on the panel under the title, as the window centers its skill bar, and as wide as that allows
-- while clearing the portrait ring on the left by RANK_BAR_CLEARANCE (docs/client-notes.md, "Panel").
local RANK_BAR_CLEARANCE = 4
local RANK_BAR_LEFT = PORTRAIT_SIZE - PORTRAIT_LEFT + RANK_BAR_CLEARANCE
local BAR_WIDTH = PANEL_WIDTH - 2 * RANK_BAR_LEFT
local MAX_MARKS = 1 + #ns.sourceOrder + 1 -- a lock, every source type, or the unknown mark
local ROW_TEMPLATE = "ProfessionsRecipeListRecipeTemplate"
local HEADING_TEMPLATE = "ProfessionsRecipeListCategoryTemplate"
-- The first fill of a list makes its frames in turns of at most this much time (a cold row also reads the client's recipe and tooltip
-- data, docs/client-notes.md, "Panel"), so no frame from the panel nears 16 ms; the view is placed first and the list shows then.
local BUILD_BUDGET_MS = 4
-- Items kept built past each edge of the view: the next one the d-pad reaches (a jump lands one item on, and the scroll it causes
-- moves the view by about one) and a few more for a stick or wheel moving ahead of the next fill (docs/client-notes.md, "Window of frames").
local WINDOW_BUFFER = 6
-- Frames made early (ListMixin:Warm): a full window of rows (the view's, both buffers and a margin) and a few headings; the view's height
-- is the scroll frame's, or this when it is not measured yet.
local WARM_MARGIN, WARM_HEADINGS, WARM_VIEW = 4, 5, 400
-- The empty list's words: the window's own sentence sits 60 down in a 200 wide box (Blizzard_ProfessionsRecipeList.xml:13-17).
-- The heading and its line are one size a blank line apart, as the quest log's are (QUEST_LOG_NO_QUESTS, QuestMapFrame.xml:518).
local EMPTY_TOP, EMPTY_WIDTH, EMPTY_GAP = 60, 200, 12
local WAIT_SECONDS = 1 -- at most: the client may still be loading names and factions when the window opens; the list waits instead of redrawing
-- The window's own art under Camelot, which hides the list's inset border and the schematic's inset frame (docs/client-notes.md, "Panel"):
-- the page atlas at 3, -21 (Blizzard_ProfessionsFrame.xml:71) and the schematic's sliced border (Blizzard_ProfessionsRecipeSchematicForm.xml:8).
local PAGE_ATLAS, PAGE_LEFT, PAGE_TOP, PAGE_WIDTH, PAGE_RIGHT_GAP = "Profession-Background-Template2", 3, 21, 665, 5
local PAGE_BOTTOM_GAP = 3 -- the page's 570 height in the window's 594
local WINDOW_BACKGROUND = "Profession-Background-Overview" -- Camelot/Blizzard_ProfessionsFrame.lua:137
local FORM_BORDER_ATLAS, FORM_SLICE = "common-insideframe", 53
-- The details' icon hangs off its pane where the window's portrait ring hangs off the window: the frame places that ring's corner art at
-- -13, 16 (NineSliceLayouts.lua:20), the ring spanning 5 to 71 of the 95 px art.
local RING_FROM = 5 -- the portrait ring starts this far into its 95 px corner art
local OUTPUT_RING_INSET = (58 - 47) / 2 -- the output ring's drawn edge to its button (ProfessionsOutputButtonTemplate, 47 px)
local OUTPUT_BACKING_SIZE = 56 -- a disc inside the 58 px ring, over the 53 px icon (Camelot/Blizzard_ProfessionsCrafting.lua:14)
-- The window's frame line is its edge; the pane frame's line sits inside the box's edge, so the ring moves by that much more to
-- hang off the line as the portrait does (measured against the window's portrait on the Deck).
local LINE_IN_LEFT, LINE_IN_TOP = 2, 5
local RING_LEFT = 13 - RING_FROM + LINE_IN_LEFT -- the ring's offset past the box's left, as the frame's corner piece less the art's own margin
local RING_RISE = 16 - RING_FROM - LINE_IN_TOP
local ICON_LEVEL = 600 -- above the list's whole tree and every frame of ours, so the ring draws over both boxes' borders
-- The pane's layout as measured in the live window (docs/client-notes.md, "Panel"): name 27.5 down and 14 right of the icon, the
-- requirement 5 under it; "Reagents:" 33 below the header (the window's icon ends at 75, its label at 108); icons 25.5 under the
-- label, 28 in, 45 apart, each name 46 right of its icon.
local OUTPUT_LEFT = -RING_LEFT + OUTPUT_RING_INSET
local NAME_TOP = 27.5
local NAME_LEFT = OUTPUT_LEFT + 47 + 14
local OUTPUT_SUB_GAP = 5
-- The name and requirement wrap at the pane's own limit (Camelot/Blizzard_ProfessionsRecipeSchematicFormOverride.lua:19-21,
-- GetOutputItemMaxWidth), and never under the details' scroll bar.
local OUTPUT_TEXT_MAX = 225
-- The made item's ring hangs RING_RISE above the box; the list's own bottom inset already holds LIST_BOTTOM_INSET of that, so the list
-- ends only the rest above the box. Rows then stand 6 px above the box where they stood 13, against Blizzard's 5 above its list's end
-- (Blizzard_ProfessionsRecipeList.xml:76-79, the ScrollBox's bottom anchor).
local DETAIL_GAP = RING_RISE - LIST_BOTTOM_INSET
local DETAIL_BOTTOM = 20 -- content ends this far above the pane's bottom (:62), clear of the border's corner art
-- Our icon hangs above the box, so our header ends at its requirement line (one line of name, 14, then 5 and 12): the label sits the
-- window's 33 below that, at the same place in the scrolled content for every recipe.
local HEADER_BOTTOM = NAME_TOP + 14 + OUTPUT_SUB_GAP + 12
local REAGENTS_TOP, REAGENTS_LEFT = HEADER_BOTTOM + 33, 27
local REAGENTS_LABEL_HEIGHT = 20
local REAGENT_ICON_BELOW_LABEL = 25.5
local REAGENT_LEFT, REAGENT_PITCH = 28, 45
local REAGENT_SIZE = 39 -- ProfessionsButtonTemplate (Blizzard_ProfessionsTemplates.xml:42)
local REAGENT_TEXT_GAP = 46 - REAGENT_SIZE
local REAGENT_NAME_WIDTH, REAGENT_NAME_HEIGHT = 108, 36 -- Blizzard_ProfessionsRecipeReagentSlotBase.xml:20
-- Show Map sits in the strip under the box as the window's Create button does: 7 above the bottom, the pane ending 38 above it
-- (Blizzard_ProfessionsCrafting.lua:1036; 594 less the pane's 72 top and 484 height).
local BUTTON_BOTTOM = 7
local SOURCE_HEIGHT = 28 -- the window's Create button, measured
local STRIP_HEIGHT = 38
local PANEL_INNER_WIDTH = PANEL_WIDTH - 2 * FRAME_INSET
local REAGENTS_VIEW_TOP = REAGENTS_TOP + REAGENT_ICON_BELOW_LABEL -- the first reagent icon, from the box's top
-- Everything under the hanging icon scrolls as one, the header with the reagents, as the quest log's details scroll their title
-- (QuestMapFrame.xml:801, QuestMapDetailsScrollFrame); the view starts at the box's frame line (docs/client-notes.md, "Panel").
local DETAIL_SCROLL_TOP = LINE_IN_TOP
-- The details are half the room between the list's top and the Map Pin strip, but never less than what shows the header and this
-- many reagents without scrolling; their height does not depend on the recipe (docs/client-notes.md, "Panel").
local FIT_REAGENTS = 3
local DETAIL_FIT_HEIGHT = REAGENTS_VIEW_TOP + (FIT_REAGENTS - 1) * REAGENT_PITCH + REAGENT_SIZE + DETAIL_BOTTOM
local DETAIL_SCROLL_RIGHT = FRAME_INSET -- the reagents' scroll bar clears the box's border
local DETAIL_ROWS_AHEAD = 8 -- reagent rows made before a recipe needs them; a recipe with more makes the rest

local panel -- made on the window's first page; everything before then reaches it through a guard
local Lap -- a working build times the parts of a row's work (docs/client-notes.md, "Panel")
local lapMs, lapStart = {}, 0
--@debug@
Lap = function(part)
	local now = debugprofilestop()
	if part then lapMs[part] = (lapMs[part] or 0) + now - lapStart end
	lapStart = now
end
--@end-debug@
Lap = Lap or function() end

-- Right from a row goes to the details and left from the details goes back to the row, through Blizzard's own jump overrides
-- (Blizzard_GamepadSmartNavigation/Utility.lua:414-500; docs/client-notes.md, "Gamepad"), honoured only out of combat. A plain
-- object made once with the panel, as Blizzard's loader and transaction objects are (ProfessionsRecipeLoader.lua:84).
ns.NavigationMixin = {}

function ns.NavigationMixin:Init(parent)
	self.panel = parent
	self.set = {} -- [frame] = { [direction] = target } the overrides set on it
	self.mark = {} -- [frame] = { [direction] = the last collection that wanted it }
	self.run = 0 -- the collection under way or last done
	self.pending = false -- a change waited for the end of combat
	self.combat = InCombatLockdown()
	-- The item index the cursor was last on, not its frame, which may have gone back to the pool; the way back leads to it or the nearest.
	self.lastFocused = false
	-- Entering the panel is the game's own nearest-button search, and nothing of ours moves the cursor after it lands. While the cursor is
	-- outside, the made item and the headings are marked ignored so the search does not enter there (docs/client-notes.md, "Entering the panel").
	self.zone = "outside" -- where the cursor is: outside, list or details
	self.excluded = {} -- [frame] = true while marked ignored for being outside
	self.queued = {} -- frames made in combat, prepared (Prepare) once it ends
	self.marked, self.keep, self.ms = false, "none", 0 -- what the last ApplyIgnore did
	self.holding, self.stickAt = false, false -- the stick's scroll frame is ours; which of ours it points at
	self.hints = {} -- [list or details] = the right-stick hint on that scroll bar's thumb
	self.created = false -- frames were adopted since Blizzard's button list was read
	self.refreshedAt, self.refreshMs = false, 0
	self.madeNoted = false
	-- Handed to RunNextFrame, which calls with no self.
	self.RunSync = function() self:Sync() end
	self.RunEvaluate = function() self:Evaluate() end
end

-- Nothing navigation-related is set or cleared in combat (SmartNavigation.lua:1503-1520); a change waits for PLAYER_REGEN_ENABLED.
function ns.NavigationMixin:Deferred()
	if not InCombatLockdown() then return false end
	self.pending = true
	return true
end

local function NavAvailable()
	return SMART_NAV_INPUT_DIRECTION and SmartNavigation_AddJumpNavigationOverride and SmartNavigation_ClearJumpNavigationOverridesInDirection
end

function ns.NavigationMixin:Clear()
	if not NavAvailable() or self:Deferred() then return end
	for frame, directions in pairs(self.set) do
		for direction in pairs(directions) do
			SmartNavigation_ClearJumpNavigationOverridesInDirection(frame, direction)
		end
	end
	wipe(self.set)
end

function ns.NavigationMixin:Set(frame, direction, target)
	local set, mark = self.set[frame], self.mark[frame]
	if not mark then
		mark = {}
		self.mark[frame] = mark
	end
	mark[direction] = self.run
	if not set then
		set = {}
		self.set[frame] = set
	end
	if set[direction] == target then return end
	SmartNavigation_AddJumpNavigationOverride(frame, direction, target)
	set[direction] = target
end

-- Up from the second leads to the first and down from the first to the second.
function ns.NavigationMixin:Chain(first, second)
	self:Set(first, SMART_NAV_INPUT_DIRECTION.DOWN, second)
	self:Set(second, SMART_NAV_INPUT_DIRECTION.UP, first)
end

-- The list walks in order; its rows lead right to the details, and every control there leads back to the selected row (the
-- first one when none is). Run whenever the selection, the rows or the details change.
function ns.NavigationMixin:DetailControls()
	local details = self.panel.Details
	local pins = details.Pins
	local controls = { details.Output }
	if pins.mapButton then controls[#controls + 1] = ns.PinNavFrame(pins.mapButton) end
	if pins.mapMore then controls[#controls + 1] = pins.mapMore end
	for _, list in ipairs({ details.reagentRows, pins.sourceButtons }) do
		for _, button in ipairs(list) do controls[#controls + 1] = ns.PinNavFrame(button) end
	end
	return controls
end

-- Left from any control in the details, and up from the made item at their top, lead back to this list frame: left to itself,
-- up lands on whichever row is nearest above, scrolled out of view or not.
function ns.NavigationMixin:PointBack(back)
	local output = self.panel.Details.Output
	local count = 0
	for _, control in ipairs(self:DetailControls()) do
		if control:IsShown() then
			self:Set(control, SMART_NAV_INPUT_DIRECTION.LEFT, back)
			if control == output then self:Set(control, SMART_NAV_INPUT_DIRECTION.UP, back) end
			count = count + 1
		end
	end
	return count
end

-- The frame to go back to: the last one's, else the nearest shown row or heading that has one; with none noted, the first row.
function ns.NavigationMixin:BackFrame()
	local lastFocused = self.lastFocused
	local best, bestGap
	for index, frame in pairs(self.panel.List.frames) do
		if frame:IsShown() and (lastFocused or frame.recipe) then
			local gap = lastFocused and math.abs(index - lastFocused) or index
			if not bestGap or gap < bestGap then best, bestGap = frame, gap end
		end
	end
	return best
end

-- A list row or heading the cursor reaches becomes the way back, so leaving the details returns to where the player was.
function ns.NavigationMixin:NoteListFocus(frame)
	self.lastFocused = frame.index
	if SmartNavigation and SmartNavigation.currentButton == frame then
		local list = self.panel.List
		ns.toolkit:Trace(ns.module, "cursor on item", "index", frame.index, "recipe", frame.recipe and frame.recipe.recipeID or 0,
			"band", frame.band or 0, "of", #list.items, "first", list.low, "last", list.high, "frames", list.made)
	end
	local back = self:BackFrame()
	if back and self.panel.Details:IsShown() and NavAvailable() and not InCombatLockdown() then self:PointBack(back) end
end

-- The list was rebuilt: the frames went back to the pools, and the item the cursor was on with them.
function ns.NavigationMixin:ForgetFocus()
	self.lastFocused = false
end

-- Frames the list adopted are not in Blizzard's button list until Sync asks it to look again.
function ns.NavigationMixin:NoteFramesAdded()
	self.created = true
end

-- A list frame is searched for, and the cursor drawn, at its left edge, as Blizzard's wide list rows do (Blizzard_CategoryList.lua:105-106);
-- its children given here are never focusable, so a row is one stop (docs/client-notes.md, "Entering the panel").
function ns.NavigationMixin:Prepare(frame, ...)
	if not (SmartNavigation and SmartNavigation_MarkFrameIgnored and SmartNavigation_SetCustomCursorAnchorPointForFrame and CreateAnchor) then return end
	if self:Deferred() then
		self.queued[#self.queued + 1] = { frame, ... }
		return
	end
	SmartNavigation_SetCustomCursorAnchorPointForFrame(frame, CreateAnchor("RIGHT", frame, "LEFT", SmartNavigation.cursorOffsetX or 0, 0))
	for index = 1, select("#", ...) do SmartNavigation_MarkFrameIgnored((select(index, ...))) end
end

function ns.NavigationMixin:ApplyIgnore()
	local details = self.panel.Details
	if not (SmartNavigation_MarkFrameIgnored and SmartNavigation_ClearIgnoreStatus and details and details.Output) or self:Deferred() then return end
	for _, entry in ipairs(self.queued) do self:Prepare(unpack(entry)) end
	wipe(self.queued)
	local want, started = {}, debugprofilestop()
	local keep
	if self.zone == "outside" and not self.combat then
		keep = self:ReturnFrame()
		want[details.Output] = true
		for _, frame in pairs(self.panel.List.frames) do
			-- Headings are never an entry; with a row to return to, no other row is.
			if not frame.isRow or (keep and frame ~= keep) then want[frame] = true end
		end
	end
	for frame in pairs(self.excluded) do
		if not want[frame] then
			SmartNavigation_ClearIgnoreStatus(frame)
			self.excluded[frame] = nil
		end
	end
	local marked = 0
	for frame in pairs(want) do
		if not self.excluded[frame] then
			SmartNavigation_MarkFrameIgnored(frame, frame ~= details.Output) -- a list frame's children carry marks of their own
			self.excluded[frame] = true
			marked = marked + 1
		end
	end
	self.marked, self.keep, self.ms = marked, keep and keep.index or "none", debugprofilestop() - started
end

-- The row the cursor returns to: the one last on, else the chosen recipe's, if it has a frame with its middle in the view; else none, and
-- every row is open to the search. It was centred when the cursor left it, so the game's HandleScroll (SmartNavigation.lua:1087-1110) has
-- nothing to scroll; any other row it landed on was centred in turn, and the list crept (docs/client-notes.md, "Entering the panel").
function ns.NavigationMixin:ReturnFrame()
	local scroll = self.panel.List.scroll
	local top, bottom = scroll:GetTop(), scroll:GetBottom()
	if not (top and bottom) then return end
	local function Visible(frame)
		local frameTop, frameBottom = frame:GetTop(), frame:GetBottom()
		if not (frame.recipe and frame:IsShown() and frameTop and frameBottom) then return false end
		local middle = (frameTop + frameBottom) / 2
		return middle < top and middle > bottom
	end
	local frames = self.panel.List.frames
	local frame = self.lastFocused and frames[self.lastFocused]
	if frame and Visible(frame) then return frame end
	for _, candidate in pairs(frames) do
		if self.panel.selected and candidate.recipe and candidate.recipe.recipeID == self.panel.selected.recipeID and Visible(candidate) then return candidate end
	end
end

-- The right stick scrolls the panel's current scroll frame (SmartNavigation.lua:486), which Blizzard's code sets as its focus changes
-- (Blizzard_ProfessionsFrame.lua:704, Blizzard_WorldMap.lua:603 and :624) through the wrapped SetScrollFrameForFrame (:1017). While the
-- cursor is on our list or details it points at ours; the value read first is put back when the cursor leaves, if it is still ours.
function ns.NavigationMixin:StickFor(zone)
	local info = SmartNavigation and SmartNavigation.activeInfo
	local details = self.panel.Details
	local detailScroll = details and details.scroll
	local scroll = self.panel.List.scroll
	if not (info and SmartNavigation.SetScrollFrameForFrame and scroll and detailScroll) or self:Deferred() then return end
	local want = (zone == "list" and scroll) or (zone == "details" and detailScroll) or nil
	local current = info.currentScrollFrame
	local label
	if want then
		if current == want then return end
		if not self.holding then self.saved, self.holding = current, true end
		label = zone
	else
		if not self.holding then return end
		self.holding = false
		if current ~= scroll and current ~= detailScroll then return end -- Blizzard moved it meanwhile; it is not ours to change
		want, label = self.saved, "restored"
	end
	local ok = pcall(SmartNavigation.SetScrollFrameForFrame, SmartNavigation, info.frame, want)
	ns.toolkit:Trace(ns.module, "stick scroll", "frame", label, "ok", ok)
	self.stickAt = ok and label ~= "restored" and label or false
	self:Hints()
end

-- Where the cursor is now, read from what it is on: our frames, a Map Pin shield (its control is ours), or Blizzard's.
function ns.NavigationMixin:Evaluate()
	local cursor = SmartNavigation and SmartNavigation.currentButton
	local frame, zone = cursor and (cursor.control or cursor), "outside"
	while frame do
		if frame == self.panel.List then zone = "list" break end
		if frame == self.panel.Details or frame == self.panel then zone = "details" break end
		frame = frame:GetParent()
	end
	if zone == self.zone then return end
	self.zone = zone
	self:ApplyIgnore()
	self:StickFor(zone)
	if zone == "outside" and self.marked then
		ns.toolkit:Trace(ns.module, "panel left", "return", self.keep, "marked", self.marked, "ms", self.ms)
	end
end

-- A frame of ours was selected: a list frame has an index, a control of the details a kind.
function ns.NavigationMixin:Entered(frame)
	local from, kind = self.zone, frame.navKind
	self.zone = kind and "details" or "list"
	self:ApplyIgnore()
	self:StickFor(self.zone)
	if from == "outside" then
		local at = kind or frame.index
		ns.toolkit:Trace(ns.module, "panel entered", "from", from, "to", at, "landed", at, "by", "search")
	end
end

function ns.NavigationMixin:Left()
	RunNextFrame(self.RunEvaluate)
end

-- The window closed: the cursor is gone with it, and its panel record with it.
function ns.NavigationMixin:CursorGone()
	self.zone, self.holding, self.stickAt = "outside", false, false
end

-- The craft prompt has no button context (docs/client-notes.md, "Focus glow"): note a craft that starts with the cursor in our panel.
function ns.NavigationMixin:CraftStarted()
	if self.zone ~= "outside" then ns.toolkit:Trace(ns.module, "craft started", "cursor", "panel", "zone", self.zone) end
end

-- Our jumps are refused in combat and block the d-pad there; the start of combat comes just before the lockdown, while they can
-- still be cleared (SmartNavigation.lua, the override handling in Navigate). They are set again after combat.
function ns.NavigationMixin:CombatStarted()
	self:Clear()
	-- The marks are taken off while they still can be (the lockdown refuses it): in combat the search has every row and control.
	self.combat = true
	self:ApplyIgnore()
	self.pending = true
end

function ns.NavigationMixin:CombatEnded()
	self.combat = false
	if self.pending then self:Sync() end
end

-- Every jump the list and the details need, set through Set; the count of rows and of the controls that lead back.
function ns.NavigationMixin:Collect()
	local details = self.panel.Details
	if self.panel.choice and self.panel.choice:IsShown() then
		local buttons = self.panel.choice.buttons
		for index, button in ipairs(buttons) do
			self:Set(button, SMART_NAV_INPUT_DIRECTION.UP, buttons[index - 1] or button)
			self:Set(button, SMART_NAV_INPUT_DIRECTION.DOWN, buttons[index + 1] or button)
		end
		return 0, 0
	end
	-- Up and down walk the frames in the list's own order: left to itself, the d-pad goes to the nearest button on screen, and a row
	-- scrolled out of view is farther than the details below, so down would leave the list. The window's ends stay put unless they
	-- are the list's own ends; the buffer keeps the cursor from reaching them in view (docs/client-notes.md, "Window of frames").
	local list = self.panel.List
	local frames, low, high = list.frames, list.low, list.high
	local previous, previousIndex
	for index = low, high do
		local frame = frames[index]
		if frame and frame:IsShown() then
			if previous and previousIndex == index - 1 then
				self:Chain(previous, frame)
			elseif index > 1 then
				self:Set(frame, SMART_NAV_INPUT_DIRECTION.UP, frame)
			end
			previous, previousIndex = frame, index
		end
	end
	-- Down from the window's last frame stays in the list; right is the way to the details.
	if previous then self:Set(previous, SMART_NAV_INPUT_DIRECTION.DOWN, previous) end
	if not self.panel.selected then return 0, 0 end
	local into = details.Output -- right enters the details at their top, the made item
	local first, rowCount = nil, 0
	for index = low, high do
		local frame = frames[index]
		if frame and frame:IsShown() then
			self:Set(frame, SMART_NAV_INPUT_DIRECTION.RIGHT, into) -- a heading leads right too, as a row does
			if frame.recipe then
				rowCount = rowCount + 1
				first = first or frame
			end
		end
	end
	-- The row the cursor is on may lie past the window (a wheel or stick moved the view away): it still leads right.
	local cursor = SmartNavigation and SmartNavigation.currentButton
	if cursor and cursor.recipe and frames[cursor.index] == cursor and (cursor.index < low or cursor.index > high) then
		self:Set(cursor, SMART_NAV_INPUT_DIRECTION.RIGHT, into)
	end
	-- Back from the details is the list row last highlighted, else the first.
	local back = self:BackFrame() or first
	if not back then return rowCount, 0 end
	-- Reagents walk in order and end at Show Map: a reagent scrolled out of view is farther than something on screen, so left to
	-- itself the d-pad would leave the details.
	previous = details.Output
	local firstControl
	local pins = details.Pins
	for _, button in ipairs(details.reagentRows) do
		if button:IsShown() then
			firstControl = firstControl or button
			self:Chain(previous, button)
			previous = button
		end
	end
	local pin = (pins.mapMore and pins.mapMore:IsShown() and pins.mapMore)
		or (pins.mapButton and pins.mapButton:IsShown() and pins.mapButton:IsEnabled() and ns.PinNavFrame(pins.mapButton))
	firstControl = firstControl or pin
	if pin then
		self:Chain(previous, pin)
	else
		self:Set(previous, SMART_NAV_INPUT_DIRECTION.DOWN, previous)
	end
	local count = self:PointBack(back)
	-- Right from the made item goes where down does, to the first reagent or Map Pin. Nothing lies right of the other controls (the panel
	-- is the rightmost window); left to itself, the d-pad would reach up and right into the list.
	self:Set(details.Output, SMART_NAV_INPUT_DIRECTION.RIGHT, firstControl or details.Output)
	for _, control in ipairs(self:DetailControls()) do
		if control:IsShown() and control ~= details.Output then self:Set(control, SMART_NAV_INPUT_DIRECTION.RIGHT, control) end
	end
	-- The open list is reached down from its button and walked with up and down; left from an entry goes back (above).
	if pins.placeMenu and pins.placeMenu:IsShown() then
		previous = pins.mapMore
		for _, button in ipairs(pins.sourceButtons) do
			if button:IsShown() then
				local target = ns.PinNavFrame(button)
				self:Chain(previous, target)
				previous = target
			end
		end
	end
	return rowCount, count
end

-- Only the jumps that changed are set or cleared: each is a secure write, and a list of 64 rows needs about 200 (docs/client-notes.md, "Gamepad navigation").
function ns.NavigationMixin:Sync()
	if not NavAvailable() or self:Deferred() then return end
	self.pending = false
	if not self.panel:IsShown() then
		self:Clear()
		return
	end
	self:ApplyIgnore()
	self:StickFor(self.zone) -- catches up after combat
	-- Blizzard keeps a panel's buttons until asked to look again (SmartNavigation.lua:1773, wrapped so any caller may ask out of
	-- combat); only frames newly made are missing from it, since the others are the same frames shown for other items.
	-- At most once a frame: it walks the whole window's frames, and a second ask in the frame waits for the next.
	if self.created and SmartNavigation and SmartNavigation.RefreshButtonGroups then
		local now = GetTime()
		if self.refreshedAt == now then
			RunNextFrame(self.RunSync)
			return
		end
		self.refreshedAt, self.created = now, false
		local refreshStart = debugprofilestop()
		SmartNavigation:RefreshButtonGroups()
		self.refreshMs = self.refreshMs + debugprofilestop() - refreshStart
	end
	--@debug@
	local navStarted = debugprofilestop()
	--@end-debug@
	self.run = self.run + 1
	local rowCount, backCount = self:Collect()
	for frame, directions in pairs(self.set) do
		local mark = self.mark[frame]
		for direction in pairs(directions) do
			if mark[direction] ~= self.run then
				SmartNavigation_ClearJumpNavigationOverridesInDirection(frame, direction)
				directions[direction] = nil
			end
		end
	end
	--@debug@
	ns.Perf("panel nav sync whole", navStarted)
	--@end-debug@
	ns.toolkit:Trace(ns.module, "nav set", "rows", rowCount, "controls_back", backCount)
end

-- The panel's own FrameGlow (a child PortraitFrameTemplate gives every frame made from it, Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.xml:599, with the atlas, colour and opacity Blizzard's windows use, FocusEffects.lua:8-91) shows while the
-- Professions window's does, so the two read as one window in focus. Blizzard's is only read, by hooks that replace nothing.
function ns.NavigationMixin:Glow(by)
	local ours, theirs = self.panel.FrameGlow, ProfessionsFrame and ProfessionsFrame.FrameGlow
	if type(ours) ~= "table" or type(theirs) ~= "table" then return end
	local shown = theirs:IsShown() and self.panel:IsShown()
	if ours:IsShown() == shown then return end
	ours:SetShown(shown)
	ns.toolkit:Trace(ns.module, "glow", "shown", shown, "by", by)
	self:Hints()
end

-- Blizzard's right-stick hint, an instance of its own template on each scroll bar's thumb as the professions window places its own
-- (Blizzard_ProfessionsFrame.lua:706, Blizzard_GamepadSharedUtility/InputPrompts/ScrollBarHint.xml): shown on the scroll frame the
-- stick points at while the glow is, so the one global is never touched.
function ns.NavigationMixin:Hints()
	local details = self.panel.Details
	local glow = type(self.panel.FrameGlow) == "table" and self.panel.FrameGlow:IsShown()
	for kind, frame in pairs({ list = self.panel.List.scroll, details = details and details.scroll or nil }) do
		local hint = self.hints[kind]
		local on = glow and self.stickAt == kind
		-- The game's own instance of the template being there says the template is loaded (ScrollBarHint.xml).
		local thumb = on and not hint and GamepadScrollBarHint and frame.ScrollBar and frame.ScrollBar.Track and frame.ScrollBar.Track.Thumb
		if thumb then
			hint = CreateFrame("Frame", nil, thumb, "GamepadScrollBarHintTemplate")
			hint:SetOwner(thumb, "CENTER")
			self.hints[kind] = hint
		end
		if hint then hint:SetShown(on and true or false) end
	end
end

-- The shown button of the gamepad's active window nearest a point on screen: its groups are read, never written.
function ns.NavigationMixin:Nearest(info, at)
	local best, bestDistance
	local function Look(buttons)
		for _, button in ipairs(buttons or {}) do
			local x, y = button:GetCenter()
			if x and button:IsVisible() then
				local scale = button:GetEffectiveScale()
				local distance = (x * scale - at.x) ^ 2 + (y * scale - at.y) ^ 2
				if not bestDistance or distance < bestDistance then best, bestDistance = button, distance end
			end
		end
	end
	for _, group in pairs(info.buttonGroups or {}) do
		Look(group.buttons)
		for _, scrolled in ipairs(group.scrollFrames or {}) do Look(scrolled.buttons) end
	end
	return best
end
--@debug@

-- Where the cursor goes when it leaves the made item: by a d-pad move the game made, the outgoing callbacks name the direction
-- (SmartNavigation.lua:1573-1575); any other move (the stick following its scroll, UpdateScrollSelection :62) is named "other" a
-- frame after the made item is deselected. A press that moves nothing writes nothing.
function ns.NavigationMixin:WatchMadeItem(output)
	if SmartNavigation_RegisterOutgoingDirNavCallback and SMART_NAV_INPUT_DIRECTION and not InCombatLockdown() then
		for name, direction in pairs(SMART_NAV_INPUT_DIRECTION) do
			SmartNavigation_RegisterOutgoingDirNavCallback(output, direction, function()
				self.madeNoted = true
				local to = SmartNavigation.currentButton
				ns.toolkit:Trace(ns.module, "made left", "dir", name, "to", to and (to.navKind or to.index) or "none")
			end)
		end
		output.OnSmartNavDeselect = function()
			self:Left()
			self.madeNoted = false
			RunNextFrame(function()
				if self.madeNoted then return end
				local to = SmartNavigation.currentButton
				ns.toolkit:Trace(ns.module, "made left", "dir", "other", "to", to and (to.navKind or to.index) or "none")
			end)
		end
	end
end
--@end-debug@

-- ANCHOR_RIGHT would clamp the tooltip over the panel at the screen's edge; with no room on the right it goes to the left
-- of the panel, level with the hovered frame (docs/client-notes.md, "Panel").
local TOOLTIP_ROOM = 340 -- a typical item tooltip's width
function ns.OwnTooltip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	if UIParent:GetRight() - panel:GetRight() < TOOLTIP_ROOM then
		GameTooltip:SetPoint("TOPRIGHT", owner, "TOPLEFT", -(owner:GetLeft() - panel:GetLeft()), 0)
	else
		GameTooltip:SetPoint("TOPLEFT", owner, "TOPLEFT", panel:GetRight() - owner:GetLeft(), 0)
	end
end

-- A plain scroll frame (a ScrollBox would hold our data in Blizzard's secure code) with Blizzard's minimal scroll bar as its
-- recipe list places it: right of the frame, thumb sized to the share in view, hidden while all fits. The bar's column is only
-- reserved while it shows, so `place(frame, barShown)` anchors the far corner; the child follows the frame's width.
function ns.CreateSlimScroll(parent, place)
	local frame = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
	frame.ScrollBar:ClearAllPoints()
	frame.ScrollBar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
	frame.ScrollBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
	frame.ScrollBar:SetHideIfUnscrollable(true)
	local content = CreateFrame("Frame", nil, frame)
	content:SetSize(1, 1)
	frame:SetScrollChild(content)
	frame.ScrollBar:HookScript("OnShow", function() place(frame, true) end)
	frame.ScrollBar:HookScript("OnHide", function() place(frame, false) end)
	frame:HookScript("OnSizeChanged", function(_, width) content:SetWidth(width) end)
	place(frame, frame.ScrollBar:IsShown())
	return frame, content
end

-- Keeps a row inside a scroll frame's view. The d-pad's jumps land on rows scrolled out of view without scrolling to them, and the
-- list's end moves up once when the details open; both would leave the cursor on a row nobody can see.
function ns.ScrollIntoView(row, frame)
	local top, bottom = frame:GetTop(), frame:GetBottom()
	local rowTop, rowBottom = row:GetTop(), row:GetBottom()
	if not (top and bottom and rowTop and rowBottom) then return end
	local offset = frame:GetVerticalScroll()
	if rowTop > top then
		offset = offset - (rowTop - top)
	elseif rowBottom < bottom then
		offset = offset + (bottom - rowBottom)
	else
		return
	end
	frame:SetVerticalScroll(math.max(0, math.min(offset, frame:GetVerticalScrollRange())))
end

-- Rows and headings are Blizzard's templates, which are mixins of their own (Blizzard_ProfessionsRecipeList.lua); ours add
-- methods to each frame the pools make, under names those mixins do not use (OnEnter, OnClick and Init are theirs).
-- Called by SelectButton on a button of ours (Blizzard_TrainerUI.lua:859 defines it as a method too).
ns.NavStopMixin = {}
function ns.NavStopMixin:OnSmartNavSelect() ns.panel.Nav:Entered(self) end
function ns.NavStopMixin:OnSmartNavDeselect() ns.panel.Nav:Left() end
ns.RowMixin, ns.HeadingMixin = {}, {}

-- Ours in place of Blizzard's, which would select a recipe in its own list.
function ns.RowMixin:OnRowEnter()
	if not self.recipe then return end
	local list = self.list
	ns.ScrollIntoView(self, list.scroll)
	list.panel.Nav:NoteListFocus(self)
	self.Label:SetVertexColor(HIGHLIGHT_FONT_COLOR:GetRGB())
	self.Count:SetVertexColor(HIGHLIGHT_FONT_COLOR:GetRGB())
	for slot = 1, self.markCount do
		ns.SetMarkStrength(self.marks[slot], true)
	end
	-- The game's own tooltip for what the recipe makes, so other addons' tooltip hooks run, then our source lines.
	local recipeID = self.recipe.recipeID
	local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
	local itemID = schematic and schematic.outputItemID
	ns.OwnTooltip(self)
	if itemID then
		GameTooltip:SetItemByID(itemID)
	else
		GameTooltip:SetSpellByID(recipeID)
	end
	GameTooltip_AddBlankLineToTooltip(GameTooltip)
	ns.AddSourceLines(GameTooltip, self.recipe, true, true)
	GameTooltip:Show()
end

function ns.RowMixin:OnRowLeave()
	if self.recipe then
		self.Label:SetVertexColor(self.color:GetRGB())
		self.Count:SetVertexColor(self.color:GetRGB())
	end
	for slot = 1, self.markCount or 0 do
		ns.SetMarkStrength(self.marks[slot], false)
	end
	GameTooltip_Hide()
end

-- A tap selects, as Blizzard's list does (Blizzard_ProfessionsRecipeList.lua:46-62); the details below hold the sources. A menu would taint (docs/client-notes.md, "Gamepad").
function ns.RowMixin:OnRowClick(button)
	if not self.recipe or button == "RightButton" then return end
	PlaySound(SOUNDKIT.UI_90_BLACKSMITHING_TREEITEMCLICK)
	self.list.panel:SelectRecipe(self.recipe)
end

-- Made once by the row pool (ListMixin:Init) and then reused for other recipes.
function ns.RowMixin:Setup()
	self.list.panel.Nav:Prepare(self, self.SkillUps, self.LockedIcon)
	self.isRow, self.band, self.markCount = true, false, 0 -- every field a frame reads exists from its making, false where it has no value
	self.SkillUps:Hide()
	self.SkillUps:ClearAllPoints()
	self.SkillUps:SetPoint("LEFT", self, "LEFT", SKILL_X, 0)
	self.Label:ClearAllPoints()
	self.Label:SetPoint("LEFT", self.SkillUps, "RIGHT", LABEL_GAP, 0)
	self.Label:SetWordWrap(false)

	-- Marks stack from the right edge, in display order from the left.
	local marks = {}
	self.marks = marks
	for slot = 1, MAX_MARKS do
		local texture = self:CreateTexture(nil, "ARTWORK")
		marks[slot] = { Texture = texture }
		if slot == 1 then
			texture:SetPoint("RIGHT", self, "RIGHT", -ROW_PAD, 0)
		else
			texture:SetPoint("RIGHT", marks[slot - 1].Texture, "LEFT", -ROW_PAD, 0)
		end
	end
	self.markNames, self.shownMarks = {}, {}
	self:SetScript("OnEnter", ns.RowMixin.OnRowEnter)
	self:SetScript("OnLeave", ns.RowMixin.OnRowLeave)
	self:SetScript("OnClick", ns.RowMixin.OnRowClick)
end

local function InitRow(row)
	Mixin(row, ns.NavStopMixin, ns.RowMixin)
	row:Setup()
end

function ns.HeadingMixin:OnHeadingEnter()
	ns.ScrollIntoView(self, self.list.scroll)
	self.list.panel.Nav:NoteListFocus(self)
end

function ns.HeadingMixin:OnHeadingClick()
	local list = self.list
	local key = list:BandKey(self.band)
	list.toggled[key] = not list:IsOpen(self.band)
	ns.toolkit:Trace(ns.module, "band toggled", "band", self.band, "open", list.toggled[key] and true or false)
	list.panel.Request()
end

function ns.HeadingMixin:Setup()
	self.list.panel.Nav:Prepare(self)
	self.isRow, self.recipe = false, false
	self.RankBar:Hide() -- Blizzard's skill line progress bar; a band has none
	-- The count after the name, smaller and dim as Blizzard's rows show theirs, so it is not part of the title font.
	self.Count = self:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	-- The template's own OnEnter and OnLeave stay: they only light the title and the marker. A heading the d-pad reaches is
	-- scrolled into view as a row is.
	self:HookScript("OnEnter", ns.HeadingMixin.OnHeadingEnter)
	self:SetScript("OnClick", ns.HeadingMixin.OnHeadingClick)
end

local function InitHeading(heading)
	Mixin(heading, ns.NavStopMixin, ns.HeadingMixin)
	heading:Setup()
end

-- White when the character's skill can learn it now, grey when not yet or not at all. Skill-up colors would
-- mislead: a recipe not yet learned cannot be made, so it gives no skill.
local function NameColor(recipeInfo, profession)
	local skill = profession and profession.skillLevel or 0
	if recipeInfo.disabled or recipeInfo.lockReason or (recipeInfo.requiredSkill or 0) > skill then
		return DISABLED_FONT_COLOR
	end
	return HIGHLIGHT_FONT_COLOR
end

-- The arrow for a row: none for a dim name (the recipe is above the skill or locked) or when the client says it gives no skill-up.
local function SkillUpArrow(recipeInfo, dim)
	if dim or not recipeInfo.canSkillUp then return nil end
	return SKILL_UP_ATLAS[recipeInfo.relativeDifficulty]
end

-- Everything a row shows that does not move it, so a skill rise or new source updates a row without a rebuild. Only what changed is
-- written, and the label's width is worked out from known widths (LABEL_ROOM), so a refresh of an unchanged row is a few reads.
function ns.RowMixin:ShowRecipe(recipeInfo, selected, profession)
	Lap()
	local list = self.list
	self.recipe = recipeInfo
	self:SetSelected(selected and selected.recipeID == recipeInfo.recipeID) -- the template's own selected look
	Lap("selected")
	recipeInfo.lockReason = ns.GetRecipeLock(recipeInfo.recipeID) or nil
	Lap("lock")
	local name = recipeInfo.name
	if self.shownName ~= name then
		self.Label:SetText(name)
		self.shownName = name
	end
	self.color = NameColor(recipeInfo, profession)
	if not self:IsMouseMotionFocus() then
		self.Label:SetVertexColor(self.color:GetRGB())
		self.Count:SetVertexColor(self.color:GetRGB())
	end
	Lap("name")
	local count = list:CraftableCount(recipeInfo.recipeID)
	Lap("count")
	if self.shownCount ~= count then
		self.shownCount = count
		self.Count:SetShown(count > 0)
		if count > 0 then self.Count:SetFormattedText(" [%d] ", count) end
	end
	-- Blizzard's skill-up arrow (Blizzard_ProfessionsRecipeList.lua, SetRecipeInfo) from the client's own answer for this recipe at this
	-- skill, which for unlearned recipes follows the thresholds and the rank cap (docs/client-notes.md, "Panel"). The self never shows a number.
	local arrow = SkillUpArrow(recipeInfo, self.color == DISABLED_FONT_COLOR)
	if self.shownArrow ~= (arrow or false) then
		self.shownArrow = arrow or false
		self.SkillUps:SetShown(arrow ~= nil)
		if arrow then
			self.SkillUps:ClearAllPoints()
			-- Blizzard lifts the Optimal arrow one pixel.
			self.SkillUps:SetPoint("LEFT", self, "LEFT", SKILL_X, recipeInfo.relativeDifficulty == Enum.TradeskillRelativeDifficulty.Optimal and 1 or 0)
			self.SkillUps.Icon:SetAtlas(arrow, TextureKitConstants.UseAtlasSize)
			self.SkillUps.Text:Hide()
		end
	end
	Lap("skill")
	local markCount = ns.GetMarks(recipeInfo, self.markNames)
	self.markCount = markCount
	local marksWidth = 0
	for slot, mark in ipairs(self.marks) do
		local markName = self.markNames[slot]
		if markName ~= self.shownMarks[slot] then
			self.shownMarks[slot] = markName
			mark.Texture:SetShown(markName ~= nil)
			if markName then
				ns.ApplyMark(mark, markName)
				ns.SetMarkStrength(mark, false)
			end
		end
		if markName then marksWidth = marksWidth + ns.MarkWidth(markName) + (slot > 1 and ROW_PAD or 0) end
	end
	Lap("marks")
	-- The name stops where the count and the marks begin, as Blizzard's self trims its label for the count.
	local widths = list.textWidths
	local countWidth = 0
	if count > 0 then
		countWidth = widths.counts[count]
		if not countWidth then
			countWidth = self.Count:GetStringWidth()
			widths.counts[count] = countWidth
		end
	end
	local nameWidth = widths.names[name]
	if not nameWidth then
		self.Label:SetWidth(0)
		nameWidth = self.Label:GetStringWidth()
		widths.names[name] = nameWidth
	end
	local width = math.min(LABEL_ROOM - marksWidth - countWidth, nameWidth)
	if self.shownWidth ~= width then
		self.shownWidth = width
		self.Label:SetWidth(width)
	end
	Lap("width")
end

function ns.HeadingMixin:ShowBand(item, profession)
	self.band = item.band
	local professionID = profession.professionID
	self:SetHeaderText(ns.BandTitle(professionID, item.band, function()
		-- Only if the heading still shows this band when the rank's name arrives.
		local current = self.list.panel.profession
		if self.band == item.band and current and current.professionID == professionID then
			self:ShowBand(item, current)
		end
	end))
	self.Count:SetShown(not item.open)
	if not item.open then
		self.Count:SetText(L["[%d]"]:format(item.count))
		self.Count:SetPoint("LEFT", self, "LEFT", HEADING_TEXT_LEFT + self.ButtonText:GetStringWidth() + COUNT_GAP, 0)
	end
	self:UpdateCollapsedState(not item.open)
end

-- The list: a Blizzard scroll frame holding the full height of the items, with real Buttons only for those near the view, on the
-- frame the panel makes for it. Why and how: docs/client-notes.md, "Window of frames". A plain mixin, as the other parts are.
ns.ListMixin = {}

-- Made once, with the panel: the scroll frame, the pools, the hooks that move the window, and every field the list reads.
function ns.ListMixin:Init(parent)
	self.panel = parent
	self.items = {} -- what the list shows, in order: { band = n } for a heading, { recipe = info } for a row; each with top and bottom in the child
	-- The frames of the list: self.frames[item index] for the items near the view, and the two pools they come from.
	self.frames, self.low, self.high = {}, 1, 0
	self.ms, self.passes, self.moves, self.made, self.madeKind = 0, 0, 0, 0, {}
	self.makeMs, self.initMs, self.madeInFill, self.tracedAt = 0, 0, 0, 0
	self.order = {} -- the order frames are wanted in, kept between passes
	self.rows, self.headings = false, false
	self.orphan, self.wantCursor = false, false -- the frame the cursor was on through a rebuild, and the item it goes back to
	self.settingUp, self.finished, self.warming, self.warmed = false, false, false, false
	self.rowsWanted, self.headingsWanted = 0, 0
	self.recipeCount, self.bandCount = 0, 0
	self.placedKey = false -- where the list and the details were last placed
	self.toggled = {} -- [professionID .. ":" .. band] = open, for the session only: the player's own choices
	-- Text widths a row reuses: a name's and a count's never change, and reading one asks the client to measure the text.
	self.textWidths = { names = {}, counts = {} }
	-- How many the bags and bank could make: a recipe's reagents are read once, the count held of each until the bags or bank change.
	self.craftable = { needs = {}, held = {} }
	-- Handed to something that calls with no self: the scroll frame's hooks, RunNextFrame and the coalesced pass.
	self.RunMoved = function() self:Moved() end
	self.RunWarmStep = function() self:WarmStep() end
	self.RunScrollToSelected = function() self:ScrollToSelected() end
	-- The next pass, a frame on: the window still lacks frames, or a size changed after this frame's own work.
	self.Queue = ns.toolkit:Coalesce(ns.module, function() self:Fill() end, nil, "window fill")

	-- Frames the pools make wait on the holder, hidden, until they are adopted.
	self.holder = CreateFrame("Frame", nil, UIParent)
	self.holder:Hide()
	self.scroll, self.child = ns.CreateSlimScroll(self, function(frame, barShown)
		frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", barShown and -SCROLLBAR_WIDTH or 0, LIST_BOTTOM_INSET)
	end)
	local scroll = self.scroll
	scroll.revealed, scroll.worstStepMs, scroll.mostStepItems = false, 0, 0
	scroll:SetPoint("TOPLEFT", self, "TOPLEFT", LIST_LEFT, 0)
	scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 0, -LIST_BOTTOM_INSET) -- clear of the list's top edge, as of its bottom
	self.child:SetWidth(LIST_WIDTH)

	-- Made once, with the template's parts set up; reset on every release.
	local function Reset(init)
		return function(_, frame, new)
			if new then
				frame.list = self
				self.made = self.made + 1
				self.madeKind[init] = (self.madeKind[init] or 0) + 1
				local initStart = debugprofilestop()
				init(frame)
				self.initMs = self.initMs + debugprofilestop() - initStart
			else
				-- Out of the view: whatever the mouse or the gamepad's cursor lit on it goes dark with it.
				if GameTooltip and GameTooltip:IsOwned(frame) then GameTooltip_Hide() end
				if frame.isRow then
					for slot = 1, frame.markCount or 0 do ns.SetMarkStrength(frame.marks[slot], false) end
				end
				frame.recipe, frame.band, frame.index = false, false, false
			end
			frame:Hide()
			frame:ClearAllPoints()
		end
	end
	-- Made under a hidden frame, so a new one is not shown, laid out or scripted in the panel; Adopt moves it into the list.
	self.rows = CreateUnsecuredFramePool("Button", self.holder, ROW_TEMPLATE, Reset(InitRow))
	self.headings = CreateUnsecuredFramePool("Button", self.holder, HEADING_TEMPLATE, Reset(InitHeading))
	-- The frames follow the view: the wheel, the bar, the stick and the d-pad's own scroll all end in these (docs/client-notes.md, "Window of frames").
	scroll:HookScript("OnVerticalScroll", self.RunMoved)
	scroll:HookScript("OnSizeChanged", self.RunMoved)

	self.empty = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	self.empty:SetWidth(EMPTY_WIDTH)
	self.empty:SetText(PROFESSIONS_NO_JOURNAL_ENTRIES) -- "There are no results with your current filters.", the window's own
	self.empty:Hide()
	self.empty.Head = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	self.empty.Head:SetWidth(EMPTY_WIDTH)
	self.empty.Head:SetPoint("TOP", scroll, "TOP", 0, -EMPTY_TOP)
	self.empty.Head:SetText(L["No recipes discovered yet"])
	self.empty.Head:Hide()
end

-- A band is open unless the player closed it this session.
function ns.ListMixin:BandKey(band)
	return self.panel.profession.professionID .. ":" .. band
end

function ns.ListMixin:IsOpen(band)
	local chosen = self.toggled[self:BandKey(band)]
	if chosen ~= nil then return chosen end
	return true -- every band starts open, as the window's categories do; one the player closes stays closed for the session
end

-- How many the bags and bank could make, as Blizzard's rows show it in brackets (Blizzard_ProfessionsRecipeList.lua, SetCraftableCount).
-- The client counts only learned recipes, so an unlearned one is counted from its basic reagents.
function ns.ListMixin:CraftableCount(recipeID)
	local craftable = self.craftable
	local needs = craftable.needs[recipeID]
	if not needs then
		needs = {}
		local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
		if not schematic then return 0 end -- not loaded yet: asked again on the next redraw, never cached as no reagents
		for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
			local reagent = slot.reagentType == Enum.CraftingReagentType.Basic and slot.reagents[1]
			if reagent and reagent.itemID then needs[#needs + 1] = { reagent.itemID, slot.quantityRequired } end
		end
		craftable.needs[recipeID] = needs
	end
	if #needs == 0 then return 0 end
	local count = math.huge
	for _, need in ipairs(needs) do
		local held = craftable.held[need[1]]
		if not held then
			held = C_Item.GetItemCount(need[1], true)
			craftable.held[need[1]] = held
		end
		count = math.min(count, math.floor(held / need[2]))
	end
	return count
end

-- The bags or bank changed: the next draw reads the counts held again.
function ns.ListMixin:ForgetCounts()
	wipe(self.craftable.held)
end

-- An empty list says why, as the game's own windows do (docs/client-notes.md, "Panel"): nothing found yet is a heading and
-- what to do about it; a search or filter that matches nothing is the window's own flat sentence.
function ns.ListMixin:ShowEmpty()
	local empty = self.empty
	local none = #self.items == 0
	local nothing = none and self.panel.nothingFound
	empty.Head:SetShown(nothing)
	empty:ClearAllPoints()
	if nothing then
		empty:SetFontObject(GameFontHighlight)
		empty:SetText(L["Visit a trainer or vendor to discover recipes."])
		empty:SetPoint("TOP", empty.Head, "BOTTOM", 0, -EMPTY_GAP)
	else
		empty:SetFontObject(GameFontNormal)
		empty:SetText(PROFESSIONS_NO_JOURNAL_ENTRIES)
		empty:SetPoint("TOP", self.scroll, "TOP", 0, -EMPTY_TOP)
	end
	empty:SetShown(none)
end

-- Shows the list once every item in the view is placed; the rest of the window is filled behind it (Fill).
-- Nothing visible is half-placed (docs/client-notes.md, "Panel").
function ns.ListMixin:Reveal()
	local scroll = self.scroll
	if scroll.revealed then return end
	scroll.revealed = true
	self:ShowEmpty()
	scroll:SetAlpha(1)
	ns.toolkit:Trace(ns.module, "list visible", "frames", self.made, "ms", self.ms)
end

-- Where the list starts for the chosen recipe: its row in the middle of the view, though no frame is made for it yet.
function ns.ListMixin:PickOffset()
	local scroll = self.scroll
	local room = scroll:GetHeight()
	local selected = self.panel.selected
	if not selected or not room or room <= 0 then return 0 end
	for _, item in ipairs(self.items) do
		if item.recipe and item.recipe.recipeID == selected.recipeID then
			local offset = math.max(0, math.min(item.top - (room - ROW_HEIGHT) / 2, self.child:GetHeight() - room))
			ns.toolkit:Trace(ns.module, "list scroll", "offset", offset, "recipe", selected.recipeID)
			return offset
		end
	end
	return 0
end

function ns.ListMixin:Finish()
	local host, scroll = self.panel, self.scroll
	self:Warm()
	self:ShowEmpty() -- a list kept shown through its rebuild skipped Reveal's own check
	-- A cursor left on a card that is gone goes to the list's first item, or with an empty list to the button nearest where
	-- it was, by the game's own call for any caller, out of combat (Blizzard_GamepadSmartNavigation/SecureHelper.lua:162-190,
	-- SmartNavigation.lua:1004-1015). The target is cleared again, so the window does not open on it next time.
	if host.cursorLost and not InCombatLockdown() then
		local at, info = host.cursorLost, SmartNavigation.activeInfo
		host.cursorLost = false
		local first = #self.items > 0 and (self.frames[1] or self.frames[self.low])
		first = first and first:IsShown() and first
		local target = first or (info and host.Nav:Nearest(info, at))
		if info and target then
			SmartNavigation:SetTargetButtonForFrame(info.frame, target)
			SmartNavigation:SetTargetButtonForFrame(info.frame, nil)
		end
		ns.toolkit:Trace(ns.module, "cursor moved", "to", first and "list" or target and "nearest" or "none")
	end
	ns.toolkit:Trace(ns.module, "list shown", "id", host.built, "rows", self.recipeCount, "groups", self.bandCount, "ms", self.ms, "passes", self.passes,
		"made", self.madeInFill, "frames", self.made, "active", self.rows:GetNumActive() + self.headings:GetNumActive(), "worst_frame_ms", scroll.worstStepMs or 0, "max_items_frame", scroll.mostStepItems or 0)
	--@debug@
	local names, parts = {}, {}
	for part in pairs(lapMs) do names[#names + 1] = part end
	table.sort(names)
	for _, part in ipairs(names) do
		parts[#parts + 1], parts[#parts + 2] = part:gsub("(%u)", function(c) return "_" .. c:lower() end) .. "_ms", lapMs[part]
	end
	ns.toolkit:Trace(ns.module, "build parts", unpack(parts))
	--@end-debug@
	--@debug@
	ns.PerfMs("panel build", self.ms)
	--@end-debug@
end

-- The scroll child has the list's full height, so the bar and the Gamepad UI's centring (SmartNavigation.lua HandleScroll, engine calls
-- only) behave as with every row present; Buttons exist only for items near the view, at their true tops, from Blizzard's frame
-- pools (Blizzard_SharedXMLBase/Pools.lua). Why and how: docs/client-notes.md, "Window of frames".

-- Items are in order of top, and bottoms follow: the first one a test holds for, by halving.
local function Search(items, test, y)
	local low, high = 1, #items + 1
	while low < high do
		local mid = math.floor((low + high) / 2)
		if test(items[mid], y) then high = mid else low = mid + 1 end
	end
	return low
end
local function EndsBelow(item, y) return item.bottom > y end
local function StartsBelow(item, y) return item.top >= y end

-- Frames made and not in use: the pool's own count of those made, less those in use.
function ns.ListMixin:IdleCount(framePool)
	return (self.madeKind[framePool == self.rows and InitRow or InitHeading] or 0) - framePool:GetNumActive()
end

function ns.ListMixin:PoolOf(frame)
	return frame.isRow and self.rows or self.headings
end

function ns.ListMixin:DropOrphan()
	self:PoolOf(self.orphan):Release(self.orphan)
	self.orphan = false
end

function ns.ListMixin:Release(frame)
	self.frames[frame.index] = nil
	self:PoolOf(frame):Release(frame)
end

-- A frame from the pool, its making timed apart from anything done with it.
function ns.ListMixin:Take(framePool)
	local start = debugprofilestop()
	local frame, new = framePool:Acquire()
	if new then self.makeMs = self.makeMs + debugprofilestop() - start end
	return frame
end

-- Under the list's child, where Blizzard's search for buttons looks: a frame moved there is not in its cached list until it looks again.
function ns.ListMixin:Adopt(frame)
	local child = self.child
	if frame:GetParent() ~= child then
		frame:SetParent(child)
		self.panel.Nav:NoteFramesAdded()
	end
end

function ns.ListMixin:Place(index)
	local item = self.items[index]
	local isRow = item.recipe ~= nil
	local frame = self:Take(isRow and self.rows or self.headings)
	self:Adopt(frame)
	frame.index = index
	local child = self.child
	frame:SetPoint("TOPLEFT", child, "TOPLEFT", isRow and ROW_INDENT or 0, -item.top)
	frame:SetPoint("TOPRIGHT", child, "TOPRIGHT", -LIST_PAD, -item.top)
	frame:SetHeight(item.bottom - item.top)
	Lap()
	local host = self.panel
	if isRow then frame:ShowRecipe(item.recipe, host.selected, host.profession) else frame:ShowBand(item, host.profession) end
	Lap()
	frame:Show()
	Lap("show")
	self.frames[index] = frame
end

-- The cursor, kept where it was when its frame was reassigned: by the game's own call out of combat, and cleared again.
local function Retarget(target)
	local info = SmartNavigation and SmartNavigation.activeInfo
	if not (info and target) or InCombatLockdown() then return false end
	if SmartNavigation.currentButton ~= target then
		SmartNavigation:SetTargetButtonForFrame(info.frame, target)
		SmartNavigation:SetTargetButtonForFrame(info.frame, nil)
	end
	return true
end

-- The list changed under its frames: they go back to the pools. The one the cursor is on stays, hidden but anchored (a cursor on an
-- unanchored frame has no place for SmartNavigation to move from), until the cursor is put on the same item of the new list.
function ns.ListMixin:Reset()
	local cursor = SmartNavigation and SmartNavigation.currentButton
	local frames = self.frames
	local keep = cursor and cursor.index and frames[cursor.index] == cursor and cursor or nil
	if self.orphan and self.orphan ~= keep then self:DropOrphan() end
	for _, frame in pairs(frames) do
		if frame ~= keep then self:Release(frame) end
	end
	wipe(frames)
	self.low, self.high = 1, 0
	self.wantCursor = keep and keep.index or false
	if keep then
		keep:Hide()
		self.orphan = keep
	end
end

-- The view's range of items and the window's around it, from where the scroll frame is.
function ns.ListMixin:Range()
	local scroll, items = self.scroll, self.items
	local view = scroll:GetHeight()
	if not view or view < 0 then view = 0 end
	local offset = scroll:GetVerticalScroll() or 0
	local viewLow = Search(items, EndsBelow, offset)
	local viewHigh = Search(items, StartsBelow, offset + view) - 1
	local count = #items
	return viewLow, viewHigh, math.max(1, viewLow - WINDOW_BUFFER), math.min(count, viewHigh + WINDOW_BUFFER), offset, view
end

-- Brings the frames to the window: those past it go back to the pool (never the one the cursor is on), and those it lacks are
-- placed, the view first, in turns of BUILD_BUDGET_MS while the list is not yet shown. Frames that stay in the window are never
-- reassigned, so the cursor's button keeps showing the recipe it was on. The jumps and the game's button list follow, out of combat.
function ns.ListMixin:Fill(frameStart)
	local host, scroll = self.panel, self.scroll
	if not (self.rows and host:IsShown()) then return end
	local frames, items, nav = self.frames, self.items, host.Nav
	local started = debugprofilestop()
	local budgetStart = frameStart or started
	local cursor = SmartNavigation and SmartNavigation.currentButton
	local viewLow, viewHigh, low, high, offset = self:Range()
	local released, placed = 0, 0
	local madeBefore = self.made
	nav.refreshMs = 0
	self.makeMs, self.initMs = 0, 0
	for _, frame in pairs(frames) do
		if (frame.index < low or frame.index > high) and frame ~= cursor then
			self:Release(frame)
			released = released + 1
		end
	end
	-- The order frames are wanted in: the cursor's item, the view top down, then below it, then above it.
	local order = self.order
	wipe(order)
	local want = self.wantCursor and math.min(self.wantCursor, #items)
	if want and want >= 1 then order[1] = want else self.wantCursor, want = false, false end
	for index = math.max(viewLow, 1), math.min(viewHigh, #items) do order[#order + 1] = index end
	for index = math.max(viewHigh + 1, 1), high do order[#order + 1] = index end
	for index = math.min(viewLow - 1, #items), low, -1 do order[#order + 1] = index end
	for _, index in ipairs(order) do
		if not frames[index] then
			local inView = index >= viewLow and index <= viewHigh
			-- Once shown, an item in view is placed whatever the time: a blank row in view is worse than a long frame.
			if placed > 0 and debugprofilestop() - budgetStart >= BUILD_BUDGET_MS and not (inView and scroll.revealed) then break end
			self:Place(index)
			placed = placed + 1
		end
	end
	local missing, viewMissing = 0, 0
	for _, index in ipairs(order) do
		if not frames[index] then
			missing = missing + 1
			if index >= viewLow and index <= viewHigh then viewMissing = viewMissing + 1 end
		end
	end
	self.low, self.high = low, high
	local changed = placed > 0 or released > 0
	if viewMissing == 0 and not scroll.revealed then
		self:Reveal()
		changed = true
	end
	-- The cursor's old item, now placed again: the cursor goes to it, and the hidden frame it was on is let go.
	if self.wantCursor and frames[want] then
		local moved = Retarget(frames[want])
		if moved then self.wantCursor = false end
		ns.toolkit:Trace(ns.module, "cursor kept", "index", want, "moved", moved)
	end
	if self.orphan and not self.wantCursor and self.orphan ~= (SmartNavigation and SmartNavigation.currentButton) then self:DropOrphan() end
	local placeMs = debugprofilestop() - started
	local syncStart = debugprofilestop()
	if changed then nav:Sync() end
	local syncMs = debugprofilestop() - syncStart
	local ms = debugprofilestop() - started
	self.ms = self.ms + ms
	self.passes = self.passes + 1
	scroll.worstStepMs, scroll.mostStepItems = math.max(scroll.worstStepMs or 0, ms), math.max(scroll.mostStepItems or 0, placed)
	--@debug@
	lapMs.worstStep = scroll.worstStepMs
	--@end-debug@
	if missing > 0 then
		self.Queue()
	elseif not self.finished then
		self.finished = true
		self:Finish()
	end
	self.madeInFill = self.madeInFill + self.made - madeBefore
	if placed + released > 0 then
		self.moves = self.moves + 1
		local now = GetTime()
		if now - self.tracedAt >= 0.25 then
			self.tracedAt = now
			ns.toolkit:Trace(ns.module, "window moved", "offset", offset, "first", low, "last", high, "of", #items, "placed", placed,
				"made", self.made - madeBefore, "released", released, "missing", missing, "moves", self.moves, "frames", self.made, "ms", ms,
				"place_ms", placeMs, "sync_ms", syncMs, "refresh_ms", nav.refreshMs, "make_ms", self.makeMs, "init_ms", self.initMs)
			self.moves = 0
		end
	end
end

-- Frames for a whole window, made idle so no fill or move makes one (docs/client-notes.md, "Window of frames"). The templates load with
-- the first window, so its first fill makes the view's and this follows it, in BUILD_BUDGET_MS turns.
function ns.ListMixin:Warm()
	if self.warming or self.warmed or not self.rows then return end
	-- The most one window can use: the list is never taller than the panel, so the target is fixed once and never grows.
	local view = self.panel:GetHeight()
	if not view or view <= 0 then view = WARM_VIEW end
	self.rowsWanted = math.ceil(view / (ROW_HEIGHT + ROW_SPACING)) + 2 * WINDOW_BUFFER + WARM_MARGIN
	self.headingsWanted = WARM_HEADINGS
	self.warming = true
	RunNextFrame(self.RunWarmStep)
end

function ns.ListMixin:WarmStep()
	if InCombatLockdown() then
		self.warming = false -- PLAYER_REGEN_ENABLED asks again
		return
	end
	local rows, headings = self.rows, self.headings
	local rowsWanted, headingsWanted = self.rowsWanted, self.headingsWanted
	local started, held = debugprofilestop(), {}
	local madeBefore = self.made
	self.makeMs, self.initMs = 0, 0
	for _, kind in ipairs({ { rows, rowsWanted }, { headings, headingsWanted } }) do
		local framePool, target = kind[1], kind[2]
		-- Frames in use count: only the shortfall is made.
		for _ = 1, target - framePool:GetNumActive() do
			if #held > 0 and debugprofilestop() - started >= BUILD_BUDGET_MS then break end
			held[#held + 1] = { framePool, self:Take(framePool) }
			self:Adopt(held[#held][2])
		end
	end
	for _, entry in ipairs(held) do entry[1]:Release(entry[2]) end
	local more = false
	for _, kind in ipairs({ { rows, rowsWanted }, { headings, headingsWanted } }) do
		if kind[1]:GetNumActive() + self:IdleCount(kind[1]) < kind[2] then more = true end
	end
	ns.toolkit:Trace(ns.module, "window warm", "made", self.made - madeBefore, "frames", self.made, "ms", debugprofilestop() - started, "make_ms", self.makeMs, "init_ms", self.initMs, "more", more)
	if more then
		RunNextFrame(self.RunWarmStep)
	else
		self.warming, self.warmed = false, true
		self.panel.Nav:Sync() -- the adopted frames are not in Blizzard's button list until it looks again
	end
end

-- Rows kept in place show a new skill, count or find without moving (a rebuild is for changed content only).
function ns.ListMixin:Refresh()
	local items, host = self.items, self.panel
	local selected, profession = host.selected, host.profession
	for index, frame in pairs(self.frames) do
		local item = items[index]
		if item and item.recipe and frame.isRow then frame:ShowRecipe(item.recipe, selected, profession) end
	end
end

-- Keeps an item inside the view by scrolling the frame, for an item that may have no frame: the same move ScrollIntoView makes from a frame.
function ns.ListMixin:ScrollTo(index)
	local item, scroll = self.items[index], self.scroll
	local view = scroll:GetHeight()
	if not (item and view and view > 0) then return end
	local offset = scroll:GetVerticalScroll()
	if item.top < offset then
		offset = item.top
	elseif item.bottom > offset + view then
		offset = item.bottom - view
	else
		return
	end
	scroll:SetVerticalScroll(math.max(0, math.min(offset, scroll:GetVerticalScrollRange())))
end

-- The chosen recipe's row brought into view once the frames have their new size (Panel:ShowDetails).
function ns.ListMixin:ScrollToSelected()
	local selected = self.panel.selected
	for index, item in ipairs(self.items) do
		if item.recipe and selected and item.recipe.recipeID == selected.recipeID then self:ScrollTo(index) break end
	end
end

-- The scroll frame moved or resized: the window follows. Scrolling is the engine's, so this runs inside the game's own calls
-- (the d-pad's HandleScroll, the stick, the wheel, the bar); it only places frames and sets jumps, out of combat for the latter.
function ns.ListMixin:Moved()
	if not self.settingUp then self:Fill() end
end

-- A new list in place of the last: its frames go back to the pools and the next pass is the one fill for it, whatever moves the
-- scroll frame meanwhile. A new profession stays hidden until the frames in view are placed (Reveal); a shown list of the same
-- profession keeps showing while its frames are filled in place, so a content change never blanks it.
function ns.ListMixin:Rebuild(frameStart, rowCount, headingCount, height, sameProfession)
	local scroll = self.scroll
	self.recipeCount, self.bandCount = rowCount, headingCount
	self.ms, self.passes, self.finished, self.madeInFill = 0, 0, false, 0
	self.settingUp = true
	self:Reset()
	scroll.worstStepMs, scroll.mostStepItems = 0, 0
	wipe(lapMs)
	self.child:SetHeight(math.max(height, 1))
	self.empty:Hide()
	self.empty.Head:Hide()
	local keepShown = scroll.revealed and sameProfession
	if not keepShown then
		scroll:SetAlpha(0)
		scroll.revealed = false
	end
	ns.toolkit:Trace(ns.module, "list build", "id", self.panel.profession.professionID, "rows", rowCount, "shown", keepShown and "kept" or "hidden_until_placed")
	if not sameProfession then scroll:SetVerticalScroll(self:PickOffset()) end
	self.settingUp = false
	self:Fill(frameStart)
end

-- The window's own filters, read where they can apply to a recipe not yet learned (docs/client-notes.md, "Panel"). The third value says
-- a search or filter is on, which keeps the panel up with its message when nothing matches.
function ns.ListMixin:CollectRecipes(recipes)
	local found = {}
	-- "Have materials" and "Show unlearned" are left out: nothing here is makeable, and Forever turns Show
	-- unlearned off by default, which emptied the panel. Skill-up reads the difficulty color, since a recipe
	-- not yet learned never reports that it can skill up.
	local search = CaseAccentInsensitiveParse(ProfessionsFrame.CraftingPage.RecipeList.SearchBox:GetText())
	local skillUpOnly = C_TradeSkillUI.GetOnlyShowSkillUpRecipes()
	local firstCraftOnly = C_TradeSkillUI.GetOnlyShowFirstCraftRecipes()
	for _, recipeInfo in ipairs(recipes) do
		if (search == "" or recipeInfo.searchName:find(search, 1, true))
			and not (skillUpOnly and recipeInfo.relativeDifficulty == Enum.TradeskillRelativeDifficulty.Trivial)
			and not (firstCraftOnly and not recipeInfo.firstCraft) then
			found[#found + 1] = recipeInfo
		end
	end
	return found, search, search ~= "" or skillUpOnly or firstCraftOnly
end

-- The list as items with their tops, and a signature of what it shows: the recipes in order, which bands are open
-- and the search. Equal signatures need no rebuild and no re-anchoring (docs/client-notes.md, "Panel").
function ns.ListMixin:LayOut(found, search)
	local newItems, parts, top = {}, { self.panel.profession.professionID, search }, LIST_PAD
	local rowCount, headingCount = 0, 0
	local index = 1
	while index <= #found do
		local band = ns.BandOf(ns.SkillOf(found[index]))
		local last = index
		while found[last + 1] and ns.BandOf(ns.SkillOf(found[last + 1])) == band do last = last + 1 end
		local open = self:IsOpen(band)
		headingCount = headingCount + 1
		newItems[#newItems + 1] = { band = band, open = open, count = last - index + 1, top = top, bottom = top + HEADING_HEIGHT }
		parts[#parts + 1] = (open and "+" or "-") .. band .. "x" .. (last - index + 1)
		top = top + HEADING_HEIGHT + ROW_SPACING
		if open then
			top = top + TOP_PAD + ROW_SPACING
			for at = index, last do
				rowCount = rowCount + 1
				newItems[#newItems + 1] = { recipe = found[at], top = top, bottom = top + ROW_HEIGHT }
				parts[#parts + 1] = found[at].recipeID
				top = top + ROW_HEIGHT + ROW_SPACING
			end
			top = top + BOTTOM_PAD + ROW_SPACING
		end
		index = last + 1
	end
	return newItems, table.concat(parts, ","), rowCount, headingCount, top + LIST_PAD
end

-- The list area sits where the crafting page's own list does: its top and bottom are read when shown (the window can be a
-- different size) and only re-anchored when they change. The details and the Map Pin strip are fixed, so the list is too: choosing
-- a recipe moves nothing under the cursor (docs/client-notes.md, "Panel").
function ns.ListMixin:PlaceList()
	local host = self.panel
	local details = host.Details
	local theirs = ProfessionsFrame.CraftingPage.RecipeList
	local panelTop, panelBottom = host:GetTop(), host:GetBottom()
	local listTop, listBottom = theirs:GetTop(), theirs:GetBottom()
	if not (panelTop and panelBottom and listTop and listBottom) then return end
	local top = math.max(panelTop - listTop, CONTENT_TOP)
	local bottom = math.max(listBottom - panelBottom, FRAME_INSET)
	-- The details open with the first recipe chosen and keep one size from then on, so only that first choice moves the list's end.
	local open = host.selected and true or false
	local key = ("%s:%s:%s"):format(top, bottom, tostring(open))
	if key == self.placedKey then return end
	self.placedKey = key
	local boxBottom = bottom + STRIP_HEIGHT - FRAME_INSET
	local room = panelTop - panelBottom - top - boxBottom - DETAIL_GAP
	self:SetPoint("TOPLEFT", host, "TOPLEFT", FRAME_INSET, -top)
	details:SetHeight(math.max(math.floor(room / 2), DETAIL_FIT_HEIGHT))
	details:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", FRAME_INSET, boxBottom)
	details:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -FRAME_INSET, boxBottom)
	details:SetShown(open)
	if open then
		self:SetPoint("BOTTOMRIGHT", details, "TOPRIGHT", 0, DETAIL_GAP)
	else
		self:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -FRAME_INSET, bottom)
	end
	-- The list's background is drawn at the full height of the page's list and cut off at the list's end, so the list reads as a
	-- closed box over the page as the window's does: squeezed into a shorter list, its dark bottom fade showed as a bar above the box.
	self.BackgroundFrame:SetHeight(panelTop - panelBottom - top - bottom)
end

-- The details drawn for the chosen recipe, the list placed first: the details opening or closing changes how much room the list has.
-- A list just made shorter has its chosen row brought back into view once its frames have their new size.
ns.PanelMixin = {}
function ns.PanelMixin:ShowDetails()
	local wasOpen = self.Details:IsShown()
	self.List:PlaceList()
	if self.selected and not wasOpen then RunNextFrame(self.List.RunScrollToSelected) end
	self.Details:Fill(self.selected, self.profession)
end


-- Discovery, as a challenge's progress: found of every recipe the character could still learn here. The total, and the fill that
-- encodes it, show only at Public: below it the player has not chosen public data, and the total would spoil what is left
-- (docs/data.md, "Discovery"). Made with the panel, on the bar's frame.
ns.DiscoveryBarMixin = {}

function ns.DiscoveryBarMixin:ShowsTotal()
	return ns.options.sourceLevel >= ns.LEVEL.PUBLIC
end

function ns.DiscoveryBarMixin:UpdateDiscovery(found, total)
	local withTotal = self:ShowsTotal()
	local key = ("%s:%d:%d:%s"):format(self.panel.profession.professionID, found, total, tostring(withTotal))
	if key == self.shownKey then return end
	self.shownKey = key
	if not withTotal then
		self.Fill:Hide() -- the empty frame and the count
		self.text:SetText(L["%d discovered"]:format(found))
		return
	end
	-- The fill's width is the share found, as the skill bar's mask shows its share.
	local share = total > 0 and math.min(found / total, 1) or 0
	self.Fill:SetShown(share > 0)
	self.Mask:SetWidth(math.max(BAR_WIDTH * share, 1)) -- GetMaskWidth: the bar's width times the share
	self.text:SetText(L["%d / %d discovered"]:format(found, total))
end

function ns.DiscoveryBarMixin:OnEnter()
	ns.OwnTooltip(self)
	GameTooltip_AddNormalLine(GameTooltip, self:ShowsTotal() and L["Recipes you have found, out of those Recipe Vacuum knows you can still learn."]
		or L["Recipes you have found and can still learn in this profession."])
	GameTooltip:Show()
end

-- A frame of a pool of one kind, made by its maker when needed and reused for any recipe.
local function Pooled(frames, index, make, owner)
	frames[index] = frames[index] or make(owner)
	return frames[index]
end

-- Blizzard's own dropdown art, for whichever menu family the client loaded (Blizzard_Menu/Classic or Mainline MenuTemplates):
-- the filter button's background bleed past its box (WowStyle1FilterDropdownTemplate) and the menu's background, shade and inset
-- (the Generate and GetInset of the style that button's menu uses). Read when first needed; we never call Blizzard's Menu system.
local MENU_ART = {
	classic = { bleed = 2, bg = "common-dropdown-classic-b-bg", bgTopLeft = { -3, 1 }, bgBottomRight = { 3, -4 },
		shade = { 7, -4, -8, 8 }, inset = { left = 14, top = 14, right = 14, bottom = 14 } },
	mainline = { bleed = 4, bg = "common-dropdown-bg", bgTopLeft = { -10, 3 }, bgBottomRight = { 10, -3 }, alpha = .925,
		inset = { left = 8, top = 8, right = 8, bottom = 15 } },
}
local function MenuArt()
	-- The family's own state constants name its atlases (Classic/MenuConstants.lua, MenuConstants.lua).
	return WowStyle1FilterDropdownStateEnabled:find("classic", 1, true) and MENU_ART.classic or MENU_ART.mainline
end
local PLACE_ENTRY_HEIGHT = 20 -- one entry of Blizzard's menus (11_0_0_MenuImplementationGuide.lua)
local MENU_OFFSET_X, MENU_OFFSET_Y = 6, 2 -- the filter button's menuPointX and menuPointY (WowStyle1FilterDropdownTemplate)
-- Blizzard_Menu/MenuVariants.lua:41-50: a menu entry's hover.
local MENU_HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"

-- Show Map's two buttons and the floating list of places under them. An object, not a frame, as Blizzard's own are
-- (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsTransaction.lua:59); the details make it and reach it as `details.Pins`.
ns.PinsMixin = {}

function ns.PinsMixin:Init(details)
	self.details, self.panel = details, details.panel
	self.mapButton, self.mapMore = false, false -- Show Map: a plain button for one place, the dropdown-looking one for several
	self.placeMenu = false -- the floating list of places under mapMore
	self.mapOpen = false -- that list is open; a press toggles it, focus never does
	self.sourceButtons = {}
	self.combat = InCombatLockdown() -- Map Pin opens the map only through its secure button, which cannot be placed in combat
end

function ns.PinsMixin:MakeSourceButton()
	local pins = self
	local button = CreateFrame("Button", nil, self.placeMenu)
	button:SetHeight(PLACE_ENTRY_HEIGHT)
	button:SetHighlightTexture(MENU_HIGHLIGHT, "ADD")
	-- A Button has no font string until given one; SetText("") does not make it.
	local text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	button:SetFontString(text)
	text:SetPoint("LEFT")
	text:SetPoint("RIGHT")
	text:SetJustifyH("LEFT")
	text:SetWordWrap(false)
	-- One source's pin, exactly: an entry pins what it names, then the list closes (docs/client-notes.md, "Panel").
	button:SetScript("OnClick", function(entry)
		ns.toolkit:Trace(ns.module, "source pressed", "label", entry.source.label)
		ns.ShowOnMap(entry.source.target)
		pins:Close()
	end)
	button:SetScript("OnEnter", function(entry)
		ns.OwnTooltip(entry)
		GameTooltip_SetTitle(GameTooltip, entry.source.place)
		GameTooltip_AddNormalLine(GameTooltip, L["Press to mark this place on your map."])
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	return button
end

-- Every source, one line each: "who, type" left and its place right (none for a source with no place). The hint only when a press pins.
function ns.PinsMixin:ShowTooltip(control)
	ns.OwnTooltip(control)
	if self.combat then GameTooltip_AddErrorLine(GameTooltip, ERR_NOT_IN_COMBAT) end
	if #control.sources == 0 and control.recipeInfo then ns.AddSourceLines(GameTooltip, control.recipeInfo, false, true) end
	for _, source in ipairs(control.sources) do
		GameTooltip:AddDoubleLine(source.label, source.place or "", HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b,
			NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
	end
	if control.single then
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
		GameTooltip_AddNormalLine(GameTooltip, L["Press to mark this place on your map."])
	end
	GameTooltip:Show()
end

-- The floating list of places, drawn as Blizzard's dropdown menu is: its background art and inset, under the button, on its own
-- strata so it covers whatever it drops over and never changes the details' layout.
function ns.PinsMixin:MakePlaceMenu()
	local pins, art = self, MenuArt()
	local menu = CreateFrame("Frame", nil, self.panel)
	menu:SetFrameStrata("DIALOG")
	menu:EnableMouse(true)
	menu:Hide()
	local bg = menu:CreateTexture(nil, "BACKGROUND")
	bg:SetAtlas(art.bg)
	bg:SetPoint("TOPLEFT", unpack(art.bgTopLeft))
	bg:SetPoint("BOTTOMRIGHT", unpack(art.bgBottomRight))
	bg:SetAlpha(art.alpha or 1)
	if art.shade then
		local shade = menu:CreateTexture(nil, "BACKGROUND", nil, -1)
		shade:SetColorTexture(0, 0, 0, .8)
		shade:SetPoint("TOPLEFT", bg, "TOPLEFT", art.shade[1], art.shade[2])
		shade:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", art.shade[3], art.shade[4])
	end
	-- Escape closes it and is not passed on, so it does not also close the Professions window; every other key goes on.
	menu:EnableKeyboard(true)
	menu:SetScript("OnKeyDown", function(frame, key)
		local escape = key == "ESCAPE"
		frame:SetPropagateKeyboardInput(not escape)
		if escape then pins:Close() end
	end)
	-- A press anywhere else closes it, as Blizzard's menus do; the button's own press toggles.
	local outsidePress = ns.toolkit:EventFrame(ns.module, {
		GLOBAL_MOUSE_DOWN = function()
			if not (menu:IsMouseOver() or (pins.mapMore and pins.mapMore:IsMouseOver())) then pins:Close() end
		end,
	}, { later = { GLOBAL_MOUSE_DOWN = true } })
	menu:SetScript("OnShow", function() outsidePress:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
	menu:SetScript("OnHide", function() outsidePress:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
	return menu
end

-- The several-places button: the window's Filter button's own art (state atlases from Blizzard_Menu's constants, arrow included),
-- on a Button of ours, so no Blizzard menu is ever set up on it.
function ns.PinsMixin:MakeMapMore()
	local pins, art = self, MenuArt()
	local button = CreateFrame("Button", nil, self.details)
	Mixin(button, ns.NavStopMixin)
	button.navKind = "pin"
	button:SetSize(PANEL_INNER_WIDTH, SOURCE_HEIGHT)
	button.Background = button:CreateTexture(nil, "BACKGROUND")
	button.Background:SetPoint("TOPLEFT", -art.bleed, art.bleed)
	button.Background:SetPoint("BOTTOMRIGHT", art.bleed, -art.bleed)
	-- The Filter button's own fonts: gold, grey when disabled (WowStyle1FilterDropdownTemplate's baseFontObject and disableFontObject).
	button:SetNormalFontObject("GameFontNormal")
	button:SetDisabledFontObject("GameFontDisable")
	button:SetText(MAP_PIN)
	local text = button:GetFontString()
	text:ClearAllPoints()
	text:SetPoint("LEFT", 12, 0)
	text:SetPoint("RIGHT", -24, 0) -- the arrow's room
	text:SetJustifyH("CENTER")
	button:SetPushedTextOffset(2, -1) -- WowStyle1FilterDropdownMixin:OnLoad's displacement
	local function Look(control)
		local over, down = control:IsMouseOver(), control:GetButtonState() == "PUSHED"
		local atlas = WowStyle1FilterDropdownStateEnabled
		if over and down then atlas = WowStyle1FilterDropdownStateDownOver
		elseif over then atlas = WowStyle1FilterDropdownStateOver
		elseif down then atlas = WowStyle1FilterDropdownStateDown end
		control.Background:SetAtlas(atlas, TextureKitConstants.UseAtlasSize)
	end
	Look(button)
	button:SetScript("OnClick", function()
		-- Keys go to the open list through a call the client restricts in combat (PLAYER_REGEN_DISABLED closes it).
		if InCombatLockdown() then return end
		pins.mapOpen = not pins.mapOpen
		pins:Update()
	end)
	button:HookScript("OnMouseDown", Look)
	button:HookScript("OnMouseUp", Look)
	button:SetScript("OnEnter", function(control) Look(control); pins:ShowTooltip(control) end)
	button:SetScript("OnLeave", function(control) Look(control); GameTooltip_Hide() end)
	return button
end

-- The game's own word for what a press does, Map Pin (MAP_PIN): it places the map pin and focuses it, and never opens the map. One place is a plain button that pins it;
-- several are the dropdown-looking button above, which opens the list of places. Our own Buttons throughout: a Blizzard menu
-- would taint the Gamepad UI (docs/client-notes.md, "Gamepad").
function ns.PinsMixin:MakeMapButton()
	local pins = self
	local button = CreateFrame("Button", nil, self.details, "UIPanelButtonTemplate")
	Mixin(button, ns.NavStopMixin)
	button.navKind = "pin"
	button:SetSize(PANEL_INNER_WIDTH, SOURCE_HEIGHT)
	button:SetText(MAP_PIN)
	button:SetScript("OnClick", function(control)
		if control.single then
			ns.toolkit:Trace(ns.module, "source pressed", "label", control.single.label)
			ns.ShowOnMap(control.single.target)
		end
	end)
	-- A disabled button still shows its tooltip: the sources are the reason it is disabled.
	button:SetMotionScriptsWhileDisabled(true)
	button:SetScript("OnEnter", function(control) pins:ShowTooltip(control) end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	return button
end

-- Opens or closes the floating list to match mapOpen: down from the button like Blizzard's dropdown menus, above it when the
-- screen has no room below (the flip of Blizzard_Menu/Menu.lua FlipPositionIfOffscreen).
function ns.PinsMixin:Update()
	local more = self.mapMore
	local places = more and more:IsShown() and more.places
	if not (self.mapOpen and places and #places > 1) then
		self.mapOpen = false
		if self.placeMenu then self.placeMenu:Hide() end
		self.panel.Nav:Sync()
		return
	end
	self.placeMenu = self.placeMenu or self:MakePlaceMenu()
	local menu = self.placeMenu
	local inset = MenuArt().inset
	local width = more:GetWidth()
	menu:SetSize(width, #places * PLACE_ENTRY_HEIGHT + inset.top + inset.bottom)
	for index, source in ipairs(places) do
		local button = Pooled(self.sourceButtons, index, self.MakeSourceButton, self)
		button.source = source
		button:SetWidth(width - inset.left - inset.right)
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", menu, "TOPLEFT", inset.left, -inset.top - (index - 1) * PLACE_ENTRY_HEIGHT)
		button:SetText(source.label)
		button:Show()
		ns.PinShield(button, source.target)
	end
	for index = #places + 1, #self.sourceButtons do self.sourceButtons[index]:Hide() end
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", more, "BOTTOMLEFT", MENU_OFFSET_X, MENU_OFFSET_Y)
	menu:Show()
	local bottom = menu:GetBottom()
	if bottom and bottom < 0 then
		menu:ClearAllPoints()
		menu:SetPoint("BOTTOMLEFT", more, "TOPLEFT", MENU_OFFSET_X, -MENU_OFFSET_Y)
	end
	self.panel.Nav:Sync()
end

function ns.PinsMixin:Close()
	if not self.mapOpen then return end
	self.mapOpen = false
	self:Update()
end

-- The panel hid: the list would show again with it, with nothing left to close it, and the jumps are cleared by the caller.
function ns.PinsMixin:Dismiss()
	self.mapOpen = false
	if self.placeMenu then self.placeMenu:Hide() end
end

-- Show Map's two buttons sit in the strip under the box, in the details' frame.
function ns.PinsMixin:Adopt(button)
	-- Placed once: a control made ahead may already be the details' child yet have no point, and an unplaced frame draws nothing.
	if button:GetParent() == self.details and button:GetNumPoints() > 0 then return end
	button:SetParent(self.details)
	button:ClearAllPoints()
	button:SetPoint("BOTTOMLEFT", self.panel, "BOTTOMLEFT", FRAME_INSET, BUTTON_BOTTOM) -- the window's action buttons sit at the bottom of their page
end

-- The buttons for what the details show. The sources are the button's tooltip, not lines in the box. With none to pin it stays,
-- disabled, so the tooltip still tells them.
function ns.PinsMixin:Fill(data, recipeInfo)
	self.mapButton = self.mapButton or self:MakeMapButton()
	self.mapMore = self.mapMore or self:MakeMapMore()
	local button, more = self.mapButton, self.mapMore
	self:Adopt(button)
	self:Adopt(more)
	local several = #data.places > 1
	button:SetShown(not several)
	button.canPin = #data.places > 0
	button:SetEnabled(button.canPin and not self.combat)
	button.sources = data.sources
	button.recipeInfo = recipeInfo
	button.single = #data.places == 1 and data.places[1] or false
	ns.PinShield(button, button:IsShown() and button.single and button.single.target or nil)
	more:SetShown(several)
	more:SetEnabled(not self.combat)
	more.sources = data.sources
	more.places = data.places

	self:Update() -- the list floats: it never takes height from the details
	ns.toolkit:Trace(ns.module, "map controls", "sources", #data.sources, "places", #data.places, "button_shown", button:IsShown(),
		"button_visible", button:IsVisible(), "more_shown", more:IsShown(), "detail_visible", self.details:IsVisible(),
		"top", button:GetTop(), "bottom", button:GetBottom(), "alpha", button:GetEffectiveAlpha(),
		"more_visible", more:IsVisible(), "more_left", more:GetLeft(), "more_top", more:GetTop(), "more_width", more:GetWidth(),
		"more_height", more:GetHeight(), "more_alpha", more:GetEffectiveAlpha(), "more_level", more:GetFrameLevel(),
		"button_level", button:GetFrameLevel(), "more_atlas", more.Background:GetAtlas(),
		"more_text_shown", more:GetFontString() and more:GetFontString():IsShown())
end

-- Combat starts: Map Pin opens the map only through its secure button, which cannot be placed then, so both are off until it ends.
-- Answers whether one that shows was refused, for the line said once.
function ns.PinsMixin:Lock()
	self.combat = true
	if self.mapButton then self.mapButton:Disable() end
	if self.mapMore then self.mapMore:Disable() end
	return (self.mapButton and self.mapButton:IsVisible() and self.mapButton.canPin) or (self.mapMore and self.mapMore:IsVisible())
end

function ns.PinsMixin:Unlock()
	self.combat = false
	if self.mapButton then self.mapButton:SetEnabled(self.mapButton.canPin) end
	if self.mapMore then self.mapMore:Enable() end
end

-- The recipe's details, drawn as the window's recipe pane is, in a box of fixed size under the list (Panel:ShowDetails).
ns.DetailsMixin = {}

-- Made on the frame the panel makes for them, once the panel exists.
function ns.DetailsMixin:Init(parent)
	self.panel = parent
	self.signature = false -- what the details show, so an unchanged draw writes nothing; false when nothing is
	self.recipeID, self.itemID, self.backgroundInfo, self.cropHooked = false, false, false, false
	self.reagentRows = {}
	self.itemWait = {} -- reagents whose data is awaited, one wait each
	self.redrawQueued = false
	self.CropHook = function() self:CropBackground() end
	self.RedrawNow = function()
		self.redrawQueued = false
		self.signature = false
		if self.panel.selected then self.panel:ShowDetails() end
	end
	-- The details' frames are made one a frame, out of combat, once the panel exists: the first draw of a session made them in its own
	-- frame (docs/client-notes.md, "Frame pool"). A pause in combat ends with PLAYER_REGEN_ENABLED, which asks again.
	self.Resume = ns.toolkit:Coalesce(ns.module, function()
		if InCombatLockdown() then return end
		if self:MakeAhead() then self.Resume() end
	end, nil, "details ahead")

	self.Background = self:CreateTexture(nil, "BACKGROUND")
	self.Background:SetAllPoints()
	self.Border = self:CreateTexture(nil, "BORDER")
	self.Border:SetAtlas(FORM_BORDER_ATLAS)
	self.Border:SetAllPoints()
	self.Border:SetTextureSliceMargins(FORM_SLICE, FORM_SLICE, FORM_SLICE, FORM_SLICE)
	self.Border:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
	-- The made item as the window's recipe pane shows it (its output icon and brown ring), placed where the portrait's ring would hang so
	-- it hangs off the pane's frame line. The ring is 68 px around the 47 px button and drawn about 58 across.
	local output = CreateFrame("Button", nil, self, "ProfessionsOutputButtonTemplate")
	self.Output = output
	output:SetPoint("TOPLEFT", self, "TOPLEFT", OUTPUT_LEFT, RING_RISE - OUTPUT_RING_INSET)
	output:SetFrameLevel(ICON_LEVEL)
	-- A dark disc behind the round icon, inside its ring, so the list above never shows through the ring's open middle; the
	-- window's own icon sits on its pane. The circle is the mask Blizzard gives the icon (ItemButtonTemplate.xml:32).
	local backing = output:CreateTexture(nil, "BACKGROUND")
	backing:SetColorTexture(0, 0, 0, 1)
	backing:SetPoint("CENTER")
	backing:SetSize(OUTPUT_BACKING_SIZE, OUTPUT_BACKING_SIZE)
	local disc = output:CreateMaskTexture()
	disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	disc:SetAllPoints(backing)
	backing:AddMaskTexture(disc)
	output:SetScript("OnEnter", function(button)
		-- The d-pad reaching the made item brings its name back into view; a mouse resting on it leaves the scroll alone.
		if ns.toolkit.IsGamepadUI() then self.scroll:SetVerticalScroll(0) end
		ns.OwnTooltip(button)
		if self.itemID then GameTooltip:SetItemByID(self.itemID) else GameTooltip:SetSpellByID(self.recipeID) end
		GameTooltip:Show()
	end)
	output:SetScript("OnLeave", GameTooltip_Hide)
	-- One scroll for the rest of the box: it clips, so the hanging icon stays on the box itself, as the window's portrait stays put.
	self.scroll, self.child = ns.CreateSlimScroll(self, function(frame, barShown)
		frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(DETAIL_SCROLL_RIGHT + (barShown and SCROLLBAR_WIDTH or 0)), DETAIL_BOTTOM)
	end)
	self.scroll:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -DETAIL_SCROLL_TOP)
	local content = self.child
	local textWidth = math.min(OUTPUT_TEXT_MAX, PANEL_INNER_WIDTH - NAME_LEFT - FRAME_INSET - SCROLLBAR_WIDTH)
	self.Name = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightMed2")
	self.Name:SetPoint("TOPLEFT", content, "TOPLEFT", NAME_LEFT, -(NAME_TOP - DETAIL_SCROLL_TOP))
	self.Name:SetWidth(textWidth)
	self.Name:SetJustifyH("LEFT")
	self.Name:SetJustifyV("TOP")
	self.Sub = content:CreateFontString(nil, "ARTWORK", "GameFontNormal") -- the pane's own requirement line font, measured
	self.Sub:SetPoint("TOPLEFT", self.Name, "BOTTOMLEFT", 0, -OUTPUT_SUB_GAP)
	self.Sub:SetWidth(textWidth)
	self.Sub:SetJustifyH("LEFT")
	self.ReagentsLabel = content:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	self.ReagentsLabel:SetText(PROFESSIONS_REAGENT_CONTAINER_LABEL)
	self.ReagentsLabel:SetHeight(REAGENTS_LABEL_HEIGHT)
	self.ReagentsLabel:SetJustifyH("LEFT")
	self.ReagentsLabel:SetPoint("TOPLEFT", content, "TOPLEFT", REAGENTS_LEFT, -(REAGENTS_TOP - DETAIL_SCROLL_TOP))
	Mixin(output, ns.NavStopMixin)
	output.navKind = "made"
	--@debug@
	self.panel.Nav:WatchMadeItem(output)
	--@end-debug@
	self.Pins = CreateAndInitFromMixin(ns.PinsMixin, self)
end

-- The details bar sits in the box as the list's sits in the list: the box's right column, as far inside the box's frame line as
-- the list's stands inside its edge, alike at top and bottom.
function ns.DetailsMixin:PlaceBar()
	local inset = LINE_IN_TOP + LIST_BOTTOM_INSET
	self.scroll.ScrollBar:ClearAllPoints()
	self.scroll.ScrollBar:SetPoint("TOPLEFT", self, "TOPRIGHT", -SCROLLBAR_WIDTH, -inset)
	self.scroll.ScrollBar:SetPoint("BOTTOMLEFT", self, "BOTTOMRIGHT", -SCROLLBAR_WIDTH, inset)
end

-- The next draw writes everything again, whatever it holds.
function ns.DetailsMixin:Invalidate()
	self.signature = false
end

-- The details drawn again, however many items arrive in a frame.
function ns.DetailsMixin:Redraw()
	if self.redrawQueued then return end
	self.redrawQueued = true
	RunNextFrame(self.RedrawNow)
end

function ns.DetailsMixin:MakeReagentRow()
	local button = CreateFrame("ItemButton", nil, self.child, "ProfessionsButtonTemplate")
	Mixin(button, ns.NavStopMixin)
	button.navKind = "reagent"
	button:SetScript("OnEnter", function(control)
		ns.ScrollIntoView(control, self.scroll) -- a reagent the d-pad reaches is scrolled into view, as a list row is
		ns.OwnTooltip(control)
		GameTooltip:SetItemByID(control.itemID)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	-- On the button, so the pair moves to the details together when a pooled one is adopted.
	button.Text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlight_NoShadow")
	button.Text:SetPoint("LEFT", button, "RIGHT", REAGENT_TEXT_GAP, 0)
	button.Text:SetSize(REAGENT_NAME_WIDTH, REAGENT_NAME_HEIGHT) -- Blizzard's slot name box, so long names wrap as the pane's do
	button.Text:SetJustifyH("LEFT")
	return button
end

-- A handful of reagent rows are made ahead (Resume); a recipe with more makes the rest. A frame made waits hidden for the details.
function ns.DetailsMixin:MakeAhead()
	local pins, frame = self.Pins
	if #self.reagentRows < DETAIL_ROWS_AHEAD then
		frame = self:MakeReagentRow()
		self.reagentRows[#self.reagentRows + 1] = frame
	elseif not pins.mapButton then
		frame = pins:MakeMapButton()
		pins.mapButton = frame
	elseif not pins.mapMore then
		frame = pins:MakeMapMore()
		pins.mapMore = frame
	else
		return false
	end
	frame:Hide() -- the details show it when a recipe needs it
	return true
end

-- What the details show: the made item, the basic reagents with what the character holds, and every source (those with a place
-- first, the player's zone first among them).
function ns.DetailsMixin:Data(recipeInfo, profession)
	local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeInfo.recipeID, false)
	local data = { schematic = schematic, reagents = {}, plain = {}, places = {}, sources = {} }
	local targets, rowOf = {}, {}
	for _, row in ipairs(ns.SourceRows(recipeInfo)) do
		if row.target then
			targets[#targets + 1] = row.target
			rowOf[row.target] = row
		else
			data.plain[#data.plain + 1] = row
		end
	end
	ns.SortTargets(targets) -- the player's zone first
	for _, target in ipairs(targets) do data.places[#data.places + 1] = rowOf[target] end
	for _, list in ipairs({ data.places, data.plain }) do
		for _, source in ipairs(list) do data.sources[#data.sources + 1] = source end
	end
	local parts = { recipeInfo.recipeID }
	for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
		local reagent = slot.reagentType == Enum.CraftingReagentType.Basic and slot.reagents[1]
		if reagent and reagent.itemID then
			local entry = { itemID = reagent.itemID, need = slot.quantityRequired, have = C_Item.GetItemCount(reagent.itemID, true) }
			entry.name = C_Item.GetItemNameByID(reagent.itemID)
			-- The client answers only for items it has loaded, and loads one only when asked. The game's own wait for an item's data
			-- (ItemMixin), once per item however often the details draw; the answer redraws the details in one frame's work.
			if not entry.name and not self.itemWait[reagent.itemID] then
				local waitingID = reagent.itemID
				self.itemWait[waitingID] = true
				Item:CreateFromItemID(waitingID):ContinueOnItemLoad(function()
					self.itemWait[waitingID] = nil
					self:Redraw()
				end)
			end
			data.reagents[#data.reagents + 1] = entry
			parts[#parts + 1] = ("%d:%d:%d:%s"):format(entry.itemID, entry.have, entry.need, entry.name or "")
		end
	end
	for _, source in ipairs(data.plain) do parts[#parts + 1] = source.label .. "-" end
	for _, source in ipairs(data.places) do parts[#parts + 1] = source.label .. "+" end
	parts[#parts + 1] = ":" .. (profession.skillLevel or 0)
	return data, table.concat(parts, ",")
end


-- What the box shows with no recipe, and between recipes: the schematic background of the profession, as the window's pane has it
-- before a pick.

-- The art keeps the scale the window's pane gives it, cut to our shorter box from its bottom right, where its picture sits.
function ns.DetailsMixin:CropBackground()
	local info = self.backgroundInfo
	local pane = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
	pane = type(pane) == "table" and pane.GetWidth and pane
	local paneWidth, paneHeight = pane and pane:GetWidth() or 0, pane and pane:GetHeight() or 0
	if not info or paneWidth <= 0 or paneHeight <= 0 then return end
	local shareX = math.min(self:GetWidth() / paneWidth, 1)
	local shareY = math.min(self:GetHeight() / paneHeight, 1)
	local du, dv = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
	self.Background:SetTexture(info.file)
	self.Background:SetTexCoord(info.rightTexCoord - du * shareX, info.rightTexCoord, info.bottomTexCoord - dv * shareY, info.bottomTexCoord)
	ns.toolkit:Trace(ns.module, "details art", "share_x", shareX, "share_y", shareY, "pane_width", paneWidth, "pane_height", paneHeight)
end

function ns.DetailsMixin:SetBackground(profession)
	local atlas = profession and Professions.GetProfessionBackgroundAtlas(profession)
	self.Background:SetAtlas(atlas or "Professions-background-summarylist", TextureKitConstants.IgnoreAtlasSize)
	self.backgroundInfo = atlas and C_Texture.GetAtlasInfo(atlas) or false
	if not self.cropHooked then
		self.cropHooked = true
		self:HookScript("OnSizeChanged", self.CropHook)
	end
	self:CropBackground()
end

function ns.DetailsMixin:ShowEmpty(profession)
	self.recipeID, self.itemID = false, false
	for _, part in ipairs({ self.Output, self.Name, self.Sub, self.ReagentsLabel, self.scroll }) do part:Hide() end
	for _, button in ipairs(self.reagentRows) do
		button:Hide()
		button.Text:Hide()
	end
	-- Like the window's Create button, the Map Pin button is not there until a recipe is picked (Blizzard_ProfessionsCrafting.lua:812).
	local pins = self.Pins
	if pins.mapButton then pins.mapButton:Hide() end
	if pins.mapMore then pins.mapMore:Hide() end
	self:SetBackground(profession)
	pins:Close()
	self.panel.Nav:Sync()
end

-- Draws the recipe in the details; the box itself never changes size. No recipe closes them.
function ns.DetailsMixin:Fill(recipe, profession)
	if not recipe then
		if self.signature ~= "" then
			self.signature = ""
			self:ShowEmpty(profession)
		end
		return
	end
	--@debug@
	local part = debugprofilestop()
	--@end-debug@
	local data, signature = self:Data(recipe, profession)
	--@debug@
	ns.PerfMs("details data", debugprofilestop() - part)
	--@end-debug@
	if signature == self.signature then return end
	--@debug@
	part = debugprofilestop()
	--@end-debug@
	self.signature = signature
	local schematic = data.schematic
	local itemID = schematic and schematic.outputItemID
	local changedRecipe = self.recipeID ~= recipe.recipeID
	self.itemID = itemID or false
	self.recipeID = recipe.recipeID
	Professions.SetupOutputIconCommon(self.Output, schematic and schematic.quantityMin or 1, schematic and schematic.quantityMax or 1,
		recipe.icon, itemID, itemID and C_Item.GetItemQualityByID(itemID) or 1)
	self.Name:SetText(recipe.name)
	local skill = recipe.requiredSkill
	self.Sub:SetShown(skill ~= nil)
	if skill then
		-- Colored as an item tooltip colors its requirement line: red while the skill is short (docs/client-notes.md, "Panel").
		local color = (profession.skillLevel or 0) >= skill and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR
		self.Sub:SetText(color:WrapTextInColorCode(ITEM_MIN_SKILL:format(profession.professionName, skill)))
	end
	self.Output:Show()
	self.Name:Show()
	self:SetBackground(profession) -- the window's own schematic background (Blizzard_ProfessionsCrafting.lua:1032)

	self.ReagentsLabel:SetShown(#data.reagents > 0)
	self.scroll:Show()
	if changedRecipe then self.scroll:SetVerticalScroll(0) end -- a new recipe opens at its name
	--@debug@
	ns.PerfMs("details header", debugprofilestop() - part)
	part = debugprofilestop()
	--@end-debug@
	local reagentRows = self.reagentRows
	local y = REAGENTS_VIEW_TOP - DETAIL_SCROLL_TOP -- within the scroll child, under the header and label
	for index, entry in ipairs(data.reagents) do
		local button = Pooled(reagentRows, index, self.MakeReagentRow, self)
		if button:GetParent() ~= self.child then button:SetParent(self.child) end
		button.itemID = entry.itemID
		button:SetPoint("TOPLEFT", self.child, "TOPLEFT", REAGENT_LEFT, -y)
		button.Icon:SetTexture(C_Item.GetItemIconByID(entry.itemID))
		local quality = C_Item.GetItemQualityByID(entry.itemID)
		if quality then button:SetSlotQuality(quality) else button.IconBorder:Hide() end
		local color = entry.have >= entry.need and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR
		button.Text:SetText(color:WrapTextInColorCode(("%s %s"):format(TRADESKILL_REAGENT_COUNT:format(entry.have, entry.need), entry.name or "")))
		button:Show()
		button.Text:Show()
		y = y + REAGENT_PITCH
	end
	for index = #data.reagents + 1, #reagentRows do
		reagentRows[index]:Hide()
		reagentRows[index].Text:Hide()
	end
	-- To the last icon's bottom, or the requirement line's with no reagents.
	self.child:SetHeight(#data.reagents > 0 and y - REAGENT_PITCH + REAGENT_SIZE or HEADER_BOTTOM - DETAIL_SCROLL_TOP)

	--@debug@
	ns.PerfMs("details reagents", debugprofilestop() - part)
	part = debugprofilestop()
	--@end-debug@
	self.Pins:Fill(data, recipe)
	--@debug@
	ns.PerfMs("details map", debugprofilestop() - part)
	--@end-debug@
end

function ns.PanelMixin:SelectRecipe(recipeInfo)
	self.selected = recipeInfo
	if self.profession then self.lastPick[self.profession.professionID] = recipeInfo.recipeID end
	self.Details.Pins:Close()
	ns.toolkit:Trace(ns.module, "recipe selected", "id", recipeInfo.recipeID)
	for _, frame in pairs(self.List.frames) do
		if frame.recipe then frame:SetSelected(frame.recipe.recipeID == recipeInfo.recipeID) end
	end
	self:ShowDetails()
	self.Nav:Sync() -- the details may be unchanged while the row to go back to is not
end

-- A selected recipe that left the list (a filter, a search) is cleared; one still there is the list's current copy of it.
function ns.PanelMixin:ReconcileSelection(found)
	if not self.selected then return end
	local kept
	for _, recipeInfo in ipairs(found) do
		if recipeInfo.recipeID == self.selected.recipeID then kept = recipeInfo break end
	end
	self.selected = kept or false
end

-- The list of a profession just switched to is not ready: nothing of the last profession stays up to be read or chosen.
function ns.PanelMixin:HoldBack(reason)
	local professionID = self.profession.professionID
	if self.built == professionID or self.heldBack == professionID then return end
	self.heldBack = professionID
	local list, bar = self.List, self.DiscoveryBar
	list.scroll:SetAlpha(0) -- shown again when the new list is complete (Reveal)
	bar.shownKey = false
	-- An empty list's words and bar stay until the next list is ready, so going from one empty list to another redraws
	-- nothing (docs/client-notes.md, "Panel").
	if not list.empty:IsShown() then
		list.empty:Hide()
		list.empty.Head:Hide()
		bar.Fill:Hide()
		bar.text:SetText("")
	end
	self:ShowDetails() -- no recipe is chosen yet, so the details close
	ns.toolkit:Trace(ns.module, "profession open", "id", self.profession.professionID, "list", "waiting", "reason", reason)
end

-- The first choice takes the list's place and gives it back once made.
function ns.PanelMixin:ShowChoice(shown)
	if shown == (self.choice and self.choice:IsShown() or false) then return end
	-- The gamepad's cursor on a card loses its button when the choice goes; it is moved once the list is back (Finish).
	local cursor = not shown and SmartNavigation and SmartNavigation.currentButton
	self.cursorLost = false
	if cursor and tContains(self.choice.buttons, cursor) then
		local x, y = cursor:GetCenter()
		local scale = cursor:GetEffectiveScale()
		if x then self.cursorLost = { x = x * scale, y = y * scale } end
	end
	self.choice = self.choice or ns.MakeChoice(self, function(level)
		ns.options.sourceLevel = level
		ns.ChoiceMade()
		ns.share:Update()
		ns.SourcesChanged()
	end)
	self.choice:SetShown(shown)
	for _, part in ipairs({ self.List, self.DiscoveryBar, self.Details }) do part:SetShown(not shown) end
	ns.toolkit:Trace(ns.module, "level choice", "shown", shown)
	self.Nav:Sync()
end

-- Runs whenever the window or the data changes, coalesced into one call a frame (Request).
function ns.PanelMixin:Update()
	local frameStart = debugprofilestop() -- the build and refresh steps below spend what this frame has left
	-- Runs while the panel is hidden too: a find, a learned recipe or a search can bring it back.
	if not (self.wanted and self.profession) then return end
	local choosing = ns.ChoiceWaits and ns.ChoiceWaits() or false
	self:ShowChoice(choosing)
	if choosing then
		self:UpdateVisibility()
		-- The client's recipes are read while the choice is up, so the list is there as soon as it is made: the choice changes
		-- whose finds count, not what the client knows (Unlearned.lua, Read).
		ns.GetUnlearnedRecipes(self.profession)
		return
	end
	--@debug@
	local stage = debugprofilestop()
	--@end-debug@
	local list, complete, total = ns.GetListedRecipes(self.profession)
	--@debug@
	ns.PerfMs("panel update list", debugprofilestop() - stage)
	stage = debugprofilestop()
	--@end-debug@
	-- Not ready: the client's list update comes back through the events below. Until then the last profession's rows and count
	-- must not stay on screen to be chosen.
	if not list then
		-- This profession's list already on screen stays up while its recipes are read again (a craft's skill rise clears the
		-- summaries), so a craft never blanks it (docs/client-notes.md, "Panel"). The read's end comes back here, and the same
		-- content then refreshes in place.
		if self.built == self.profession.professionID and self.shownSignature and self.List.scroll.revealed then
			ns.toolkit:Trace(ns.module, "list kept", "id", self.profession.professionID, "reason", "reread")
			return
		end
		self.List.scroll:SetAlpha(0)
		self:HoldBack("list not ready")
		self.shownSignature = false
		return
	end
	-- Names or factions still loading: hold the list back for up to WAIT_SECONDS, then show what there is. The
	-- client's own events end the wait early, so the list is drawn once rather than shown and redrawn.
	if not complete then
		self.waitUntil = self.waitUntil or (GetTime() + WAIT_SECONDS)
		local left = self.waitUntil - GetTime()
		if left > 0 then
			self:HoldBack("names still loading")
			if not self.waitQueued then
				self.waitQueued = true
				C_Timer.After(left, self.RunWaited)
			end
			return
		end
	end
	local found, search = self.List:CollectRecipes(list)
	-- A list that is ready shows, empty or not, and an empty one says why: a panel that goes away with nothing found yet reads
	-- as broken (docs/client-notes.md, "Panel").
	self.nothingFound = #list == 0
	self.bare = false
	self:UpdateVisibility()
	if not self:IsShown() then return end -- another window holds the center
	self.List:PlaceList()
	self.DiscoveryBar:UpdateDiscovery(#list, total)
	self:ReconcileSelection(found)
	local newItems, signature, rowCount, headingCount, height = self.List:LayOut(found, search)
	--@debug@
	ns.PerfMs("panel update layout", debugprofilestop() - stage)
	stage = debugprofilestop()
	--@end-debug@
	-- A recipe is always chosen while the list has one, as the window opens on one: the last one chosen in this profession,
	-- else the first in the list. The details then never open or close under the cursor.
	if not self.selected then
		local first, last
		for _, item in ipairs(newItems) do
			if item.recipe then
				first = first or item.recipe
				if item.recipe.recipeID == self.lastPick[self.profession.professionID] then last = item.recipe end
			end
		end
		self.selected = last or first or false
	end
	self:ShowDetails()
	--@debug@
	ns.PerfMs("panel update details", debugprofilestop() - stage)
	--@end-debug@
	local area = self.List
	area.items = newItems
	if signature == self.shownSignature then
		-- Same content: the frames stay where they are, refreshed in place, and any the view lacks are placed.
		area:Refresh()
		area:Fill(frameStart)
		return
	end
	self.shownSignature = signature
	self.Nav:Clear() -- the frames go back to the pools; the fill sets the jumps again
	self.Nav:ForgetFocus()
	local sameProfession = self.built == self.profession.professionID
	if not sameProfession then
		self.built = self.profession.professionID
		self.heldBack = false
	end
	area:Rebuild(frameStart, rowCount, headingCount, height, sameProfession)
end
--@debug@
-- The whole redraw in one frame: the list read, the unlearned recipes, the signature and the start of the build.
do
	local redraw = ns.PanelMixin.Update
	ns.PanelMixin.Update = function(self)
		local started = debugprofilestop()
		redraw(self)
		ns.Perf("panel update", started)
	end
end
--@end-debug@

-- Another window beside Professions takes the center slot, or one before it (the world map) pushes Professions out of the left
-- slot; either way the panel steps aside until Blizzard lays its windows out again (kit decision 0077). The Gamepad UI shows one
-- window at a time, so this never triggers there.
function ns.PanelMixin:UpdateVisibility()
	local left, center = GetUIPanel("left"), GetUIPanel("center")
	local covered = (center and center ~= ProfessionsFrame) or (left and left ~= ProfessionsFrame)
	self:SetShown(self.wanted and not covered and (not self.bare or (ns.ChoiceWaits ~= nil and ns.ChoiceWaits())))
end

-- Run by the panel's own OnHide.
function ns.PanelMixin:Hidden()
	self.Nav:CursorGone()
	self.cursorLost = false -- the cursor follows a pick only while the panel stays up
	self.Details.Pins:Dismiss() -- the list would show again with the panel, with nothing left to close it
	--@debug@
	local started = debugprofilestop()
	--@end-debug@
	self.Nav:Clear()
	--@debug@
	ns.Perf("panel hidden", started)
	--@end-debug@
end

function ns.PanelMixin:RequestAndNav()
	self.Request()
	self.Nav:Sync() -- hiding cleared the jumps; an unchanged list and details would not set them again
end

function ns.PanelMixin:Shown()
	self:SetHeight(ProfessionsFrame:GetHeight())
	self.List.placedKey = false -- the window may have changed size
	self.DiscoveryBar.shownKey = false
	self:RequestAndNav()
	self.Nav:Glow("panel shown")
end

-- Made under the window, so it shows and hides with it and the Gamepad UI treats it as part of it. The window itself is a
-- PortraitFrameTemplate (Blizzard_ProfessionsFrameBase.xml:5), so the panel has the same border and title strip.
function ns.PanelMixin:Init()
	local window = ProfessionsFrame
	self.Nav = CreateAndInitFromMixin(ns.NavigationMixin, self)
	-- Read by every part and set by the panel, never copied: all exist from the making, false where they hold nothing.
	self.selected = false -- the recipe whose details show: set by a tap, kept until another is tapped, the profession changes or it leaves the list
	self.profession = false -- the open profession's info, as the window's page last gave it
	self.built = false -- the profession whose list was last built
	self.choice = false -- the first choice's cards, made when first shown
	self.cursorLost, self.nothingFound, self.saidUnderFire = false, false, false
	self.wanted = false -- a character's own crafting page is open
	-- No list has been read yet for the page that is up, so the panel waits: opening never shows it half-made. An empty list
	-- still shows, and says why it is empty (docs/client-notes.md, "Panel").
	self.bare = true
	self.waitUntil = false -- when the wait for the client's data ends, for the open profession
	self.waitQueued = false
	self.heldBack = false -- the profession whose first draw is held back while its list is not ready (HoldBack)
	self.shownSignature = false
	self.lastPick = {} -- the last recipe chosen in each profession this session, brought back when the window opens on it again
	-- Handed to something that calls with no self: the coalesced request and the wait's timer.
	self.Request = ns.toolkit:Coalesce(ns.module, function() self:Update() end, nil, "panel update")
	self.RunWaited = function()
		self.waitQueued = false
		self.Request()
	end
	self:SetWidth(PANEL_WIDTH)
	self:SetPoint("TOPLEFT", window.ProfessionsOverviewTab, "TOPRIGHT", PANEL_GAP, TAB_TOP_OFFSET)
	self:Hide()
	-- The panel follows the Professions window and never closes on its own.
	self.CloseButton:Hide()
	self:SetTitleOffsets(nil, -FRAME_INSET)
	-- The name and, dim like a model number, the version; a working build has no version to show. The template's
	-- title is one string, so the version is a color escape in it rather than a second font string.
	local version = C_AddOns.GetAddOnMetadata(addonName, "Version")
	-- A Deck copy's version is "<short>[+]@SS <full> <UTC>"; the title shows the first word, the log all of it. Only the
	-- packager's unfilled token, which starts with "@", is a checkout with no version.
	version = version and not version:find("^@") and version:match("^%S+") or L["dev"]
	self:SetTitle(ns.module.title .. " " .. DISABLED_FONT_COLOR:WrapTextInColorCode(version))
	-- One place for the icon: the TOC's IconTexture, which the addon list shows too.
	self:SetPortraitToAsset(C_AddOns.GetAddOnMetadata(addonName, "IconTexture"))

	-- The window's own page art under everything: its background, no top streaks, and the left share of the page atlas that
	-- holds the title band and the list's dark ground (docs/client-notes.md, "Panel").
	if SetTextureWithAddressModeOptions then SetTextureWithAddressModeOptions(self.Bg, WINDOW_BACKGROUND) end
	self.TopTileStreaks:Hide()
	local page = self:CreateTexture(nil, "BACKGROUND", nil, -3)
	local pageInfo = C_Texture.GetAtlasInfo(PAGE_ATLAS)
	if pageInfo then
		local share = (PANEL_WIDTH - PAGE_LEFT - PAGE_RIGHT_GAP) / PAGE_WIDTH
		page:SetTexture(pageInfo.file)
		page:SetTexCoord(pageInfo.leftTexCoord, pageInfo.leftTexCoord + (pageInfo.rightTexCoord - pageInfo.leftTexCoord) * share,
			pageInfo.topTexCoord, pageInfo.bottomTexCoord)
		page:SetPoint("TOPLEFT", self, "TOPLEFT", PAGE_LEFT, -PAGE_TOP)
		page:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -PAGE_RIGHT_GAP, PAGE_BOTTOM_GAP)
	end

	-- The list area as the window's recipe list draws it under Camelot: the summary list atlas, no border (Blizzard_ProfessionsRecipeList.xml:10).
	local listArea = CreateFrame("Frame", nil, self)
	Mixin(listArea, ns.ListMixin)
	self.List = listArea
	listArea.Clip = CreateFrame("Frame", nil, listArea)
	listArea.Clip:SetClipsChildren(true)
	listArea.Clip:SetAllPoints()
	listArea.Clip:SetFrameLevel(listArea:GetFrameLevel()) -- under the list's rows, which sit a level above
	listArea.BackgroundFrame = CreateFrame("Frame", nil, listArea.Clip)
	listArea.BackgroundFrame:SetPoint("TOPLEFT")
	listArea.BackgroundFrame:SetPoint("TOPRIGHT")
	listArea.BackgroundFrame:SetHeight(1)
	listArea.Background = listArea.BackgroundFrame:CreateTexture(nil, "BACKGROUND")
	listArea.Background:SetAtlas("Professions-background-summarylist")
	listArea.Background:SetAllPoints()
	listArea:SetPoint("TOPLEFT", self, "TOPLEFT", FRAME_INSET, -LIST_TOP_DEFAULT)
	listArea:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -FRAME_INSET, FRAME_INSET)

	-- The window's skill bar art (Professions-skillbar-bg and -frame, placed as Blizzard_ProfessionsRankBar.xml does), sliced past its
	-- 3 px clipped corners (measured on the Deck) to keep its edges at our width; the fill is the reputation bar's still green,
	-- since the template's fills are each profession's own animated art and its code recolors them.
	local rankBar = CreateFrame("Frame", nil, self)
	Mixin(rankBar, ns.DiscoveryBarMixin)
	self.DiscoveryBar = rankBar
	rankBar.panel, rankBar.shownKey = self, false -- the key of what the bar last showed
	rankBar:SetSize(BAR_WIDTH, RANK_BAR_HEIGHT)
	-- Each art is three pieces cut from its atlas by texture coordinates: both ends at their own size, the even middle stretched.
	-- The engine's slice margins clipped the ends here, so the cut is ours and in the atlas's own pixels.
	for key, atlas in pairs({ Background = "Professions-skillbar-bg", Border = "Professions-skillbar-frame" }) do
		local info = C_Texture.GetAtlasInfo(atlas)
		local holder = CreateFrame("Frame", nil, rankBar)
		holder:SetPoint("TOPLEFT")
		holder:SetSize(BAR_WIDTH, info and info.height or RANK_BAR_HEIGHT)
		holder:SetFrameLevel(rankBar:GetFrameLevel() + (key == "Background" and 0 or 2))
		if info then
			local layer = key == "Background" and "BACKGROUND" or "OVERLAY"
			local span = info.rightTexCoord - info.leftTexCoord
			local capShare = BAR_CAP / info.width
			local pieces = {
				{ "LEFT", info.leftTexCoord, info.leftTexCoord + span * capShare, BAR_CAP },
				{ "MIDDLE", info.leftTexCoord + span * capShare, info.rightTexCoord - span * capShare },
				{ "RIGHT", info.rightTexCoord - span * capShare, info.rightTexCoord, BAR_CAP },
			}
			local previous
			for _, piece in ipairs(pieces) do
				local texture = holder:CreateTexture(nil, layer)
				texture:SetTexture(info.file)
				texture:SetTexCoord(piece[2], piece[3], info.topTexCoord, info.bottomTexCoord)
				texture:SetPoint("TOP")
				texture:SetPoint("BOTTOM")
				if piece[1] == "LEFT" then
					texture:SetPoint("LEFT")
					texture:SetWidth(piece[4])
				elseif piece[1] == "RIGHT" then
					texture:SetPoint("RIGHT")
					texture:SetWidth(piece[4])
					previous:SetPoint("RIGHT", texture, "LEFT")
				else
					texture:SetPoint("LEFT", previous, "RIGHT")
				end
				previous = texture
			end
		end
		rankBar[key] = holder
	end
	-- The fill sits where the template's does: 5 in, 3 down, 12 narrower than the bar (Blizzard_ProfessionsRankBar.xml).
	-- Background under the fill, the frame over it and the text over all, by frame level, as the template's sublevels order them.
	local fillLayer = CreateFrame("Frame", nil, rankBar)
	fillLayer:SetAllPoints()
	fillLayer:SetFrameLevel(rankBar:GetFrameLevel() + 1)
	local textLayer = CreateFrame("Frame", nil, rankBar)
	textLayer:SetAllPoints()
	textLayer:SetFrameLevel(rankBar:GetFrameLevel() + 3)
	-- The fill spans the bar under the skill bar's own mask, set as the template sets it (Blizzard_ProfessionsRankBar.xml: Fill and
	-- Mask, at its atlas size, LEFT of the fill plus 1, clamped to black past its edges); the mask's width is the share shown.
	rankBar.Fill = fillLayer:CreateTexture(nil, "ARTWORK")
	rankBar.Fill:SetAtlas("UI-HUD-ExperienceBar-Fill-Reputation-Faction-Green") -- the reputation bar's Friendly fill (ReputationBar.lua)
	rankBar.Fill:SetPoint("TOPLEFT", BAR_FILL_LEFT, -BAR_FILL_TOP)
	rankBar.Fill:SetSize(BAR_WIDTH - BAR_FILL_INSET, RANK_BAR_HEIGHT)
	rankBar.Mask = fillLayer:CreateMaskTexture()
	local maskInfo = C_Texture.GetAtlasInfo("Professions-skillbar-mask")
	if maskInfo then
		rankBar.Mask:SetTexture(maskInfo.file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		rankBar.Mask:SetTexCoord(maskInfo.leftTexCoord, maskInfo.rightTexCoord, maskInfo.topTexCoord, maskInfo.bottomTexCoord)
		rankBar.Mask:SetHeight(maskInfo.height)
	end
	rankBar.Mask:SetPoint("LEFT", rankBar.Fill, "LEFT", 1, 0)
	rankBar.Fill:AddMaskTexture(rankBar.Mask)
	rankBar.text = textLayer:CreateFontString(nil, "OVERLAY", "Number12FontOutline") -- the skill bar's own font
	rankBar.text:SetPoint("CENTER", 0, -BAR_FILL_TOP)
	rankBar:SetPoint("CENTER", self, "TOP", 0, -(CONTENT_TOP + RANK_BAR_HEIGHT / 2))
	rankBar:EnableMouse(true)
	rankBar:SetScript("OnEnter", rankBar.OnEnter)
	rankBar:SetScript("OnLeave", GameTooltip_Hide)

	-- The recipe's details, drawn as the window's recipe pane is, in a box of fixed size under the list (PlaceList, Panel:ShowDetails).
	local detail = CreateFrame("Frame", nil, self)
	Mixin(detail, ns.DetailsMixin)
	detail:Init(self)
	self.Details = detail
	listArea:Init(self)

	self:HookScript("OnHide", self.Hidden)
	self:SetScript("OnShow", self.Shown)
end

-- Open Map With Pin changed: the secure buttons are placed or taken away with the details' next draw.
function ns.RedrawDetail()
	if panel then panel.Details:Redraw() end
end

-- However many times the window rebuilds its page in a frame, the panel asks once, on the next. The events, the hooks and the other
-- files reach it here, and before the panel is made there is nothing to ask.
local function Request()
	if panel then panel.Request() end
end

-- A find, a change of the data level, or the end of the sliced read of the unlearned recipes (Unlearned.lua) asks for a draw here.
function ns.RequestPanel()
	Request()
end

local function UpdateVisibility()
	if panel then panel:UpdateVisibility() end
end

-- Read-only post-hook: the window's own crafting page tells which profession is open. It runs once per
-- rebuild of the page, and several times when the window opens, so it only asks for one rebuild of ours.
local function OnInit(_, info)
	if not panel then
		panel = CreateFrame("Frame", nil, ProfessionsFrame, "PortraitFrameTemplate")
		ns.panel = panel
		Mixin(panel, ns.PanelMixin)
		panel:Init()
		panel.Details:PlaceBar()
		panel.Details.Resume()
	end
	local changed = not (panel.profession and panel.profession.professionID == info.professionID)
	panel.profession = info
	if changed then
		panel.waitUntil = false
		-- The details stay up until the new list picks its recipe or holds the panel back (HoldBack), so they do not close and reopen.
		panel.selected = false
		panel.Details:Invalidate()
		panel.cursorLost = false
		ns.toolkit:Trace(ns.module, "profession changed", "id", info.professionID, "details", "kept")
	end
	-- Only this character's own professions have recipes to learn, and only while their page is the one up: the window also
	-- runs Init with the overview showing (docs/client-notes.md, "Panel").
	panel.wanted = ProfessionsFrame.CraftingPage:IsShown() and Professions.InLocalCraftingMode()
	panel:UpdateVisibility()
	panel.Request()
end

-- The events that change what the window lists: its own list update (also sent by a filter change), the data
-- source switching, and learning or a skill change (docs/client-notes.md, "Panel").
ns.toolkit:EventFrame(ns.module, {
	-- Our jumps are refused in combat and block the d-pad there; this event comes just before the lockdown, while they can
	-- still be cleared (SmartNavigation.lua, the override handling in Navigate). They are set again after combat.
	PLAYER_REGEN_DISABLED = function()
		local pins = panel and panel.Details.Pins
		if pins then pins:Close() end -- its key handler calls a function the client restricts in combat
		ns.HidePinShields()
		if panel then panel.Nav:CombatStarted() end
		-- Map Pin opens the map only through its secure button, which cannot be placed in combat: off until it ends, said once.
		local refused = pins and pins:Lock()
		if refused and not panel.saidUnderFire and ns.options.announceNewFinds then
			panel.saidUnderFire = true
			ns.toolkit:Say(ns.module, ns.voice.underFire)
		end
	end,
	PLAYER_REGEN_ENABLED = function()
		if panel then panel.Details.Pins:Unlock() end
		ns.RestorePinShields()
		if panel then panel.Nav:CombatEnded() end
		local list = panel and panel.List
		if list and list.finished then list:Warm() end
		if panel then panel.Details.Resume() end
		if list and (list.wantCursor or list.orphan) then list:Fill() end -- a cursor kept through a rebuild in combat goes to its item now
	end,
	-- The next draw reads the bank's counts again; a bank change alone asks for no redraw.
	PLAYERBANKSLOTS_CHANGED = function()
		if panel then panel.List:ForgetCounts() end
	end,
	-- Bags change the counts; the same content refreshes rows in place.
	BAG_UPDATE_DELAYED = function()
		if panel then panel.List:ForgetCounts() end
		Request()
	end,
	NEW_RECIPE_LEARNED = Request,
	SKILL_LINES_CHANGED = Request,
	TRADE_SKILL_LIST_UPDATE = Request,
	-- The craft prompt has no button context (docs/client-notes.md, "Focus glow"): note a craft that starts with the cursor in our panel.
	TRADE_SKILL_CRAFT_BEGIN = function()
		if panel then panel.Nav:CraftStarted() end
	end,
	TRADE_SKILL_DATA_SOURCE_CHANGED = Request,
})

hooksecurefunc("UpdateUIPanelPositions", UpdateVisibility)

EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
	local page = ProfessionsFrame.CraftingPage
	hooksecurefunc(page, "Init", OnInit)
	local glow = ProfessionsFrame.FrameGlow
	if type(glow) == "table" then
		glow:HookScript("OnShow", function() if panel then panel.Nav:Glow("OnShow") end end)
		glow:HookScript("OnHide", function() if panel then panel.Nav:Glow("OnHide") end end)
	end
	-- The window's search box drives the same filter the list uses.
	page.RecipeList.SearchBox:HookScript("OnTextChanged", Request)
	-- The overview page has no profession to list.
	page:HookScript("OnHide", function()
		if not panel then return end
		panel.wanted = false
		panel:UpdateVisibility()
	end)
	-- Tabs switched quickly can hide the page after its Init ran for the profession now open, and show it again with no Init:
	-- the page showing asks again, so the panel never stays off beside a page that is up (docs/client-notes.md, "Panel").
	page:HookScript("OnShow", function()
		if not (panel and panel.profession) then return end
		panel.wanted = Professions.InLocalCraftingMode() -- the page is up: this is its OnShow
		panel:UpdateVisibility()
		panel.Request()
	end)
end)

--@debug@
-- The layout command measures our frames beside Blizzard's (Troubleshooting.lua, docs/development.md "Working build").
function ns.DevPanelParts()
	local detail = panel and panel.Details
	local pins = detail and detail.Pins
	local area = panel and panel.List
	local frames = area and area.frames or {}
	local order, rows, headings = {}, {}, {}
	for index in pairs(frames) do order[#order + 1] = index end
	table.sort(order)
	for _, index in ipairs(order) do
		local list = frames[index].isRow and rows or headings
		list[#list + 1] = frames[index]
	end
	return { panel = panel, listArea = area, scroll = area and area.scroll, detailScroll = detail and detail.scroll, rankBar = panel and panel.DiscoveryBar, detail = detail, rows = rows, headings = headings,
		reagentRows = detail and detail.reagentRows, mapButton = pins and pins.mapButton or nil, mapMore = pins and pins.mapMore or nil }
end
-- The game's own refusal of a move it cannot trust (SmartNavigation.lua, EnsureIsSecure): a log line with what the cursor was on, so a
-- Deck run shows whether a move onto one of the window's frames was refused.
if DisplayInterfaceActionBlockedMessage then
	hooksecurefunc("DisplayInterfaceActionBlockedMessage", function()
		local cursor = SmartNavigation and SmartNavigation.currentButton
		ns.toolkit:Trace(ns.module, "action blocked", "index", cursor and cursor.index or 0, "recipe", cursor and cursor.recipe and cursor.recipe.recipeID or 0,
			"frames", panel and panel.List.made or 0, "first", panel and panel.List.low or 1, "last", panel and panel.List.high or 0)
	end)
end
--@end-debug@
