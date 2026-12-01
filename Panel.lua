-- GPL-3.0 with additional terms under section 7: README.md, "License".

local addonName, ns = ...
local L = ns.L
local FRAME_INSET, CONTENT_TOP, PANEL_WIDTH = ns.layout.FRAME_INSET, ns.layout.CONTENT_TOP, ns.layout.PANEL_WIDTH
-- Read by the details, until they have their own file.
local SCROLLBAR_WIDTH, LIST_BOTTOM_INSET, PANEL_INNER_WIDTH = ns.layout.SCROLLBAR_WIDTH, ns.layout.LIST_BOTTOM_INSET, ns.layout.PANEL_INNER_WIDTH

-- The player-facing list of unlearned recipes: a panel of our own beside the Professions window, never a write into Blizzard's list (docs/client-notes.md, "Gamepad").

-- NineSliceLayouts.lua:20 (PortraitFrameTemplate): the top left and bottom left corners stand this far outside the frame, so
-- the panel keeps that much extra from the tab column and the corner never covers a tab.
local CORNER_OVERHANG = 13
local PANEL_GAP = 2 + CORNER_OVERHANG -- space between the tab column and the panel
-- The overview tab sits this far below the window's top (Blizzard_ProfessionsFrame.xml), so the panel lifts by the same.
local TAB_TOP_OFFSET = 60
-- Blizzard_ProfessionsCrafting.xml:157 (RecipeList TOPLEFT y=-72): where the window's list starts; read from the window when shown.
local LIST_TOP_DEFAULT = 72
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
ns.layout.DETAIL_GAP = RING_RISE - LIST_BOTTOM_INSET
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
ns.layout.STRIP_HEIGHT = 38
local REAGENTS_VIEW_TOP = REAGENTS_TOP + REAGENT_ICON_BELOW_LABEL -- the first reagent icon, from the box's top
-- Everything under the hanging icon scrolls as one, the header with the reagents, as the quest log's details scroll their title
-- (QuestMapFrame.xml:801, QuestMapDetailsScrollFrame); the view starts at the box's frame line (docs/client-notes.md, "Panel").
local DETAIL_SCROLL_TOP = LINE_IN_TOP
-- The details are half the room between the list's top and the Map Pin strip, but never less than what shows the header and this
-- many reagents without scrolling; their height does not depend on the recipe (docs/client-notes.md, "Panel").
local FIT_REAGENTS = 3
ns.layout.DETAIL_FIT_HEIGHT = REAGENTS_VIEW_TOP + (FIT_REAGENTS - 1) * REAGENT_PITCH + REAGENT_SIZE + DETAIL_BOTTOM
local DETAIL_SCROLL_RIGHT = FRAME_INSET -- the reagents' scroll bar clears the box's border
local DETAIL_ROWS_AHEAD = 8 -- reagent rows made before a recipe needs them; a recipe with more makes the rest

local panel -- made on the window's first page; everything before then reaches it through a guard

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
