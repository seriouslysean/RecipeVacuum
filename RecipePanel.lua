local _, ns = ...
local log = ns.module.log

-- Map pins for recipe sources. A pin is the user waypoint, super-tracked, and the map opens
-- through the game's own /mappin from a secure button (docs/design.md, "Gamepad").

-- Rows with a target, the player's own map first.
function ns.SortPlaces(rows)
	local here = C_Map.GetBestMapForUnit("player")
	table.sort(rows, function(left, right)
		left, right = left.target, right.target
		if (left.mapID == here) ~= (right.mapID == here) then
			return left.mapID == here
		end
		local order = strcmputf8i(left.name, right.name)
		if order == 0 then order = strcmputf8i(left.place, right.place) end
		return order < 0
	end)
end

-- Each { kind, label, target, place, note, event, over }: label is a source line's key and value, place its right side, note and
-- event the lines under it (ns.AddSource), and over an event that is not on; target is nil for a source with no place this
-- character can be sent to, shown as plain text, as for a vendor whose event is over. pinOnly marks a row that is only a place on Map Pin's list, never a source line.
-- The creature drops are one row, as in the tooltip, and each spot they were seen at is a place on the list.
function ns.SourceRows(recipeInfo)
	local rows = {}
	local entries = ns.GetSources(recipeInfo) or {}
	-- The auction house's line stands in their place.
	if ns.OtherFactionOnly(entries) then
		return ns.AuctionRows(entries) or rows
	end
	if not entries[1] then
		local auction, where = ns.AnyAuctionText(recipeInfo.recipeID)
		if auction then rows[1] = { label = auction, place = where } end
		return rows
	end
	local scope = ns.DropScope(entries)
	local dropRow, spots = nil, {}
	for _, observation in ipairs(entries) do
		local name = ns.SourceLabel(observation)
		local mapID, x, y = ns.SourcePosition(observation)
		local place = ns.PlaceName(observation, mapID and C_Map.GetMapInfo(mapID)) -- a drop names its subzone
		local event, over = ns.SourceEvent(observation)
		local target
		if mapID and x and not over and C_Map.CanSetUserWaypointOnMap(mapID) and not ns.IsOtherFactionNPC(observation) then
			target = { name = name, place = place, mapID = mapID, x = x, y = y,
				npc = observation.quest and ns.QuestNPC(observation) or nil }
		end
		if observation.kind == "drop" and not observation.fishing and not observation.container then
			if not dropRow then
				dropRow = { kind = "drop", label = ns.KindText("drop", scope.label), place = scope.place, note = scope.note }
				rows[#rows + 1] = dropRow
			end
			if target then spots[#spots + 1] = { label = name, place = place, target = target, pinOnly = true } end
		else
			rows[#rows + 1] = { kind = observation.kind, label = ns.KindText(observation.kind, name), target = target, place = place,
				note = ns.SourceNote(observation), event = event, over = over }
		end
	end
	-- One spot is the drop row's own pin. Several are each a place on the list.
	if #spots == 1 then
		dropRow.target = spots[1].target
	else
		for _, spot in ipairs(spots) do rows[#rows + 1] = spot end
	end
	return rows
end

-- Never opens the map: from addon code that taints the Gamepad UI.
function ns.ShowOnMap(target)
	log.beta("map pin", "npc", target.npc, "map", target.mapID)
	if not C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(target.mapID, target.x, target.y)) then
		return
	end
	C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	if ns.options.alertLevel == ns.ALERT.OFF then return end
	-- A click on the game's own pin link sets this pin again
	-- and opens the map, so chat keeps the pins set before.
	local link = C_Map.GetUserWaypointHyperlink and C_Map.GetUserWaypointHyperlink()
	if not ns.toolkit.Readable(link) or link == "" then link = MAP_PIN end
	-- A quest is pinned at its NPC, so the line names that NPC, read now: its name can arrive after the row was drawn.
	local name = target.npc and ns.NPCName(target.npc) or target.name
	local named, placed = name and name ~= UNKNOWN, target.place and target.place ~= UNKNOWN
	if named and placed then
		ns.toolkit:Say(ns.module, ns.voice.pinned, name, target.place, link)
	elseif named or placed then
		ns.toolkit:Say(ns.module, ns.voice.pinnedPlace, named and name or target.place, link)
	end
end

-- The game's own /mappin opens the map in Blizzard's code, the one way measured clean on the Deck.
local shields = {} -- [control] = the secure button over it
local HOVER_STRATA = "FULLSCREEN_DIALOG" -- above the place list's DIALOG

-- The gamepad's A presses the cursor's button by MouseDown and MouseUp, shown or not and past its hit rect
-- (Blizzard_GamepadSmartNavigation/SmartNavigation.lua, Click): with no action type a press does nothing. It is never
-- disabled for that, as the cursor may be on it (docs/design.md, "Gamepad").
local function Arm(shield, on)
	if shield.armed == on then return end
	shield.armed = on
	shield:SetAttribute("type", on and "macro" or nil)
end

-- The button is UIParent's, so a scroll frame's clip does not reach it: its hit rect is cut to the part of
-- the control in view, or the mouse would press a place scrolled out of the list. Wholly out of view it is unarmed.
local function ClipToView(shield, control)
	local view = control.scrollFrame
	local top, bottom = view and view:GetTop(), view and view:GetBottom()
	local controlTop, controlBottom = control:GetTop(), control:GetBottom()
	local cutTop, cutBottom, out = 0, 0, false
	if top and bottom and controlTop and controlBottom and controlTop > controlBottom then
		local height = controlTop - controlBottom
		local scale = control:GetEffectiveScale() / shield:GetEffectiveScale()
		cutTop = math.min(height, math.max(0, controlTop - top))
		cutBottom = math.min(height - cutTop, math.max(0, bottom - controlBottom))
		out = cutTop + cutBottom >= height
		cutTop, cutBottom = cutTop * scale, cutBottom * scale
	end
	shield:SetHitRectInsets(0, 0, cutTop, cutBottom)
	Arm(shield, not out)
end

local function Place(shield)
	local control = shield.control
	if InCombatLockdown() then return end
	if shield.target and control:IsVisible() then
		shield:SetAttribute("macrotext", ("%s %d %.1f %.1f"):format(SLASH_MAPPIN1, shield.target.mapID, shield.target.x * ns.COORDINATE_SCALE,
			shield.target.y * ns.COORDINATE_SCALE))
		shield:ClearAllPoints()
		shield:SetAllPoints(control)
		ClipToView(shield, control)
		shield:SetFrameStrata(control:GetFrameStrata())
		shield:SetFrameLevel(control:GetFrameLevel() + 5)
		shield:Show()
	else
		shield:Hide()
		shield:ClearAllPoints()
		Arm(shield, false)
	end
end

local function MakeShield(control)
	local shield = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	shield.control = control
	shield:Hide()
	shield:RegisterForClicks("AnyUp", "AnyDown")
	shield.armed, shield.pressed = false, false
	shield:SetScript("PreClick", function(_, _, down)
		shield.started = debugprofilestop()
		if down then shield.pressed = shield.armed end -- opening the map can unarm it before the press is done
		if down and shield.pressed and control:IsEnabled() then control:SetButtonState("PUSHED") end
	end)
	shield:SetScript("PostClick", function(_, _, down)
		if not shield.pressed then return end
		if log.BETA then
			log.beta("map opened", "down", down, "shown", WorldMapFrame and WorldMapFrame:IsShown(),
				"map", WorldMapFrame and WorldMapFrame:GetMapID(), "ms", debugprofilestop() - (shield.started or debugprofilestop()))
		end
		if down then
			-- The map opens on the press, and Blizzard can close the profession window with it (seen
			-- under the Gamepad UI and on a narrow screen), so the pin is set at once. The mouse
			-- gets no release after that; the gamepad does, and its release sets nothing again.
			shield.pinned = not control:IsVisible()
			if shield.pinned then
				control:SetButtonState("NORMAL")
				control:GetScript("OnClick")(control)
			end
			return
		end
		control:SetButtonState("NORMAL")
		if not shield.pinned then control:Click() end
		shield.pinned = nil
	end)
	-- The cursor stops on this button, not the control: the control's select scrolls it into view.
	shield.OnSmartNavSelect = function() if control.OnSmartNavSelect then control:OnSmartNavSelect() end end
	shield.OnSmartNavDeselect = function() if control.OnSmartNavDeselect then control:OnSmartNavDeselect() end end
	shield:SetScript("OnEnter", function()
		control:LockHighlight()
		local enter = control:GetScript("OnEnter")
		if enter then enter(control) end
	end)
	shield:SetScript("OnLeave", function()
		control:UnlockHighlight()
		if not InCombatLockdown() then shield:SetFrameStrata(control:GetFrameStrata()) end
		local leave = control:GetScript("OnLeave")
		if leave then leave(control) end
	end)
	-- The profession window is toplevel, and its raised level puts our control over the secure
	-- button, which is UIParent's: the mouse would press the plain control. Raise() leaves the
	-- button at level 0 (Deck), so the button takes a higher strata while the mouse is on it,
	-- and only then: at rest it must not take clicks meant for a window over Map Pin.
	control:HookScript("OnEnter", function()
		if InCombatLockdown() or not shield:IsShown() or shield:GetFrameStrata() == HOVER_STRATA then return end
		shield:SetFrameStrata(HOVER_STRATA)
	end)
	control:HookScript("OnShow", function() Place(shield) end)
	control:HookScript("OnHide", function() Place(shield) end)
	shields[control] = shield
	return shield
end

-- A secure button cannot be made and set up in combat: a
-- first target asked for then waits here until combat ends.
local waiting = {} -- [control] = target

function ns.PinShield(control, target)
	local shield = shields[control]
	if not shield then
		if InCombatLockdown() then
			waiting[control] = target
			return
		end
		shield = MakeShield(control)
	end
	-- With Open Map With Pin off there is no secure button: the
	-- control sets the pin, and its chat line's link opens the map.
	shield.target = ns.options.openMap ~= false and target or false
	Place(shield)
end

function ns.PinNavFrame(control)
	local shield = control and shields[control]
	return shield and shield:IsShown() and shield or control
end

-- Shown or not: a place the list stops showing hides its secure button with the cursor still on it.
function ns.PinShieldOf(control)
	return shields[control]
end

-- Protected frames cannot be hidden, moved or changed in combat,
-- so they go before it; Map Pin is greyed out until it ends.
function ns.HidePinShields()
	if InCombatLockdown() then return end
	for _, shield in pairs(shields) do
		shield:Hide()
		shield:ClearAllPoints()
		Arm(shield, false)
	end
end

function ns.RestorePinShields()
	for control, target in pairs(waiting) do ns.PinShield(control, target) end
	wipe(waiting)
	for _, shield in pairs(shields) do Place(shield) end
end
