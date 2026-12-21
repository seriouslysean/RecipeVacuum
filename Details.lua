local _, ns = ...
local L = ns.L
local FRAME_INSET, SCROLLBAR_WIDTH, LIST_BOTTOM_INSET, DETAIL_WIDTH = ns.layout.FRAME_INSET, ns.layout.SCROLLBAR_WIDTH, ns.layout.LIST_BOTTOM_INSET, ns.layout.DETAIL_WIDTH

-- The pane's sliced border (Blizzard_ProfessionsRecipeSchematicForm.xml), which Camelot hides.
local FORM_BORDER_ATLAS, FORM_SLICE = "common-insideframe", 53

-- Hangs off the pane as the portrait ring off the window: its corner art at -13, 16
-- (NineSliceLayouts.lua), the ring spanning 5 to 71 of the 95 px art.
local RING_FROM = 5
local OUTPUT_BUTTON_SIZE, OUTPUT_RING_SIZE = 47, 58
local OUTPUT_RING_INSET = (OUTPUT_RING_SIZE - OUTPUT_BUTTON_SIZE) / 2 -- the output ring's drawn edge to its button
local OUTPUT_BACKING_SIZE = 56 -- a disc inside the 58 px ring, over the 53 px icon (Blizzard_ProfessionsCrafting.lua)
-- The frame line sits inside the box's edge, set by eye against the window's portrait on the Deck, not measured.
local LINE_IN_LEFT, LINE_IN_TOP = 2, 5
local RING_LEFT = 13 - RING_FROM + LINE_IN_LEFT -- the frame's corner piece less the art's own margin
local RING_RISE = 16 - RING_FROM - LINE_IN_TOP
-- Under the window's gold NineSlice at 500 (SharedUIPanelTemplates.xml), above the list's tree.
local LINE_LEVEL = 499
local ICON_LEVEL = 600 -- above the gold (500), its glow (505) and the list's whole tree
-- Measured in the live window by the layout command (build 71139, device not recorded): name 27.5 down and 14
-- right of the icon, the requirement 5 under it; "Reagents:" 33 below the header, as in the window's header (icon
-- ends 75, label 108); icons 25.5 under the label, 28 in, 45 apart, each name 46 right of its icon, as in the window's
-- recipe pane (Blizzard_ProfessionsRecipeSchematicForm.lua, Blizzard_ProfessionsRecipeReagentSlotBase.xml).
local OUTPUT_LEFT = -RING_LEFT + OUTPUT_RING_INSET
local NAME_TOP = 27.5
local NAME_LEFT = OUTPUT_LEFT + OUTPUT_BUTTON_SIZE + 14
local OUTPUT_SUB_GAP = 5
-- The pane's own wrap limit (Blizzard_ProfessionsRecipeSchematicFormOverride.lua,
-- GetOutputItemMaxWidth), never under the details' scroll bar.
local OUTPUT_TEXT_MAX = 225
local DETAIL_BOTTOM = 20 -- clear of the border's corner art
-- Our icon hangs above the box, so the header ends at the requirement line (name 14, then 5 and 12).
local HEADER_BOTTOM = NAME_TOP + 14 + OUTPUT_SUB_GAP + 12
local REAGENTS_TOP, REAGENTS_LEFT = HEADER_BOTTOM + 33, 27
local REAGENTS_LABEL_HEIGHT = 20
local REAGENT_ICON_BELOW_LABEL = 25.5
local REAGENT_LEFT, REAGENT_PITCH = 28, 45
local REAGENT_SIZE = 39 -- ProfessionsButtonTemplate (Blizzard_ProfessionsTemplates.xml)
local REAGENT_TEXT_GAP = 46 - REAGENT_SIZE
local REAGENT_NAME_WIDTH, REAGENT_NAME_HEIGHT = 108, 36 -- Blizzard_ProfessionsRecipeReagentSlotBase.xml
-- A rank's spell description stands where a recipe's reagents start, under its requirement line, as a trainer's details
-- show a service's description under its requirements; in white, as Blizzard adds a spell's description to a tooltip
-- (Blizzard_PVPUI/Mainline/Blizzard_PVPUI.lua:2624, GameTooltip_AddHighlightLine).
-- 7 above the bottom, as the window's Create button (Blizzard_ProfessionsCrafting.lua).
local BUTTON_BOTTOM = 7
-- The Create button's height (SharedButtonSmallTemplate).
local SOURCE_HEIGHT = 28
local BUTTON_SIDE = FRAME_INSET
local DECORATION_RIGHT = 7
local BUTTON_TEMPLATE = "SharedButtonSmallTemplate"
local BUTTON_WIDTH = DETAIL_WIDTH - DECORATION_RIGHT
local REAGENTS_VIEW_TOP = REAGENTS_TOP + REAGENT_ICON_BELOW_LABEL -- the first reagent icon, from the box's top
-- The header scrolls with the reagents as one; the view starts at the box's frame line.
local DETAIL_SCROLL_TOP = LINE_IN_TOP
-- Half the room above the Map Pin strip, never less than shows the header and this many reagents.
-- The height does not depend on the recipe.
local FIT_REAGENTS = 3
ns.layout.DETAIL_FIT_HEIGHT = REAGENTS_VIEW_TOP + (FIT_REAGENTS - 1) * REAGENT_PITCH + REAGENT_SIZE + DETAIL_BOTTOM
local DETAIL_SCROLL_RIGHT = FRAME_INSET -- clears the box's border
local DETAIL_ROWS_AHEAD = 8 -- a recipe with more makes the rest

-- Each pool's maker gives the parent: reagent rows are made under the list's hidden holder and moved in on their
-- first draw, as one made under the window in combat shows the blocked-action message (docs/design.md, "Gamepad");
-- places are made under the list of places' content, as the list opens only out of combat.
local function Pooled(frames, index, make, owner)
	frames[index] = frames[index] or make(owner)
	return frames[index]
end

-- Blizzard's dropdown art for the loaded menu family (Blizzard_Menu MenuTemplates), read when first
-- needed: Blizzard's Menu system is never called. A checkbox entry's art is each family's MenuVariants.CreateCheckbox:
-- Mainline/MenuVariants.lua, the tick over the box; Cata/MenuVariants.lua, the tick in the box's place.
local MENU_ART = {
	classic = { bleed = 2, bg = "common-dropdown-classic-b-bg", bgTopLeft = { -3, 1 }, bgBottomRight = { 3, -4 },
		shade = { 7, -4, -8, 8 }, inset = { left = 14, top = 14, right = 14, bottom = 14 },
		check = { box = "common-dropdown-ticksquare-classic", tick = "common-dropdown-icon-checkmark-yellow-classic", swap = true, textX = 2, textY = -1 } },
	mainline = { bleed = 4, bg = "common-dropdown-bg", bgTopLeft = { -10, 3 }, bgBottomRight = { 10, -3 }, alpha = .925,
		inset = { left = 8, top = 8, right = 8, bottom = 15 },
		check = { box = "common-dropdown-ticksquare", tick = "common-dropdown-icon-checkmark-yellow", tickX = 2, tickY = 1, textX = 7, textY = 1 } },
}
local function MenuArt()
	-- The family's own state constants name its atlases.
	return WowStyle1FilterDropdownStateEnabled:find("classic", 1, true) and MENU_ART.classic or MENU_ART.mainline
end
local DROP_ENTRY_HEIGHT = 20 -- one entry of Blizzard's menus (11_0_0_MenuImplementationGuide.lua)
-- A long menu scrolls past 8 entries: the guide's "Scrolling Menus" example, and the SetScrollMode extent of
-- Blizzard_CurrencyTransfer.lua, Blizzard_HousingHouseFinder.lua and the housing dashboard's and settings' house dropdowns.
local DROP_SCROLL_EXTENT = 8 * DROP_ENTRY_HEIGHT
local DROP_SCROLLBAR_PAD = 10 -- between the entries and the bar (Menu.lua, MenuProxyMixin:InitScrollLayout)
local MENU_OFFSET_X, MENU_OFFSET_Y = 6, 2 -- WowStyle1FilterDropdownTemplate's menuPointX and menuPointY
-- A menu entry's hover (Blizzard_Menu MenuVariants.lua).
local MENU_HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"

local dropLists = {}

-- The combat restriction refuses the frame manager's calls from an addon (SecureHelper.lua:25-28, :162-190), and it may
-- begin apart from the lockdown (RestrictedActionsConstantsDocumentation.lua:26).
function ns.CombatRestricted()
	if InCombatLockdown() then return true end
	local restriction = Enum.AddOnRestrictionType
	return restriction ~= nil and C_RestrictedActions.IsAddOnRestrictionActive(restriction.Combat)
end

local function FrameManager()
	local manager = GamepadMode and GamepadMode.FrameControlsManager
	return manager and manager.HandlePopupShown and manager.HandlePopupHide and manager or nil
end

-- A list closed while the restriction held is let go once it ends. Not seen is enough: a list hidden with the panel, by
-- the window or the page, keeps its own shown flag, and the panel's Hidden then hides it unseen, which runs no OnHide.
function ns.ReleaseDropLists()
	local manager = FrameManager()
	if not manager or ns.CombatRestricted() then return end
	for _, menu in ipairs(dropLists) do
		if menu.popup and not menu:IsVisible() then
			menu.popup = false
			manager:HandlePopupHide(menu)
		end
	end
end

-- A stop of the list's: an entry, or a place's secure button, which is UIParent's (RecipePanel.lua).
function ns.InDropList(list, frame)
	frame = rawget(frame, "control") or frame
	while frame do
		if frame == list then return true end
		frame = frame:GetParent()
	end
	return false
end

-- The open list the frame manager focuses, else nil: to Blizzard it is a window of its own while open.
function ns.FocusedDropList()
	local info = SmartNavigation and SmartNavigation.activeInfo
	local frame = info and info.frame
	return frame and rawget(frame, "isDropList") and frame or nil
end

-- Our own list dropped from a control of ours, in Blizzard's dropdown art: Map Pin's places, and the filter arrow's boxes
-- (Panel.lua). On its own strata, so it covers whatever it drops over and never changes the layout under it. close runs on
-- Escape, on a press outside the list and the control it dropped from, and on B.
-- Under the Gamepad UI an open list is a popup of Blizzard's frame manager, as Blizzard's menus are its frames
-- (Blizzard_GamepadSharedUtility/FrameControlsManager.lua:248-283): it takes the cursor, onto its first entry as a menu's
-- (Blizzard_GamepadSmartNavigation/SmartNavigation.lua:949-958), and keeps it there; B runs its close handler
-- (SmartNavigation.lua:1661-1668); closed, the window it opened from takes focus back, and the cursor its last button,
-- the opener (FrameControlsManager.lua:489-503). HandlePopupShown and HandlePopupHide are the manager's entry points for
-- other frames, behind its taint barrier (FrameControlsManager.lua:563-589). Opened by the mouse, with the gamepad's
-- focus off the windows, it is no popup, as nothing would come back to.
function ns.MakeDropList(parent, close)
	local art = MenuArt()
	local menu = CreateFrame("Frame", nil, parent)
	menu:SetFrameStrata("DIALOG")
	menu:EnableMouse(true)
	menu:Hide()
	menu.opener = false
	menu.uncapped = false
	menu.isDropList = true
	menu.popup = false -- held by the frame manager, until let go
	-- Blizzard calls both only through SecureCallOptionalFunction (SmartNavigation.lua:1665, FrameControlsManager.lua:47,
	-- :688). No dismissOnUnfocus as a menu has (:254-260): the manager reads it unwrapped (:672, GamepadRadial.lua:540),
	-- and our value would taint the rest of its unfocus.
	menu.SmartNavigationCloseHandler = function()
		close()
		return true
	end
	-- The triggers move focus to the next window (FrameControlsManager.lua:183-184, :309-332) and leave the list open
	-- behind it, and the gamepad's focus leaving the windows keeps it the focused frame (:660-699): it closes, a frame
	-- later, so the manager has finished handing focus on.
	menu.UnfocusGamepad = function()
		RunNextFrame(function()
			local manager = FrameManager()
			if menu:IsShown() and manager and (manager:GetActiveFrame() ~= menu or not manager.isUIFocused) then close() end
		end)
	end
	dropLists[#dropLists + 1] = menu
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
	local inset = art.inset
	menu.scroll, menu.content = ns.CreateSlimScroll(menu, function(frame, barShown)
		frame:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -(inset.right + (barShown and frame.ScrollBar:GetWidth() or 0)), inset.bottom)
	end, true)
	menu.scroll:SetPoint("TOPLEFT", menu, "TOPLEFT", inset.left, -inset.top)
	menu.scroll:SetPanExtent(DROP_ENTRY_HEIGHT) -- a wheel step is one entry, as the menu's list view pans (ScrollBoxListView.lua, GetPanExtent)
	-- As MenuTemplateBase (Camelot/Menu.xml): the wheel never reaches what the list covers.
	menu:SetScript("OnMouseWheel", nop)
	-- Escape is not passed on, so it does not also close the Professions window; every other key goes on.
	menu:EnableKeyboard(true)
	menu:SetScript("OnKeyDown", function(frame, key)
		local escape = key == "ESCAPE"
		frame:SetPropagateKeyboardInput(not escape)
		if escape then close() end
	end)
	local outsidePress = ns.toolkit:EventFrame(ns.module, {
		GLOBAL_MOUSE_DOWN = function()
			if not (menu:IsMouseOver() or (menu.opener and menu.opener:IsMouseOver())) then close() end
		end,
	}, { later = { GLOBAL_MOUSE_DOWN = true } })
	menu:SetScript("OnShow", function()
		outsidePress:RegisterEvent("GLOBAL_MOUSE_DOWN")
		local manager = FrameManager()
		if manager and manager.isUIFocused and not menu.popup and not ns.CombatRestricted() then
			menu.popup = true
			manager:HandlePopupShown(menu)
		end
	end)
	menu:SetScript("OnHide", function()
		outsidePress:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		ns.ReleaseDropLists()
	end)
	return menu
end

-- An entry: a Button the cursor stops on, its text left in the entry's height, lit on hover as a menu entry.
function ns.MakeDropEntry(menu, navKind)
	local button = CreateFrame("Button", nil, menu.content)
	Mixin(button, ns.NavStopMixin)
	button.navKind = navKind
	button.scrollFrame = menu.scroll
	button:SetHeight(DROP_ENTRY_HEIGHT)
	button:SetHighlightTexture(MENU_HIGHLIGHT, "ADD")
	-- A Button has no font string until given one; SetText("") does not make it.
	local text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	button:SetFontString(text)
	text:SetJustifyH("LEFT")
	text:SetWordWrap(false)
	return button, text
end

-- A checkbox entry's box and tick, left of its text, in the loaded family's art (MENU_ART).
function ns.MakeDropCheck(button, text)
	local check = MenuArt().check
	button.Box = button:CreateTexture(nil, "ARTWORK")
	button.Box:SetPoint("LEFT")
	button.Tick = button:CreateTexture(nil, "ARTWORK", nil, 1)
	button.Tick:SetPoint("CENTER", button.Box, "CENTER", check.tickX or 0, check.tickY or 0)
	text:SetPoint("LEFT", button.Box, "RIGHT", check.textX, check.textY)
	text:SetPoint("RIGHT")
	button.Label = text
end

-- A plain entry in a checkbox entry's place: no box, its text at the entry's left, as a menu button's
-- (Blizzard_Menu/MenuVariants.lua:15-20, CreateFontString). Shown again, the box and its text's place come back.
function ns.SetDropCheckShown(button, shown)
	local check = MenuArt().check
	button.Box:SetShown(shown)
	if not shown then button.Tick:Hide() end
	button.Label:ClearAllPoints()
	if shown then
		button.Label:SetPoint("LEFT", button.Box, "RIGHT", check.textX, check.textY)
	else
		button.Label:SetPoint("LEFT")
	end
	button.Label:SetPoint("RIGHT")
end

function ns.SetDropCheck(button, checked)
	local check = MenuArt().check
	button.Box:SetAtlas(check.swap and checked and check.tick or check.box, TextureKitConstants.UseAtlasSize)
	button.Tick:SetShown(checked and not check.swap)
	if checked and not check.swap then button.Tick:SetAtlas(check.tick, TextureKitConstants.UseAtlasSize) end
	button.checked = checked
end

-- The width a checkbox entry asks for: its box, the gap and its whole text. Unbounded: a label anchored inside a narrower
-- entry reports only the part it shows.
function ns.DropCheckWidth(button)
	return (button.Box:GetWidth() or 0) + MenuArt().check.textX + (button.Label:GetUnboundedStringWidth() or 0)
end

-- Down from the opener, or above it when the screen has no room below and more above: the flip is Menu.lua's
-- FlipPositionIfOffscreen, the room comparison ours (docs/design.md, "Map Pin's list of places"); past the cap or the
-- room on that side it scrolls, in whole entries. fill(entry, index) dresses each of count entries, pooled in entries
-- with a new one from make(host), and may return the width the entry asks for, and true to leave its slot to a frame
-- of the caller's at ns.DropSlotTop(index): the list is at least width, else as wide
-- as its widest entry with the insets, and the bar's room while it scrolls. It opens at its first entry, as Blizzard's
-- menus do.
function ns.OpenDropList(menu, opener, offsetX, offsetY, width, entries, count, make, host, fill)
	local inset = MenuArt().inset
	local full = count * DROP_ENTRY_HEIGHT
	-- A list made with no cap (menu.uncapped) scrolls only when the screen has no room for it.
	local extent = menu.uncapped and full or math.min(full, DROP_SCROLL_EXTENT)
	local flip = false
	local bottom, top, screenTop = opener:GetBottom(), opener:GetTop(), UIParent:GetTop()
	if bottom and top and screenTop then
		-- In the opener's units: the window may be scaled apart from UIParent.
		screenTop = screenTop * UIParent:GetEffectiveScale() / opener:GetEffectiveScale()
		local edges = inset.top + inset.bottom
		local below, above = bottom + offsetY - edges, screenTop - top + offsetY - edges
		flip = below < extent and above > below
		local room = flip and above or below
		extent = math.min(extent, math.max(1, math.floor(room / DROP_ENTRY_HEIGHT)) * DROP_ENTRY_HEIGHT)
	end
	menu.content:SetHeight(full)
	local scrolls = full > extent
	local barRoom = scrolls and DROP_SCROLLBAR_PAD or 0
	local widest = 0
	for index = 1, count do
		local button = Pooled(entries, index, make, host)
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", menu.content, "TOPLEFT", 0, -(index - 1) * DROP_ENTRY_HEIGHT)
		button:SetPoint("RIGHT", menu.content, "RIGHT", -barRoom, 0)
		local asked, skip = fill(button, index)
		widest = math.max(widest, asked or 0)
		button:SetShown(not skip)
	end
	if widest > 0 then
		local bar = scrolls and (barRoom + (menu.scroll.ScrollBar:GetWidth() or 0)) or 0
		width = math.max(width, inset.left + inset.right + widest + bar)
	end
	-- No wider than the screen, so the clamp a caller sets can hold it on screen.
	local screenWidth, scale = UIParent:GetWidth(), opener:GetEffectiveScale()
	if screenWidth and scale and width then width = math.min(width, screenWidth * UIParent:GetEffectiveScale() / scale) end
	menu:SetSize(width, extent + inset.top + inset.bottom)
	for index = count + 1, #entries do entries[index]:Hide() end
	menu:ClearAllPoints()
	if flip then
		menu:SetPoint("BOTTOMLEFT", opener, "TOPLEFT", offsetX, -offsetY)
	else
		menu:SetPoint("TOPLEFT", opener, "BOTTOMLEFT", offsetX, offsetY)
	end
	menu.opener = opener
	if not menu:IsShown() then menu.scroll:SetVerticalScroll(0) end
	menu:Show()
end

-- A slot's top in a dropped list's content, for a frame of the caller's in an entry's place.
function ns.DropSlotTop(index)
	return -(index - 1) * DROP_ENTRY_HEIGHT
end

-- The cursor on one of a list's entries, or on an entry's secure button (RecipePanel.lua): a list closed under it
-- leaves it on a hidden button.
function ns.DropCursorIn(entries)
	local cursor = SmartNavigation and SmartNavigation.currentButton
	if not cursor then return false end
	for _, entry in ipairs(entries) do
		if cursor == entry or cursor == ns.PinShieldOf(entry) then return true end
	end
	return false
end

ns.PinsMixin = {}

function ns.PinsMixin:Init(details)
	self.details, self.panel = details, details.panel
	self.mapButton, self.mapMore = false, false -- a plain button for one place, the dropdown-looking one for several
	self.placeMenu = false
	self.mapOpen = false -- a press toggles it, focus never does
	self.sourceButtons = {}
	self.combat = InCombatLockdown()
end

function ns.PinsMixin:MakeSourceButton()
	local pins = self
	local button, text = ns.MakeDropEntry(self.placeMenu, "place")
	text:SetPoint("LEFT")
	text:SetPoint("RIGHT")
	button:SetScript("OnClick", function(entry)
		ns.toolkit:Trace(ns.module, "source pressed", "label", (ns.PlainText(entry.source.label)))
		ns.ShowOnMap(entry.source.target)
		pins:Close()
	end)
	button:SetScript("OnEnter", function(entry)
		ns.OwnTooltip(entry)
		GameTooltip_SetTitle(GameTooltip, entry.source.target.place)
		GameTooltip_AddNormalLine(GameTooltip, L["Press to mark this place on your map."])
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	return button
end

function ns.PinsMixin:ShowTooltip(control)
	ns.OwnTooltip(control)
	if self.combat then GameTooltip_AddErrorLine(GameTooltip, ERR_NOT_IN_COMBAT) end
	if #control.sources == 0 and control.recipeInfo then
		ns.AddSourceLines(GameTooltip, control.recipeInfo, true)
	else
		for _, source in ipairs(control.sources) do
			ns.AddSourceLine(GameTooltip, source.label, source.place)
			if source.note then GameTooltip_AddColoredLine(GameTooltip, source.note, GRAY_FONT_COLOR, false) end
		end
	end
	-- A town is only a place, never a source line: with one, its name is said here, as the list of several says it.
	if control.single and control.single.pinOnly then ns.AddSourceLine(GameTooltip, control.single.label) end
	if control.single then
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
		GameTooltip_AddNormalLine(GameTooltip, L["Press to mark this place on your map."])
	end
	GameTooltip:Show()
end

function ns.PinsMixin:MakePlaceMenu()
	local pins = self
	local menu = ns.MakeDropList(self.panel, function() pins:Close() end)
	menu.scroll:HookScript("OnVerticalScroll", function()
		pins:FollowScroll()
		pins:PlaceShields()
	end)
	return menu
end

-- The window's Filter button's own art on a Button of ours, so no Blizzard menu is ever set up on it.
function ns.PinsMixin:MakeMapMore()
	local pins, art = self, MenuArt()
	local button = CreateFrame("Button", nil, self.panel.List.holder)
	Mixin(button, ns.NavStopMixin)
	button.navKind = "pin"
	button:SetSize(BUTTON_WIDTH, SOURCE_HEIGHT)
	button.Background = button:CreateTexture(nil, "BACKGROUND")
	button.Background:SetPoint("TOPLEFT", -art.bleed, art.bleed)
	button.Background:SetPoint("BOTTOMRIGHT", art.bleed, -art.bleed)
	-- WowStyle1FilterDropdownTemplate's baseFontObject and disableFontObject.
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
		if not control:IsEnabled() then atlas = WowStyle1FilterDropdownStateDisabled
		elseif over and down then atlas = WowStyle1FilterDropdownStateDownOver
		elseif over then atlas = WowStyle1FilterDropdownStateOver
		elseif down then atlas = WowStyle1FilterDropdownStateDown end
		control.Background:SetAtlas(atlas, TextureKitConstants.UseAtlasSize)
	end
	Look(button)
	button:SetScript("OnClick", function()
		-- Keys reach the open list through a call the client restricts in combat, and the frame manager refuses it then;
		-- the restriction's start closes it (Panel.lua).
		if ns.CombatRestricted() then return end
		pins.mapOpen = not pins.mapOpen
		if pins.mapOpen then pins.panel.Filters:Close() end -- one list open at a time, as Blizzard's menus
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

-- Map Pin places and focuses the pin, and never opens the map. Our own Buttons throughout: a
-- Blizzard menu would taint the Gamepad UI (docs/design.md, "Gamepad").
function ns.PinsMixin:MakeMapButton()
	local pins = self
	local button = CreateFrame("Button", nil, self.panel.List.holder, BUTTON_TEMPLATE)
	Mixin(button, ns.NavStopMixin)
	button.navKind = "pin"
	button:SetSize(BUTTON_WIDTH, SOURCE_HEIGHT)
	button:SetText(MAP_PIN)
	button:SetScript("OnClick", function(control)
		if control.single then
			ns.toolkit:Trace(ns.module, "source pressed", "label", (ns.PlainText(control.single.label)))
			ns.ShowOnMap(control.single.target)
		end
	end)
	-- A disabled button still shows its tooltip: the sources are the reason it is disabled.
	button:SetMotionScriptsWhileDisabled(true)
	button:SetScript("OnEnter", function(control) pins:ShowTooltip(control) end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	return button
end

-- Open under Map Pin's list button, the width of it (ns.OpenDropList).
function ns.PinsMixin:Update()
	local more = self.mapMore
	local places = more and more:IsShown() and more.places
	if not (self.mapOpen and places and #places > 1) then
		self.mapOpen = false
		if self.placeMenu and self.placeMenu:IsShown() then
			self.placeMenu:Hide()
			self:ReturnCursor()
		end
		self.panel.Nav:Sync()
		return
	end
	self.placeMenu = self.placeMenu or self:MakePlaceMenu()
	ns.OpenDropList(self.placeMenu, more, MENU_OFFSET_X, MENU_OFFSET_Y, more:GetWidth(), self.sourceButtons, #places, self.MakeSourceButton, self,
		function(button, index)
			button.source = places[index]
			button:SetText(places[index].label)
		end)
	self:PlaceShields()
	-- The manager puts the cursor on the first entry; its secure button is the stop that opens the map.
	local cursor = SmartNavigation and SmartNavigation.currentButton
	for _, button in ipairs(self.sourceButtons) do
		if cursor == button and ns.PinNavFrame(button) ~= button then
			ns.Retarget(ns.PinNavFrame(button))
			break
		end
	end
	self:FollowScroll() -- fewer places can hide the one the cursor is on
	self.panel.Nav:Sync()
end

-- After the list is placed: each secure button's hit rect is cut to its entry's part in view (RecipePanel.lua).
function ns.PinsMixin:PlaceShields()
	for _, button in ipairs(self.sourceButtons) do
		if button:IsShown() then ns.PinShield(button, button.source.target) end
	end
end

-- The stick scrolls the list with the cursor held on a place's secure button (Navigation.lua, HoldOnScroll). Once that
-- place's middle leaves the view, where Blizzard counts a button out of it (SmartNavigation.lua, IsButtonValid), the
-- cursor moves to the nearest place in view, onto its secure button, as Blizzard's lists reselect one in view after a
-- scroll (UpdateScrollSelection). A whole place is taken first: a cut one's select scrolls it in, against the stick.
-- At the one-place floor a place can have its middle on the view's edge, out by Blizzard's strict test, with no other
-- place whole or with its middle in: then any other place in view is taken. Ties go to the nearer, then the upper.
-- A place the list no longer shows moves the cursor the same way.
local PLACE_OUT, PLACE_SHOWING, PLACE_MIDDLE, PLACE_WHOLE = 0, 1, 2, 3
function ns.PinsMixin:FollowScroll()
	local cursor = SmartNavigation and SmartNavigation.currentButton
	local view = self.placeMenu.scroll
	local top, bottom = view:GetTop(), view:GetBottom()
	-- The scroll reset before the list shows runs this too, with no place in view to move to.
	if not (cursor and top and bottom and self.placeMenu:IsShown()) then return end
	local function InView(entry)
		local entryTop, entryBottom = entry:GetTop(), entry:GetBottom()
		if not (entry:IsShown() and entryTop and entryBottom) then return PLACE_OUT end
		if entryTop <= top and entryBottom >= bottom then return PLACE_WHOLE end
		local middle = (entryTop + entryBottom) / 2
		if middle < top and middle > bottom then return PLACE_MIDDLE end
		return math.min(entryTop, top) > math.max(entryBottom, bottom) and PLACE_SHOWING or PLACE_OUT
	end
	local entries, at = self.sourceButtons, nil
	for index, entry in ipairs(entries) do
		if cursor ~= entry and ns.PinShieldOf(entry) == cursor then at = index break end
	end
	if not at or InView(entries[at]) >= PLACE_MIDDLE then return end
	local best, bestGap, bestPart = nil, nil, PLACE_OUT
	for index, entry in ipairs(entries) do
		local part, gap = InView(entry), math.abs(index - at)
		if index ~= at and (part > bestPart or (part == bestPart and part > PLACE_OUT and gap < bestGap)) then
			best, bestGap, bestPart = index, gap, part
		end
	end
	if not best then return end
	local moved = ns.Retarget(ns.PinNavFrame(entries[best]))
	ns.toolkit:Trace(ns.module, "place followed", "from", at, "to", best, "moved", moved)
end

-- A cursor on a place of the list just closed is on a hidden button: it goes back to Map Pin, as Blizzard's menus give
-- focus back to the control that opened them; to Map Pin's secure button when it has one. A hidden Map Pin (the panel
-- gone) takes nothing.
function ns.PinsMixin:ReturnCursor()
	if not ns.DropCursorIn(self.sourceButtons) then return end
	local more, button = self.mapMore, self.mapButton
	local opener = (more and more:IsVisible() and more) or (button and button:IsVisible() and ns.PinNavFrame(button)) or nil
	local moved = ns.Retarget(opener)
	ns.toolkit:Trace(ns.module, "places closed", "to", opener == more and "more" or opener and "button" or "none", "moved", moved)
end

function ns.PinsMixin:Close()
	if not self.mapOpen then return end
	self.mapOpen = false
	self:Update()
end

-- The list would show again with the panel, with nothing left to close it; the caller clears the jumps.
function ns.PinsMixin:Dismiss()
	self.mapOpen = false
	if self.placeMenu then self.placeMenu:Hide() end
end

-- Blizzard reads the window's buttons again for a frame moved under it.
function ns.PinsMixin:Adopt(button)
	if button:GetParent() == self.details then return end
	button:SetParent(self.details)
	button:SetPoint("BOTTOMLEFT", self.panel, "BOTTOMLEFT", BUTTON_SIDE, BUTTON_BOTTOM)
	self.panel.Nav:NoteFramesAdded()
end

-- With no place to pin, the button stays disabled, so its tooltip still names the sources.
function ns.PinsMixin:Fill(data, recipeInfo)
	--@debug@
	local part = debugprofilestop()
	--@end-debug@
	self.mapButton = self.mapButton or self:MakeMapButton()
	self.mapMore = self.mapMore or self:MakeMapMore()
	--@debug@
	ns.Perf("map pin make", part)
	part = debugprofilestop()
	--@end-debug@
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
	--@debug@
	ns.Perf("map pin place", part)
	part = debugprofilestop()
	--@end-debug@
	ns.PinShield(button, button:IsShown() and button.single and button.single.target or nil)
	--@debug@
	ns.Perf("map pin secure button", part)
	--@end-debug@
	more:SetShown(several)
	more:SetEnabled(not self.combat)
	more.sources = data.sources
	more.places = data.places

	--@debug@
	part = debugprofilestop()
	--@end-debug@
	self:Update() -- the list floats: it never takes height from the details
	--@debug@
	ns.Perf("map pin update", part)
	--@end-debug@
	--@debug@
	-- Written only when it changes: each details draw calls it, most with the same controls.
	if not ns.toolkit:Keeps(ns.module, "map controls") then return end
	part = debugprofilestop()
	local function Changed(...)
		local key = strjoin("|", tostringall(...))
		if key == self.mapControlsLine then return end
		self.mapControlsLine = key
		ns.toolkit:Trace(ns.module, "map controls", ...)
	end
	Changed("sources", #data.sources, "places", #data.places, "button_shown", button:IsShown(),
		"button_visible", button:IsVisible(), "more_shown", more:IsShown(), "detail_visible", self.details:IsVisible(),
		"top", button:GetTop(), "bottom", button:GetBottom(), "alpha", button:GetEffectiveAlpha(),
		"more_visible", more:IsVisible(), "more_left", more:GetLeft(), "more_top", more:GetTop(), "more_width", more:GetWidth(),
		"more_height", more:GetHeight(), "more_alpha", more:GetEffectiveAlpha(), "more_level", more:GetFrameLevel(),
		"button_level", button:GetFrameLevel(), "more_atlas", more.Background:GetAtlas(),
		"more_text_shown", more:GetFontString() and more:GetFontString():IsShown())
	ns.Perf("map controls read", part) -- the working build's own reading, not a player's cost
	--@end-debug@
end

-- Off in combat: the secure Map Pin button cannot be placed then. Returns whether a shown one
-- was refused, for the line said once.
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

ns.DetailsMixin = {}

function ns.DetailsMixin:Init(parent)
	self.panel = parent
	self.signature = false -- so an unchanged draw writes nothing
	self.recipeID, self.itemID, self.spellID = false, false, false
	self.reagentRows = {}
	self.itemWait = {}
	self.reagents = {} -- the drawn recipe's, with the counts drawn
	self.redrawQueued = false
	self.RedrawNow = function()
		self.redrawQueued = false
		self.signature = false
		if self.panel.selected then self.panel:ShowDetails() end
	end
	-- One a frame, out of combat: making them all in the first draw took a long frame
	-- (docs/design.md, "Frame pool").
	self.Resume = ns.toolkit:Coalesce(ns.module, function()
		if InCombatLockdown() then return end
		self.making = self:MakeAhead()
		if self.making then
			self.Resume()
		elseif self.panel:IsShown() then
			self.panel.Nav:Sync() -- a closed panel's frames wait for it to open
		end
	end, nil, "details ahead")
	self.making = true -- until MakeAhead has made them all; Nav:Sync waits for it

	self.Background = self:CreateTexture(nil, "BACKGROUND")
	self.Background:SetAllPoints()
	self.Background:SetAtlas(ns.LIST_BACKGROUND_ATLAS, TextureKitConstants.IgnoreAtlasSize)
	-- The frame line is drawn over the list's rows, which are clipped at it, and under the
	-- panel's gold border: a frame of its own at LINE_LEVEL does both, and takes no mouse.
	local line = CreateFrame("Frame", nil, self)
	line:SetAllPoints()
	line:SetFrameLevel(LINE_LEVEL)
	self.Border = line:CreateTexture(nil, "BORDER")
	self.Border:SetAtlas(FORM_BORDER_ATLAS)
	self.Border:SetAllPoints()
	self.Border:SetTextureSliceMargins(FORM_SLICE, FORM_SLICE, FORM_SLICE, FORM_SLICE)
	self.Border:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
	local output = CreateFrame("Button", nil, self, "ProfessionsOutputButtonTemplate")
	self.Output = output
	output:SetPoint("TOPLEFT", self, "TOPLEFT", OUTPUT_LEFT, RING_RISE - OUTPUT_RING_INSET)
	output:SetFrameLevel(ICON_LEVEL)
	-- A dark disc in the ring, so the list never shows through; the icon's own mask (ItemButtonTemplate.xml).
	local backing = output:CreateTexture(nil, "BACKGROUND")
	backing:SetColorTexture(0, 0, 0, 1)
	backing:SetPoint("CENTER")
	backing:SetSize(OUTPUT_BACKING_SIZE, OUTPUT_BACKING_SIZE)
	local disc = output:CreateMaskTexture()
	disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	disc:SetAllPoints(backing)
	backing:AddMaskTexture(disc)
	output:SetScript("OnEnter", function(button)
		-- The d-pad reaching the made item brings its name back
		-- into view; a resting mouse leaves the scroll alone.
		if ns.toolkit.IsGamepadUI() then self.scroll:SetVerticalScroll(0) end
		ns.OwnTooltip(button)
		if self.itemID then
			GameTooltip:SetItemByID(self.itemID)
		elseif self.spellID then
			GameTooltip:SetSpellByID(self.spellID)
		else
			GameTooltip_SetTitle(GameTooltip, self.Name:GetText()) -- a rank with no spell known
		end
		GameTooltip:Show()
	end)
	output:SetScript("OnLeave", GameTooltip_Hide)
	-- It clips, so the hanging icon stays on the box itself.
	self.scroll, self.child = ns.CreateSlimScroll(self, function(frame, barShown)
		frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(DETAIL_SCROLL_RIGHT + (barShown and SCROLLBAR_WIDTH or 0)), DETAIL_BOTTOM)
	end, true)
	self.scroll:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -DETAIL_SCROLL_TOP)
	local content = self.child
	local textWidth = math.min(OUTPUT_TEXT_MAX, DETAIL_WIDTH - NAME_LEFT - FRAME_INSET - SCROLLBAR_WIDTH)
	self.Name = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightMed2")
	self.Name:SetPoint("TOPLEFT", content, "TOPLEFT", NAME_LEFT, -(NAME_TOP - DETAIL_SCROLL_TOP))
	self.Name:SetWidth(textWidth)
	self.Name:SetJustifyH("LEFT")
	self.Name:SetJustifyV("TOP")
	self.Sub = content:CreateFontString(nil, "ARTWORK", "GameFontNormal") -- the pane's own requirement line font
	self.Sub:SetPoint("TOPLEFT", self.Name, "BOTTOMLEFT", 0, -OUTPUT_SUB_GAP)
	self.Sub:SetWidth(textWidth)
	self.Sub:SetJustifyH("LEFT")
	self.Description = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	self.Description:SetPoint("TOPLEFT", content, "TOPLEFT", REAGENTS_LEFT, -(REAGENTS_TOP - DETAIL_SCROLL_TOP))
	self.Description:SetWidth(DETAIL_WIDTH - REAGENTS_LEFT - FRAME_INSET - SCROLLBAR_WIDTH)
	self.Description:SetJustifyH("LEFT")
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

function ns.DetailsMixin:PlaceBar()
	local inset = LINE_IN_TOP + LIST_BOTTOM_INSET
	self.scroll.ScrollBar:ClearAllPoints()
	self.scroll.ScrollBar:SetPoint("TOPLEFT", self, "TOPRIGHT", -SCROLLBAR_WIDTH, -inset)
	self.scroll.ScrollBar:SetPoint("BOTTOMLEFT", self, "BOTTOMRIGHT", -SCROLLBAR_WIDTH, inset)
end

function ns.DetailsMixin:Invalidate()
	self.signature = false
	self.panel:AskAgain()
end

-- After a bag change: drawn again only when the held count of a reagent it shows moved.
function ns.DetailsMixin:Recount()
	for _, entry in ipairs(self.reagents) do
		if C_Item.GetItemCount(entry.itemID, true) ~= entry.have then return self.panel:ShowDetails() end
	end
end

function ns.DetailsMixin:Redraw()
	if self.redrawQueued then return end
	self.redrawQueued = true
	RunNextFrame(self.RedrawNow)
end

function ns.DetailsMixin:MakeReagentRow()
	local button = CreateFrame("ItemButton", nil, self.panel.List.holder, "ProfessionsButtonTemplate")
	Mixin(button, ns.NavStopMixin)
	button.navKind = "reagent"
	button.scrollFrame = self.scroll -- the cursor scrolls it into view, as a list row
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

function ns.DetailsMixin:AdoptReagent(button)
	if button:GetParent() == self.child then return end
	button:SetParent(self.child)
	self.panel.Nav:NoteFramesAdded()
end

-- Moved in as they are made: one first moved in by a click cost that click a read of the window's buttons
-- (11 ms, Deck, 71346).
function ns.DetailsMixin:MakeAhead()
	local pins, frame = self.Pins
	if #self.reagentRows < DETAIL_ROWS_AHEAD then
		frame = self:MakeReagentRow()
		self.reagentRows[#self.reagentRows + 1] = frame
		frame:Hide()
		self:AdoptReagent(frame)
		return true
	elseif not pins.mapButton then
		frame = pins:MakeMapButton()
		pins.mapButton = frame
	elseif not pins.mapMore then
		frame = pins:MakeMapMore()
		pins.mapMore = frame
	else
		return false
	end
	frame:Hide()
	pins:Adopt(frame)
	return true
end

function ns.DetailsMixin:Data(recipeInfo, profession)
	-- A rank row makes nothing and needs no reagents.
	local schematic = not recipeInfo.isRank and C_TradeSkillUI.GetRecipeSchematic(recipeInfo.recipeID, false) or nil
	local data = { schematic = schematic, reagents = {}, plain = {}, places = {}, sources = {} }
	local rows = ns.SourceRows(recipeInfo)
	for _, row in ipairs(rows) do
		table.insert(row.target and data.places or data.plain, row)
	end
	ns.SortPlaces(data.places)
	for _, list in ipairs({ data.places, data.plain }) do
		for _, source in ipairs(list) do
			if not source.pinOnly then data.sources[#data.sources + 1] = source end
		end
	end
	-- A rank's spell text is empty until its data loads; the rank's name waits for it and redraws (Ranks.lua, RankName).
	if recipeInfo.isRank and recipeInfo.spellID then data.description = C_Spell.GetSpellDescription(recipeInfo.spellID) or "" end
	-- A rank's name and description change once its spell loads.
	local parts = { recipeInfo.recipeID, recipeInfo.name, data.description or "" }
	-- A rank's requirement line reads its records and the character's level.
	if recipeInfo.isRank then
		parts[#parts + 1] = ("%s:%s:%s:%d"):format(tostring(recipeInfo.learned), recipeInfo.skillReq or "", recipeInfo.levelReq or "", UnitLevel("player"))
	end
	for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
		local reagent = slot.reagentType == Enum.CraftingReagentType.Basic and slot.reagents[1]
		if reagent and reagent.itemID then
			local entry = { itemID = reagent.itemID, need = slot.quantityRequired, have = C_Item.GetItemCount(reagent.itemID, true) }
			entry.name = C_Item.GetItemNameByID(reagent.itemID)
			if not entry.name then self.panel:AskAgain() end
			-- The client loads an item only when asked: one wait per item, and the answers redraw in one frame.
			-- A failed load answers too, with no redraw: the redraw would ask again at once, forever. The next draw asks.
			if not entry.name and not self.itemWait[reagent.itemID] then
				local waitingID = reagent.itemID
				self.itemWait[waitingID] = true
				Item:CreateFromItemID(waitingID):ContinueOnItemLoad(function(_, success)
					self.itemWait[waitingID] = nil
					if success then self:Redraw() end
				end)
			end
			data.reagents[#data.reagents + 1] = entry
			parts[#parts + 1] = ("%d:%d:%d:%s"):format(entry.itemID, entry.have, entry.need, entry.name or "")
		end
	end
	for _, source in ipairs(data.plain) do parts[#parts + 1] = ("%s-%s-%s"):format(source.label, source.place or "", source.note or "") end
	for _, source in ipairs(data.places) do
		local target = source.target
		parts[#parts + 1] = ("%s+%s+%d:%s:%s:%s:%s"):format(source.label, target.label, target.mapID, target.x, target.y, source.place or "", source.note or "")
	end
	parts[#parts + 1] = ("%s:%d"):format(recipeInfo.requiredSkill or "", profession.skillLevel or 0)
	return data, table.concat(parts, ",")
end

function ns.DetailsMixin:ShowEmpty()
	self.recipeID, self.itemID, self.spellID = false, false, false
	for _, part in ipairs({ self.Output, self.Name, self.Sub, self.Description, self.ReagentsLabel, self.scroll }) do part:Hide() end
	for _, button in ipairs(self.reagentRows) do
		button:Hide()
		button.Text:Hide()
	end
	-- Like the window's Create button, Map Pin is not there until a recipe is picked.
	local pins = self.Pins
	if pins.mapButton then pins.mapButton:Hide() end
	if pins.mapMore then pins.mapMore:Hide() end
	pins:Close()
	self.panel.Nav:Sync()
end

-- The box never changes size. No recipe closes them.
function ns.DetailsMixin:Fill(recipe, profession)
	if not recipe then
		if self.signature ~= "" then
			self.signature, self.reagents = "", {}
			self:ShowEmpty()
		end
		return
	end
	--@debug@
	local part = debugprofilestop()
	--@end-debug@
	local data, signature = self:Data(recipe, profession)
	if not (data.schematic or recipe.isRank) then self.panel:AskAgain() end
	--@debug@
	ns.PerfMs("details data", debugprofilestop() - part)
	--@end-debug@
	if signature == self.signature then return end
	--@debug@
	part = debugprofilestop()
	--@end-debug@
	self.signature, self.reagents = signature, data.reagents
	local schematic = data.schematic
	local itemID = schematic and schematic.outputItemID
	local changedRecipe = self.recipeID ~= recipe.recipeID
	self.itemID = itemID or false
	self.recipeID = recipe.recipeID
	self.spellID = recipe.recipeID -- a recipe ID is its spell's
	if recipe.isRank then self.spellID = recipe.spellID end
	Professions.SetupOutputIconCommon(self.Output, schematic and schematic.quantityMin or 1, schematic and schematic.quantityMax or 1,
		recipe.icon, itemID, itemID and C_Item.GetItemQualityByID(itemID) or 1)
	self.Name:SetText(recipe.name)
	local skill = recipe.requiredSkill
	local sub
	if skill then
		-- Red while the skill is short, as an item tooltip colors its requirement line.
		local color = (profession.skillLevel or 0) >= skill and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR
		sub = color:WrapTextInColorCode(ITEM_MIN_SKILL:format(profession.professionName, skill))
	elseif recipe.isRank then
		-- A reached rank says so as the trainer's requirement line does for a used service; one not reached shows what it
		-- requires, when known, as the trainer's line does (Blizzard_TrainerUI/Mainline/Blizzard_TrainerUI.lua:625-678):
		-- the skill in a recipe's own form, then the trainer's level, each red while unmet.
		local lines = {}
		if recipe.learned then
			lines[#lines + 1] = ITEM_SPELL_KNOWN
		else
			local parts = {}
			if recipe.skillReq then
				local color = (profession.skillLevel or 0) >= recipe.skillReq and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR
				parts[#parts + 1] = color:WrapTextInColorCode(ITEM_MIN_SKILL:format(profession.professionName, recipe.skillReq))
			end
			if recipe.levelReq then
				local level = (UnitLevel("player") >= recipe.levelReq and TRAINER_REQ_LEVEL or TRAINER_REQ_LEVEL_RED):format(recipe.levelReq)
				parts[#parts + 1] = recipe.skillReq and level or REQUIRES_LABEL .. " " .. level
			end
			if #parts > 0 then lines[#lines + 1] = table.concat(parts, PLAYER_LIST_DELIMITER) end
		end
		sub = #lines > 0 and table.concat(lines, "\n") or nil
	end
	self.Sub:SetShown(sub ~= nil)
	if sub then self.Sub:SetText(sub) end
	local description = data.description or ""
	self.Description:SetShown(description ~= "")
	self.Description:SetText(description)
	self.Output:Show()
	self.Name:Show()

	self.ReagentsLabel:SetShown(#data.reagents > 0)
	self.scroll:Show()
	if changedRecipe then self.scroll:SetVerticalScroll(0) end -- a new recipe opens at its name
	--@debug@
	ns.PerfMs("details header", debugprofilestop() - part)
	part = debugprofilestop()
	--@end-debug@
	local reagentRows = self.reagentRows
	local y = REAGENTS_VIEW_TOP - DETAIL_SCROLL_TOP -- within the scroll child
	for index, entry in ipairs(data.reagents) do
		local button = Pooled(reagentRows, index, self.MakeReagentRow, self)
		self:AdoptReagent(button)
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
	local height = #data.reagents > 0 and y - REAGENT_PITCH + REAGENT_SIZE or HEADER_BOTTOM - DETAIL_SCROLL_TOP
	if description ~= "" then height = math.max(height, REAGENTS_TOP - DETAIL_SCROLL_TOP + (self.Description:GetStringHeight() or 0)) end
	self.child:SetHeight(height)

	--@debug@
	ns.PerfMs("details reagents", debugprofilestop() - part)
	part = debugprofilestop()
	--@end-debug@
	self.Pins:Fill(data, recipe)
	--@debug@
	ns.PerfMs("details map", debugprofilestop() - part)
	--@end-debug@
end
