-- GPL-3.0 with additional terms under section 7: README.md, "License".

local addonName, ns = ...
local L = ns.L
local FRAME_INSET, CONTENT_TOP, PANEL_WIDTH = ns.layout.FRAME_INSET, ns.layout.CONTENT_TOP, ns.layout.PANEL_WIDTH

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
