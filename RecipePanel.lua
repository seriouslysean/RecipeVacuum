-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...

-- Map pins for recipe sources. Recipe Vacuum writes nothing into Blizzard's frames: a pin is the user waypoint, super-tracked, and
-- the map opens through the game's own /mappin from a secure button (docs/client-notes.md, "Gamepad").

-- One source's pin, or nil when it has no place this character can be sent to.
function ns.SourceTarget(observation)
	local mapID, x, y = ns.SourcePosition(observation)
	if mapID and x and C_Map.CanSetUserWaypointOnMap(mapID) and not ns.IsOtherFactionNPC(observation) then
		local name = ns.SourceInfo(observation) or UNKNOWN
		local place = ns.PlaceName(observation, C_Map.GetMapInfo(mapID)) -- a drop names its subzone
		return { label = ("%s (%s)"):format(name, place), name = name, place = place, mapID = mapID, x = x, y = y }
	end
end

-- The zone the player is in first, then by label.
function ns.SortTargets(targets)
	local here = C_Map.GetBestMapForUnit("player")
	table.sort(targets, function(left, right)
		if (left.mapID == here) ~= (right.mapID == here) then
			return left.mapID == here
		end
		return strcmputf8i(left.label, right.label) < 0
	end)
end

-- Drops follow their scope (docs/data.md, "Drops"): one creature is pinned where it was killed; a zone or world drop has no one place to pin.
local function IsPinnable(observation, scope)
	return observation.kind ~= "drop" or observation.fishing or (scope and scope.scope == "single")
end

-- Mappable sources, each { label, mapID, x, y }.
function ns.MapTargets(recipeInfo)
	local targets = {}
	local entries = ns.GetSources(recipeInfo) or {}
	local scope = ns.DropScope(entries)
	for _, observation in ipairs(entries) do
		local target = IsPinnable(observation, scope) and ns.SourceTarget(observation)
		if target then
			table.insert(targets, target)
		end
	end
	ns.SortTargets(targets)
	return targets
end

-- The recipe's sources as the details list them, each { label, target, place }: "who, type" as the source tooltip names it, the pin
-- when it has a place (nil otherwise, shown as plain text) and the place's name. Drops with no one creature are one row naming the scope.
function ns.SourceRows(recipeInfo)
	local rows = {}
	local entries = ns.GetSources(recipeInfo) or {}
	local scope = ns.DropScope(entries)
	local scopeShown = false
	for _, observation in ipairs(entries) do
		if IsPinnable(observation, scope) or observation.container then
			local name = ns.SourceInfo(observation)
			local target = IsPinnable(observation, scope) and ns.SourceTarget(observation) or nil
			local mapID = ns.SourcePosition(observation)
			rows[#rows + 1] = {
				label = ("%s, %s"):format(name or UNKNOWN, ns.sourceTypes[observation.kind].label),
				target = target,
				place = ns.PlaceName(observation, mapID and C_Map.GetMapInfo(mapID)),
			}
		elseif not scopeShown and scope then
			scopeShown = true
			rows[#rows + 1] = { label = ns.DropHeader(scope) }
		end
	end
	return rows
end

-- As Blizzard's own pin links do (ItemRefHandlers.lua). Never opens the map: from addon code that taints the Gamepad UI (kit
-- decision 0068).
function ns.ShowOnMap(target)
	ns.toolkit:Trace(ns.module, "map pin", "label", target.label, "map", target.mapID)
	if not C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(target.mapID, target.x, target.y)) then
		return
	end
	C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	if not ns.options.announceNewFinds then return end
	-- The game's own link to the pin (as players paste one in chat): a click sets this pin again and opens the map
	-- (LinkUtil.lua, the WorldMapWaypoint handler), so chat keeps the pins set before.
	local link = C_Map.GetUserWaypointHyperlink and C_Map.GetUserWaypointHyperlink()
	if not ns.toolkit.Readable(link) or link == "" then link = MAP_PIN end
	local named, placed = target.name and target.name ~= UNKNOWN, target.place and target.place ~= UNKNOWN
	if named and placed then
		ns.toolkit:Say(ns.module, ns.voice.pinned, target.name, target.place, link) -- the place in the sentence, as Tackletron says its zone
	elseif named or placed then
		ns.toolkit:Say(ns.module, ns.voice.pinnedPlace, named and target.name or target.place, link)
	end
end

-- The game's own /mappin opens the map in Blizzard's code, the one open measured clean on the Deck (kit decision 0068).
local shields = {} -- [control] = the secure button over it
local HOVER_STRATA = "FULLSCREEN_DIALOG" -- above the place list's DIALOG

local function Place(shield)
	local control = shield.control
	if InCombatLockdown() then return end
	if shield.target and control:IsVisible() then
		shield:SetAttribute("macrotext", ("%s %d %.1f %.1f"):format(SLASH_MAPPIN1, shield.target.mapID, shield.target.x * 100,
			shield.target.y * 100))
		shield:ClearAllPoints()
		shield:SetAllPoints(control)
		shield:SetFrameStrata(control:GetFrameStrata())
		shield:SetFrameLevel(control:GetFrameLevel() + 5)
		shield:Show()
	else
		shield:Hide()
		shield:ClearAllPoints()
	end
end

local function MakeShield(control)
	local shield = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	shield.control = control
	shield:Hide()
	shield:RegisterForClicks("AnyUp", "AnyDown")
	shield:SetAttribute("type", "macro")
	shield:SetScript("PreClick", function(_, _, down)
		--@debug@
		shield.started = debugprofilestop()
		--@end-debug@
		if down and control:IsEnabled() then control:SetButtonState("PUSHED") end
	end)
	shield:SetScript("PostClick", function(_, _, down)
		ns.toolkit:Trace(ns.module, "map opened", "down", down, "shown", WorldMapFrame and WorldMapFrame:IsShown(),
			"map", WorldMapFrame and WorldMapFrame:GetMapID(), "ms", debugprofilestop() - (shield.started or debugprofilestop()))
		if down then
			-- The map opens on the press, and Blizzard can close the profession window with it: seen under the Gamepad UI and on a narrow
			-- screen. Then the pin is set now. The mouse gets no release after that, the gamepad does (Deck): the release sets nothing again.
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
	-- The profession window is toplevel (ProfessionsFrameBase), and its raised level puts our control over the secure button, which is
	-- UIParent's: the mouse would press the plain control. Raise() leaves the button at level 0 (Deck), so the button takes a higher
	-- strata while the mouse is on it, and only then: at rest it must not take clicks meant for a window over Map Pin.
	control:HookScript("OnEnter", function()
		if InCombatLockdown() or not shield:IsShown() or shield:GetFrameStrata() == HOVER_STRATA then return end
		shield:SetFrameStrata(HOVER_STRATA)
		--@debug@
		RunNextFrame(function()
			local top = GetMouseFoci()[1]
			ns.toolkit:Trace(ns.module, "pin button lifted", "strata", shield:GetFrameStrata(), "button_level", shield:GetFrameLevel(),
				"control_strata", control:GetFrameStrata(), "control_raised", control:GetRaisedFrameLevel(),
				"under_mouse", top == shield and "button" or top == control and "control" or "other")
		end)
		--@end-debug@
	end)
	control:HookScript("OnShow", function() Place(shield) end)
	control:HookScript("OnHide", function() Place(shield) end)
	shields[control] = shield
	return shield
end

-- A secure button cannot be made and set up in combat: a first target asked for then waits here until combat ends.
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
	-- With Open Map With Pin off there is no secure button: the control sets the pin, and its chat line's link opens the map.
	shield.target = ns.options.openMap ~= false and target or nil
	Place(shield)
end

function ns.PinNavFrame(control)
	local shield = control and shields[control]
	return shield and shield:IsShown() and shield or control
end

-- Protected frames cannot be hidden or moved in combat, so they go before it (PLAYER_REGEN_DISABLED); Map Pin is greyed out until it ends.
function ns.HidePinShields()
	for _, shield in pairs(shields) do
		shield:Hide()
		shield:ClearAllPoints()
	end
end

function ns.RestorePinShields()
	for control, target in pairs(waiting) do ns.PinShield(control, target) end
	wipe(waiting)
	for _, shield in pairs(shields) do Place(shield) end
end
