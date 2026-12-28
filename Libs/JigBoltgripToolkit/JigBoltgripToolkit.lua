-- What exists once per game session: the module registry and the toolkit's settings page, /boltgrip, the copy window,
-- log storage and views, the fault listeners and the corner label. LibStub keeps the newest copy.

-- A module's own code is Work.lua, and Share.lua in one that shares, loaded into the module's namespace. They call only
-- the calls declared here (tests/public-api.txt) and never reach into this file's tables.

-- The module record's fields this file reads: addon, title, short, workingSection, tester (a player's build), release, once,
-- saved, savedHeld, openOptions, state and stateCVars. It writes category and layout (RegisterModule). A field it reads is
-- part of the contract between the files.
local MAJOR, MINOR = "JigBoltgripToolkit-2.0", 167
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then
	return
end

lib.title = "Jig Boltgrip's Toolkit"

local L
do
	local AceLocale = LibStub("AceLocale-3.0", true)
	local english = AceLocale and AceLocale:NewLocale("JigBoltgripToolkit", "enUS", true) or {}
	for _, text in ipairs({
		"Working Build", "Read the working log. Working builds only.", "Working Log", "Show",
		"Opens every module's working log in the copy window.", "Once-Only Lines", "Clears every module's once-only lines and tips, so each shows again.",
		"Camera", "Puts the camera back to the game's default view.",
	}) do
		english[text] = true
	end
	L = AceLocale and AceLocale:GetLocale("JigBoltgripToolkit")
		or setmetatable({}, { __index = function(_, text) return text end })
end
lib.modules = lib.modules or {}
lib.commands = lib.commands or {} -- by slash word: { module, run }
lib.commandOrder = lib.commandOrder or {}

function lib.LogValue(value)
	local text = tostring(value)
	if text == "" or text:find('[%s"=]') then return '"' .. text:gsub('"', "'") .. '"' end
	return text
end

local function LogNumber(key, value)
	-- A time's key is ms or ends in _ms. "items" and "over_50ms" are counts.
	if key == "ms" or key:find("_ms$") or value % 1 ~= 0 then
		local size = math.abs(value)
		return (size > 0 and size < 0.1) and ("%.2f"):format(value) or ("%.1f"):format(value)
	end
	return ("%.0f"):format(value) -- %d is 32-bit on some clients; IDs and times run past it
end

-- The one place a log line is built, so every module writes the same form.
function lib.LogLine(event, ...)
	local parts = { event }
	for index = 1, select("#", ...), 2 do
		local key, value = select(index, ...)
		assert(type(key) == "string" and key:match("^[a-z][a-z0-9_]*$"),
			("log key %s after %q is not snake_case"):format(tostring(key), tostring(event)))
		local kind = type(value)
		-- A secret value errors on any compare, so a line that carries one still writes, with the value unread.
		local text = issecretvalue and issecretvalue(value) and "<secret>" or value == nil and "-"
			or kind == "number" and LogNumber(key, value) or kind == "boolean" and tostring(value) or lib.LogValue(value)
		parts[#parts + 1] = key .. "=" .. text
	end
	return table.concat(parts, " ")
end

-- Header for modules' key bindings: a module's Bindings.xml uses category="BINDING_HEADER_JIGBOLTGRIPTOOLKIT".
BINDING_HEADER_JIGBOLTGRIPTOOLKIT = lib.title

-- Every page, the toolkit's own included, uses only Blizzard's vertical-layout initializers: a canvas page came up
-- empty and broke the controller on the Deck.
local function GetCategory()
	if not lib.category then
		lib.category, lib.layout = Settings.RegisterVerticalLayoutCategory(lib.title)
		-- Open in the AddOns list, so the modules show; Blizzard reads the flag securely (Blizzard_Category.lua).
		lib.category:SetExpanded(true)
		Settings.RegisterAddOnCategory(lib.category)
	end
	return lib.category, lib.layout
end

-- One page per addon, so a second copy of the same module cannot add a second one.
function lib:RegisterModule(module)
	for _, existing in ipairs(self.modules) do
		if existing.addon == module.addon then
			return existing
		end
	end
	local category, layout = Settings.RegisterVerticalLayoutSubcategory(GetCategory(), module.title)
	module.category, module.layout = category, layout
	table.insert(self.modules, module)
	return module
end

local MARK = "|TInterface\\WorldMap\\GEAR_64GREY:0|t" -- the world map's gear, at the line's height
-- Blizzard's inline spacer, the gear's size, so rows under a marked line start where its text does.
local ALIGN = "|TInterface\\Common\\spacer:0|t "
-- The family's own line color: a teal that matches none of the game's chat colors.
lib.LINE_COLOR = { r = 0x5B / 255, g = 0xD9 / 255, b = 0xDE / 255 }

-- A line goes to every chat window that shows System messages, so the game's own chat settings place it. With no
-- such window it goes to the default one, where Blizzard prints its own system lines
-- (Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua, AddSystemMessage), so a line is never lost.
local function AddLine(text, color)
	color = color or lib.LINE_COLOR
	local placed = false
	for _, name in pairs(CHAT_FRAMES or {}) do
		local window = _G[name]
		if window and window.ContainsMessageGroup and window:ContainsMessageGroup("SYSTEM") then
			window:AddMessage(text, color.r, color.g, color.b)
			placed = true
		end
	end
	if not placed then DEFAULT_CHAT_FRAME:AddMessage(text, color.r, color.g, color.b) end
end

-- Blizzard's light grey sets a plain line apart from the device's voice and from the working build's darker
-- GRAY_FONT_COLOR. A voiced line passes the family's color.
function lib:Print(text, color)
	AddLine(MARK .. " " .. text, color or LIGHTGRAY_FONT_COLOR)
end

-- Never a player's line: grey with a [Debug] tag, so it reads apart from the module's own lines in chat and in a screenshot.
function lib:Debug(text)
	AddLine(MARK .. " " .. GRAY_FONT_COLOR:WrapTextInColorCode("[Debug] " .. text))
end

function lib:PrintBlock(header, rows)
	self:Print(header)
	for _, row in ipairs(rows) do
		AddLine(ALIGN .. row, LIGHTGRAY_FONT_COLOR)
	end
end

-- Asked where the answer is used, never kept: the client switches interface style on INPUT_DEVICE_INTERFACE_TRANSITION
-- without a reload (Blizzard_SharedXML/InputUtil.lua).
local function GamepadUI()
	return InputUtil ~= nil and InputUtil.IsGamepadUIEnabled ~= nil and InputUtil.IsGamepadUIEnabled() or false
end
lib.IsGamepadUI = GamepadUI

function lib.Readable(value)
	return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- Temporary CVars shared by the modules. The client keeps one temporary value for a CVar, whoever set it, and removing it
-- raises no event (docs/game.md, "Temporary CVars"), so each module's demand is kept here and the value goes with the last
-- one. The highest "at least" and the lowest "at most" win, "at most" beats "at least", and nothing is set where the player's
-- own value already fits. On the gamepad interface Blizzard sets and removes the same values itself
-- (Blizzard_Gamepad/Core.lua), so nothing is held there.
lib.cvarDemands = lib.cvarDemands or {} -- [cvar][addon] = { ["at least"] = value, ["at most"] = value }; a value alone up to MINOR 158
lib.cvarRaised = lib.cvarRaised or {} -- [cvar] = the addon whose save keeps the claim through a reload
lib.cvarSet = lib.cvarSet or {} -- [cvar] = the value the kit set; none for a claim taken back after a reload
lib.cvarFor = lib.cvarFor or {} -- [cvar] = the bounds that value was set for, where one was an "at most"

local function CVarNumber(name)
	return tonumber((C_CVar.GetCVar(name))) or 0
end

-- The client refuses a change to a secure CVar in combat; it is made as the fight ends.
local function CVarLocked(name)
	return InCombatLockdown() and (select(6, C_CVar.GetCVarInfo(name))) == true
end

-- The lowest and highest value the modules allow, nil for no bound, and the addon behind each.
local function CVarBounds(demands)
	local low, lowBy, high, highBy
	for addon, demand in pairs(demands or {}) do
		local least, most = demand, nil
		if type(demand) == "table" then least, most = demand["at least"], demand["at most"] end
		if least and (not low or least > low) then low, lowBy = least, addon end
		if most and (not high or most < high) then high, highBy = most, addon end
	end
	if low and high and low > high then low, lowBy = high, highBy end
	return low, high, lowBy, highBy
end

-- Returns the value before it was raised, when this call raised it. The player's own value coming back is not a raise, as a
-- module says a raise in chat.
function lib:UpdateCVar(name)
	-- A claim stays, and is settled as the keyboard's interface comes back.
	if GamepadUI() then return end
	local low, high, lowBy, highBy = CVarBounds(self.cvarDemands[name])
	local current, set, under = CVarNumber(name), self.cvarSet[name], self.cvarFor[name]
	local before = current
	local fits = not (low and current < low) and not (high and current > high)
	local bounds = high and tostring(low) .. " to " .. high or nil
	-- Another addon's value, put in place of the kit's, is theirs to keep and to remove.
	if set and (current > set or (high or under) and current ~= set and fits) then
		self.cvarRaised[name], self.cvarSet[name], self.cvarFor[name] = nil, nil, nil
	end
	local reset = false
	if self.cvarRaised[name] then
		-- Without an "at most" a value still high enough stays. With one it may be the player's own, lowered, so any change of
		-- the bounds starts from the player's own again.
		if high or under then reset = under ~= bounds else reset = not low or current > low end
	end
	if fits and not reset or CVarLocked(name) then return end
	if reset then
		C_CVar.RemoveTempCVar(name)
		self.cvarRaised[name], self.cvarSet[name], self.cvarFor[name] = nil, nil, nil
		current = CVarNumber(name)
	end
	local value, holder
	if low and current < low then value, holder = low, lowBy elseif high and current > high then value, holder = high, highBy end
	if not value then return end
	-- Noted first: setting it raises CVAR_UPDATE, which comes back here.
	self.cvarRaised[name], self.cvarSet[name], self.cvarFor[name] = holder, value, bounds
	C_CVar.SetTempCVar(name, tostring(value))
	if not (high or under) then before = current end
	if value > before then return before end
end

function lib:UpdateCVars()
	local names = {}
	for name in pairs(self.cvarDemands) do names[name] = true end
	for name in pairs(self.cvarRaised) do names[name] = true end
	for name in pairs(names) do self:UpdateCVar(name) end
end

-- A reload keeps temporary values and fires PLAYER_LOGOUT. What cannot be removed in a fight is left to the next load, which
-- reads the claims from the holders' saves.
function lib:LeaveCVars()
	local modules, spare = {}, nil
	for _, module in ipairs(self.modules) do
		-- A held save's copy is never written (LoadSaved), so a claim in it would be lost.
		if type(module.saved) == "table" and not module.savedHeld then
			modules[module.addon], spare = module, spare or module
			module.saved.heldCVars = nil
		end
	end
	for name, addon in pairs(self.cvarRaised) do
		local module = modules[addon] or spare
		if GamepadUI() or CVarLocked(name) then
			if module then
				module.saved.heldCVars = module.saved.heldCVars or {}
				module.saved.heldCVars[name] = self.cvarFor[name] or true
			end
		else
			C_CVar.RemoveTempCVar(name)
		end
	end
end

-- A claim from before a fresh start is worth nothing: only a reload keeps the values.
function lib:ReclaimCVars(reloading)
	for _, module in ipairs(self.modules) do
		local held = type(module.saved) == "table" and module.saved.heldCVars
		if type(held) == "table" then
			module.saved.heldCVars = nil
			for name, bounds in pairs(reloading and held or {}) do
				if not self.cvarRaised[name] then
					self.cvarRaised[name], self.cvarFor[name] = module.addon, type(bounds) == "string" and bounds or nil
				end
			end
		end
	end
	self:UpdateCVars()
end

function lib:OnCVarEvent(event, first, second)
	if event == "PLAYER_LOGOUT" then return self:LeaveCVars() end
	if event == "PLAYER_ENTERING_WORLD" then
		if first or second then self:ReclaimCVars(second) end
		return
	end
	if event == "CVAR_UPDATE" then
		-- Blizzard writes some names in another case.
		local changed = type(first) == "string" and first:lower()
		for name in pairs(self.cvarDemands) do
			if name:lower() == changed then self:UpdateCVar(name) end
		end
		return
	end
	-- A fight's end, the interface style switched, or the game's settings loaded, which can come after the world entry a module
	-- holds at: a frame later, once Blizzard has set or removed its own (Blizzard_Gamepad/Core.lua).
	C_Timer.After(0, function() lib:UpdateCVars() end)
end

-- Made at load, so it hears the first PLAYER_ENTERING_WORLD.
if not lib.cvarFrame then
	lib.cvarFrame = CreateFrame("Frame")
	lib.cvarFrame:SetScript("OnEvent", function(_, ...) lib:OnCVarEvent(...) end)
end
-- Outside the check: an older copy's frame may not hear them all.
for _, event in ipairs({ "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "INPUT_DEVICE_INTERFACE_TRANSITION",
	"VARIABLES_LOADED" }) do
	lib.cvarFrame:RegisterEvent(event)
end

-- Asking again is safe, and puts back a value another addon removed. The kind is "at least", the default, or "at most", which
-- may lower the player's own value until it is let go. A module that needs one exact value asks for both.
function lib:HoldCVar(module, name, value, kind)
	-- Only a session that holds something hears every setting change.
	if not next(self.cvarDemands) then self.cvarFrame:RegisterEvent("CVAR_UPDATE") end
	local demands = self.cvarDemands[name] or {}
	self.cvarDemands[name] = demands
	if type(demands[module.addon]) ~= "table" then demands[module.addon] = { ["at least"] = demands[module.addon] } end
	demands[module.addon][kind or "at least"] = value
	return self:UpdateCVar(name)
end

function lib:ReleaseCVar(module, name)
	local demands = self.cvarDemands[name]
	if not (demands and demands[module.addon]) then return end
	demands[module.addon] = nil
	if not next(demands) then self.cvarDemands[name] = nil end
	if not next(self.cvarDemands) then self.cvarFrame:UnregisterEvent("CVAR_UPDATE") end
	self:UpdateCVar(name)
end

-- Whether a gamepad menu or window has the pad's buttons. Asked of a gamepad bar, because 1.60.2 keeps the bindings' own
-- table from addons. The bar answers usable in Edit Mode (Blizzard_GamepadActionBars/MainActionBarFrame.lua) and, on 1.60.1,
-- while the action bar editor takes the buttons (HoldBindings.lua, SetOverrideAllowLeftRightModifiers).
function lib.GamepadMenuOpen()
	local page = GamepadMainActionBarFrame
	if not page then return false end
	if page.editModeActive or GamepadActionBarEditFrame and GamepadActionBarEditFrame:IsVisible() then return true end
	return not page:GetActionBars().topBar:IsActionBarUsable()
end

-- Holding Y on a controller makes each d-pad direction one addon's quick action. The core holds Y for all of them, because
-- two addons can't take one key. It takes Y before the press: the game opens the target's menu as Y is let go, so a tap is
-- passed on as a click on the game's own button and a hold passes nothing (MainActionBarFrame.lua, SetupNonBindableInspect).
local PAD_HOLD_TIME = 0.5 -- as PVPHelper.lua holds
local PAD_READ_EVERY = 0.1 -- while nothing is held
local PAD_Y, PAD_DIRECTIONS = 6, { left = 1, up = 2, right = 3, down = 4 } -- the gamepad bars' slots
local PAD_FRAME, PAD_GUARD = "JigBoltgripToolkitPadHold", "Guard"
lib.padChoices = lib.padChoices or {} -- by slot
lib.padKeys = lib.padKeys or {} -- the key of each slot taken now, which its override hides from GetBindingKey
lib.padTargets = lib.padTargets or {} -- what each key taken now clicks
lib.padButtonsHeard = lib.padButtonsHeard or {} -- the addons' buttons whose clicks are heard

-- A gamepad bar slot's key, also while it is taken here. None beside ConsolePort, which owns the pad's buttons.
function lib:PadKey(slot)
	if not GamepadUI() or C_AddOns.IsAddOnLoaded("ConsolePort") then return nil end
	if self.padKeys[slot] then return self.padKeys[slot] end
	for _, key in ipairs({ GetBindingKey("GAMEPADACTIONBUTTON" .. slot, nil, Enum.BindingContext.GamepadModeInGameCore) }) do
		if not key:find("-", 1, true) then return key end
	end
end

local function LogPad(...)
	local line, told = lib.LogLine(...), {}
	for _, choice in pairs(lib.padChoices) do
		if not told[choice.module.addon] then
			told[choice.module.addon] = true
			lib:Log(choice.module, line)
		end
	end
end

-- To the addons that offered something as Y was pressed, and never after "end".
local function TellPad(phase)
	local state = lib.padState
	local hearers = state.hearers
	if phase == "end" then state.hearers = {} end
	for onHold in pairs(hearers) do onHold(phase) end
end

-- The hold can end before Y is let go. Its offers, a button for each slot, are those of the press.
local function EndPadHold(why)
	local state = lib.padState
	if not state.offers then return end
	LogPad("pad hold end", "why", why, "held_s", ("%.2f"):format(GetTime() - state.startedAt), "picked", state.picked or "-")
	state.offers = nil
	TellPad("end")
end

-- Why the game keeps Y. On a pet or stance bar, and with a trigger or shoulder held, Y is another action. A key binding of the
-- player's own to an addon's button stays theirs.
local function PadTaken(key)
	local page = GamepadMainActionBarFrame
	if not next(lib.padChoices) then return "no_choice" end
	if not (page and key) then return "no_key" end
	if lib.GamepadMenuOpen() then return "menu" end
	if page.PageUnit:GetActiveBar() ~= page:GetActionBars().topBar then return "bar" end
	if GamepadMode.IsTargetingModifierDown() or GamepadMode.IsHUDBindingModifierDown() then return "shoulder" end
	if (GetBindingAction(key) or ""):find("^CLICK ") then return "own_binding" end
end

-- A key that is down keeps what it does until it is let go, or its release would run something else.
local function TakePad(slot, target, mouseButton)
	if lib.padTargets[slot] == target then return end
	local key = lib.padKeys[slot] or lib:PadKey(slot)
	if not key or IsKeyDown(key) then return end
	lib.padTargets[slot], lib.padKeys[slot] = target, target and key or nil
	if not target then
		SetOverrideBinding(lib.padWatch, true, key, nil)
		return
	end
	if target ~= PAD_FRAME and not lib.padButtonsHeard[target] then
		lib.padButtonsHeard[target] = true
		_G[target]:HookScript("OnClick", function() lib:OnPadPick(target) end)
	end
	SetOverrideBindingClick(lib.padWatch, true, key, target, mouseButton)
end

-- Made out of a fight, where its attributes can be set.
local function PadButton()
	local button = CreateFrame("Button", PAD_FRAME, UIParent, "SecureActionButtonTemplate")
	button:RegisterForClicks("AnyDown", "AnyUp")
	button:SetAttribute("useOnKeyDown", false)
	button:SetScript("PreClick", function(_, mouseButton, down) lib:OnPadPress(mouseButton, down) end)
	return button
end

function lib:UpdatePadHold()
	if InCombatLockdown() then return end
	self.padButton = self.padButton or PadButton()
	local state, why = self.padState, PadTaken(self:PadKey(PAD_Y))
	-- A bar or shoulder change comes with many presses in play, so it is not logged.
	if why ~= state.why and why ~= "bar" and why ~= "shoulder" then
		state.why = why
		LogPad("pad hold", "on", why == nil, "why", why)
	end
	-- A press whose last choice is taken back can still be a tap.
	if why and why ~= "no_choice" then EndPadHold(why) end
	if state.offers and not state.full and GetTime() - state.startedAt >= PAD_HOLD_TIME then
		state.full = true
		TellPad("full")
	end
	state.busy = state.pressed
	for _, slot in pairs(PAD_DIRECTIONS) do
		local choice, offer = self.padChoices[slot], state.offers and state.offers[slot]
		if not (offer or state.offers and choice) then
			TakePad(slot, nil)
		elseif state.full and not state.picked and choice and choice.button == offer then
			TakePad(slot, offer)
		else
			TakePad(slot, PAD_FRAME, PAD_GUARD)
		end
		state.busy = state.busy or self.padTargets[slot] ~= nil
	end
	TakePad(PAD_Y, why == nil and PAD_FRAME or nil)
	self.padWatch:SetShown(next(self.padTargets) ~= nil or next(self.padChoices) ~= nil and GamepadUI())
end

-- One hold does one thing, so the other directions do nothing after it. Told by the click, since a press can start and end
-- between two frames.
function lib:OnPadPick(button)
	local state, picked = self.padState, nil
	for direction, slot in pairs(PAD_DIRECTIONS) do
		if self.padTargets[slot] == button then picked = direction end
	end
	if not (picked and state.offers) or state.picked or InCombatLockdown() then return end
	state.picked = picked
	for direction, slot in pairs(PAD_DIRECTIONS) do
		if direction ~= picked and self.padTargets[slot] then TakePad(slot, PAD_FRAME, PAD_GUARD) end
	end
	TellPad("end")
end

function lib:OnPadUpdate(elapsed)
	local state, key = self.padState, self.padKeys[PAD_Y]
	-- A release that never came.
	if state.pressed and not (key and IsKeyDown(key)) then
		state.pressed = nil
		EndPadHold("lost")
	end
	state.sinceRead = state.sinceRead + elapsed
	if state.busy or state.sinceRead >= PAD_READ_EVERY then
		state.sinceRead = 0
		self:UpdatePadHold()
	end
end

-- Bindings are protected in a fight, and PLAYER_REGEN_DISABLED is the last moment before it.
function lib:OnPadEvent(event)
	if event ~= "PLAYER_REGEN_DISABLED" then
		self:UpdatePadHold()
		return
	end
	ClearOverrideBindings(self.padWatch)
	self.padKeys, self.padTargets = {}, {}
	self.padState.pressed = nil
	EndPadHold("fight")
	self.padWatch:Hide()
end

function lib:OnPadPress(mouseButton, down)
	if InCombatLockdown() or mouseButton == PAD_GUARD then return end
	local state = self.padState
	if down then
		-- Attributes for the left button only, so the guard's clicks find none. Cleared at the press, as they can't be in a
		-- fight that starts before the release.
		self.padButton:SetAttribute("type1", nil)
		state.pressed, state.startedAt, state.full, state.picked, state.offers, state.hearers = true, GetTime(), nil, nil, {}, {}
		for slot, choice in pairs(self.padChoices) do
			state.offers[slot] = choice.button
			if choice.onHold then state.hearers[choice.onHold] = true end
		end
		TellPad("begin")
	else
		local tap = state.pressed and GetTime() - state.startedAt < PAD_HOLD_TIME
		if tap then
			self.padButton:SetAttribute("type1", "click")
			self.padButton:SetAttribute("clickbutton1", GamepadMainActionBarFrame:GetActionBars().topBar.Right.ActionButton2)
		end
		state.pressed = nil
		EndPadHold(tap and "tap" or "let_go")
	end
	-- At once, so a direction pressed with Y or right after it does what it should.
	self:UpdatePadHold()
end

local function WatchPad()
	lib.padState = { sinceRead = 0 }
	lib.padWatch = CreateFrame("Frame")
	lib.padWatch:SetScript("OnEvent", function(_, event) lib:OnPadEvent(event) end)
	lib.padWatch:SetScript("OnUpdate", function(_, elapsed) lib:OnPadUpdate(elapsed) end)
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
		lib.padWatch:RegisterEvent(event)
	end
	-- A trigger or shoulder changes what Y does, so Y is given back or taken in the same moment (HoldBindings.lua).
	EventUtil.ContinueOnAddOnLoaded("Blizzard_Gamepad", function()
		for _, name in ipairs({ "OnCrossBarModifierChanged", "SetTargetModifier", "SetHUDBindingModifier" }) do
			hooksecurefunc(GamepadMode, name, function() lib:UpdatePadHold() end)
		end
	end)
end

-- While Y is held, the direction ("left", "up", "right", "down") clicks the module's named button; nil gives it back. Asked
-- again whenever what the module offers changes, so Y stays the game's while nobody offers anything. A hold has the offers of
-- its press. onHold hears "begin", "full" once the directions act, and "end" once they no longer do, which is at the pick or
-- as the hold ends. A direction is the first module's to ask, and the answer is whether it is yours.
function lib:SetPadChoice(module, direction, button, onHold)
	local slot = PAD_DIRECTIONS[direction]
	local choice = self.padChoices[slot]
	if choice and choice.module.addon ~= module.addon then return false end
	if not (button or choice) then return true end
	self.padChoices[slot] = button and { module = module, button = button, onHold = onHold } or nil
	if not self.padWatch then WatchPad() end
	-- Read on the next frame, as this is often called from the button's own click.
	self.padState.sinceRead = PAD_READ_EVERY
	if not InCombatLockdown() then self.padWatch:Show() end
	return true
end

-- The closed vendor window goes on redrawing itself with every bag change. Left on Buyback, each redraw puts the controller's
-- cursor on the first button of the window that has it (MerchantFrame.lua, MerchantFrame_UpdateBuybackInfo). So it hears none
-- while it is closed and a module wants it quiet. Its own OnShow draws it anew before it hears them again.
local VENDOR_REDRAWS = { "BAG_UPDATE", "UNIT_INVENTORY_CHANGED" }
lib.vendorQuiet = lib.vendorQuiet or {} -- by addon, the function that says whether it wants that now
lib.vendorStopped = lib.vendorStopped or {} -- the events stopped here

-- wanted: a function read each time the window closes, so a module's Enable option counts at once.
function lib:QuietVendor(module, wanted)
	self.vendorQuiet[module.addon] = wanted
	if self.vendorHooked then return end
	self.vendorHooked = true
	MerchantFrame:HookScript("OnHide", function(window) lib:OnVendorHide(window) end)
	MerchantFrame:HookScript("OnShow", function(window) lib:OnVendorShow(window) end)
end

function lib:OnVendorHide(window)
	local quiet = false
	for _, wanted in pairs(self.vendorQuiet) do quiet = quiet or wanted() end
	if not quiet then return end
	for _, event in ipairs(VENDOR_REDRAWS) do
		-- One that another addon has already stopped is that addon's to start again.
		if window:IsEventRegistered(event) then
			window:UnregisterEvent(event)
			self.vendorStopped[event] = true
		end
	end
end

-- Registered as the window's own OnLoad does.
function lib:OnVendorShow(window)
	if self.vendorStopped.BAG_UPDATE then window:RegisterEvent("BAG_UPDATE") end
	if self.vendorStopped.UNIT_INVENTORY_CHANGED then window:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player") end
	self.vendorStopped = {}
end

-- Working builds: one listener and one log record serve every module.

-- Temporary values, never saved: asked on only, and put back when something reverts them.
local WORKING_CVARS = {
	scriptErrors = "1",
	-- Logs/taint.log names the access that tainted a blocked call, which no event or stack shows; level 2
	-- is what Forever addon maintainers ask for when the gamepad UI blames an addon.
	taintLog = "2",
}

-- A log is kept here while the session runs and goes into the module's own saved table at logout, the only time the game
-- writes it, as one text for each session: a table entry for each line took over ten times as long to load. A full log
-- drops LOG_TRIM lines at once, so it is not shifted on every new line, and keeps its first, which says what ran.
local LOG_SESSIONS, WORKING_LINES, PLAYER_LINES, LOG_TRIM = 20, 20000, 2000, 500
-- The saved sessions' size, of which a full working one takes half: the game reads it all at every login and reload.
local LOG_BYTES = 2000000
local LOG_REFRESH_SECONDS = 0.25
lib.logs = lib.logs or {}
lib.logOrder = lib.logOrder or {} -- addon names in the order their logs started, for /boltgrip log

-- The library's own context, such as a setting it changed, for every working build's log; a player's keeps none.
function lib:LogAll(event, ...)
	local line = lib.LogLine(event, ...)
	for _, addon in ipairs(self.logOrder) do
		local log = self.logs[addon]
		if not log.tester then self:Log(log.module, line) end
	end
end

local function ApplyWorkingCVars()
	for name, value in pairs(WORKING_CVARS) do
		if C_CVar.GetCVar(name) ~= value then
			C_CVar.SetTempCVar(name, value)
			lib:LogAll("cvar set", "name", name, "value", value, "scope", "session")
		end
	end
end

-- Tables on paths blocked on the Deck and on the action bar's protected paths. taintLog names only globals read, so a
-- blocked action also lists each field here an addon wrote (issecurevariable), naming the writer; bounded, working
-- builds only (game.md). The gamepad's bindings come first, so the cap never
-- crowds them out, and SmartNavigation last: it reaches every button the d-pad has been on, other addons' included.
local TAINT_ROOTS = { "GamepadSharedUtility", "GamepadMainActionBarFrame", "GamepadMode", "CVarCallbackRegistry",
	"OverrideActionBar", "MainActionBar", "ActionBarButtonEventsFrame", "ActionBarActionEventsFrame", "HelpTip", "SmartNavigation" }
-- Depth 4 reaches a frame kept as a key of a pool's set (HelpTip.framePool.activeObjects).
local TAINT_DEPTH, TAINT_MAX = 4, 40

-- A frame's table holds its userdata at key 0.
local function IsFrame(t)
	return type(rawget(t, 0)) == "userdata" and type(t.IsForbidden) == "function"
end

-- issecurevariable takes only string keys. A frame is named by its global name, the same in every session; the
-- action bar and frame pools keep sets keyed by frames, so a key that is a table is walked as well as a value. Fields
-- of unnamed frames in one set share a path: they are one row with a count, so a long set does not fill the cap.
local function TaintedFields(path, t, depth, seen, out)
	if type(t) ~= "table" or seen[t] or depth > TAINT_DEPTH or #out >= TAINT_MAX then return end
	seen[t] = true
	if IsFrame(t) then
		-- Blizzard asks IsForbidden before it uses a frame it is handed (Blizzard_AuraContainerUtil.lua).
		if t:IsForbidden() then return end
		path = t:GetName() or path
	end
	for key, value in pairs(t) do
		if #out >= TAINT_MAX then return end
		local kind = type(key)
		if kind == "string" then
			local secure, addon = issecurevariable(t, key)
			if not secure then
				local id = path .. "." .. key .. "\n" .. tostring(addon)
				local row = out[id]
				if row then
					row.times = row.times + 1
				else
					row = { path = path .. "." .. key, addon = addon, times = 1 }
					out[id], out[#out + 1] = row, row
				end
			end
		end
		local step = (kind == "string" or kind == "number") and path .. "." .. key or path .. "[" .. kind .. "]"
		if kind == "table" then TaintedFields(step, key, depth + 1, seen, out) end
		if type(value) == "table" then TaintedFields(step, value, depth + 1, seen, out) end
	end
end

-- From depth 2, where the walk from GamepadSharedUtility reaches the bindings by their short name. Reached first by the long
-- one, each binding lay past the depth limit and the table was already marked seen.
-- Returns whether there was a table to walk: 1.60.2 keeps it from addons (docs/game.md, Gamepad), and no field found in a
-- table nobody could read is not a clean one.
local function BindingFields(seen, out)
	local bindings = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
	if not bindings then return "hidden" end
	TaintedFields("GamepadSharedUtility.InputBindingManager", bindings, 2, seen, out)
	return "read"
end

local function TaintRows()
	local out, seen = {}, {}
	local bindings = BindingFields(seen, out)
	for _, root in ipairs(TAINT_ROOTS) do
		local t = _G[root]
		if type(t) == "table" then TaintedFields(root, t, 1, seen, out) end
	end
	return out, bindings
end

function lib:ScanTaint()
	local rows, bindings = TaintRows()
	local lines = {}
	for index, row in ipairs(rows) do
		lines[index] = lib.LogLine("tainted field", "path", row.path, "addon", row.addon)
	end
	return lines, bindings
end

-- The player's own name out of free text, such as an error's message, both parts of it (Camelot/NameUtil.lua joins the
-- surname); other names in it cannot be known.
local function Scrub(text)
	if not lib.Readable(text) then return "<secret>" end
	for _, name in ipairs({ UnitName("player") }) do
		if lib.Readable(name) and type(name) == "string" and name ~= "" then text = text:gsub(name:gsub("%p", "%%%0"), "me") end
	end
	return text
end
lib.Scrub = Scrub

-- How much of a stack an error or block keeps: the top, where it failed, and the bottom, where the addon that set it off
-- usually is (docs/game.md, taint blame).
local STACK_TOP, STACK_BOTTOM = 12, 8

-- A line's key=value pairs on their own, to append to it: LogLine's form with its event cut off.
local function Tag(...)
	return " " .. lib.LogLine("x", ...):sub(3)
end

-- The module an error or block belongs to, from its stack: the game blames whichever module's kit copy ran. Returns the
-- module (first frame in a module's own file; else the module whose kit copy ran it; else the game's pick) and a tag
-- (docs/game.md, taint blame). A frame in a Libs folder says nothing of whose fault it is: one addon's copy of a library
-- serves every addon. An error is the first addon's on its stack, the kit's when its own code is on top; what set off a
-- block can lie further down.
local function BlameFromStack(stack, gameAddon, isError)
	local kitVia, other, foreign
	for folder, rest in tostring(stack or ""):gmatch("AddOns[/\\]([^/\\]+)[/\\]([^\n:\"]*)") do
		local library = rest:find("^Libs[/\\]") ~= nil
		if lib.logs[folder] then
			if not library then return folder, Tag("owner", folder) end
			if rest:find("^Libs[/\\]JigBoltgripToolkit") then kitVia = kitVia or folder end
		elseif not folder:find("^Blizzard_") then
			other = other or folder
			if isError and not library then
				foreign = not kitVia -- the kit's own code above it is where the error was
				break
			end
		end
	end
	if kitVia and not foreign then return kitVia, Tag("owner", "kit", "copy", kitVia) end
	if gameAddon and lib.logs[gameAddon] then return gameAddon, Tag("owner", gameAddon, "source", "game") end
	-- No toolkit addon on the stack: name the first other addon there, as a refusal Blizzard's code makes names none.
	return lib.logOrder[1], Tag("owner", "unknown", "blamed", gameAddon, "stack_addon", other)
end

-- The client hands a stack that holds a secret back as a secret string, and any read of one is an error.
local function ReadableStack(stack)
	if stack and not lib.Readable(stack) then return "stack hidden by the game" end
	return stack
end

-- Returns the module whose log took the line, if one did.
local function LogBlamed(line, stack, gameAddon, extra, isError)
	stack = ReadableStack(stack)
	local owner, tag = BlameFromStack(stack, gameAddon, isError)
	local log = owner and lib.logs[owner]
	if log and log.tester then
		-- A player's log holds the toolkit's own faults only: nothing from other addons, and only the toolkit's lines of the stack.
		if tag:find("owner=unknown", 1, true) then
			if not isError then lib.unownedRefusals = (lib.unownedRefusals or 0) + 1 end
			return
		end
		lib:Log(log.module, Scrub(line) .. tag)
		for part in tostring(stack or ""):gmatch("[^\n]+") do
			local folder = part:match("AddOns[/\\]([^/\\]+)")
			if folder and lib.logs[folder] then lib:Log(log.module, Scrub(part)) end
		end
		lib:LogState(log.module)
		return log.module
	end
	lib:Debug(("%s%s"):format(line, tag))
	if not log then return end
	lib:Log(log.module, line .. tag)
	if stack then lib:Log(log.module, stack) end
	for _, more in ipairs(extra or {}) do lib:Log(log.module, more) end
	lib:LogState(log.module)
	return log.module
end

-- One fault blocks hundreds of calls in a few seconds. A full report of each froze the game and pushed the lines before
-- the fault out of the log, so a burst gets one, then a count each time its number doubles. A burst ends after this
-- long without a block.
local BURST_SECONDS = 10
lib.blockBursts = lib.blockBursts or {} -- by the addon the game blamed and the module its stack names

-- A new burst, for the caller to report and give its module; nil inside one, whose count goes on. Each call is filed by
-- its own stack, so another module's fault under the same blame gets its own report.
local function NewBurst(name, stack, addon, isError, again, ...)
	local _, tag = BlameFromStack(ReadableStack(stack), addon, isError)
	local key = name .. tag
	local burst, now = lib.blockBursts[key], GetTime()
	if not burst or now - burst.at >= BURST_SECONDS then
		-- Ended ones go, or an error whose words change each time adds one for good.
		for old, ended in pairs(lib.blockBursts) do
			if now - ended.at >= BURST_SECONDS then lib.blockBursts[old] = nil end
		end
		burst = { at = now, count = 1, nextLine = 2 }
		lib.blockBursts[key] = burst
		return burst
	end
	burst.at, burst.count = now, burst.count + 1
	if burst.module and burst.count == burst.nextLine then
		burst.nextLine = burst.nextLine * 2
		lib:Log(burst.module, Scrub(lib.LogLine(again, "count", burst.count, ...)))
	end
end

-- A working build's picture of a moment it noticed, so whoever is testing has no key to press. The game saves it in its
-- Screenshots folder, and every log has the file's name (Work.lua, SCREENSHOT_SUCCEEDED). A picture can hold up a frame, so
-- there are few, and none in a fight.
local PICTURE_GAP, PICTURE_LIMIT = 10, 20
lib.pictures = lib.pictures or { count = 0 }

-- taken, if given, runs once the picture is.
function lib:TakePicture(module, why, taken)
	local log, pictures = self.logs[module.addon], self.pictures
	if not log or log.tester then return end
	local function Skip(reason) lib:Log(module, lib.LogLine("picture skipped", "why", why, "reason", reason)) end
	if InCombatLockdown() then return Skip("fight") end
	if pictures.count >= PICTURE_LIMIT then return Skip("limit") end
	if pictures.waits or pictures.at and GetTime() - pictures.at < PICTURE_GAP then return Skip("just_taken") end
	pictures.waits = true
	-- A frame later, once what was noticed is on the screen. The line says what the picture cost: the longer of the two
	-- frames after it, beside a usual one.
	C_Timer.After(0, function()
		pictures.waits = nil
		if InCombatLockdown() then return Skip("fight") end
		pictures.at, pictures.count = GetTime(), pictures.count + 1
		local count, usual, started = pictures.count, 1000 / math.max(GetFramerate(), 1), debugprofilestop()
		Screenshot()
		if taken then taken() end
		C_Timer.After(0, function()
			local first = debugprofilestop()
			C_Timer.After(0, function()
				lib:Log(module, lib.LogLine("picture", "why", why, "count", count,
					"frame_ms", math.max(first - started, debugprofilestop() - first), "usual_ms", usual))
			end)
		end)
	end)
end

-- Methods, so a newer copy's handler replaces an older copy's on the one listener.
function lib:OnBlocked(event, addon, action)
	local stack = debugstack(3, STACK_TOP, STACK_BOTTOM)
	local burst = NewBurst(tostring(addon), stack, addon, false, "blocked again", "addon", addon, "call", action)
	if not burst then return end
	local line = lib.LogLine("blocked", "event", event, "addon", addon, "call", action)
	-- The whole walk freezes a frame (decision 0122), so in a fight it waits for the end. The bindings, the ones the known
	-- fault taints, are read by WatchTaint then too.
	local extra
	if lib.fullBuild and not InCombatLockdown() then
		extra = self:TaintReport()
	elseif lib.fullBuild then
		extra, lib.reportAfterFight = { lib.LogLine("tainted fields", "reason", "after_fight") }, true
	end
	burst.module = LogBlamed(line, stack, addon, extra)
	if burst.module then self:TakePicture(burst.module, "blocked") end
end

function lib:TaintReport()
	local fields, bindings = self:ScanTaint()
	local report = { lib.LogLine("tainted fields", "count", #fields, "capped", #fields >= TAINT_MAX, "bindings", bindings) }
	for _, field in ipairs(fields) do report[#report + 1] = field end
	return report
end

-- A field an addon wrote does no harm until a fight blocks what reads it, so a full build also looks while nothing is
-- wrong: as the options close and as the input device changes. Only at the gamepad's bindings, whose every entry was
-- tainted in the fault this is for: a walk of every root took about 200 ms on the Deck and found the fields any addon's
-- own rows and frames have (decision 0122). Never in a fight: one asked for there runs as the fight ends. The line says
-- what the scan cost.
local SCAN_PATHS = 5 -- for each addon
function lib:WatchTaint(why)
	if not lib.fullBuild then return end
	if InCombatLockdown() then
		-- Every reason is kept: the first says when the fight's trouble began.
		local waiting = self.scanAfterFight
		if not waiting then
			self.scanAfterFight = why
		elseif not ("," .. waiting .. ","):find("," .. why .. ",", 1, true) then
			self.scanAfterFight = waiting .. "," .. why
		end
		return
	end
	local started, rows = debugprofilestop(), {}
	if BindingFields({}, rows) == "hidden" then
		self:LogAll("taint scan", "why", why, "bindings", "hidden")
		return
	end
	local ms = debugprofilestop() - started
	local counts, order = {}, {}
	for _, row in ipairs(rows) do
		local addon = tostring(row.addon)
		if not counts[addon] then order[#order + 1] = addon end
		counts[addon] = (counts[addon] or 0) + 1
	end
	local by = {}
	for index, addon in ipairs(order) do by[index] = addon .. ":" .. counts[addon] end
	self:LogAll("taint scan", "why", why, "paths", #rows, "capped", #rows >= TAINT_MAX, "ms", ("%.1f"):format(ms),
		"by", table.concat(by, ","))
	for _, addon in ipairs(order) do
		local written = 0
		for _, row in ipairs(rows) do
			if tostring(row.addon) == addon and written < SCAN_PATHS then
				written = written + 1
				self:LogAll("taint scan path", "addon", addon, "times", row.times, "path", row.path)
			end
		end
	end
end

-- The device flips each time the trackpad is touched, so changes within a second join, and one scan follows the last
-- change at least this long after the scan before it.
local DEVICE_SETTLE, DEVICE_GAP = 1, 10
function lib:OnDeviceChanged()
	if not lib.fullBuild or self.deviceScanWaits then return end
	self.deviceScanWaits = true
	local since = GetTime() - (self.deviceScanAt or -DEVICE_GAP)
	C_Timer.After(math.max(DEVICE_SETTLE, DEVICE_GAP - since), function()
		lib.deviceScanWaits, lib.deviceScanAt = nil, GetTime()
		lib:WatchTaint("device_changed")
	end)
end

-- A refusal came before both faults seen on the Deck, so the bindings are looked at after each burst of them. heard is the
-- refusal itself; without it the call is the chat line, which says nothing new once refusals are heard.
function lib:OnInterfaceBlocked(text, stack, heard)
	if lib.refusalsHooked and not heard then return end
	-- A blocked call's own event ends in the same function (Blizzard_Game, EventRouting.lua), and OnBlocked has it.
	if lib.Readable(stack) and stack:find("Blizzard_Game/", 1, true) then return end
	local burst = NewBurst("interface", stack, nil, false, "interface blocked again")
	if not burst then return end
	burst.module = LogBlamed(lib.LogLine("interface blocked", "text", text), stack)
	if burst.module then self:TakePicture(burst.module, "interface_blocked") end
	C_Timer.After(0, function() lib:WatchTaint("interface_blocked") end)
end

function lib:OnLuaError(message, stack)
	-- An error in an update repeats each frame; a run of one is a full report, then a count each time it doubles.
	stack = stack or tostring(message)
	local burst = NewBurst("lua error" .. tostring(message), stack, nil, true, "lua error again", "message", message)
	if not burst then return end
	burst.module = LogBlamed(lib.LogLine("lua error", "message", message), stack, nil, nil, true)
	if burst.module then self:TakePicture(burst.module, "lua_error") end
end

-- The listener's events in a full build, beside the blocks every working build hears.
local FULL_EVENTS = {
	GAME_PAD_ACTIVE_CHANGED = function() lib:OnDeviceChanged() end,
	PLAYER_REGEN_ENABLED = function()
		local why = lib.scanAfterFight
		lib.scanAfterFight = nil
		if why then lib:WatchTaint(why) end
		if lib.reportAfterFight then
			lib.reportAfterFight = nil
			for _, line in ipairs(lib:TaintReport()) do
				for _, addon in ipairs(lib.logOrder) do
					local log = lib.logs[addon]
					if not log.tester then lib:Log(log.module, line) end
				end
			end
		end
	end,
}

local function EnableWorkingBuild(tester)
	-- A player's build changes none of their settings and watches no d-pad.
	if not tester then
		lib.fullBuild = true
		ApplyWorkingCVars()
	end
	local first = not lib.blockedListener
	if first then
		lib.blockedListener = CreateFrame("Frame")
		lib.blockedListener:RegisterEvent("ADDON_ACTION_BLOCKED")
		lib.blockedListener:RegisterEvent("ADDON_ACTION_FORBIDDEN")
		lib.blockedListener:RegisterEvent("CVAR_UPDATE")
	end
	-- Outside `first`: an older copy's listener does not have these.
	if not tester then
		for event in pairs(FULL_EVENTS) do lib.blockedListener:RegisterEvent(event) end
	end
	lib.blockedListener:SetScript("OnEvent", function(_, event, addon, action)
		if FULL_EVENTS[event] then return FULL_EVENTS[event](addon) end
		if event == "CVAR_UPDATE" then
			if lib.fullBuild and WORKING_CVARS[addon] then ApplyWorkingCVars() end -- another addon reverted one
			return
		end
		-- An older copy's listener also hears events this one has no use for.
		if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then lib:OnBlocked(event, addon, action) end
	end)
	-- "Interface action failed because of an AddOn" fires no event above (SmartNavigation's EnsureIsSecure), so it is
	-- logged where Blizzard prints it (ChatFrameUtil.lua). Hooked once, calling methods, so later copies' code runs.
	if not lib.blameHooks then
		lib.blameHooks = true
		if ChatFrameUtil and ChatFrameUtil.AddSystemMessage then
			hooksecurefunc(ChatFrameUtil, "AddSystemMessage", function(text)
				if lib.Readable(text) and text == INTERFACE_ACTION_BLOCKED then
					lib:OnInterfaceBlocked(text, debugstack(3, STACK_TOP, STACK_BOTTOM))
				end
			end)
		end
		-- Lua errors, as Blizzard's error window receives them (Blizzard_ScriptErrorsFrame.lua, DisplayMessageInternal);
		-- the client's own error handler list takes secure code only (AddLuaErrorHandler asserts issecure()).
		EventUtil.ContinueOnAddOnLoaded("Blizzard_ScriptErrorsFrame", function()
			hooksecurefunc(ScriptErrorsFrame, "DisplayMessageInternal", function(_, message, _, stack)
				if not issecretvalue(message) then
					lib:OnLuaError(message, stack and not issecretvalue(stack) and stack or nil)
				end
			end)
		end)
	end
	-- Blizzard prints that line once a session (ChatFrameUtilOverrides.lua), so a full build hears the refusal itself.
	if not tester and not lib.refusalsHooked and DisplayInterfaceActionBlockedMessage then
		lib.refusalsHooked = true
		hooksecurefunc("DisplayInterfaceActionBlockedMessage", function()
			lib:OnInterfaceBlocked(INTERFACE_ACTION_BLOCKED, debugstack(3, STACK_TOP, STACK_BOTTOM), true)
		end)
	end
	if not tester and not lib.optionsWatched then
		lib.optionsWatched = true
		EventRegistry:RegisterCallback("SettingsPanel.OnHide", function()
			-- A frame later, once Blizzard's own handlers of the same moment have run.
			C_Timer.After(0, function() lib:WatchTaint("options_closed") end)
		end, lib)
	end
	if tester then
		if first then lib.padHooked = false end
		return
	end
	-- An older copy that made the listener hooked the d-pad too; only a player's build leaves it for a working one.
	if not (first or lib.padHooked == false) then return end
	lib.padHooked = true
	-- The hook only calls the method, so a newer copy's line reaches a hook an older copy made.
	EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadSmartNavigation", function()
		hooksecurefunc(SmartNavigation, "HandleNavigationInput", function(nav, isDown, direction) lib:PadMove(nav, isDown, direction) end)
	end)
end

-- A line for a d-pad release that found the cursor's state tainted, naming where it landed and who tainted it:
-- SmartNavigation's HandleNavigationInput calls EnsureIsSecure first and drops such a move. None of 23,873 clean moves
-- logged on the Deck answered anything, so those are not written.
function lib:PadMove(nav, isDown, direction)
	if isDown then return end
	local secure, by = issecurevariable(nav, "currentButton")
	if secure then return end
	if not self.padDirections then
		self.padDirections = {}
		for name, value in pairs(SMART_NAV_INPUT_DIRECTION) do self.padDirections[value] = name end
	end
	local button = nav.currentButton
	-- The trade window has buttons the game forbids to addons: any other method on one raises an error.
	local forbidden = button and button:IsForbidden()
	local target = forbidden and "forbidden" or button and button.GetDebugName and button:GetDebugName() or "nothing"
	self:LogAll("pad move", "dir", self.padDirections[direction] or "?", "to", target, "cursor", "tainted", "tainted_by", by)
end

-- The game's memory figures are read after one walk of every addon, which costs a frame: however many modules ask, it
-- runs at most once in a frame. Returns true when this call made the walk.
-- fresh: seconds within which an earlier walk still serves, so modules reading in one round make one walk.
function lib:UpdateMemory(fresh)
	if not UpdateAddOnMemoryUsage then return end
	local now, last = GetTime(), self.memoryUpdatedAt
	if last and (last == now or fresh and now - last < fresh) then return end
	self.memoryUpdatedAt = now
	UpdateAddOnMemoryUsage()
	return true
end

function lib:IsLogging(module)
	return self.logs[module.addon] ~= nil
end

-- The log window drawn again from the lines kept now, when it is open on a log.
local function RefreshLogWindow()
	local frame = lib.textFrame
	local shown = frame and frame:IsShown() and frame.log
	if shown == "all" then
		lib:ShowAllLogs(frame.allLines, true)
	elseif shown then
		lib:ShowLog(shown.module, nil, true)
	end
end

local function Append(self, log, entries)
	local lines = log.lines
	-- A stack's own lines start with a tab, so each line that does not is one entry.
	for _, text in ipairs(entries) do lines[#lines + 1] = (text:gsub("\n", "\n\t")) end
	-- After logout's save (SaveLogs), by a module whose own logout comes later. Each join copies the whole session.
	if log.savedAt then
		log.saved.log[log.savedAt] = log.saved.log[log.savedAt] .. "\n" .. table.concat(lines, "\n", #lines - #entries + 1)
	end
	if #lines > (log.tester and PLAYER_LINES or WORKING_LINES) then
		-- Dropped in one pass, not by removing the second line again and again.
		local total = #lines
		for index = 2, total do lines[index] = lines[index + LOG_TRIM] end
		if log.viewStart then log.viewStart = math.max(log.viewStart - LOG_TRIM, 1) end
	end
	-- An open log window follows on a short delay, however many lines arrive: a rebuild joins every line kept.
	local frame = self.textFrame
	if frame and frame:IsShown() and (frame.log == log or frame.log == "all") and not self.refreshQueued then
		self.refreshQueued = true
		C_Timer.After(LOG_REFRESH_SECONDS, function()
			lib.refreshQueued = nil
			RefreshLogWindow()
		end)
	end
end

-- A dated line already carries its own date, so it is not stamped again. Older work files write an empty line between runs.
function lib:Log(module, line, dated)
	local log = self.logs[module.addon]
	if not log or line == "" then return end
	Append(self, log, { dated and line or date("%H:%M:%S ") .. line })
end

-- Several lines at once, which the save takes in one join.
function lib:LogLines(module, list)
	local log, stamp, entries = self.logs[module.addon], date("%H:%M:%S "), {}
	if not log or #list == 0 then return end
	for index, line in ipairs(list) do entries[index] = stamp .. line end
	Append(self, log, entries)
end

-- Older work files call these three; a line is written as it comes, and a run is a session.
function lib:LogContext(module, line)
	self:Log(module, line)
end
function lib:DropContext() end
function lib:StartRun() end

function lib:SaveLogs()
	-- For a player's report of "Interface action failed": it was refused, and no toolkit addon was on its stack.
	local first = self.logs[self.logOrder[1]]
	if first and self.unownedRefusals then
		self:Log(first.module, lib.LogLine("unowned refusals", "count", self.unownedRefusals))
		self.unownedRefusals = nil
	end
	for _, addon in ipairs(self.logOrder) do
		local log = self.logs[addon]
		local sessions = log.saved.log
		if #log.lines > 0 and not log.savedAt then
			sessions[#sessions + 1] = table.concat(log.lines, "\n")
			local kept, bytes = 1, #sessions[#sessions]
			while kept < math.min(#sessions, LOG_SESSIONS) and bytes + #sessions[#sessions - kept] <= LOG_BYTES do
				bytes, kept = bytes + #sessions[#sessions - kept], kept + 1
			end
			for _ = 1, #sessions - kept do table.remove(sessions, 1) end
			log.savedAt = #sessions
		end
	end
end

if not lib.logFrame then
	lib.logFrame = CreateFrame("Frame")
	lib.logFrame:SetScript("OnEvent", function() lib:SaveLogs() end)
	lib.logFrame:RegisterEvent("PLAYER_LOGOUT")
end

-- What a log's window shows: this session, or a command's own lines, or with all, the saved sessions too.
local function LogText(log, all)
	local now = table.concat(log.lines, "\n", all and 1 or math.min(log.viewStart or 1, #log.lines + 1))
	if not all or #log.saved.log == 0 then return now end
	return table.concat(log.saved.log, "\n\n") .. "\n\n" .. now
end

function lib:ShowLog(module, all, refresh)
	local log = self.logs[module.addon]
	if not log then return end
	self:ShowText(module.title .. ": Log", LogText(log, all), refresh)
	self.textFrame.log = log
end

-- /boltgrip log: every module's log in one copy window, a section per module under its title. Not merged
-- by time: lines carry only the time of day, so a merge across days or reloads would interleave wrongly.
function lib:ShowAllLogs(all, refresh)
	local sections = {}
	for _, addon in ipairs(self.logOrder) do
		local log = self.logs[addon]
		sections[#sections + 1] = log.module.title .. "\n" .. LogText(log, all)
	end
	self:ShowText(self.title .. ": Log", table.concat(sections, "\n\n"), refresh)
	self.textFrame.log, self.textFrame.allLines = "all", all
end

-- The next lines are the ones a command's view starts from; a trim moves it with the lines.
function lib:StartView(module)
	local log = self.logs[module.addon]
	if log then log.viewStart = #log.lines + 1 end
end

-- The module's own state as one line: what module.state() returns as pairs, then each game setting named in
-- module.stateCVars. Written when the world loads and after a fault, and only when it differs from the last one written.
function lib:LogState(module)
	local log = self.logs[module.addon]
	if not (log and (module.state or module.stateCVars)) then return end
	-- Counted, not measured with #: a nil among the module's values would shift every pair after it.
	local function Collect(...)
		local count, pairsList = select("#", ...), { ... }
		for _, cvar in ipairs(module.stateCVars or {}) do
			pairsList[count + 1], pairsList[count + 2] = cvar:lower(), tostring(C_CVar.GetCVar(cvar))
			count = count + 2
		end
		return lib.LogLine("state", unpack(pairsList, 1, count))
	end
	local ok, line = pcall(function()
		if module.state then return Collect(module.state()) end
		return Collect()
	end)
	if not ok then line = lib.LogLine("handler error", "event", "state", "message", log.tester and Scrub(tostring(line)) or line) end
	if line == log.state then return end
	log.state = line
	self:Log(module, line)
end

-- One viewer for every module that started a log.
local LOG_ROWS = {
	"/boltgrip log [all|clear] - Show every addon's log; \"all\" shows everything kept, \"clear\" empties them",
}

local BUILDS_ROW = "/boltgrip builds - Show the version of every working build"

local function KitCommand(name, word)
	if name == "builds" and lib.buildText then
		lib:Debug(("%s: %s"):format(lib:Builds()))
		return true
	end
	if #lib.logOrder == 0 or name ~= "log" then
		return false
	end
	word = (word or ""):lower()
	if word == "clear" then
		for _, addon in ipairs(lib.logOrder) do
			local log = lib.logs[addon]
			-- The first line stays, since it says which build and session the next ones are from.
			log.saved.log, log.lines, log.viewStart = {}, { log.lines[1] }, nil
			log.state = nil -- the player's settings go in again beside the next fault
		end
		if lib.buildText then
			lib.buildsLogged = nil
			lib:LogBuilds()
		end
		RefreshLogWindow()
		lib:Print("Logs purged!")
	elseif word == "all" or word == "" then
		for _, addon in ipairs(lib.logOrder) do
			lib.logs[addon].viewStart = nil
		end
		lib:ShowAllLogs(word == "all")
	else
		lib:Debug(LOG_ROWS[1])
	end
	return true
end

-- Working builds get buttons, since a gamepad has no keyboard; no reload row, the game menu has one. A module's own
-- development commands are typed in chat (decision 0115).
local function AddKitWorkingRows()
	local _, layout = GetCategory()
	layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L["Working Build"],
		L["Read the working log. Working builds only."]))
	layout:AddInitializer(CreateSettingsButtonInitializer(L["Working Log"], L["Show"], function() KitCommand("log") end,
		L["Opens every module's working log in the copy window."], false))
	layout:AddInitializer(CreateSettingsButtonInitializer(L["Once-Only Lines"], RESET, function() lib:ResetOnce() end,
		L["Clears every module's once-only lines and tips, so each shows again."], false))
	-- Zoom and pitch are awkward to put back with a controller. As the game's Reset View 2 and Set View 2 bindings do
	-- (Blizzard_FrameXML/Bindings_Camelot.xml).
	layout:AddInitializer(CreateSettingsButtonInitializer(L["Camera"], RESET, function()
		ResetView(2)
		SetView(2)
	end, L["Puts the camera back to the game's default view."], false))
end

-- Registers the module's log in its saved table. The first call turns on the fault listeners and the toolkit page's
-- working rows. Returns whether this call started the log; a module with no saved table keeps none.
local LOG_LEVELS = { release = 1, beta = 2, working = 3 }
-- Each level keeps less than the one before it: a working build's lines name the character, a beta's hold places. So a build
-- empties a log that a fuller one wrote.
local function ReadySave(log)
	local module, saved = log.module, log.saved
	local level = not module.tester and "working" or module.release and "release" or "beta"
	if type(saved.log) ~= "table" or (LOG_LEVELS[saved.logLevel] or 0) > LOG_LEVELS[level] then saved.log = {} end
	saved.logLevel = level
	-- The log as a table of lines, up to MINOR 155.
	saved.devLog, saved.devLogRun, saved.devLogKind, saved.watch = nil, nil, nil, nil
end

-- An addon that loaded before this copy did started its log on an older one, which wrote each line into the saved table: this
-- session's, from devLogRun on, become the lines it goes on from.
for _, log in pairs(lib.logs) do
	if not log.lines then
		local old = log.saved.devLog or {}
		log.lines, log.viewStart = {}, nil
		for index = log.saved.devLogRun or 1, #old do
			if type(old[index]) == "string" and old[index] ~= "" then log.lines[#log.lines + 1] = (old[index]:gsub("\n", "\n\t")) end
		end
		ReadySave(log)
	end
end

function lib:StartLog(module, saved)
	local tester = module.tester == true
	EnableWorkingBuild(tester)
	if type(saved) ~= "table" then
		self:Debug(lib.LogLine("log off", "module", module.title, "reason", "no_saved_table"))
		return false
	end
	local log = self.logs[module.addon]
	local fresh = log == nil
	if fresh then
		log = { lines = {} }
		self.logs[module.addon] = log
		self.logOrder[#self.logOrder + 1] = module.addon
	end
	log.module, log.saved, log.tester = module, saved, tester or nil
	if not (tester or self.kitRows) then
		self.kitRows = true
		EventUtil.ContinueOnPlayerLogin(AddKitWorkingRows)
	end
	ReadySave(log)
	return fresh
end

-- Every once-ever flag a module keeps is listed in its saved table (module.once is that table), so a working build can clear
-- them all and say each line again.
function lib:ResetOnce()
	local cleared = 0
	for _, module in ipairs(self.modules) do
		local db = module.once
		for key in pairs(db and db.onceKeys or {}) do
			if db[key] ~= nil then cleared = cleared + 1 end
			db[key] = nil
		end
	end
	self:Debug(("once reset cleared=%d"):format(cleared))
	return cleared
end

-- Every working build running: its short name (module.short, else the capitals of its title) and the first word of its TOC
-- Version, as "rv.a81c4ef@08 sc.7bd31fa+@42". The code is the kit's MINOR and four characters that change with that list.
function lib:Builds()
	local parts = {}
	for _, name in ipairs(self.logOrder) do
		local log = self.logs[name]
		local module = log and log.module
		-- Up to MINOR 160 a work file could set workingSection on a player's build (log.tester).
		if module and module.workingSection and not log.tester then
			local short = module.short or (module.title or name):gsub("[^%u]", ""):lower()
			local stamp = (C_AddOns.GetAddOnMetadata(name, "Version") or "?"):match("^(%S+)") or "?"
			table.insert(parts, short .. "." .. stamp)
		end
	end
	table.sort(parts)
	local list, sum = table.concat(parts, " "), 0
	for index = 1, #list do sum = (sum * 31 + list:byte(index)) % 65536 end
	return ("jbg%d.%04x"):format(MINOR, sum), list
end

-- Every working log keeps the code beside the list, so a screenshot names its builds.
function lib:LogBuilds()
	local code, list = self:Builds()
	if list == "" or list == self.buildsLogged then return end
	self.buildsLogged = list
	self:LogAll("builds", "code", code, "list", list)
end

-- Working builds show the code in the bottom-left corner.
function lib:ShowBuilds()
	local code, list = self:Builds()
	if list == "" then
		-- An older kit can have put a player's build here. Its text goes, and /boltgrip builds with it.
		if self.buildText then self.buildText:SetText("") end
		self.buildText = nil
		return
	end
	self.buildText = self.buildText or UIParent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	-- Cleared first: a copy up to MINOR 159 put its line in the top-left corner.
	self.buildText:ClearAllPoints()
	self.buildText:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 4, 4)
	self.buildText:SetText(code)
	-- By login nearly every addon has joined. One that joins later changes the list, and its call here logs the new one. A frame
	-- later, since an addon asks before it writes its session line, which has to stay its log's first.
	EventUtil.ContinueOnPlayerLogin(function()
		C_Timer.After(0, function() lib:LogBuilds() end)
	end)
end
-- An older copy's text, when only a player's build brings this one.
if lib.buildText then lib:ShowBuilds() end

-- Escape closes the copy window through UISpecialFrames. refresh: replace the text of a window already open, without
-- taking focus or reselecting.
function lib:ShowText(title, text, refresh)
	local frame = self.textFrame
	if not frame then
		frame = CreateFrame("Frame", "JigBoltgripToolkitCopyWindow", UIParent, "BasicFrameTemplateWithInset")
		frame:SetSize(640, 420)
		frame:SetPoint("CENTER")
		frame:SetFrameStrata("DIALOG")
		frame:SetMovable(true)
		frame:EnableMouse(true)
		frame:RegisterForDrag("LeftButton")
		frame:SetScript("OnDragStart", frame.StartMoving)
		frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
		frame.Title = frame.TitleText or frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		frame.Title:SetPoint("TOP", 0, -5)
		table.insert(UISpecialFrames, frame:GetName())
		frame.ScrollingEditBox = CreateFrame("Frame", nil, frame, "ScrollingEditBoxTemplate")
		frame.ScrollingEditBox:SetPoint("TOPLEFT", 14, -32)
		frame.ScrollingEditBox:SetPoint("BOTTOMRIGHT", -30, 12)
		frame.ScrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
		frame.ScrollBar:SetPoint("TOPLEFT", frame.ScrollingEditBox, "TOPRIGHT", 6, 0)
		frame.ScrollBar:SetPoint("BOTTOMLEFT", frame.ScrollingEditBox, "BOTTOMRIGHT", 6, 0)
		ScrollUtil.RegisterScrollBoxWithScrollBar(frame.ScrollingEditBox:GetScrollBox(), frame.ScrollBar)
		-- The text opens selected, so the box has focus and takes Escape; close then.
		frame.ScrollingEditBox:GetEditBox():HookScript("OnEscapePressed", function()
			frame:Hide()
		end)
		self.textFrame = frame
	end
	frame.log = nil -- set again by the log views; any other text is not a log
	frame.Title:SetText(title)
	frame.ScrollingEditBox:SetText(text)
	frame:Show()
	-- A gamepad has no keyboard to copy with, and a focused box keeps B from closing the window (seen on the Deck):
	-- there the window opens unfocused, so B closes it through UISpecialFrames.
	if refresh or GamepadUI() then return end
	local editBox = frame.ScrollingEditBox:GetEditBox()
	editBox:SetFocus()
	editBox:HighlightText()
end

-- /boltgrip <word> <rest>: a module registers its slash word and what runs for it. Bare /boltgrip lists the words.
function lib:RegisterCommand(module, name, run)
	if not self.commands[name] then table.insert(self.commandOrder, name) end
	self.commands[name] = { module = module, run = run }
end

SLASH_BOLTGRIP1 = "/boltgrip"
SlashCmdList.BOLTGRIP = function(message)
	local name, rest = strtrim(message or ""):match("^(%S*)%s*(.-)$")
	if KitCommand(name:lower(), rest) then
		return
	end
	local command = lib.commands[name:lower()]
	if command then
		command.run(rest)
		return
	end
	local rows = {}
	for _, word in ipairs(lib.commandOrder) do
		table.insert(rows, ("/%s - %s"):format(word, lib.commands[word].module.title))
	end
	if #lib.logOrder > 0 then
		for _, row in ipairs(LOG_ROWS) do
			table.insert(rows, row)
		end
	end
	if lib.buildText then table.insert(rows, BUILDS_ROW) end
	lib:PrintBlock(lib.title .. ": /boltgrip <name> <command>", rows)
end

-- The game's addon menu calls the functions a TOC names, with the addon's name first, and runs them insecurely
-- (Blizzard_Minimap/Mainline/AddonCompartment.lua). Every module's TOC names these three, so one set serves them all.
local function MenuModule(addon)
	for _, module in ipairs(lib.modules) do
		if module.addon == addon then return module end
	end
end

-- A press opens only the module's own options page, out of combat.
function JigBoltgripToolkit_OnAddonCompartmentClick(addon)
	local module = MenuModule(addon)
	if module and module.openOptions and not InCombatLockdown() then module.openOptions() end
end

function JigBoltgripToolkit_OnAddonCompartmentEnter(addon, button)
	local module = MenuModule(addon)
	if not module then return end
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, module.title)
	GameTooltip:Show()
end

function JigBoltgripToolkit_OnAddonCompartmentLeave()
	GameTooltip_Hide()
end
