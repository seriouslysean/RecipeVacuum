-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

-- A Blizzard scroll frame holding the list's full height, with real
-- Buttons only for the items near the view (docs/client-notes.md, "Window
-- of frames"). Rows and headings are Blizzard's own recipe list templates.

-- The window's recipe list sits 5 px in from its frame's left and
-- bottom (Blizzard_ProfessionsCrafting.xml). Here the inset is on both
-- sides, so the portrait frame's border does not eat the list's width.
local FRAME_INSET = 5
-- The list's left inset, and the column right of it that the
-- scroll bar fills (Blizzard_ProfessionsRecipeList.xml).
local LIST_LEFT = 8
local SCROLLBAR_WIDTH = 20
-- The window's own recipe column width (Blizzard_ProfessionsCrafting.lua,
-- RecipeList:SetWidth), so names fit as there.
local RECIPE_COLUMN_WIDTH = 304
local LIST_WIDTH = RECIPE_COLUMN_WIDTH - LIST_LEFT - SCROLLBAR_WIDTH
local LIST_BOTTOM_INSET = 5 -- the clip's gap above the list's end; the details' scroll bar stands this far inside its box too
local PANEL_WIDTH = LIST_WIDTH + LIST_LEFT + SCROLLBAR_WIDTH + 2 * FRAME_INSET -- covers the quest tracker a little more on the Deck's 1280x800
-- Where the window's content starts below its title strip (RankBar in
-- Blizzard_ProfessionsCrafting.xml). The frame's top edge art is taller
-- than the 21 px where the background starts, so nothing sits higher.
local CONTENT_TOP = 40
-- As the window's recipe pane does (673 - 671, and its background's 2; measured on build 71139).
local DETAIL_RIGHT_INSET = 2
-- Drawn by both the list's area and the details' box (Blizzard_ProfessionsRecipeList.xml).
-- The profession's recipe art does not fit a box this short.
ns.LIST_BACKGROUND_ATLAS = "Professions-background-summarylist"
-- The list's rows end at the details' frame line, as the
-- window's rows end where its list's border band starts.
local DETAIL_GAP = -LIST_BOTTOM_INSET
-- Show Map sits in the strip under the box as the window's Create button
-- does: 38 px above the window's bottom, the pane's 594 less its 72 top
-- and 484 height (Blizzard_ProfessionsRecipeSchematicForm.xml).
local STRIP_HEIGHT = 38
-- Details.lua adds DETAIL_FIT_HEIGHT when its file
-- loads, so read it at call time, never aliased at load.
ns.layout = { FRAME_INSET = FRAME_INSET, SCROLLBAR_WIDTH = SCROLLBAR_WIDTH, LIST_BOTTOM_INSET = LIST_BOTTOM_INSET, CONTENT_TOP = CONTENT_TOP,
	PANEL_WIDTH = PANEL_WIDTH, DETAIL_RIGHT_INSET = DETAIL_RIGHT_INSET,
	DETAIL_WIDTH = PANEL_WIDTH - FRAME_INSET - DETAIL_RIGHT_INSET }
-- Blizzard_ProfessionsRecipeList.lua: view spacing, indent and pad; 20 per recipe, 20 + 5 per category.
local ROW_HEIGHT = 20
local HEADING_HEIGHT = 25
local ROW_SPACING = 1
-- An open category holds a 1 px element above its recipes and a 10 px one below them,
-- each followed by the list's spacing (Blizzard_Professions.lua).
local TOP_PAD = 1
local BOTTOM_PAD = 10
local ROW_INDENT = 10
local LIST_PAD = 5 -- top, bottom and right pad of the list's view (CreateScrollBoxListTreeListView)
local ROW_PAD = 4
-- The title's left inset (Blizzard_SharedXML ListTemplates.xml), and the gap the count keeps after it.
local HEADING_TEXT_LEFT = 8
local COUNT_GAP = 4
-- A row's SkillUps slot, 26 x 15 and 9 left of the row, and the label's gap
-- after it (Blizzard_ProfessionsRecipeList.xml). The slot holds the arrow, by
-- difficulty as SetRecipeInfo picks it, or stays empty, so names line up.
local SKILL_UP_ATLAS = {
	[Enum.TradeskillRelativeDifficulty.Optimal] = "Professions-Icon-Skill-High",
	[Enum.TradeskillRelativeDifficulty.Medium] = "Professions-Icon-Skill-Medium",
	[Enum.TradeskillRelativeDifficulty.Easy] = "Professions-Icon-Skill-Low",
}
local SKILL_WIDTH = 26
local SKILL_X = -9
local LABEL_GAP = 4
-- Computed, not read back from the frames: GetLeft on a
-- just-anchored row forces a layout pass over the whole list.
local LABEL_ROOM = LIST_WIDTH - ROW_INDENT - LIST_PAD - (SKILL_X + SKILL_WIDTH + LABEL_GAP) - 2 * ROW_PAD
local MAX_MARKS = 1 + #ns.sourceOrder + 1 -- a lock, every source type, or the unknown mark
local ROW_TEMPLATE = "ProfessionsRecipeListRecipeTemplate"
local HEADING_TEMPLATE = "ProfessionsRecipeListCategoryTemplate"
-- The first fill makes its frames in turns of at most this many ms,
-- since a cold row also reads the client's recipe and tooltip data, so
-- no frame from the panel nears 16 ms (docs/client-notes.md, "Panel").
local BUILD_BUDGET_MS = 4
-- Items kept built past each edge of the view: the next one the d-pad
-- reaches (a jump lands one item on, and its scroll moves the view about
-- one more) and a few for a stick or wheel moving ahead of the next fill.
local WINDOW_BUFFER = 6
-- A full window of rows (the view's, both buffers and a margin) and a few headings;
-- WARM_VIEW stands in for the view's height before it is measured.
local WARM_MARGIN, WARM_HEADINGS, WARM_VIEW = 4, 5, 400
-- The window's own empty sentence sits 60 down in a 200 wide box (Blizzard_ProfessionsRecipeList.xml).
-- The heading and its line are one size, a blank line apart, as the quest log's are.
local EMPTY_TOP, EMPTY_WIDTH, EMPTY_GAP = 60, 200, 12

local Lap -- a working build times the parts of a row's work
local lapMs, lapStart = {}, 0
--@debug@
Lap = function(part)
	if ns.tester then return end -- ns.tester is set after this file loads, so it is read here
	local now = debugprofilestop()
	if part then lapMs[part] = (lapMs[part] or 0) + now - lapStart end
	lapStart = now
end
--@end-debug@
Lap = Lap or function() end

-- A plain scroll frame: a ScrollBox would hold our data in Blizzard's secure code.
-- The bar's column is reserved only while it shows, so `place(frame, barShown)` anchors the far corner.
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

-- The d-pad's jumps land on rows scrolled out of view, and the list's end
-- moves up when the details open. Only the gamepad's cursor calls this; a
-- hover scrolled by itself (docs/client-notes.md, "Focus scroll").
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

-- Methods added to each frame the pools make, under names the templates' own mixins do not use
-- (OnEnter, OnClick and Init are theirs).
ns.RowMixin, ns.HeadingMixin = {}, {}

-- Blizzard's would select a recipe in its own list.
function ns.RowMixin:OnRowEnter()
	if not self.recipe then return end
	local list = self.list
	list.panel.Nav:NoteListFocus(self)
	self.Label:SetVertexColor(HIGHLIGHT_FONT_COLOR:GetRGB())
	self.Count:SetVertexColor(HIGHLIGHT_FONT_COLOR:GetRGB())
	for slot = 1, self.markCount do
		ns.SetMarkStrength(self.marks[slot], true)
	end
	-- The game's own tooltip for what the recipe makes, so
	-- other addons' tooltip hooks run, then our source lines.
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

-- A menu would taint (docs/client-notes.md, "Gamepad").
function ns.RowMixin:OnRowClick(button)
	if not self.recipe or button == "RightButton" then return end
	PlaySound(SOUNDKIT.UI_90_BLACKSMITHING_TREEITEMCLICK)
	self.list.panel:SelectRecipe(self.recipe)
end

-- Made once by the row pool and then reused for other recipes.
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
	self.RankBar:Hide() -- a band has no skill bar
	-- Smaller and dim, as Blizzard's rows show their count.
	self.Count = self:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	-- The template's own OnEnter and OnLeave stay: they only light the title and the marker.
	self:HookScript("OnEnter", ns.HeadingMixin.OnHeadingEnter)
	self:SetScript("OnClick", ns.HeadingMixin.OnHeadingClick)
end

local function InitHeading(heading)
	Mixin(heading, ns.NavStopMixin, ns.HeadingMixin)
	heading:Setup()
end

-- White when the character's skill can learn it now, grey when not yet or not at all.
-- Skill-up colors would mislead: a recipe not yet learned cannot be made, so it gives no skill.
local function NameColor(recipeInfo, profession)
	local skill = profession and profession.skillLevel or 0
	if recipeInfo.disabled or recipeInfo.lockReason or (recipeInfo.requiredSkill or 0) > skill then
		return DISABLED_FONT_COLOR
	end
	return HIGHLIGHT_FONT_COLOR
end

-- None for a dim name (above the skill or locked) or when the client says it gives no skill-up.
local function SkillUpArrow(recipeInfo, dim)
	if dim or not recipeInfo.canSkillUp then return nil end
	return SKILL_UP_ATLAS[recipeInfo.relativeDifficulty]
end

-- Everything a row shows that does not move it, so a skill rise or new source
-- updates a row without a rebuild. Only what changed is written, and the
-- label's width comes from known widths, so an unchanged row costs a few reads.
function ns.RowMixin:ShowRecipe(recipeInfo, selected, profession)
	Lap()
	local list = self.list
	self.recipe = recipeInfo
	self:SetSelected(selected and selected.recipeID == recipeInfo.recipeID)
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
	-- From the client's answer for this recipe at this skill, which for unlearned recipes follows
	-- the thresholds and the rank cap (docs/client-notes.md, "Panel"). No number is shown.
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
	-- The name stops where the count and the marks begin.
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

-- A Blizzard scroll frame holding the full height of the
-- items, with real Buttons only for those near the view.
ns.ListMixin = {}

function ns.ListMixin:Init(parent)
	self.panel = parent
	self.items = {} -- { band = n } for a heading, { recipe = info } for a row; each with top and bottom in the child
	-- self.frames[item index] for the items near the view, and the two pools they come from.
	self.frames, self.low, self.high = {}, 1, 0
	self.ms, self.passes, self.moves, self.made, self.madeKind = 0, 0, 0, 0, {}
	self.makeMs, self.initMs, self.madeInFill, self.tracedAt = 0, 0, 0, 0
	self.order = {} -- kept between passes
	self.rows, self.headings = false, false
	self.orphan, self.wantCursor = false, false -- the frame the cursor was on through a rebuild, and the item it goes back to
	self.settingUp, self.finished, self.warming, self.warmed = false, false, false, false
	self.rowsWanted, self.headingsWanted = 0, 0
	self.recipeCount, self.bandCount = 0, 0
	self.placedKey = false
	self.toggled = {} -- [professionID .. ":" .. band] = open, for the session only
	-- A name's and a count's width never change, and reading one asks the client to measure the text.
	self.textWidths = { names = {}, counts = {} }
	-- A recipe's reagents are read once, the count held of each until the bags or bank change.
	self.craftable = { needs = {}, held = {} }
	-- The scroll frame's hooks, RunNextFrame and the coalesced pass call with no self.
	self.RunMoved = function() self:Moved() end
	self.RunWarmStep = function() self:WarmStep() end
	self.RunScrollToSelected = function() self:ScrollToSelected() end
	-- The next pass, a frame on: the window still lacks
	-- frames, or a size changed after this frame's own work.
	self.Queue = ns.toolkit:Coalesce(ns.module, function() self:Fill() end, nil, "window fill")

	-- Frames the pools make wait here, hidden, until they are adopted.
	self.holder = CreateFrame("Frame", nil, UIParent)
	self.holder:Hide()
	self.scroll, self.child = ns.CreateSlimScroll(self, function(frame, barShown)
		frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", barShown and -SCROLLBAR_WIDTH or 0, LIST_BOTTOM_INSET)
	end)
	local scroll = self.scroll
	scroll.revealed, scroll.worstStepMs, scroll.mostStepItems = false, 0, 0
	scroll:SetPoint("TOPLEFT", self, "TOPLEFT", LIST_LEFT, 0)
	self.child:SetWidth(LIST_WIDTH)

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
				-- Whatever the mouse or the cursor lit on a frame leaving the view goes dark with it.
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
	-- Made under a hidden frame, so a new one is not shown, laid out or scripted in the panel.
	self.rows = CreateUnsecuredFramePool("Button", self.holder, ROW_TEMPLATE, Reset(InitRow))
	self.headings = CreateUnsecuredFramePool("Button", self.holder, HEADING_TEMPLATE, Reset(InitHeading))
	-- The wheel, the bar, the stick and the d-pad's own scroll all end in these.
	scroll:HookScript("OnVerticalScroll", self.RunMoved)
	scroll:HookScript("OnSizeChanged", self.RunMoved)

	self.empty = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	self.empty:SetWidth(EMPTY_WIDTH)
	self.empty:SetText(PROFESSIONS_NO_JOURNAL_ENTRIES) -- the window's own sentence
	self.empty:Hide()
	self.empty.Head = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	self.empty.Head:SetWidth(EMPTY_WIDTH)
	self.empty.Head:SetPoint("TOP", scroll, "TOP", 0, -EMPTY_TOP)
	self.empty.Head:SetText(L["No recipes discovered yet"])
	self.empty.Head:Hide()
end

-- Open unless the player closed it this session.
function ns.ListMixin:BandKey(band)
	return self.panel.profession.professionID .. ":" .. band
end

function ns.ListMixin:IsOpen(band)
	local chosen = self.toggled[self:BandKey(band)]
	if chosen ~= nil then return chosen end
	return true -- as the window's categories start
end

-- The client counts only learned recipes, so an unlearned one is counted from its basic reagents.
function ns.ListMixin:CraftableCount(recipeID)
	local craftable = self.craftable
	local needs = craftable.needs[recipeID]
	if not needs then
		needs = {}
		local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
		if not schematic then return 0 end -- not loaded yet: never cached as no reagents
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

function ns.ListMixin:ForgetCounts()
	wipe(self.craftable.held)
end

-- Nothing found yet is a heading and what to do about it; a search or filter that matches nothing
-- is the window's own flat sentence.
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

-- Shows the list once every item in the view is placed, so nothing visible is half-placed;
-- the rest of the window is filled behind it.
function ns.ListMixin:Reveal()
	local scroll = self.scroll
	if scroll.revealed then return end
	scroll.revealed = true
	self:ShowEmpty()
	scroll:SetAlpha(1)
	ns.toolkit:Trace(ns.module, "list visible", "frames", self.made, "ms", self.ms)
end

-- The chosen recipe's row in the middle of the view, though no frame is made for it yet.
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
	-- A cursor left on a card that is gone goes to the list's first item, or
	-- with an empty list to the button nearest where it was, out of combat. The
	-- target is cleared again, so the window does not open on it next time.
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
	if not ns.tester then -- the parts are timed in a working build only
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

-- The scroll child has the list's full height, so the bar and the Gamepad UI's
-- centring behave as with every row present; Buttons exist only for items near
-- the view, at their true tops (docs/client-notes.md, "Window of frames").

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

-- The pool's own count of those made, less those in use.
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

-- Its making timed apart from anything done with it.
function ns.ListMixin:Take(framePool)
	local start = debugprofilestop()
	local frame, new = framePool:Acquire()
	if new then self.makeMs = self.makeMs + debugprofilestop() - start end
	return frame
end

-- Blizzard's search for buttons looks under the list's child: a
-- frame moved there is not in its cached list until it looks again.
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

-- Kept where it was when its frame was reassigned, out of combat, and cleared again.
local function Retarget(target)
	local info = SmartNavigation and SmartNavigation.activeInfo
	if not (info and target) or InCombatLockdown() then return false end
	if SmartNavigation.currentButton ~= target then
		SmartNavigation:SetTargetButtonForFrame(info.frame, target)
		SmartNavigation:SetTargetButtonForFrame(info.frame, nil)
	end
	return true
end

-- The one the cursor is on stays, hidden but anchored, until the cursor is put on the same item of
-- the new list: a cursor on an unanchored frame has no place for SmartNavigation to move from.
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

-- Frames past the window go back to the pool (never the cursor's), and those it lacks are
-- placed, the view first, in turns of BUILD_BUDGET_MS while the list is not yet shown. Frames
-- that stay are never reassigned, so the cursor's button keeps showing the recipe it was on.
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
	-- The cursor's item, the view top down, then below it, then above it.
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
			-- Once shown, an item in view is placed whatever the
			-- time: a blank row in view is worse than a long frame.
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
	-- The cursor's old item, placed again: the cursor goes to it, and the hidden frame it was on is let go.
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

-- Made idle, so no fill or move makes one. The templates load with the first window,
-- so its first fill makes the view's and this follows it.
function ns.ListMixin:Warm()
	if self.warming or self.warmed or not self.rows then return end
	-- The list is never taller than the panel, so the target is fixed once and never grows.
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
		-- Only the shortfall is made.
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

-- A rebuild is for changed content only.
function ns.ListMixin:Refresh()
	local items, host = self.items, self.panel
	local selected, profession = host.selected, host.profession
	for index, frame in pairs(self.frames) do
		local item = items[index]
		if item and item.recipe and frame.isRow then frame:ShowRecipe(item.recipe, selected, profession) end
	end
end

-- For an item that may have no frame. It reads offsets in the list's content where ScrollIntoView
-- reads a frame's screen edges (signs differ), so the two share only the one-line clamp.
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

-- Once the frames have their new size.
function ns.ListMixin:ScrollToSelected()
	local selected = self.panel.selected
	for index, item in ipairs(self.items) do
		if item.recipe and selected and item.recipe.recipeID == selected.recipeID then self:ScrollTo(index) break end
	end
end

-- Scrolling is the engine's, so this runs inside the game's own calls (the d-pad's HandleScroll,
-- the stick, the wheel, the bar); it only places frames, and sets jumps out of combat.
function ns.ListMixin:Moved()
	if not self.settingUp then self:Fill() end
end

-- The next pass is the one fill for the new list, whatever moves the scroll frame meanwhile. A new
-- profession stays hidden until the frames in view are placed; a shown list of the same profession
-- keeps showing while its frames are filled in place, so a content change never blanks it.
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

-- The window's own filters, where they can apply to a recipe not yet learned. The third value
-- says a search or filter is on, which keeps the panel up with its message when nothing matches.
function ns.ListMixin:CollectRecipes(recipes)
	local found = {}
	-- "Have materials" and "Show unlearned" are left out: nothing here is makeable, and Forever turns
	-- Show unlearned off by default, which would empty the panel. Skill-up reads the difficulty color,
	-- since a recipe not yet learned never reports that it can skill up.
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

-- The signature is the recipes in order, which bands are open and the search;
-- equal signatures need no rebuild and no re-anchoring.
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

-- The list area sits where the crafting page's own list does, read when
-- shown since the window can be a different size. The details and the Map
-- Pin strip are fixed, so choosing a recipe moves nothing under the cursor.
function ns.ListMixin:PlaceList()
	local host = self.panel
	local details = host.Details
	local theirs = ProfessionsFrame.CraftingPage.RecipeList
	local panelTop, panelBottom = host:GetTop(), host:GetBottom()
	local listTop, listBottom = theirs:GetTop(), theirs:GetBottom()
	if not (panelTop and panelBottom and listTop and listBottom) then return end
	local top = math.max(panelTop - listTop, CONTENT_TOP)
	local bottom = math.max(listBottom - panelBottom, FRAME_INSET)
	-- The details open with the first recipe chosen and keep one
	-- size, so only that first choice moves the list's end.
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
	-- Drawn at the full height of the page's list and cut off at the list's end, so it reads as a
	-- closed box: squeezed into a shorter list, its dark bottom fade shows as a bar above the box.
	self.BackgroundFrame:SetHeight(panelTop - panelBottom - top - bottom)
end
