-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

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
local LIST_BOTTOM_INSET = 5 -- the clip's gap above the list's end (:76-79); the details' own scroll bar also stands this far inside its box
local PANEL_WIDTH = LIST_WIDTH + LIST_LEFT + SCROLLBAR_WIDTH + 2 * FRAME_INSET -- covers the quest tracker a little more on the Deck's 1280x800 (docs/client-notes.md, "Panel")
-- Blizzard_ProfessionsCrafting.xml:199 (RankBar, TOPLEFT y=-40): where the window's own content starts below its title strip.
-- The frame's top edge art (NineSliceLayouts.lua:24, drawn over the frame's own layers) is taller than the 21 px at which the
-- background starts (SharedUIPanelTemplates.xml:629), so nothing sits higher than this.
local CONTENT_TOP = 40
-- The recipe pane's right edge stands this far inside its frame, as the window's does (673 - 671, and its bg's 2: measured, build
-- 71139, layout record; ours was FRAME_INSET, 3 more under the gold border). The list stays FRAME_INSET in, as the window's list does.
local DETAIL_RIGHT_INSET = 2
-- The list's own background, drawn whole by the list's area and by the details' box (Blizzard_ProfessionsRecipeList.xml:10); the
-- profession's recipe art does not fit a box this short (docs/client-notes.md, "Panel"). One constant, since both draw it.
ns.LIST_BACKGROUND_ATLAS = "Professions-background-summarylist"
-- The list's rows end at the details' frame line, as the window's rows end where its list's border band starts (the clip LIST_BOTTOM_INSET
-- above the list's end, Blizzard_ProfessionsRecipeList.xml:76-79): the clip edge is the box's top.
local DETAIL_GAP = -LIST_BOTTOM_INSET
-- Show Map sits in the strip under the box as the window's Create button does: the strip is 38 px above the window's bottom, as the
-- pane's 594 less its 72 top and 484 height (Blizzard_ProfessionsCrafting.xml:157, Blizzard_ProfessionsRecipeSchematicForm.xml:5).
local STRIP_HEIGHT = 38
-- The measures that the list, the details and the panel all lay out from. Details.lua adds DETAIL_FIT_HEIGHT, derived from its own
-- constants, when its file loads, so read it at call time, never aliased at load.
ns.layout = { FRAME_INSET = FRAME_INSET, SCROLLBAR_WIDTH = SCROLLBAR_WIDTH, LIST_BOTTOM_INSET = LIST_BOTTOM_INSET, CONTENT_TOP = CONTENT_TOP,
	PANEL_WIDTH = PANEL_WIDTH, DETAIL_RIGHT_INSET = DETAIL_RIGHT_INSET,
	DETAIL_WIDTH = PANEL_WIDTH - FRAME_INSET - DETAIL_RIGHT_INSET }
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

local Lap -- a working build times the parts of a row's work (docs/client-notes.md, "Panel")
local lapMs, lapStart = {}, 0
--@debug@
Lap = function(part)
	if ns.tester then return end -- a tester build times no part of a row (ns.tester is set after this file loads, so read here)
	local now = debugprofilestop()
	if part then lapMs[part] = (lapMs[part] or 0) + now - lapStart end
	lapStart = now
end
--@end-debug@
Lap = Lap or function() end

-- A plain scroll frame (a ScrollBox would hold our data in Blizzard's secure code) with Blizzard's minimal scroll bar as its
-- recipe list places it: flush with the frame's top and bottom corners (Blizzard_ProfessionsRecipeList.xml:76-79), thumb sized to
-- the share in view, hidden while all fits. The bar's column is only reserved while it shows, so `place(frame, barShown)` anchors the far corner; the child follows the frame's width.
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

-- Keeps a row inside a scroll frame's view: the d-pad's jumps land on rows scrolled out of view, and the list's end moves up when the
-- details open. Only the gamepad's cursor calls it (ns.NavStopMixin:OnSmartNavSelect); a hover scrolled by itself (docs/client-notes.md,
-- "Focus scroll").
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
ns.RowMixin, ns.HeadingMixin = {}, {}

-- Ours in place of Blizzard's, which would select a recipe in its own list.
function ns.RowMixin:OnRowEnter()
	if not self.recipe then return end
	local list = self.list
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
	self.scrollFrame = self.list.scroll -- the frame the cursor scrolls this stop into view in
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
	self.scrollFrame = self.list.scroll -- the frame the cursor scrolls this stop into view in
	self.isRow, self.recipe = false, false
	self.RankBar:Hide() -- Blizzard's skill line progress bar; a band has none
	-- The count after the name, smaller and dim as Blizzard's rows show theirs, so it is not part of the title font.
	self.Count = self:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	-- The template's own OnEnter and OnLeave stay: they only light the title and the marker.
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
	if not ns.tester then -- the parts are timed in a working build only (Lap), so a tester's build assembles none
		local names, parts = {}, {}
		for part in pairs(lapMs) do names[#names + 1] = part end
		table.sort(names)
		for _, part in ipairs(names) do
			parts[#parts + 1], parts[#parts + 2] = part:gsub("(%u)", function(c) return "_" .. c:lower() end) .. "_ms", lapMs[part]
		end
		ns.toolkit:Trace(ns.module, "build parts", unpack(parts))
	end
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
	if not ns.tester then lapMs.worstStep = scroll.worstStepMs end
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

-- Keeps an item inside the view by scrolling the frame, for an item that may have no frame. It reads the item's offsets in the list's content, where ScrollIntoView reads a frame's
-- screen edges (signs differ), so the two share only the clamp, which is one line.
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
	details:SetHeight(math.max(math.floor(room / 2), ns.layout.DETAIL_FIT_HEIGHT))
	details:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", FRAME_INSET, boxBottom)
	details:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -ns.layout.DETAIL_RIGHT_INSET, boxBottom)
	details:SetShown(open)
	if open then
		self:SetPoint("BOTTOMRIGHT", details, "TOPRIGHT", ns.layout.DETAIL_RIGHT_INSET - FRAME_INSET, DETAIL_GAP)
	else
		self:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -FRAME_INSET, bottom)
	end
	-- The list's background is drawn at the full height of the page's list and cut off at the list's end, so the list reads as a
	-- closed box over the page as the window's does: squeezed into a shorter list, its dark bottom fade showed as a bar above the box.
	self.BackgroundFrame:SetHeight(panelTop - panelBottom - top - bottom)
end
