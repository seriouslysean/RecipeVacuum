local _, ns = ...
local L = ns.L
local log = ns.module.log

-- The scroll child has the list's full height, so the bar and the Gamepad UI's centring behave as
-- with every row present; Buttons exist only near the view (docs/design.md, "Window of frames").

-- The window's list inset (Blizzard_ProfessionsCrafting.xml), on both sides here so the border
-- does not eat the list's width.
local FRAME_INSET = 5
-- Blizzard_ProfessionsRecipeList.xml.
local LIST_LEFT = 8
local SCROLLBAR_WIDTH = 20
-- Blizzard_ProfessionsCrafting.lua, RecipeList:SetWidth.
local RECIPE_COLUMN_WIDTH = 304
local LIST_WIDTH = RECIPE_COLUMN_WIDTH - LIST_LEFT - SCROLLBAR_WIDTH
local LIST_BOTTOM_INSET = 5 -- the clip's gap above the list's end, and the details' bar inset
local PANEL_WIDTH = LIST_WIDTH + LIST_LEFT + SCROLLBAR_WIDTH + 2 * FRAME_INSET -- covers the quest tracker a little more on the Deck's 1280x800
-- Below the title strip (RankBar in Blizzard_ProfessionsCrafting.xml): the top edge art
-- reaches below the 21 px where the background starts.
local CONTENT_TOP = 40
-- As the window's recipe pane does (673 - 671, and its background's 2; measured on build 71139).
local DETAIL_RIGHT_INSET = 2
-- Blizzard_ProfessionsRecipeList.xml; the profession's own art does not fit a box this short.
ns.LIST_BACKGROUND_ATLAS = "Professions-background-summarylist"
-- Rows end at the details' frame line, as the window's end at its list's border band.
local DETAIL_GAP = -LIST_BOTTOM_INSET
-- The window's Create button strip: 594 less 72 and 484 (Blizzard_ProfessionsRecipeSchematicForm.xml).
local STRIP_HEIGHT = 38
-- Details.lua adds DETAIL_FIT_HEIGHT at load: read it at call time, never alias it.
ns.layout = { FRAME_INSET = FRAME_INSET, SCROLLBAR_WIDTH = SCROLLBAR_WIDTH, LIST_BOTTOM_INSET = LIST_BOTTOM_INSET, CONTENT_TOP = CONTENT_TOP,
	PANEL_WIDTH = PANEL_WIDTH, DETAIL_RIGHT_INSET = DETAIL_RIGHT_INSET,
	DETAIL_WIDTH = PANEL_WIDTH - FRAME_INSET - DETAIL_RIGHT_INSET }
-- Blizzard_ProfessionsRecipeList.lua: view spacing, indent and pad; 20 per recipe, 20 + 5 per category.
local ROW_HEIGHT = 20
local HEADING_HEIGHT = 25
local ROW_SPACING = 1
-- An open category's 1 px pad above its recipes and 10 px below (Blizzard_Professions.lua).
local TOP_PAD = 1
local BOTTOM_PAD = 10
local ROW_INDENT = 10
local LIST_PAD = 5 -- top, bottom and right pad of the list's view (CreateScrollBoxListTreeListView)
local ROW_PAD = 4
-- The title's left inset (Blizzard_SharedXML ListTemplates.xml), and the gap the count keeps after it.
local HEADING_TEXT_LEFT = 8
local COUNT_GAP = 4
-- A row's SkillUps slot and the label's gap after it (Blizzard_ProfessionsRecipeList.xml).
local SKILL_UP_ATLAS = {
	[Enum.TradeskillRelativeDifficulty.Optimal] = "Professions-Icon-Skill-High",
	[Enum.TradeskillRelativeDifficulty.Medium] = "Professions-Icon-Skill-Medium",
	[Enum.TradeskillRelativeDifficulty.Easy] = "Professions-Icon-Skill-Low",
}
local SKILL_WIDTH = 26
local SKILL_HEIGHT = 15
local SKILL_X = -9
local LABEL_GAP = 4
-- A known row's check, in the SkillUps slot: the Professions tracker's check for a met reagent
-- (Blizzard_ObjectiveTracker/Blizzard_ProfessionsRecipeTracker.lua:193), at the slot's height.
local KNOWN_ATLAS = "ui-questtracker-tracker-check"
-- Computed: GetLeft on a just-anchored row forces a layout pass over the whole list.
local LABEL_ROOM = LIST_WIDTH - ROW_INDENT - LIST_PAD - (SKILL_X + SKILL_WIDTH + LABEL_GAP) - 2 * ROW_PAD
local MAX_MARKS = 1 + #ns.sourceOrder -- a lock and every source type
local ROW_TEMPLATE = "ProfessionsRecipeListRecipeTemplate"
local HEADING_TEMPLATE = "ProfessionsRecipeListCategoryTemplate"
-- A cold row reads recipe and tooltip data; turns this short keep every frame under 16 ms
-- (docs/design.md, "List").
local BUILD_BUDGET_MS = 4
-- One item for the d-pad's next jump and the scroll it makes, and a few for a stick or wheel.
local WINDOW_BUFFER = 6
-- WARM_VIEW stands in for the view's height before it is measured.
local WARM_MARGIN, WARM_HEADINGS, WARM_VIEW = 4, 5, 400
-- The window's own empty sentence sits 60 down in a 200 wide box (Blizzard_ProfessionsRecipeList.xml).
local EMPTY_TOP, EMPTY_WIDTH, EMPTY_GAP = 60, 200, 12

-- The list's filters, in the order the filter arrow's list shows them (Panel.lua), each ticked to show: key, label,
-- the label's color, the row mark a source box shows, its section and the value a character starts with. Reach first, in
-- the trainer filter's words, colors and order (Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:263-265). Then the
-- sources under SOURCES, in the order the Professions window's Sources filter lists them, by source index
-- (Blizzard_ProfessionsTemplates/Blizzard_Professions.lua:1255-1272, BATTLE_PET_SOURCE_1 to _4): Drop, Quest, Vendor,
-- then Trainer where Profession stands; the other faction's, for recipes only its vendors sell or quests give; Unknown, for recipes with no source recorded, last. The choice is kept per
-- character (docs/data.md, "Layers").
local FILTERS = {
	{ key = "available", label = AVAILABLE, color = GREEN_FONT_COLOR, default = true },
	{ key = "unavailable", label = UNAVAILABLE, color = RED_FONT_COLOR, default = true },
	{ key = "learned", label = USED, color = GRAY_FONT_COLOR, default = false },
	{ key = "drop", label = ns.sourceTypes.drop.label, mark = "drop", section = SOURCES, default = true },
	{ key = "quest", label = ns.sourceTypes.quest.label, mark = "quest", section = SOURCES, default = true },
	{ key = "vendor", label = ns.sourceTypes.vendor.label, mark = "vendor", section = SOURCES, default = true },
	{ key = "trainer", label = ns.sourceTypes.trainer.label, mark = "trainer", section = SOURCES, default = true },
	-- Labelled at draw (Panel.lua): the faction is not known when the file loads.
	{ key = "faction", mark = "faction", section = SOURCES, default = true },
	{ key = "unknown", label = UNKNOWN, section = SOURCES, default = true },
}
ns.LIST_FILTERS = FILTERS

-- A choice left unset is the filter's default, so it needs no schema step.
function ns.ListFilter(key)
	local chosen = ns.character and ns.character.listFilters and ns.character.listFilters[key]
	if chosen ~= nil then return chosen end
	for _, filter in ipairs(FILTERS) do
		if filter.key == key then return filter.default end
	end
	return false
end

-- Only a choice away from its default is saved; with none, nothing is.
function ns.SetListFilter(filter, on)
	local saved = ns.character.listFilters or {}
	if on == filter.default then saved[filter.key] = nil else saved[filter.key] = on end
	ns.character.listFilters = next(saved) and saved or nil
end

-- A lock read once its item loaded (Sources.lua) can move its recipe between Available and Unavailable. The panel's request
-- runs once on the next frame, however many items load in this one.
function ns.LocksRead()
	if ns.panel then ns.panel:AskAgain() end
	if ns.ListFilter("available") ~= ns.ListFilter("unavailable") and ns.RequestPanel then ns.RequestPanel() end
end

-- A plain scroll frame: a ScrollBox would hold our data in Blizzard's secure code.
-- With `hideWhenFits` the bar's column is reserved only while it shows, so `place(frame, barShown)`
-- anchors the far corner; without it the bar stays, as the window's recipe list keeps its own.
function ns.CreateSlimScroll(parent, place, hideWhenFits)
	local frame = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
	frame.ScrollBar:ClearAllPoints()
	frame.ScrollBar:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, 0)
	frame.ScrollBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
	if hideWhenFits then frame.ScrollBar:SetHideIfUnscrollable(true) end
	local content = CreateFrame("Frame", nil, frame)
	content:SetSize(1, 1)
	frame:SetScrollChild(content)
	frame.ScrollBar:HookScript("OnShow", function() place(frame, true) end)
	frame.ScrollBar:HookScript("OnHide", function() place(frame, false) end)
	frame:HookScript("OnSizeChanged", function(_, width) content:SetWidth(width) end)
	place(frame, frame.ScrollBar:IsShown())
	return frame, content
end

-- Only the gamepad's cursor calls this; a hover scrolled the list by itself
-- (docs/design.md, "Focus scroll").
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

-- Names the templates' own mixins do not use (OnEnter, OnClick and Init are theirs).
ns.RowMixin, ns.HeadingMixin = {}, {}

-- Unseen frames answer nothing: held back, the list's are another profession's (Panel.lua, HoldBack), and the gamepad can
-- press one hidden under its cursor, which stays there while a fight lasts.
local function Unseen(frame)
	return frame.list.panel.heldBack or not frame:IsShown()
end

-- Blizzard's would select a recipe in its own list.
function ns.RowMixin:OnRowEnter()
	if not self.recipe or Unseen(self) then return end
	self.Label:SetVertexColor(HIGHLIGHT_FONT_COLOR:GetRGB())
	self.Count:SetVertexColor(HIGHLIGHT_FONT_COLOR:GetRGB())
	for slot = 1, self.markCount do
		ns.SetMarkStrength(self.marks[slot], true)
	end
	-- The game's own item tooltip, so other addons' tooltip hooks run; our source lines come from AddRowSources.
	-- A rank row shows its rank's spell, else its name and sources.
	-- SetItemByID and SetSpellByID size and show the tooltip themselves (TooltipDataHandler.lua, InternalProcessInfo).
	local recipe = self.recipe
	local itemID = not recipe.isRank and self.list:MadeItem(recipe.recipeID)
	local spellID = recipe.recipeID -- a recipe ID is its spell's
	if recipe.isRank then spellID = recipe.spellID end
	ns.OwnTooltip(self)
	local started = debugprofilestop()
	if itemID then
		GameTooltip:SetItemByID(itemID)
	elseif spellID then
		GameTooltip:SetSpellByID(spellID)
	else
		ns.AddSourceLines(GameTooltip, recipe)
		GameTooltip:Show()
	end
	if log.BETA then ns.toolkit:Time(ns.module, "game tooltip", started) end
end
ns.RowMixin.OnRowEnter = ns.toolkit:Timed(ns.module, "row tooltip", ns.RowMixin.OnRowEnter)

-- The game builds an item's tooltip again when its data arrives (TOOLTIP_DATA_UPDATE) and drops any line added
-- after the first build; a post call runs on every build, before the game sizes the tooltip to its lines
-- (Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua, InternalProcessInfo; docs/design.md, "Tooltips").
local function AddRowSources(tooltip)
	if tooltip ~= GameTooltip then return end
	local owner = tooltip:GetOwner()
	if not (owner and owner.OnRowEnter == ns.RowMixin.OnRowEnter and owner.recipe and ns.HasSourceLines(owner.recipe)) then return end
	GameTooltip_AddBlankLineToTooltip(tooltip)
	ns.AddSourceLines(tooltip, owner.recipe, true)
end
AddRowSources = ns.toolkit:Timed(ns.module, "row sources", AddRowSources)
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddRowSources)
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, AddRowSources)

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

-- With Shift held and a chat box open, the game's own call puts a link in it. While the window's search box has the keyboard
-- that call writes an item's name there instead (ChatFrameUtilOverrides.lua, InsertLink), and a write from here would taint
-- the window's list, so nothing is linked then.
function ns.LinkInChat(link)
	return not ProfessionsFrame.CraftingPage.RecipeList.SearchBox:HasFocus() and ChatFrameUtil.TryInsertChatLink(link)
end

-- A menu would taint (docs/design.md, "Gamepad").
function ns.RowMixin:OnRowClick(button)
	if not self.recipe or button == "RightButton" or Unseen(self) then return end
	PlaySound(SOUNDKIT.UI_90_BLACKSMITHING_TREEITEMCLICK)
	-- With a chat box open, Shift links the recipe and selects nothing, as in the window's own list
	-- (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua, Initializer). A rank has no recipe link.
	if not self.recipe.isRank and ns.LinkInChat(C_TradeSkillUI.GetRecipeLink(self.recipe.recipeID)) then return end
	self.list.panel.Nav:NoteListFocus(self)
	self.list.panel:SelectRecipe(self.recipe)
end

function ns.RowMixin:Setup()
	self.cursorAt = false -- the row's own left, 10 px in
	-- The template's mark gives the button the window's Y menu, whose Share, Favorite and Track act on the recipe selected
	-- in the window's own list (Blizzard_Professions/Blizzard_ProfessionsFrame.lua, GetRecipeMoreOptions).
	self.buttonContext = nil
	self.list.panel.Nav:Prepare(self, self.SkillUps, self.LockedIcon)
	self.scrollFrame = self.list.scroll
	self.isRow, self.band, self.markCount = true, false, 0 -- false, never nil, where a field has no value
	self.SkillUps:Hide()
	self.SkillUps:ClearAllPoints()
	self.Label:ClearAllPoints()
	self.Label:SetPoint("LEFT", self.SkillUps, "RIGHT", LABEL_GAP, 0)
	self.Label:SetWordWrap(false)
	self.Known = self:CreateTexture(nil, "ARTWORK")
	self.Known:SetAtlas(KNOWN_ATLAS, false)
	self.Known:SetSize(SKILL_HEIGHT, SKILL_HEIGHT)
	self.SkillUps:SetPoint("LEFT", self, "LEFT", SKILL_X, 0)
	-- Where the slot's arrow sits (Blizzard_ProfessionsRecipeList.xml, the SkillUps Icon's anchor), from the row and not the
	-- slot, which an Optimal arrow lifts a pixel and a recycled row keeps.
	self.Known:SetPoint("RIGHT", self, "LEFT", SKILL_X + SKILL_WIDTH, -1)
	self.Known:Hide()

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

function ns.HeadingMixin:OnHeadingClick()
	if Unseen(self) then return end
	local list = self.list
	list.panel.Nav:NoteListFocus(self)
	local key = list:BandKey(self.band)
	list.toggled[key] = not list:IsOpen(self.band)
	list.panel:AskAgain()
	log.working("band toggled", "band", self.band, "open", list.toggled[key] and true or false)
	list.panel.Request()
end

function ns.HeadingMixin:Setup()
	-- The nearest search takes a scrolled button only with its cursor point strictly inside the scroll frame, and a
	-- heading's left is the list's left; the title is inset (docs/design.md, "Entering the panel").
	self.cursorAt = self.ButtonText
	self.list.panel.Nav:Prepare(self)
	self.scrollFrame = self.list.scroll
	self.isRow, self.recipe = false, false
	self.RankBar:Hide() -- a band has no skill bar
	self.Count = self:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	-- The template's own OnEnter and OnLeave stay: they only light the title and the marker.
	self:SetScript("OnClick", ns.HeadingMixin.OnHeadingClick)
end

local function InitHeading(heading)
	Mixin(heading, ns.NavStopMixin, ns.HeadingMixin)
	heading:Setup()
end

-- A specialization lock and the difficulty, read when the row is drawn; a rank is no craft. Either still loading is asked
-- again at the panel's next redraw.
local function ReadCraft(recipeInfo, panel)
	local lock = not recipeInfo.isRank and ns.GetRecipeLock(recipeInfo.recipeID)
	recipeInfo.lockReason = lock or nil
	if lock == nil or not ns.FreshDifficulty(recipeInfo) then panel:AskAgain() end
end

-- What the row greys and the reach filters split: Available, else Unavailable.
local function InReach(recipeInfo, profession)
	local skill = profession and profession.skillLevel or 0
	return not (recipeInfo.disabled or recipeInfo.lockReason or (recipeInfo.requiredSkill or 0) > skill) and (ns.ReputationMet(recipeInfo))
end

-- Skill-up colors would mislead: a recipe not yet learned cannot be made, so it gives no skill. Three states: learned in
-- the color Blizzard's recipe list gives a learned recipe, and grey for one not yet in reach as it gives an unlearned one
-- (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua:249-250, GetLabelColor); one that can be learned now
-- white, as the mount journal's one-line rows set what can be used apart from grey for what cannot
-- (Blizzard_Collections/Mainline/Blizzard_MountCollection.lua:302-321). Not the journal's gold: the recipe list's headings
-- are gold, and gold rows under them read as one (docs/design.md, "List").
local function NameColor(recipeInfo, inReach)
	if recipeInfo.learned then return PROFESSION_RECIPE_COLOR end
	return inReach and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR
end

-- A rank not reached is in reach when it is the next one, learned only after the one before it, and its requirements are
-- met: the skill a trainer recorded, and the level a trainer recorded, else the spell's learned level above 1. The next one
-- with no skill recorded is in reach on its level alone, as a recipe with no required skill (Ranks.lua, MakeRank).
local function RankInReach(rank, profession)
	local cap = profession and ns.RankCap(profession)
	return cap ~= nil and rank.band <= ns.NextBand(cap)
		and (rank.skillReq or 0) <= (profession.skillLevel or 0) and (rank.levelReq or 0) <= UnitLevel("player")
end

-- Tick to show: a recipe shows when the box of its reach is ticked, and the box of one of its source types or, with none
-- recorded, the unknown box. Learned recipes are in the list only while Already Known is ticked (Panel.lua). The lock is the
-- one the sliced read or a row drew last, brought up to date from what is read already: this runs for every recipe in one
-- call, where a lock read is an item's tooltip (docs/design.md, "Filter arrow").
local function Passes(recipeInfo, on, profession, panel)
	if not recipeInfo.learned and on.available ~= on.unavailable then
		local lock = ns.KnownRecipeLock(recipeInfo.recipeID)
		if lock ~= nil then recipeInfo.lockReason = lock or nil else panel:AskAgain() end
		if not on[InReach(recipeInfo, profession) and "available" or "unavailable"] then return false end
	elseif not (recipeInfo.learned or on.available) then
		return false
	end
	local types = recipeInfo.sourceTypes
	if not types then return on.unknown end
	for _, kind in ipairs(ns.sourceOrder) do
		if types[kind] and on[kind] then return true end
	end
	return false
end

local function SkillUpArrow(recipeInfo, dim)
	if dim or not recipeInfo.canSkillUp then return nil end
	return SKILL_UP_ATLAS[recipeInfo.relativeDifficulty]
end

local ROW_SHOWN = "RecipeVacuum.RowShown" -- on EventRegistry: the row, and the item its recipe makes or nil

-- What a row shows that does not move it, so a skill rise or a new source needs no rebuild.
function ns.RowMixin:ShowRecipe(recipeInfo, selected, profession)
	local list = self.list
	self.recipe = recipeInfo
	self:SetSelected(selected and selected.recipeID == recipeInfo.recipeID)
	-- A rank row is no craft: no lock, count or arrow (docs/design.md, "Ranks").
	local isRank = recipeInfo.isRank
	ReadCraft(recipeInfo, list.panel)
	local name = recipeInfo.name
	if self.shownName ~= name then
		self.Label:SetText(name)
		self.shownName = name
	end
	local inReach
	if isRank then inReach = RankInReach(recipeInfo, profession) else inReach = InReach(recipeInfo, profession) end
	self.color = NameColor(recipeInfo, inReach)
	if not self:IsMouseMotionFocus() then
		self.Label:SetVertexColor(self.color:GetRGB())
		self.Count:SetVertexColor(self.color:GetRGB())
	end
	-- A known row trades the arrow for the check: the panel is for what to learn, and the window shows a known recipe's
	-- skill-ups (docs/design.md, "List").
	local known = recipeInfo.learned or false
	self.Known:SetShown(known)
	local count = isRank and 0 or list:CraftableCount(recipeInfo.recipeID)
	if self.shownCount ~= count then
		self.shownCount = count
		self.Count:SetShown(count > 0)
		if count > 0 then self.Count:SetFormattedText(" [%d] ", count) end
	end
	-- The client's answer at this skill follows the thresholds and rank cap for unlearned recipes too
	-- (docs/design.md, "List").
	local arrow = SkillUpArrow(recipeInfo, known or not inReach)
	if self.shownArrow ~= (arrow or false) then
		self.shownArrow = arrow or false
		self.SkillUps:SetShown(arrow ~= nil)
		if arrow then
			-- Blizzard lifts the Optimal arrow one pixel.
			self.SkillUps:SetPoint("LEFT", self, "LEFT", SKILL_X, recipeInfo.relativeDifficulty == Enum.TradeskillRelativeDifficulty.Optimal and 1 or 0)
			self.SkillUps.Icon:SetAtlas(arrow, TextureKitConstants.UseAtlasSize)
			self.SkillUps.Text:Hide()
		end
	end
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
		self.shownWidth = 0
		nameWidth = self.Label:GetStringWidth()
		widths.names[name] = nameWidth
	end
	local width = math.min(LABEL_ROOM - marksWidth - countWidth, nameWidth)
	if self.shownWidth ~= width then
		self.shownWidth = width
		self.Label:SetWidth(width)
	end
	EventRegistry:TriggerEvent(ROW_SHOWN, self, not isRank and list.craftable.made[recipeInfo.recipeID] or nil)
end
ns.RowMixin.ShowRecipe = ns.toolkit:Timed(ns.module, "list row", ns.RowMixin.ShowRecipe)

function ns.HeadingMixin:ShowBand(item, profession)
	self.band = item.band
	local professionID = profession.professionID
	self:SetHeaderText(ns.BandTitle(profession, item.band, function()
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

ns.ListMixin = {}

function ns.ListMixin:Init(parent)
	self.panel = parent
	self.items = {} -- { band = n } or { recipe = info }, with top and bottom in the child
	-- frames[index] for the items from low to high.
	self.frames, self.low, self.high = {}, 1, 0
	self.ms, self.passes, self.moves, self.made, self.madeKind = 0, 0, 0, 0, {}
	self.makeMs, self.initMs, self.madeInFill, self.tracedAt = 0, 0, 0, 0
	self.order = {}
	self.rows, self.headings = false, false
	self.orphan, self.wantCursor = false, false -- the cursor's frame through a rebuild, and the item it returns to
	self.sameList = false -- the last rebuild kept the profession
	self.settingUp, self.finished, self.warming, self.warmed = false, false, false, false
	self.budgetAt, self.budgetStart = false, 0
	self.rowsWanted, self.headingsWanted = 0, 0
	self.recipeCount, self.bandCount = 0, 0
	self.placedKey = false
	self.toggled = {} -- [professionID .. ":" .. band] = open, for the session only
	-- A name's and a count's width never change, and reading one asks the client to measure the text.
	self.textWidths = { names = {}, counts = {} }
	-- A recipe's reagents and the item it makes are read once, the count held of each until the bags or bank change.
	self.craftable = { needs = {}, made = {}, held = {} }
	self.countsForgotten = false -- the bags or bank changed since the counts drawn
	self.RunMoved = function() self:Moved() end
	self.RunWarmStep = function() self:WarmStep() end
	self.RunScrollToSelected = function() self:ScrollToSelected() end
	self.Queue = ns.toolkit:Coalesce(ns.module, function() self:Fill() end, nil, "window fill")

	self.holder = CreateFrame("Frame", nil, UIParent)
	self.holder:Hide()
	self.scroll, self.child = ns.CreateSlimScroll(self, function(frame)
		frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -SCROLLBAR_WIDTH, LIST_BOTTOM_INSET)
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
	self.empty.Head:SetText(L["No recipes found yet"])
	self.empty.Head:Hide()
end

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
		if not schematic then -- not loaded yet: never cached as no reagents
			self.panel:AskAgain()
			return 0
		end
		for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
			local reagent = slot.reagentType == Enum.CraftingReagentType.Basic and slot.reagents[1]
			if reagent and reagent.itemID then needs[#needs + 1] = { reagent.itemID, slot.quantityRequired } end
		end
		craftable.needs[recipeID], craftable.made[recipeID] = needs, schematic.outputItemID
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

-- The item a recipe makes, nil for none or not loaded yet: the count reads the same schematic, once a session.
function ns.ListMixin:MadeItem(recipeID)
	if not self.craftable.needs[recipeID] then self:CraftableCount(recipeID) end
	return self.craftable.made[recipeID]
end

function ns.ListMixin:ForgetCounts()
	wipe(self.craftable.held)
	self.countsForgotten = true
end

-- A bag change moves only counts, as Blizzard's page redraws only its reagents for one (Blizzard_ProfessionsCrafting.lua:314).
function ns.ListMixin:Recount()
	self.countsForgotten = false
	local host = self.panel
	for _, frame in pairs(self.frames) do
		local recipeInfo = frame.isRow and frame.recipe
		if recipeInfo and not recipeInfo.isRank and self:CraftableCount(recipeInfo.recipeID) ~= frame.shownCount then
			frame:ShowRecipe(recipeInfo, host.selected, host.profession)
		end
	end
end

function ns.ListMixin:ShowEmpty()
	local empty = self.empty
	local none = #self.items == 0
	local nothing = none and self.panel.nothingFound
	empty.Head:SetShown(nothing)
	empty:ClearAllPoints()
	if nothing then
		empty:SetFontObject(GameFontHighlight)
		empty:SetText(L["Visit a trainer or vendor to find recipes."])
		empty:SetPoint("TOP", empty.Head, "BOTTOM", 0, -EMPTY_GAP)
	else
		empty:SetFontObject(GameFontNormal)
		empty:SetText(PROFESSIONS_NO_JOURNAL_ENTRIES)
		empty:SetPoint("TOP", self.scroll, "TOP", 0, -EMPTY_TOP)
	end
	empty:SetShown(none)
end

-- Only once every item in the view is placed, so nothing visible is half-placed.
function ns.ListMixin:Reveal()
	local scroll = self.scroll
	if scroll.revealed then return end
	scroll.revealed = true
	self:ShowEmpty()
	scroll:SetAlpha(1)
end

-- The chosen recipe's row in the middle of the view, though no frame is made for it yet.
function ns.ListMixin:PickOffset()
	local scroll = self.scroll
	local room = scroll:GetHeight()
	local selected = self.panel.selected
	if not selected or not room or room <= 0 then return 0 end
	for _, item in ipairs(self.items) do
		if item.recipe and item.recipe.recipeID == selected.recipeID then
			return math.max(0, math.min(item.top - (room - ROW_HEIGHT) / 2, self.child:GetHeight() - room))
		end
	end
	return 0
end

function ns.ListMixin:Finish()
	local host, scroll = self.panel, self.scroll
	self:Warm()
	self:ShowEmpty() -- a list kept shown through its rebuild skipped Reveal's own check
	log.working("list shown", "id", host.built, "rows", self.recipeCount, "groups", self.bandCount, "ms", self.ms, "passes", self.passes,
		"made", self.madeInFill, "frames", self.made, "active", self.rows:GetNumActive() + self.headings:GetNumActive(), "worst_frame_ms", scroll.worstStepMs, "max_items_frame", scroll.mostStepItems)
	ns.toolkit:TimeMs(ns.module, "panel build", self.ms) -- its passes, each timed as "list fill"
end

-- Items are in order of top, and bottoms follow, so a halving search holds.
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

-- Selecting a button has the window bind its whole button footer again, 4 ms (Deck, 71346; Blizzard_ProfessionsFrame.lua,
-- UpdateSmartNavFocus), so the heading under the cursor keeps its frame while it stays the same band of the same list.
function ns.ListMixin:KeepCursorFrame(index, item)
	local frame = self.orphan
	if not (frame and self.sameList) or item.recipe or frame.isRow or index ~= self.wantCursor or frame.band ~= item.band then return end
	self.orphan, self.wantCursor = false, false
	self.panel.Nav.lastFocused = index -- as selecting it would note
	return frame
end

function ns.ListMixin:Place(index)
	local item = self.items[index]
	local isRow = item.recipe ~= nil
	local frame = self:KeepCursorFrame(index, item) or self:Take(isRow and self.rows or self.headings)
	self:Adopt(frame)
	frame.index = index
	local child = self.child
	frame:SetPoint("TOPLEFT", child, "TOPLEFT", isRow and ROW_INDENT or 0, -item.top)
	frame:SetPoint("TOPRIGHT", child, "TOPRIGHT", -LIST_PAD, -item.top)
	frame:SetHeight(item.bottom - item.top)
	local host = self.panel
	if isRow then frame:ShowRecipe(item.recipe, host.selected, host.profession) else frame:ShowBand(item, host.profession) end
	frame:Show()
	self.frames[index] = frame
end
ns.ListMixin.Place = ns.toolkit:Timed(ns.module, "list place", ns.ListMixin.Place)

-- Cleared right after, so the window does not open on that button next time.
-- While an open list holds the cursor (ns.MakeDropList), only its own stops take it.
function ns.Retarget(target)
	local info = SmartNavigation and SmartNavigation.activeInfo
	if not (info and target) or ns.CombatRestricted() then return false end
	local list = ns.FocusedDropList()
	if list and not ns.InDropList(list, target) then return false end
	if SmartNavigation.currentButton ~= target then
		SmartNavigation:SetTargetButtonForFrame(info.frame, target)
		SmartNavigation:SetTargetButtonForFrame(info.frame, nil)
	end
	return true
end
ns.Retarget = ns.toolkit:Timed(ns.module, "list retarget", ns.Retarget)

-- The one the cursor is on stays, hidden but anchored, until the cursor is put on the same item of
-- the new list: a cursor on an unanchored frame has no place for SmartNavigation to move from.
-- It stays through every rebuild of a fight, which holds the cursor where it is.
function ns.ListMixin:Reset()
	local cursor = SmartNavigation and SmartNavigation.currentButton
	local frames = self.frames
	local isOurs = cursor and (cursor == self.orphan or cursor.index and frames[cursor.index] == cursor)
	local keep = isOurs and cursor or nil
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
ns.ListMixin.Reset = ns.toolkit:Timed(ns.module, "list reset", ns.ListMixin.Reset)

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

-- One budget a frame, for a fill, one more queued into it, the spare frames and Blizzard's read of the buttons: added up,
-- they took 10.3 to 12.0 ms as professions changed (Deck, 71619). Returns whether this frame's was still unopened.
function ns.ListMixin:OpenBudget(started)
	local now = GetTime()
	if self.budgetAt == now then return false end
	self.budgetAt, self.budgetStart = now, started
	return true
end

-- Frames that stay are never reassigned, so the cursor's button keeps showing its recipe.
function ns.ListMixin:Fill(frameStart)
	local host, scroll = self.panel, self.scroll
	if not (self.rows and host:IsShown()) or host.heldBack then return end -- held back, these are another profession's rows, unseen
	local frames, items, nav = self.frames, self.items, host.Nav
	local started = debugprofilestop()
	local now = GetTime()
	self:OpenBudget(frameStart or started)
	local budgetStart = self.budgetStart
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
	if self.wantCursor and frames[want] then
		local moved = ns.Retarget(frames[want])
		if moved then self.wantCursor = false end
		log.working("cursor kept", "index", want, "moved", moved)
	end
	-- An emptied list has no item to return to: the cursor goes to the arrow, whose boxes can fill the list again.
	if #items == 0 and self.orphan and self.orphan == cursor then
		local moved = ns.Retarget(host.Filters.arrow)
		log.working("cursor kept", "index", 0, "moved", moved)
	end
	if self.orphan and not self.wantCursor and self.orphan ~= (SmartNavigation and SmartNavigation.currentButton) then self:DropOrphan() end
	local placeMs = debugprofilestop() - started
	local syncStart = debugprofilestop()
	if changed then nav:Sync() end
	local syncMs = debugprofilestop() - syncStart
	local ms = debugprofilestop() - started
	self.ms = self.ms + ms
	self.passes = self.passes + 1
	scroll.worstStepMs, scroll.mostStepItems = math.max(scroll.worstStepMs, ms), math.max(scroll.mostStepItems, placed)
	if missing > 0 then
		self.Queue()
	elseif not self.finished then
		self.finished = true
		self:Finish()
	end
	self.madeInFill = self.madeInFill + self.made - madeBefore
	if placed + released > 0 then
		self.moves = self.moves + 1
		if now - self.tracedAt >= 0.25 then
			self.tracedAt = now
			log.working("window moved", "offset", offset, "first", low, "last", high, "of", #items, "placed", placed,
				"made", self.made - madeBefore, "released", released, "missing", missing, "moves", self.moves, "frames", self.made, "ms", ms,
				"place_ms", placeMs, "sync_ms", syncMs, "refresh_ms", nav.refreshMs, "make_ms", self.makeMs, "init_ms", self.initMs)
			self.moves = 0
		end
	end
end
ns.ListMixin.Fill = ns.toolkit:Timed(ns.module, "list fill", ns.ListMixin.Fill)

-- Made idle, so no fill or move makes one. The templates load with the first window, so this
-- follows its first fill.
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
	-- PLAYER_REGEN_ENABLED asks again, or Finish once the list is drawn.
	if InCombatLockdown() or not self.finished then
		self.warming = false
		return
	end
	local started, held = debugprofilestop(), {}
	if not self:OpenBudget(started) then
		RunNextFrame(self.RunWarmStep)
		return
	end
	local rows, headings = self.rows, self.headings
	local rowsWanted, headingsWanted = self.rowsWanted, self.headingsWanted
	for _, kind in ipairs({ { rows, rowsWanted }, { headings, headingsWanted } }) do
		local framePool, target = kind[1], kind[2]
		for _ = 1, target - framePool:GetNumActive() do
			if #held > 0 and debugprofilestop() - started >= BUILD_BUDGET_MS then break end
			held[#held + 1] = { framePool, self:Take(framePool) }
			self:Adopt(held[#held][2])
		end
	end
	for _, entry in ipairs(held) do entry[1]:Release(entry[2]) end
	ns.toolkit:Time(ns.module, "list warm", started)
	local more = false
	for _, kind in ipairs({ { rows, rowsWanted }, { headings, headingsWanted } }) do
		if kind[1]:GetNumActive() + self:IdleCount(kind[1]) < kind[2] then more = true end
	end
	if more then
		RunNextFrame(self.RunWarmStep)
	else
		self.warming, self.warmed = false, true
		RunNextFrame(self.panel.Nav.RunSync) -- the adopted frames are not in Blizzard's button list until it looks again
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

-- For an item that may have no frame: offsets in the content, where ScrollIntoView reads screen edges.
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

-- A new profession stays hidden until the view is placed; a shown list of the same profession
-- is filled in place, so a content change never blanks it.
function ns.ListMixin:Rebuild(frameStart, rowCount, headingCount, height, sameProfession)
	local scroll = self.scroll
	self.recipeCount, self.bandCount = rowCount, headingCount
	self.ms, self.passes, self.finished, self.madeInFill = 0, 0, false, 0
	self.settingUp = true
	self.sameList = sameProfession
	self:Reset()
	scroll.worstStepMs, scroll.mostStepItems = 0, 0
	self.child:SetHeight(math.max(height, 1))
	self.empty:Hide()
	self.empty.Head:Hide()
	-- A page turned away from and back leaves the list hidden and still marked as shown.
	local keepShown = scroll.revealed and sameProfession and scroll:GetAlpha() > 0
	if not keepShown then
		scroll:SetAlpha(0)
		scroll.revealed = false
	end
	if not sameProfession then scroll:SetVerticalScroll(self:PickOffset()) end
	self.settingUp = false
	self:Fill(frameStart)
end

-- The recipes the search and the filters show, and the folded search.
function ns.ListMixin:CollectRecipes(recipes)
	local found = {}
	-- "Have materials" and "Show unlearned" are left out: nothing here is makeable, and Forever turns
	-- Show unlearned off by default, which would empty the panel. Skill-up reads the difficulty color,
	-- since a recipe not yet learned never reports that it can skill up.
	local search = CaseAccentInsensitiveParse(ProfessionsFrame.CraftingPage.RecipeList.SearchBox:GetText())
	local skillUpOnly = C_TradeSkillUI.GetOnlyShowSkillUpRecipes()
	local firstCraftOnly = C_TradeSkillUI.GetOnlyShowFirstCraftRecipes()
	local on = {}
	for _, filter in ipairs(FILTERS) do on[filter.key] = ns.ListFilter(filter.key) end
	local profession = self.panel.profession
	for _, recipeInfo in ipairs(recipes) do
		if skillUpOnly and not ns.FreshDifficulty(recipeInfo) then self.panel:AskAgain() end
		if (search == "" or recipeInfo.searchName:find(search, 1, true))
			and not (skillUpOnly and recipeInfo.relativeDifficulty == Enum.TradeskillRelativeDifficulty.Trivial)
			and not (firstCraftOnly and not recipeInfo.firstCraft)
			and Passes(recipeInfo, on, profession, self.panel) then
			found[#found + 1] = recipeInfo
		end
	end
	return found, search
end

-- The rank rows the search shows (ns.BandRanks): a rank is no craft, so the skill-up and first-craft filters, which read
-- a recipe's difficulty and first craft, pass it (docs/design.md, "Ranks").
function ns.ListMixin:CollectRanks(ranks, search)
	if search == "" then return ranks end
	local shown = {}
	for _, rank in ipairs(ranks) do
		if rank.searchName:find(search, 1, true) then shown[#shown + 1] = rank end
	end
	return shown
end

-- ranks: rank rows in band order, each first under its band's heading; a band with a rank row shows with no recipes.
-- A heading's count is of its recipes only.
function ns.ListMixin:LayOut(found, search, ranks)
	local newItems, parts, top = {}, { self.panel.profession.professionID, search }, LIST_PAD
	local rowCount, headingCount = 0, 0
	local index, rankIndex = 1, 1
	while index <= #found or ranks[rankIndex] do
		local band = found[index] and ns.BandOf(ns.SkillOf(found[index]))
		local rank = ranks[rankIndex]
		if rank and not (band and band < rank.band) then band = rank.band end
		if not (rank and rank.band == band) then rank = nil end
		local last = index - 1
		while found[last + 1] and ns.BandOf(ns.SkillOf(found[last + 1])) == band do last = last + 1 end
		local open = self:IsOpen(band)
		headingCount = headingCount + 1
		newItems[#newItems + 1] = { band = band, open = open, count = last - index + 1, top = top, bottom = top + HEADING_HEIGHT }
		parts[#parts + 1] = (open and "+" or "-") .. band .. "x" .. (last - index + 1)
		top = top + HEADING_HEIGHT + ROW_SPACING
		if open then
			top = top + TOP_PAD + ROW_SPACING
			if rank then
				rowCount = rowCount + 1
				newItems[#newItems + 1] = { recipe = rank, top = top, bottom = top + ROW_HEIGHT }
				parts[#parts + 1] = rank.recipeID
				top = top + ROW_HEIGHT + ROW_SPACING
			end
			for at = index, last do
				rowCount = rowCount + 1
				newItems[#newItems + 1] = { recipe = found[at], top = top, bottom = top + ROW_HEIGHT }
				parts[#parts + 1] = found[at].recipeID
				top = top + ROW_HEIGHT + ROW_SPACING
			end
			top = top + BOTTOM_PAD + ROW_SPACING
		end
		if rank then rankIndex = rankIndex + 1 end
		index = last + 1
	end
	return newItems, table.concat(parts, ","), rowCount, headingCount, top + LIST_PAD
end

-- Read when shown, since the window can be a different size. The details and the Map Pin strip
-- are fixed, so choosing a recipe moves nothing under the cursor.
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
