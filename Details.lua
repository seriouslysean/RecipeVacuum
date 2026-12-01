-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L
local FRAME_INSET, SCROLLBAR_WIDTH, LIST_BOTTOM_INSET, DETAIL_WIDTH = ns.layout.FRAME_INSET, ns.layout.SCROLLBAR_WIDTH, ns.layout.LIST_BOTTOM_INSET, ns.layout.DETAIL_WIDTH

-- The sliced border of the pane (Blizzard_ProfessionsRecipeSchematicForm.xml:8), which Camelot hides (docs/client-notes.md, "Panel").
local FORM_BORDER_ATLAS, FORM_SLICE = "common-insideframe", 53
-- The profession's recipe art is 360 x 484 and our pane is shorter: two plain textures show its top rows and its bottom shadow at
-- natural size, and the rows between, which hold the emblem, are not drawn (docs/client-notes.md, "Panel", has the measures).
local BACKGROUND_EDGE = 24 -- the bottom shadow's depth, the art's last rows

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
-- The window's gold border is a NineSlice at level 500 (NineSlicePanelTemplate, SharedUIPanelTemplates.xml:381) over its pages, which
-- sit at the default level just above the window's; our pane's frame line takes the last level under it, above the list's tree, so
-- the gold covers whatever of the pane reaches under it (docs/client-notes.md, "Panel").
local LINE_LEVEL = 499
-- The ring hangs off the pane's edge over the gold, as the window's portrait does (the portrait ring's art is in the NineSlice).
local ICON_LEVEL = 600 -- above the gold (500), its glow (505) and the list's whole tree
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
-- The list's rows end at the box's frame line, as the window's rows end where its list's border band starts (the clip 5 above the
-- list's end, Blizzard_ProfessionsRecipeList.xml:76-79): the clip edge, LIST_BOTTOM_INSET above the list's end, is the box's top.
ns.layout.DETAIL_GAP = -LIST_BOTTOM_INSET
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
-- The window's Create button: SharedButtonSmallTemplate, 28 tall (Camelot/Blizzard_ProfessionsCrafting.lua:30). Its row spans the pane's
-- decoration: from the pane's left to 7 inside its right, where the flourishes end (docs/client-notes.md, "Map Pin row"); ours does too.
local SOURCE_HEIGHT = 28
local BUTTON_SIDE = FRAME_INSET
local DECORATION_RIGHT = 7
local BUTTON_TEMPLATE = "SharedButtonSmallTemplate"
local BUTTON_WIDTH = DETAIL_WIDTH - DECORATION_RIGHT -- from the box's left, BUTTON_SIDE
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
	button:SetSize(BUTTON_WIDTH, SOURCE_HEIGHT)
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
		if not control:IsEnabled() then atlas = WowStyle1FilterDropdownStateDisabled -- as MenuTemplates.lua:1037 picks it
		elseif over and down then atlas = WowStyle1FilterDropdownStateDownOver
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
	button:HookScript("OnDisable", Look)
	button:HookScript("OnEnable", Look)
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
	local button = CreateFrame("Button", nil, self.details, BUTTON_TEMPLATE)
	Mixin(button, ns.NavStopMixin)
	button.navKind = "pin"
	button:SetSize(BUTTON_WIDTH, SOURCE_HEIGHT)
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
	button:SetPoint("BOTTOMLEFT", self.panel, "BOTTOMLEFT", BUTTON_SIDE, BUTTON_BOTTOM) -- the window's action buttons sit at the bottom of their page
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
	self.recipeID, self.itemID = false, false
	self.backgroundInfo = false -- the art's atlas info, or false while the empty state's art is shown
	self.OnFit = function() self:FitBackground() end
	self:HookScript("OnSizeChanged", self.OnFit)
	self.reagentRows = {}
	self.itemWait = {} -- reagents whose data is awaited, one wait each
	self.redrawQueued = false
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
	self.BackgroundBottom = self:CreateTexture(nil, "BACKGROUND")
	-- The frame line is drawn over the list's rows, which run down to it and are clipped there (DETAIL_GAP), and under the panel's
	-- gold border; a frame of its own at LINE_LEVEL does both, and takes no mouse.
	local line = CreateFrame("Frame", nil, self)
	line:SetAllPoints()
	line:SetFrameLevel(LINE_LEVEL)
	self.Border = line:CreateTexture(nil, "BORDER")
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
	local textWidth = math.min(OUTPUT_TEXT_MAX, DETAIL_WIDTH - NAME_LEFT - FRAME_INSET - SCROLLBAR_WIDTH)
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
	button.scrollFrame = self.scroll -- the cursor scrolls it into view (NavStopMixin:OnSmartNavSelect), as a list row
	button:SetScript("OnEnter", function(control)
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

-- Two textures cut by tex coords: the art's top rows, and its last rows as the bottom shadow, both at natural size from the art's
-- right edge; slice margins did not collapse the middle (docs/client-notes.md, "Panel"). The empty state's art draws whole.
function ns.DetailsMixin:FitBackground()
	local info, top, bottom = self.backgroundInfo, self.Background, self.BackgroundBottom
	top:ClearAllPoints()
	if not info then
		top:SetAllPoints()
		bottom:Hide()
		return
	end
	local width, height = self:GetWidth(), self:GetHeight()
	if width <= 0 or height <= 0 then return end
	top:SetPoint("TOPLEFT")
	top:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, BACKGROUND_EDGE)
	bottom:ClearAllPoints()
	bottom:SetPoint("BOTTOMLEFT")
	bottom:SetPoint("BOTTOMRIGHT")
	bottom:SetHeight(BACKGROUND_EDGE)
	bottom:Show()
	local du, dv = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
	local left = info.rightTexCoord - du * math.min(width / info.width, 1)
	self.topRows = math.min(math.max(height - BACKGROUND_EDGE, 0), info.height - BACKGROUND_EDGE)
	top:SetTexCoord(left, info.rightTexCoord, info.topTexCoord, info.topTexCoord + dv * self.topRows / info.height)
	bottom:SetTexCoord(left, info.rightTexCoord, info.bottomTexCoord - dv * BACKGROUND_EDGE / info.height, info.bottomTexCoord)
end

function ns.DetailsMixin:SetBackground(profession)
	-- The list's own background, drawn whole as the window's list draws it (Blizzard_ProfessionsRecipeList.xml:10): it has no
	-- emblem and no fade to cut, so it fits a pane of any height; the profession's 484 px art does not fit this one.
	local info = false
	self.backgroundInfo = info or false
	if info then
		self.Background:SetTexture(info.file)
		self.BackgroundBottom:SetTexture(info.file)
	else
		self.Background:SetAtlas("Professions-background-summarylist", TextureKitConstants.IgnoreAtlasSize)
	end
	self:FitBackground()
	--@debug@
	-- Once a session: what decides the border's and the art's look (docs/client-notes.md, "Panel"), read when the pane first has a size.
	local pane = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
	pane = type(pane) == "table" and pane.GetWidth and pane
	if not self.artTraced and self:GetWidth() > 0 and pane then
		self.artTraced = true
		local border = C_Texture.GetAtlasInfo(FORM_BORDER_ATLAS) or {}
		ns.toolkit:Trace(ns.module, "details frame art", "border_w", border.width, "border_h", border.height, "slice", FORM_SLICE,
			"back_h", info and info.height, "top_rows", self.topRows, "bottom_from", info and info.height - BACKGROUND_EDGE,
			"pane_w", self:GetWidth(), "pane_h", (self:GetHeight()), "form_w", pane:GetWidth(), "form_h", (pane:GetHeight()))
	end
	--@end-debug@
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
