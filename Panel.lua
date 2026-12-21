local addonName, ns = ...
local L = ns.L
local FRAME_INSET, CONTENT_TOP, PANEL_WIDTH = ns.layout.FRAME_INSET, ns.layout.CONTENT_TOP, ns.layout.PANEL_WIDTH

-- The player-facing list of unlearned recipes: a panel of our own beside the Professions window,
-- never a write into Blizzard's list (docs/design.md, "Gamepad").

-- PortraitFrameTemplate's left corners overhang by this (NineSliceLayouts.lua); kept off the tabs.
local CORNER_OVERHANG = 13
local PANEL_GAP = 2 + CORNER_OVERHANG
local PORTRAIT_ICON = "Interface\\Icons\\INV_Gizmo_01"
-- The overview tab's drop below the top (Blizzard_ProfessionsFrame.xml); the panel lifts by it.
local TAB_TOP_OFFSET = 60
-- RecipeList's top in Blizzard_ProfessionsCrafting.xml; the window's own is read when shown.
local LIST_TOP_DEFAULT = 72
-- The template's fill at 5, -3, 441 wide, inside its 451 px Border art (Blizzard_ProfessionsRankBar.xml): 5 px of art each side.
local BAR_FILL_LEFT, BAR_FILL_TOP, TEMPLATE_FILL_WIDTH, TEMPLATE_ART_WIDTH = 5, 3, 441, 451
local BAR_FILL_INSET = TEMPLATE_ART_WIDTH - TEMPLATE_FILL_WIDTH
local RANK_BAR_HEIGHT = 18 -- the window's rank bar, whose line ours keeps
-- The window's portrait hangs 5 left of and 7 above its corner (SharedUIPanelTemplates.xml).
local PORTRAIT_SIZE, PORTRAIT_LEFT = 62, 5
local RANK_BAR_CLEARANCE = 4
local RANK_BAR_LEFT = PORTRAIT_SIZE - PORTRAIT_LEFT + RANK_BAR_CLEARANCE
local BAR_WIDTH = PANEL_WIDTH - 2 * RANK_BAR_LEFT
local BAR_FILL_WIDTH = BAR_WIDTH - BAR_FILL_INSET
local WAIT_SECONDS = 1 -- names and factions may still be loading when the window opens
-- The window's own art, which Camelot hides: the page atlas at 3, -21 (Blizzard_ProfessionsFrame.xml)
-- and the schematic's sliced border (Blizzard_ProfessionsRecipeSchematicForm.xml).
local PAGE_ATLAS, PAGE_LEFT, PAGE_TOP, PAGE_WIDTH, PAGE_RIGHT_GAP = "Profession-Background-Template2", 3, 21, 665, 5
local PAGE_BOTTOM_GAP = 3 -- the page's 570 height in the window's 594
local WINDOW_BACKGROUND = "Profession-Background-Overview" -- Blizzard_ProfessionsFrame.lua
-- The toggle is the window's link button's form (Blizzard_ProfessionsCrafting.xml:356-382, ProfessionsLinkButtonMixin in
-- Blizzard_ProfessionsCrafting.lua:31-51): 23 px, a square background by state on BACKGROUND, the icon centred on ARTWORK.
-- Its level is the character window's side-pane toggle's, over the window's border (Camelot/CharacterFrame.xml).
local TOGGLE_SIZE, TOGGLE_LEVEL = 23, 510
local TOGGLE_NORMAL, TOGGLE_HOVER = "common-button-tertiary-square-normal", "common-button-tertiary-square-hover"
local TOGGLE_PRESSED = "common-button-tertiary-square-pressed"
-- The square fills the button in every state, as the link button's unanchored Background does: its 34 px atlas draws
-- at 23 (docs/design.md, "Toggle"). The icon is three quarters of the square, rounded to odd to centre on whole pixels.
local TOGGLE_ICON_SHARE = 0.75
local ICON_CROP = 0.078125 -- an item icon's border cut from each side (ItemButtonTemplate.xml, CircularGiantItemButtonTemplate)
-- The link button's place on the rank bar (Blizzard_ProfessionsCrafting.xml). Its 2 px under the HIGH strata bar are
-- clear in both arts (docs/design.md, "Toggle").
local LINK_X, LINK_Y = -2, -4
-- Puts the toggle's square as far from the link button's as the link button's is from the rank bar's art: the bar's
-- frame art is clear 5 px at its right, the square 3 of its 34 texels a side, 2 at 23 px, so 5 + 2 = 2 + 3 + 2
-- (docs/design.md, "Toggle"). Where the Gamepad UI hides the link button the toggle takes its place.
local TOGGLE_GAP = 3
-- The filter arrow is the spell book's settings arrow (Blizzard_PlayerSpells/Camelot/SpellBook/Blizzard_SpellBookTemplates.xml:63,
-- SpellBookSettingsDropdownTemplate), whose art and size are UIPanelArrowDropdownButtonTemplate's
-- (Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:2336): the icon at its atlas size, the same atlas added at 0.4
-- as the highlight, nudged 1 right and 1 down while pressed (SharedUIPanelTemplates.lua, UIPanelIconDropdownButtonMixin).
local ARROW_WIDTH, ARROW_HEIGHT, ARROW_ATLAS, ARROW_HIGHLIGHT_ALPHA = 15, 16, "common-dropdown-a-button", 0.4
-- The spell book's search box ends 5 left of the arrow (Blizzard_SpellBookTemplates.xml:74, SpellBookSearchBoxTemplate);
-- the discovery bar stands where the box does.
local ARROW_GAP = 5
-- The arrow art's visible box sits 2 px above its texture's middle, its shadow below (measured on the Deck, docs/design.md,
-- "Filter arrow"); Blizzard likewise draws the shadowed arrow 2 below its button's middle
-- (Blizzard_Menu/Mainline/MenuTemplates.xml:41-52, WowStyle1ArrowDropdownTemplate).
local ARROW_ART_DROP = 2
-- A source box's row mark sits in a column at the entry's right, its label at the box's usual place, as the minimap's tracking menu
-- draws a checkbox's icon (Blizzard_Minimap/Mainline/Minimap.lua:784-818, CreateCheckboxWithIcon).
local FILTER_MARK_GAP = 8 -- between the widest label and the marks' column, set by eye
-- The reset mark (Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:867-871, UIResetButtonTemplate, 23 px) at the
-- size it has on a 22 px tall dropdown button (SharedUIPanelTemplates.xml:879-880, UIResettableDropdownButtonTemplate, 93 by
-- 22), scaled to the arrow's height so it covers a corner as there and the arrow stays seen; its middle on the top right
-- corner, 3 px in, scaled the same (SharedUIPanelTemplates.lua:973-974).
local RESET_SCALE = ARROW_HEIGHT / 22
local RESET_SIZE, RESET_X = math.floor(23 * RESET_SCALE + 0.5), -math.floor(3 * RESET_SCALE + 0.5)
local RESET_ATLAS, RESET_HIGHLIGHT_ALPHA = "auctionhouse-ui-filter-redx", 0.4
-- The mark takes clicks only up to the arrow's centre lines, so the arrow's middle and its lower and left parts stay the
-- arrow's: a stray press there would reset every box. From the mark's left edge to the arrow's vertical centre line, and
-- from its bottom edge to the arrow's horizontal one.
local RESET_HIT_LEFT = math.max(0, RESET_SIZE / 2 - RESET_X - ARROW_WIDTH / 2)
local RESET_HIT_BOTTOM = math.max(0, RESET_SIZE / 2 - ARROW_HEIGHT / 2)
-- A section of Blizzard's menus: a divider, then a title (Blizzard_Menu/MenuVariants.lua:22-29, CreateDivider: the tooltip
-- divider, 13 high across the entry; MenuTemplates.lua:294-303, CreateTitle: GameFontHighlight at the left).
local SECTION_DIVIDER, SECTION_DIVIDER_HEIGHT = "Interface\\Common\\UI-TooltipDivider-Transparent", 13

-- Any box away from its default: only those are saved (List.lua, ns.SetListFilter).
local function FiltersChanged()
	return ns.options ~= nil and ns.options.listFilters ~= nil
end

-- The list's slots: each filter, before a section's first filter its divider and title (List.lua, LIST_FILTERS), and
-- while a box is away from its default a divider and the reset entry last, so the boxes above never move under the cursor.
local function FilterSlots()
	local slots, section = {}, nil
	for _, filter in ipairs(ns.LIST_FILTERS) do
		if filter.section ~= section then
			section = filter.section
			slots[#slots + 1] = { divider = true }
			slots[#slots + 1] = { title = section }
		end
		slots[#slots + 1] = { filter = filter }
	end
	if FiltersChanged() then
		slots[#slots + 1] = { divider = true }
		slots[#slots + 1] = { reset = true }
	end
	return slots
end

local panel -- made on the window's first page
local waitingInit = false -- that page's info, when it came in combat

-- Closed stays closed for this character until the player opens it again (docs/data.md, "Layers").
local function Closed()
	return ns.options ~= nil and ns.options.panelClosed == true
end

-- ANCHOR_RIGHT would clamp the tooltip over the panel at the screen's edge,
-- so with no room on the right it goes left of the panel, level with the hovered frame.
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

-- The list is placed before the details are drawn: opening or closing them changes its room.
ns.PanelMixin = {}
function ns.PanelMixin:ShowDetails()
	local wasOpen = self.Details:IsShown()
	self.List:PlaceList()
	if self.selected and not wasOpen then RunNextFrame(self.List.RunScrollToSelected) end
	self.Details:Fill(self.selected, self.profession)
end

-- Learned over learned plus found and unlearned, so the bar fills as the character learns them.
-- The count is the list's own, so it names nothing the show rule hides.
local DiscoveryBarMixin = {}

function DiscoveryBarMixin:UpdateDiscovery(unlearned, learned)
	local key = ("%s:%d:%d"):format(self.panel.profession.professionID, unlearned, learned)
	if key == self.shownKey then return end
	self.shownKey = key
	local total = learned + unlearned
	local share = total > 0 and learned / total or 0
	self.Fill:SetShown(share > 0)
	-- Over the fill's width, so a full share ends where the fill does; the template's spans its frame (GetMaskWidth).
	self.Mask:SetWidth(math.max(BAR_FILL_WIDTH * share, 1))
	self.text:SetText(L["%d %s"]:format(unlearned, PROFESSIONS_CATEGORY_UNLEARNED))
end

function DiscoveryBarMixin:OnEnter()
	ns.OwnTooltip(self)
	GameTooltip_AddNormalLine(GameTooltip, L["Recipes you have found and can still learn in this profession."])
	GameTooltip:Show()
end

-- The list's filters (List.lua, LIST_FILTERS) as checkboxes in our own list under the arrow, on Map Pin's machinery
-- (Details.lua, ns.OpenDropList). A menu or dropdown would taint (docs/design.md, "Gamepad").
local FiltersMixin = {}

function FiltersMixin:Init(host, bar)
	self.panel = host
	self.open = false -- a press toggles it, focus never does
	self.menu = false
	self.entries = {}
	local arrow = CreateFrame("Button", nil, bar)
	self.arrow = arrow
	Mixin(arrow, ns.NavStopMixin)
	arrow.navKind = "arrow"
	arrow:SetSize(ARROW_WIDTH, ARROW_HEIGHT)
	-- Beside the bar as the link button sits beside the window's (LINK_Y): the bar's visible body, 13 px under its frame's
	-- top (measured on the Deck), is centred on that line.
	arrow:SetPoint("LEFT", bar, "RIGHT", ARROW_GAP, LINK_Y)
	arrow.Icon = arrow:CreateTexture(nil, "ARTWORK")
	arrow.Icon:SetAtlas(ARROW_ATLAS, TextureKitConstants.UseAtlasSize)
	arrow.Icon:SetPoint("CENTER", 0, -ARROW_ART_DROP)
	local highlight = arrow:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAtlas(ARROW_ATLAS, TextureKitConstants.UseAtlasSize)
	highlight:SetBlendMode("ADD")
	highlight:SetAlpha(ARROW_HIGHLIGHT_ALPHA)
	highlight:SetPoint("CENTER", arrow.Icon)
	arrow:SetScript("OnMouseDown", function(control) if control:IsEnabled() then control.Icon:AdjustPointsOffset(1, -1) end end)
	arrow:SetScript("OnMouseUp", function(control) if control:IsEnabled() then control.Icon:AdjustPointsOffset(-1, 1) end end)
	arrow:SetScript("OnClick", function()
		-- Keys reach the open list through a call the client restricts in combat, as Map Pin's (Details.lua).
		if ns.CombatRestricted() then return end
		self.open = not self.open
		-- A dropdown's own open and close sounds (Blizzard_Menu/DropdownButton.lua:315, :321; MenuVariants.lua).
		PlaySound(self.open and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		if self.open then host.Details.Pins:Close() end -- one list open at a time, as Blizzard's menus
		self:Update()
	end)
	-- The cursor never stops on it, as on Blizzard's, whose filter button and its children are ignored
	-- (Blizzard_ProfessionsRecipeList.xml:32-35, smartNavigationIgnored); the open list's last entry resets instead.
	local reset = CreateFrame("Button", nil, arrow)
	self.resetButton = reset
	reset:Hide()
	reset:SetSize(RESET_SIZE, RESET_SIZE)
	reset:SetPoint("CENTER", arrow, "TOPRIGHT", RESET_X, 0)
	reset:SetHitRectInsets(RESET_HIT_LEFT, 0, 0, RESET_HIT_BOTTOM)
	reset.Icon = reset:CreateTexture(nil, "ARTWORK")
	reset.Icon:SetAtlas(RESET_ATLAS)
	reset.Icon:SetAllPoints()
	local resetHighlight = reset:CreateTexture(nil, "HIGHLIGHT")
	resetHighlight:SetAtlas(RESET_ATLAS)
	resetHighlight:SetBlendMode("ADD")
	resetHighlight:SetAlpha(RESET_HIGHLIGHT_ALPHA)
	resetHighlight:SetAllPoints()
	reset:SetScript("OnClick", function() self:Reset() end)
	host.Nav:Prepare(arrow, reset)
	self:UpdateReset()
end

-- Every box back to its default, as the reset mark does (Blizzard_Menu/MenuTemplates.lua:913-924,
-- WowDropdownFilterBehaviorMixin:OnLoad): saved, the list rebuilt once and the open list closed. Not in combat, as the arrow.
function FiltersMixin:Reset()
	if InCombatLockdown() or not FiltersChanged() then return end
	ns.options.listFilters = nil
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	ns.toolkit:Trace(ns.module, "filters reset")
	self:Close()
	self:UpdateReset()
	self.panel.Request()
end

-- Shown only while a box is away from its default (MenuTemplates.lua:945-949, ValidateResetState).
function FiltersMixin:UpdateReset()
	self.resetButton:SetShown(FiltersChanged())
end

function FiltersMixin:MakeEntry()
	local filters = self
	local entry, text = ns.MakeDropEntry(self.menu, "filter")
	ns.MakeDropCheck(entry, text)
	entry.Mark = { Texture = entry:CreateTexture(nil, "ARTWORK") }
	-- Checked stays open, as Blizzard's menu checkbox (MenuTemplates.lua, CreateCheckbox: MenuResponse.Refresh).
	entry:SetScript("OnClick", function(pressed)
		if not pressed.filter then return filters:Reset() end
		local on = not ns.ListFilter(pressed.filter.key)
		ns.SetListFilter(pressed.filter, on)
		ns.SetDropCheck(pressed, on)
		PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) -- MenuVariants.lua
		ns.toolkit:Trace(ns.module, "filter toggled", "filter", pressed.filter.key, "on", on)
		-- The reset entry comes or goes with the first change or the last undone.
		if #filters.slots ~= #FilterSlots() then filters:Update() else filters:UpdateReset() end
		filters.panel.Request()
	end)
	return entry
end

-- Open under the arrow, as wide as its widest entry, clamped to the screen as Blizzard's menus are (Menu.lua,
-- SetClampedToScreen after FlipPositionIfOffscreen): the arrow is near the panel's right edge.
function FiltersMixin:Update()
	self:UpdateReset()
	if not (self.open and self.arrow:IsVisible()) then
		self.open = false
		if self.menu and self.menu:IsShown() then
			self.menu:Hide()
			-- Back to the arrow, as Blizzard's menus give focus back to the control that opened them.
			if ns.DropCursorIn(self.entries) then ns.Retarget(self.arrow) end
		end
		self.panel.Nav:Sync()
		return
	end
	if not self.menu then
		self.menu = ns.MakeDropList(self.panel, function() self:Close() end)
		self.menu:SetClampedToScreen(true)
		-- Blizzard's filter menus set no scroll mode (Blizzard_Professions.lua, Blizzard_TrainerUI.lua): no 8-entry cap.
		self.menu.uncapped = true
	end
	local slots = FilterSlots()
	self.slots = slots
	for _, part in pairs(self.parts or {}) do part:Hide() end
	-- The marks' column: as wide as the widest, each mark centred in it, so marks of different widths share a centre line.
	local column = 0
	for _, filter in ipairs(ns.LIST_FILTERS) do
		if filter.mark then column = math.max(column, ns.MarkWidth(filter.mark)) end
	end
	ns.OpenDropList(self.menu, self.arrow, 0, 0, 0, self.entries, #slots, self.MakeEntry, self, function(entry, index)
		local slot = slots[index]
		local filter = slot.filter
		entry.filter = filter or false
		ns.SetDropCheckShown(entry, filter ~= nil)
		entry.Mark.Texture:SetShown(filter ~= nil and filter.mark ~= nil)
		if slot.reset then
			entry:SetText(CONTEXT_ACTION_LABEL_RESET_FILTERS)
			return entry.Label:GetUnboundedStringWidth() or 0
		end
		if not filter then return self:SectionPart(index, slot), true end
		local label = filter.label or ns.sourceTypes[filter.mark].label
		entry:SetText(filter.color and filter.color:WrapTextInColorCode(label) or label)
		ns.SetDropCheck(entry, ns.ListFilter(filter.key))
		local mark = filter.mark
		entry.Mark.Texture:SetShown(mark ~= nil)
		if not mark then return ns.DropCheckWidth(entry) end
		ns.ApplyMark(entry.Mark, mark)
		ns.SetMarkStrength(entry.Mark, true)
		entry.Mark.Texture:SetPoint("CENTER", entry, "RIGHT", -column / 2, 0)
		entry.Label:SetPoint("RIGHT", entry, "RIGHT", -(column + FILTER_MARK_GAP), 0)
		return ns.DropCheckWidth(entry) + FILTER_MARK_GAP + column
	end)
	self.panel.Nav:Sync()
end

-- A section's divider or title in an entry's slot: no Button, so the cursor never stops on it. Returns the width it asks.
function FiltersMixin:SectionPart(index, slot)
	self.parts = self.parts or {}
	local key = index .. ":" .. (slot.title or "divider")
	local part = self.parts[key]
	if not part then
		part = CreateFrame("Frame", nil, self.menu.content)
		part.Text = false
		if slot.divider then
			local divider = part:CreateTexture(nil, "ARTWORK")
			divider:SetTexture(SECTION_DIVIDER)
			divider:SetPoint("LEFT")
			divider:SetPoint("RIGHT")
			divider:SetHeight(SECTION_DIVIDER_HEIGHT)
		else
			part.Text = part:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			part.Text:SetPoint("LEFT")
			part.Text:SetText(slot.title)
		end
		self.parts[key] = part
	end
	part:ClearAllPoints()
	part:SetPoint("TOPLEFT", self.menu.content, "TOPLEFT", 0, ns.DropSlotTop(index))
	part:SetPoint("BOTTOMRIGHT", self.menu.content, "TOPRIGHT", 0, ns.DropSlotTop(index + 1))
	part.slot = index
	part:Show()
	return part.Text and part.Text:GetUnboundedStringWidth() or 0
end

function FiltersMixin:Close()
	if not self.open then return end
	self.open = false
	self:Update()
end

-- The list would show again with the panel, with nothing left to close it; the caller clears the jumps.
function FiltersMixin:Dismiss()
	self.open = false
	if self.menu then self.menu:Hide() end
end

function ns.PanelMixin:SelectRecipe(recipeInfo)
	self.Nav:Hold()
	self.selected = recipeInfo
	if self.profession then self.lastPick[self.profession.professionID] = recipeInfo.recipeID end
	self.Details.Pins:Close()
	self.Filters:Close()
	ns.toolkit:Trace(ns.module, "recipe selected", "id", recipeInfo.recipeID)
	for _, frame in pairs(self.List.frames) do
		if frame.recipe then frame:SetSelected(frame.recipe.recipeID == recipeInfo.recipeID) end
	end
	self:ShowDetails()
	self.Nav:Sync() -- the details may be unchanged while the row to go back to is not
	self.Nav:Unhold()
end

-- A selected recipe or rank that left the list is cleared; one still there, its band closed or not, becomes the
-- list's copy.
function ns.PanelMixin:ReconcileSelection(found, ranks)
	if not self.selected then return end
	local kept
	for _, rows in ipairs({ found, ranks }) do
		for _, recipeInfo in ipairs(rows) do
			if recipeInfo.recipeID == self.selected.recipeID then kept = recipeInfo end
		end
	end
	self.selected = kept or false
end

-- Nothing of the last profession stays up to be read or chosen.
function ns.PanelMixin:HoldBack(reason)
	local professionID = self.profession.professionID
	if self.built == professionID or self.heldBack == professionID then return end
	self.heldBack = professionID
	self:AskAgain()
	local list, bar = self.List, self.DiscoveryBar
	list.scroll:SetAlpha(0)
	bar.shownKey = false
	-- An empty list's words and bar stay until the next list is
	-- ready, so going from one empty list to another redraws nothing.
	if not list.empty:IsShown() then
		bar.Fill:Hide()
		bar.text:SetText("")
	end
	self:ShowDetails() -- no recipe is chosen yet, so the details close
	ns.toolkit:Trace(ns.module, "profession open", "id", self.profession.professionID, "list", "waiting", "reason", reason)
end

-- What was drawn no longer stands: the next update draws again whatever its inputs. Asked while drawing, by a part whose
-- data has not loaded, it holds past that draw.
function ns.PanelMixin:AskAgain()
	self.settled, self.unsure = false, true
end

local function FilterBits()
	local bits = 0
	for index, filter in ipairs(ns.LIST_FILTERS) do
		if ns.ListFilter(filter.key) then bits = bits + 2 ^ index end
	end
	return bits
end

-- Every input a full draw reads, compared by value with the last draw's: the page's Init hands a new profession table each
-- time. The bags and bank are apart (List.lua, Recount). What is not here calls AskAgain.
function ns.PanelMixin:InputsMoved(...)
	local drawn, moved = self.drawn, false
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		if drawn[index] ~= value then drawn[index], moved = value, true end
	end
	return moved
end

function ns.PanelMixin:Update()
	local frameStart = debugprofilestop()
	-- Runs while the panel is hidden too: a find, a learned recipe or a search can bring it back.
	if not (self.wanted and self.profession) or Closed() then return end
	-- Learned recipes are read only while Already Known is ticked.
	local withLearned = ns.ListFilter("learned")
	--@debug@
	local stage = debugprofilestop()
	--@end-debug@
	-- The discovery bar counts the unlearned recipes listed alone, so no filter moves it.
	local list, complete, learned, unlearned = ns.GetListedRecipes(self.profession, withLearned)
	--@debug@
	ns.PerfMs("panel update list", debugprofilestop() - stage)
	stage = debugprofilestop()
	--@end-debug@
	-- Not ready: the client's list update comes back through the events below.
	-- Until then the last profession's rows and count must not stay on screen to be chosen.
	if not list then
		-- Kept up while its recipes are read again (a learned recipe or an option clears the summaries), so a craft
		-- never blanks it; the read's end refreshes the same content in place.
		if self.built == self.profession.professionID and self.shownSignature and self.List.scroll.revealed then
			ns.toolkit:Trace(ns.module, "list kept", "id", self.profession.professionID, "reason", "reread")
			return
		end
		self.List.scroll:SetAlpha(0)
		self:HoldBack("list not ready")
		self:AskAgain() -- hidden here, so the same list must draw again
		self.shownSignature = false
		return
	end
	-- Names or factions still loading: hold the list back for up to WAIT_SECONDS. The client's own events
	-- end the wait early, so the list is drawn once rather than shown and redrawn.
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
	local profession, page = self.profession, ProfessionsFrame.CraftingPage.RecipeList
	local bandRanks = ns.BandRanks(profession, withLearned) -- one table until a rank, its source or the cap changes
	local moved = self:InputsMoved(self.selected and self.selected.recipeID, list, bandRanks, learned, unlearned, complete, profession.professionID, profession.skillLevel, ns.SkillChanges(),
		UnitLevel("player"), C_Map.GetBestMapForUnit("player"), page.SearchBox:GetText(), C_TradeSkillUI.GetOnlyShowSkillUpRecipes(), C_TradeSkillUI.GetOnlyShowFirstCraftRecipes(),
		FilterBits(), page:GetHeight(), self:GetHeight())
	if not moved and self.settled and self:IsShown() then
		if self.List.countsForgotten then
			self.List:Recount()
			self.Details:Recount()
		end
		return
	end
	self.settled, self.unsure, self.List.countsForgotten = false, false, false
	local found, search = self.List:CollectRecipes(list)
	local ranks = self.List:CollectRanks(bandRanks, search)
	-- A ready list shows, empty or not: a panel that goes away with nothing found yet reads as broken. A list the
	-- filters empty says the window's sentence for its own filters.
	self.nothingFound = #list == 0
	self.bare = false
	self:UpdateVisibility()
	if not self:IsShown() then return end -- another window holds the center
	self.List:PlaceList()
	self.DiscoveryBar:UpdateDiscovery(unlearned, learned)
	self:ReconcileSelection(found, ranks)
	local newItems, signature, rowCount, headingCount, height = self.List:LayOut(found, search, ranks)
	--@debug@
	ns.PerfMs("panel update layout", debugprofilestop() - stage)
	stage = debugprofilestop()
	--@end-debug@
	-- A recipe is always chosen while the list has one, as the window opens on one: the last one chosen
	-- in this profession, else the first. The details then never open or close under the cursor. A rank row
	-- is chosen only as the last pick, or when the list holds nothing else, a rank not reached before one reached
	-- (docs/design.md, "Ranks").
	if not self.selected then
		local first, firstRank, firstReached, last
		for _, item in ipairs(newItems) do
			local recipe = item.recipe
			if recipe then
				if not recipe.isRank then
					first = first or recipe
				elseif recipe.learned then
					firstReached = firstReached or recipe
				else
					firstRank = firstRank or recipe
				end
				if recipe.recipeID == self.lastPick[self.profession.professionID] then last = recipe end
			end
		end
		self.selected = last or first or firstRank or firstReached or false
	end
	self.drawn[1] = self.selected and self.selected.recipeID -- the pick this draw made or dropped
	self.Nav:Hold()
	self:ShowDetails()
	--@debug@
	ns.PerfMs("panel update details", debugprofilestop() - stage)
	--@end-debug@
	local area = self.List
	area.items = newItems
	if signature == self.shownSignature then
		area:Refresh()
		area:Fill(frameStart)
		self.Nav:Unhold()
		self.settled = not self.unsure
		return
	end
	self.shownSignature = signature
	self.Nav:ClearForRebuild() -- the fill sets the list's jumps again
	local sameProfession = self.built == self.profession.professionID
	local selected = self.selected
	self.Nav:ForgetFocus(not sameProfession, selected and selected.recipeID == self.lastPick[self.profession.professionID])
	if not sameProfession then
		self.built = self.profession.professionID
		self.heldBack = false
	end
	--@debug@
	stage = debugprofilestop()
	--@end-debug@
	area:Rebuild(frameStart, rowCount, headingCount, height, sameProfession)
	self.Nav:Unhold()
	self.settled = not self.unsure
	--@debug@
	ns.Perf("panel update rebuild", stage)
	--@end-debug@
end

-- Another window beside Professions takes the center slot, or one before it (the world map)
-- pushes Professions out of the left slot: the panel steps aside until Blizzard lays its
-- windows out again. The Gamepad UI shows one window at a time, so this never triggers there.
function ns.PanelMixin:UpdateVisibility()
	local left, center = GetUIPanel("left"), GetUIPanel("center")
	local covered = (center and center ~= ProfessionsFrame) or (left and left ~= ProfessionsFrame)
	self:SetShown(self.wanted and not Closed() and not covered and not self.bare)
	self:UpdateToggle()
end

-- The link button's atlases (Blizzard_ProfessionsCrafting.lua:31-51) in a dropdown's order: pressed over hover, hover,
-- held down off the button, then normal (Blizzard_Menu/Mainline/MenuTemplates.lua:2-17, GetWowStyle1ArrowButtonState).
-- Open holds the pressed square under hover, as a micro button stays pushed while its window is open
-- (Blizzard_MicroMenu/Mainline/MainMenuBarMicroButtons.lua:482; docs/design.md, "Toggle"). Over is set by OnEnter,
-- which the gamepad cursor runs too (FocusEnter, SmartNavigation.lua:747-751).
local function ToggleLook(toggle)
	local atlas = TOGGLE_NORMAL
	if toggle.down then
		atlas = TOGGLE_PRESSED
	elseif toggle.over then
		atlas = TOGGLE_HOVER
	elseif not Closed() then
		atlas = TOGGLE_PRESSED
	end
	toggle.Background:SetAtlas(atlas)
end

-- Placed by reading the window's position only: after the link button, or in its place when it is hidden.
function ns.PanelMixin:UpdateToggle()
	local page, toggle = ProfessionsFrame.CraftingPage, self.Toggle
	toggle:ClearAllPoints()
	if page.LinkButton:IsShown() then
		toggle:SetPoint("LEFT", page.LinkButton, "RIGHT", TOGGLE_GAP, 0)
	else
		toggle:SetPoint("LEFT", page.RankBar, "RIGHT", LINK_X, LINK_Y)
	end
	ToggleLook(toggle)
	toggle:SetShown(self.wanted)
end

-- As CharacterFrameRightPaneToggleButtonMixin, with the addon's name over Blizzard's Show or Hide.
local function ToggleTooltip(button)
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ns.module.title)
	GameTooltip_AddNormalLine(GameTooltip, Closed() and SHOW or HIDE)
	GameTooltip:Show()
end

-- A child of the window, as the panel: Blizzard's navigation looks for buttons only among the open window's
-- descendants (Blizzard_GamepadSmartNavigation/Utility.lua, FindButtons), and a closed panel hides its own.
function ns.PanelMixin:MakeToggle()
	local toggle = CreateFrame("Button", nil, ProfessionsFrame)
	self.Toggle = toggle
	toggle:Hide()
	toggle:SetSize(TOGGLE_SIZE, TOGGLE_SIZE)
	toggle:SetFrameLevel(TOGGLE_LEVEL)
	toggle.Background = toggle:CreateTexture(nil, "BACKGROUND")
	toggle.Background:SetAllPoints()
	local icon = toggle:CreateTexture(nil, "ARTWORK")
	toggle.Icon = icon
	icon:SetTexture(PORTRAIT_ICON)
	icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
	local side = 2 * math.floor(TOGGLE_SIZE * TOGGLE_ICON_SHARE / 2) + 1
	icon:SetSize(side, side)
	icon:SetPoint("CENTER")
	toggle.over, toggle.down = false, false
	-- Over and down are kept as ButtonStateBehaviorMixin keeps them (Blizzard_SharedXMLBase/ButtonStateBehavior.lua).
	toggle:SetScript("OnShow", function(button) button.over, button.down = false, false; ToggleLook(button) end)
	toggle:SetScript("OnMouseDown", function(button) button.down = true; ToggleLook(button) end)
	toggle:SetScript("OnMouseUp", function(button) button.down = false; ToggleLook(button) end)
	toggle:SetScript("OnClick", function(button)
		PlaySound(Closed() and SOUNDKIT.IG_CHARACTER_INFO_OPEN or SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
		self:SetOpen(Closed())
		if GameTooltip:GetOwner() == button then ToggleTooltip(button) end
	end)
	toggle:SetScript("OnEnter", function(button)
		button.over = true
		ToggleLook(button)
		ToggleTooltip(button)
	end)
	toggle:SetScript("OnLeave", function(button)
		button.over = false
		ToggleLook(button)
		GameTooltip_Hide()
	end)
	Mixin(toggle, ns.NavStopMixin)
	toggle.navKind = "toggle"
	-- The window's buttons may have been read before this frame was made; with the panel closed nothing else asks again.
	self.Nav:NoteFramesAdded()
	self.Nav.toggleAdded = true
	self.Nav:Sync()
end

-- A closed panel does no list work; opening it reads the list afresh.
function ns.PanelMixin:SetOpen(open)
	ns.options.panelClosed = not open or nil
	ns.toolkit:Trace(ns.module, "panel toggled", "open", open)
	self:UpdateVisibility()
	if open then self.Request() end
end

function ns.PanelMixin:Hidden()
	self.Nav:CursorGone()
	self.Details.Pins:Dismiss()
	self.Filters:Dismiss()
	--@debug@
	local started = debugprofilestop()
	--@end-debug@
	self.Nav:Clear()
	-- A list already unseen here runs no OnHide as it is hidden, and its OnHide's order against this is not seen.
	ns.ReleaseDropLists()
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
	self:AskAgain()
	self.List.placedKey = false -- the window may have changed size
	self.DiscoveryBar.shownKey = false
	self:RequestAndNav()
	self.Nav:Glow("panel shown")
end

-- Made under the window, so it shows and hides with it and the Gamepad UI treats it as part of it.
function ns.PanelMixin:Init()
	local window = ProfessionsFrame
	self.Nav = CreateAndInitFromMixin(ns.NavigationMixin, self)
	self.selected = false -- kept until another is tapped, the profession changes or it leaves the list
	self.profession = false
	self.built = false -- the profession whose list was last built
	self.nothingFound, self.saidUnderFire = false, false
	self.wanted = false -- a character's own crafting page is open
	-- No list read yet for the page that is up: opening never shows it half-made.
	self.bare = true
	self.waitUntil = false
	self.waitQueued = false
	self.heldBack = false -- the profession whose first draw is held back while its list is not ready
	self.drawn, self.settled, self.unsure = {}, false, false -- the last draw's inputs, and whether it stands (AskAgain)
	self.shownSignature = false
	self.lastPick = {} -- the last recipe chosen in each profession this session
	self.Request = ns.toolkit:Coalesce(ns.module, function() self:Update() end, nil, "panel update")
	self.RunWaited = function()
		self.waitQueued = false
		self.Request()
	end
	self:SetWidth(PANEL_WIDTH)
	self:SetPoint("TOPLEFT", window.ProfessionsOverviewTab, "TOPRIGHT", PANEL_GAP, TAB_TOP_OFFSET)
	self:Hide()
	-- The template's button calls this and, on false, hides nothing itself, so HideUIPanel never runs:
	-- the profession window's own side panel closes this way (ScrollingFlatPanel.lua, CraftingOutputLog).
	self.onCloseCallback = function()
		PlaySound(SOUNDKIT.UI_PROFESSION_CRAFTING_RESULT_EXIT)
		self:SetOpen(false)
		return false
	end
	Mixin(self.CloseButton, ns.NavStopMixin)
	self.CloseButton.navKind = "close"
	-- The template's title is one string, so the version is a color escape in it.
	local version = C_AddOns.GetAddOnMetadata(addonName, "Version")
	-- A Deck copy's version is "<short>[+]@SS <full> <UTC>", and the title shows the first word.
	-- Only the packager's unfilled token, which starts with "@", is a checkout with no version.
	version = version and not version:find("^@") and version:match("^%S+") or L["dev"]
	self:SetTitle(ns.module.title .. " " .. DISABLED_FONT_COLOR:WrapTextInColorCode(version))
	self:SetPortraitToAsset(PORTRAIT_ICON)

	-- The window's own page art under everything: its background, no top streaks, and the
	-- left share of the page atlas that holds the title band and the list's dark ground.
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

	-- As the window's recipe list draws it under Camelot: the summary list atlas, no border.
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
	listArea.Background:SetAtlas(ns.LIST_BACKGROUND_ATLAS)
	listArea.Background:SetAllPoints()
	listArea:SetPoint("TOPLEFT", self, "TOPLEFT", FRAME_INSET, -LIST_TOP_DEFAULT)
	listArea:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -FRAME_INSET, FRAME_INSET)

	-- The window's skill bar art (453 wide in Blizzard_ProfessionsRankBar.xml) at our width: its left and right halves at
	-- the atlas's own size, one texel to a pixel as the template draws it, meeting where the art is even past its 3 px
	-- clipped corners (measured on the Deck). A stretched middle or the engine's slice margins resample it. The fill is
	-- the reputation bar's still green, since the template's fills are each profession's animated art, which its code recolors.
	local rankBar = CreateFrame("Frame", nil, self)
	Mixin(rankBar, DiscoveryBarMixin)
	self.DiscoveryBar = rankBar
	rankBar.panel, rankBar.shownKey = self, false
	rankBar:SetSize(BAR_WIDTH, RANK_BAR_HEIGHT)
	local leftWidth = math.floor(BAR_WIDTH / 2)
	for key, atlas in pairs({ Background = "Professions-skillbar-bg", Border = "Professions-skillbar-frame" }) do
		local info = C_Texture.GetAtlasInfo(atlas)
		local holder = CreateFrame("Frame", nil, rankBar)
		holder:SetPoint("TOPLEFT")
		holder:SetSize(BAR_WIDTH, info and info.height or RANK_BAR_HEIGHT)
		holder:SetFrameLevel(rankBar:GetFrameLevel() + (key == "Background" and 0 or 2))
		if info then
			local layer = key == "Background" and "BACKGROUND" or "OVERLAY"
			local perPoint = (info.rightTexCoord - info.leftTexCoord) / info.width
			local pieces = {
				{ "LEFT", info.leftTexCoord, info.leftTexCoord + perPoint * leftWidth, leftWidth },
				{ "RIGHT", info.rightTexCoord - perPoint * (BAR_WIDTH - leftWidth), info.rightTexCoord, BAR_WIDTH - leftWidth },
			}
			for _, piece in ipairs(pieces) do
				local texture = holder:CreateTexture(nil, layer)
				texture:SetTexture(info.file)
				texture:SetTexCoord(piece[2], piece[3], info.topTexCoord, info.bottomTexCoord)
				texture:SetSize(piece[4], info.height)
				texture:SetPoint("TOP" .. piece[1])
				-- The template's frame snaps its texels (texelSnappingBias="1.0" on Border); its background sets nothing.
				if key == "Border" then
					texture:SetSnapToPixelGrid(true)
					texture:SetTexelSnappingBias(1)
				end
			end
		end
		rankBar[key] = holder
	end
	-- Frame levels stand in for the template's sublevels: background, fill, frame, then text.
	local fillLayer = CreateFrame("Frame", nil, rankBar)
	fillLayer:SetAllPoints()
	fillLayer:SetFrameLevel(rankBar:GetFrameLevel() + 1)
	local textLayer = CreateFrame("Frame", nil, rankBar)
	textLayer:SetAllPoints()
	textLayer:SetFrameLevel(rankBar:GetFrameLevel() + 3)
	-- Under the skill bar's own mask, as the template sets it (Blizzard_ProfessionsRankBar.xml).
	rankBar.Fill = fillLayer:CreateTexture(nil, "ARTWORK")
	rankBar.Fill:SetAtlas("UI-HUD-ExperienceBar-Fill-Reputation-Faction-Green")
	rankBar.Fill:SetPoint("TOPLEFT", BAR_FILL_LEFT, -BAR_FILL_TOP)
	rankBar.Fill:SetSize(BAR_FILL_WIDTH, RANK_BAR_HEIGHT)
	rankBar.Mask = fillLayer:CreateMaskTexture()
	local maskInfo = C_Texture.GetAtlasInfo("Professions-skillbar-mask")
	if maskInfo then
		rankBar.Mask:SetTexture(maskInfo.file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		rankBar.Mask:SetTexCoord(maskInfo.leftTexCoord, maskInfo.rightTexCoord, maskInfo.topTexCoord, maskInfo.bottomTexCoord)
		rankBar.Mask:SetHeight(maskInfo.height)
	end
	rankBar.Mask:SetPoint("LEFT", rankBar.Fill, "LEFT", 1, 0)
	rankBar.Fill:AddMaskTexture(rankBar.Mask)
	rankBar.text = textLayer:CreateFontString(nil, "OVERLAY", "Number12FontOutline")
	rankBar.text:SetPoint("CENTER", 0, -BAR_FILL_TOP)
	rankBar:SetPoint("CENTER", self, "TOP", 0, -(CONTENT_TOP + RANK_BAR_HEIGHT / 2))
	rankBar:EnableMouse(true)
	rankBar:SetScript("OnEnter", rankBar.OnEnter)
	rankBar:SetScript("OnLeave", GameTooltip_Hide)
	self.Filters = CreateAndInitFromMixin(FiltersMixin, self, rankBar)

	local detail = CreateFrame("Frame", nil, self)
	Mixin(detail, ns.DetailsMixin)
	self.Details = detail
	detail:Init(self)
	listArea:Init(self)

	self:HookScript("OnHide", self.Hidden)
	self:SetScript("OnShow", self.Shown)
end

-- Open Map With Pin changed: the secure buttons are placed or taken away with the details' next draw.
function ns.RedrawDetail()
	if panel then panel.Details:Redraw() end
end

-- However many times the window rebuilds its page in a frame, the panel asks once, on the next.
local function Request()
	if panel then panel.Request() end
end

function ns.RequestPanel()
	Request()
end

local function UpdateVisibility()
	if panel then panel:UpdateVisibility() end
end

-- Read-only post-hook. It runs once per rebuild of the page, and several times when the window opens,
-- so it only asks for one rebuild of ours.
local function OnInit(_, info)
	if not panel then
		-- Blizzard's navigation refreshes the window's buttons for each frame made under it, which combat refuses
		-- (docs/design.md, "Gamepad").
		if InCombatLockdown() then
			waitingInit = info
			return
		end
		panel = CreateFrame("Frame", nil, ProfessionsFrame, "PortraitFrameTemplate")
		ns.panel = panel
		Mixin(panel, ns.PanelMixin)
		panel:Init()
		panel:MakeToggle()
		panel.Details:PlaceBar()
		panel.Details.Resume()
	end
	local changed = not (panel.profession and panel.profession.professionID == info.professionID)
	panel.profession = info
	if changed then
		panel.waitUntil = false
		-- The details stay up until the new list picks its recipe or
		-- holds the panel back, so they do not close and reopen.
		panel.selected = false
		panel.Details:Invalidate()
		ns.toolkit:Trace(ns.module, "profession changed", "id", info.professionID, "details", "kept")
	end
	-- Only this character's own professions have recipes to learn, and only while their page is up:
	-- the window also runs Init with the overview showing.
	panel.wanted = ProfessionsFrame.CraftingPage:IsShown() and Professions.InLocalCraftingMode()
	panel:UpdateVisibility()
	panel.Request()
end

-- The window's own list update (also sent by a filter change), the data source switching,
-- and learning or a skill change (docs/design.md, "List").
ns.toolkit:EventFrame(ns.module, {
	-- Our jumps are refused in combat and block the d-pad there. This event comes just before the lockdown,
	-- while they can still be cleared; they are set again after combat.
	PLAYER_REGEN_DISABLED = function()
		local pins = panel and panel.Details.Pins
		if pins then pins:Close() end -- its key handler calls a function the client restricts in combat
		if panel then panel.Filters:Close() end -- the same handler
		ns.HidePinShields()
		if panel then panel.Nav:CombatStarted() end
		local refused = pins and pins:Lock()
		if refused and not panel.saidUnderFire and ns.options.alertLevel ~= ns.ALERT.OFF then
			panel.saidUnderFire = true
			ns.toolkit:Say(ns.module, ns.voice.underFire)
		end
	end,
	-- The frame manager refuses an addon's calls while the combat restriction is active, and IsAddOnRestrictionActive is
	-- false while this is sent for its start (RestrictedActionsDocumentation.lua:55-60, :96-106): an open list closes here,
	-- let go by the manager while it still can be. Its end lets go a list hidden meanwhile.
	ADDON_RESTRICTION_STATE_CHANGED = function(kind, state)
		local restriction, states = Enum.AddOnRestrictionType, Enum.AddOnRestrictionState
		if not (restriction and states) or kind ~= restriction.Combat then return end
		if state == states.Activating and panel then
			panel.Details.Pins:Close()
			panel.Filters:Close()
		elseif state == states.Inactive then
			ns.ReleaseDropLists()
		end
	end,
	PLAYER_REGEN_ENABLED = function()
		ns.ReleaseDropLists()
		if panel then panel.Details.Pins:Unlock() end
		ns.RestorePinShields()
		if panel then panel.Nav:CombatEnded() end
		local list = panel and panel.List
		if list and list.finished then list:Warm() end
		if panel then panel.Details.Resume() end
		if list and (list.wantCursor or list.orphan) then list:Fill() end -- a cursor kept through a rebuild in combat goes to its item
		local info = waitingInit
		waitingInit = false
		if info and not panel and ProfessionsFrame:IsShown() then OnInit(nil, info) end
	end,
	-- A bank change alone asks for no redraw.
	PLAYERBANKSLOTS_CHANGED = function()
		if panel then panel.List:ForgetCounts() end
	end,
	BAG_UPDATE_DELAYED = function()
		if panel then panel.List:ForgetCounts() end
		Request()
	end,
	NEW_RECIPE_LEARNED = Request,
	SKILL_LINES_CHANGED = Request,
	TRADE_SKILL_LIST_UPDATE = Request,
	TRADE_SKILL_CRAFT_BEGIN = function()
		if panel then panel.Nav:CraftStarted() end
	end,
	TRADE_SKILL_DATA_SOURCE_CHANGING = function() ns.CancelReads("profession changing") end,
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
	page.RecipeList.SearchBox:HookScript("OnTextChanged", Request)
	-- The overview page has no profession to list.
	page:HookScript("OnHide", function()
		ns.CancelReads("page closed")
		if not panel then return end
		panel.wanted = false
		panel:UpdateVisibility()
	end)
	-- Tabs switched quickly can hide the page after its Init and show it again with no Init: the
	-- page showing asks again, so the panel never stays off beside a page that is up.
	page:HookScript("OnShow", function()
		if not (panel and panel.profession) then return end
		panel.wanted = Professions.InLocalCraftingMode() -- the page is up: this is its OnShow
		panel:UpdateVisibility()
		panel.Request()
	end)
end)

--@debug@
-- The layout command measures our frames beside Blizzard's.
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
--@end-debug@
