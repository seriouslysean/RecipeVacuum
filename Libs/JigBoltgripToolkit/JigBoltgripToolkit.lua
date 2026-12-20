-- What exists once per game session: the module registry and the toolkit's settings page, /boltgrip, the copy window,
-- log storage and views, the fault listeners and the corner label. LibStub keeps the newest copy.

-- A module's own code is Work.lua, and Share.lua in one that shares, loaded into the module's namespace. They call only
-- the calls declared here (tests/public-api.txt) and never reach into this file's tables.

-- The module record's fields this file reads: addon, title, short, workingSection, tester, once, state and stateCVars. It
-- writes category and layout (RegisterModule). A field it reads is part of the contract between the files.
local MAJOR, MINOR = "JigBoltgripToolkit-2.0", 155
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
	if key:find("ms$") or value % 1 ~= 0 then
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
-- one. The highest demand wins, and nothing is set where the player's own value is already as high. On the gamepad interface
-- Blizzard sets and removes the same values itself (Blizzard_Gamepad/Core.lua), so nothing is held there.
lib.cvarDemands = lib.cvarDemands or {} -- [cvar][addon] = value
lib.cvarRaised = lib.cvarRaised or {} -- [cvar] = the addon whose save keeps the claim through a reload
lib.cvarSet = lib.cvarSet or {} -- [cvar] = the value the kit set; none for a claim taken back after a reload

local function CVarNumber(name)
	return tonumber((C_CVar.GetCVar(name))) or 0
end

-- The client refuses a change to a secure CVar in combat; it is made as the fight ends.
local function CVarLocked(name)
	return InCombatLockdown() and (select(6, C_CVar.GetCVarInfo(name))) == true
end

-- Returns the value before it was raised, when this call raised it.
function lib:UpdateCVar(name)
	-- A claim stays, and is settled as the keyboard's interface comes back.
	if GamepadUI() then return end
	local wanted, holder
	for addon, value in pairs(self.cvarDemands[name] or {}) do
		if not wanted or value > wanted then wanted, holder = value, addon end
	end
	local current = CVarNumber(name)
	-- A value above the one the kit set is another addon's, put in its place: theirs to keep and to remove.
	if self.cvarSet[name] and current > self.cvarSet[name] then
		self.cvarRaised[name], self.cvarSet[name] = nil, nil
	end
	local over = self.cvarRaised[name] and (not wanted or current > wanted)
	if not over and not (wanted and current < wanted) or CVarLocked(name) then return end
	if over then
		-- A higher demand has gone: back to the player's own, which may be high enough for what is left.
		C_CVar.RemoveTempCVar(name)
		self.cvarRaised[name], self.cvarSet[name] = nil, nil
		current = CVarNumber(name)
	end
	if wanted and current < wanted then
		-- Noted first: setting it raises CVAR_UPDATE, which comes back here.
		self.cvarRaised[name], self.cvarSet[name] = holder, wanted
		C_CVar.SetTempCVar(name, tostring(wanted))
		return current
	end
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
				module.saved.heldCVars[name] = true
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
			for name in pairs(reloading and held or {}) do self.cvarRaised[name] = self.cvarRaised[name] or module.addon end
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
	-- A fight's end, or the interface style switched: a frame later, once Blizzard has set or removed its own.
	C_Timer.After(0, function() lib:UpdateCVars() end)
end

-- Made at load, so it hears the first PLAYER_ENTERING_WORLD.
if not lib.cvarFrame then
	lib.cvarFrame = CreateFrame("Frame")
	lib.cvarFrame:SetScript("OnEvent", function(_, ...) lib:OnCVarEvent(...) end)
	for _, event in ipairs({ "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
		lib.cvarFrame:RegisterEvent(event)
	end
end

-- Asking again is safe, and puts back a value another addon removed.
function lib:HoldCVar(module, name, value)
	-- Only a session that holds something hears every setting change.
	if not next(self.cvarDemands) then self.cvarFrame:RegisterEvent("CVAR_UPDATE") end
	self.cvarDemands[name] = self.cvarDemands[name] or {}
	self.cvarDemands[name][module.addon] = value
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

-- Working builds: one listener and one log record serve every module.

-- Temporary values, never saved: asked on only, and put back when something reverts them.
local WORKING_CVARS = {
	scriptErrors = "1",
	-- Logs/taint.log names the access that tainted a blocked call, which no event or stack shows; level 2
	-- is what Forever addon maintainers ask for when the gamepad UI blames an addon.
	taintLog = "2",
}

-- The log lives in the module's own saved table, since the library has none. Trimming LOG_TRIM at once means a full
-- log is not shifted on every new line.
local LOG_LINES, LOG_TRIM = 20000, 1000
local LOG_REFRESH_SECONDS = 0.25
lib.logs = lib.logs or {}
lib.logOrder = lib.logOrder or {} -- addon names in the order their logs started, for /boltgrip log

local TESTER_LINES, TESTER_TRIM = 4000, 500

-- The library's own context, such as a setting it changed, for every full build's log; a tester's keeps none.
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
local function BindingFields(seen, out)
	local bindings = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
	TaintedFields("GamepadSharedUtility.InputBindingManager", bindings, 2, seen, out)
end

local function TaintRows()
	local out, seen = {}, {}
	BindingFields(seen, out)
	for _, root in ipairs(TAINT_ROOTS) do
		local t = _G[root]
		if type(t) == "table" then TaintedFields(root, t, 1, seen, out) end
	end
	return out
end

function lib:ScanTaint()
	local lines = {}
	for index, row in ipairs(TaintRows()) do
		lines[index] = lib.LogLine("tainted field", "path", row.path, "addon", row.addon)
	end
	return lines
end

-- The player's own name out of free text, such as an error's message, both parts of it (Camelot/NameUtil.lua joins the
-- surname); other names in it cannot be known.
local function Scrub(text)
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
-- (docs/game.md, taint blame).

local function BlameFromStack(stack, gameAddon)
	local kitVia, other
	for folder, rest in tostring(stack or ""):gmatch("AddOns[/\\]([^/\\]+)[/\\]([^\n:\"]*)") do
		if lib.logs[folder] then
			if rest:find("^Libs[/\\]JigBoltgripToolkit") then
				kitVia = kitVia or folder
			else
				return folder, Tag("owner", folder)
			end
		elseif not other and not folder:find("^Blizzard_") then
			other = folder
		end
	end
	if kitVia then return kitVia, Tag("owner", "kit", "copy", kitVia) end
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
local function LogBlamed(line, stack, gameAddon, extra)
	stack = ReadableStack(stack)
	local owner, tag = BlameFromStack(stack, gameAddon)
	local log = owner and lib.logs[owner]
	if log and log.tester then
		-- A tester's log holds the toolkit's own faults only: nothing from other addons, and only the toolkit's lines of the stack.
		if tag:find("owner=unknown", 1, true) then return end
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
local function NewBurst(name, stack, addon, again, ...)
	local _, tag = BlameFromStack(ReadableStack(stack), addon)
	local key = name .. tag
	local burst, now = lib.blockBursts[key], GetTime()
	if not burst or now - burst.at >= BURST_SECONDS then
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

-- Methods, so a newer copy's handler replaces an older copy's on the one listener.
function lib:OnBlocked(event, addon, action)
	local stack = debugstack(3, STACK_TOP, STACK_BOTTOM)
	local burst = NewBurst(tostring(addon), stack, addon, "blocked again", "addon", addon, "call", action)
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
end

function lib:TaintReport()
	local fields = self:ScanTaint()
	local report = { lib.LogLine("tainted fields", "count", #fields, "capped", #fields >= TAINT_MAX) }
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
	BindingFields({}, rows)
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
	local burst = NewBurst("interface", stack, nil, "interface blocked again")
	if not burst then return end
	burst.module = LogBlamed(lib.LogLine("interface blocked", "text", text), stack)
	C_Timer.After(0, function() lib:WatchTaint("interface_blocked") end)
end

function lib:OnLuaError(message, stack)
	-- An error in an update repeats each frame; a run of one is a full report, then a count each time it doubles.
	stack = stack or tostring(message)
	local burst = NewBurst("lua error" .. tostring(message), stack, nil, "lua error again", "message", message)
	if burst then burst.module = LogBlamed(lib.LogLine("lua error", "message", message), stack) end
end

-- Why a window at an NPC is slow to fill: for a few seconds after one opens, a full build reads each frame's length and
-- what the game's profiler charges to addons, so a wait on the game or its server reads apart from addon work. The frame
-- runs only for those seconds (decision 0125).
local WINDOW_SECONDS, LONG_FRAME_MS, LONG_FRAME_LINES, LONG_FRAME_ADDONS = 3, 50, 5, 3

local function TopAddOns()
	local top = {}
	for index, row in ipairs(C_AddOnProfiler.GetTopKAddOnsForMetric(Enum.AddOnProfilerMetric.LastTime, LONG_FRAME_ADDONS)) do
		top[index] = ("%s:%.1f"):format(row.addOnName, row.metricValue)
	end
	return table.concat(top, ",")
end

local function EndWindowWatch()
	local watch = lib.windowWatch
	if not watch then return end
	lib.windowWatch = nil
	lib.windowFrame:Hide()
	if watch.frames == 0 then return end -- two events opened the one window
	lib:LogAll("window frames", "window", watch.window, "seconds", watch.seconds, "frames", watch.frames, "long", watch.long,
		"worst_ms", watch.worst, "addons_ms", watch.addons)
end

local function OnWindowFrame(_, elapsed)
	local watch, metric = lib.windowWatch, Enum.AddOnProfilerMetric.LastTime
	if not watch then return end
	-- A frame's length is known on the next one, so a call in the frame that opened the window gives the one before it.
	if watch.opened == GetTime() then return end
	local ms, addons = elapsed * 1000, C_AddOnProfiler.GetOverallMetric(metric)
	watch.frames, watch.seconds = watch.frames + 1, watch.seconds + elapsed
	watch.worst, watch.addons = math.max(watch.worst, ms), watch.addons + addons
	if ms >= LONG_FRAME_MS then
		watch.long = watch.long + 1
		if watch.long <= LONG_FRAME_LINES then
			-- The profiler's last frame is the one this length is of (docs/game.md).
			lib:LogAll("long frame", "window", watch.window, "after_s", watch.seconds, "frame_ms", ms,
				"game_ms", C_AddOnProfiler.GetApplicationMetric(metric), "addons_ms", addons, "top", TopAddOns())
		end
	end
	if watch.seconds >= WINDOW_SECONDS then EndWindowWatch() end
end

local function WatchWindow(kind)
	if not (C_AddOnProfiler and C_AddOnProfiler.IsEnabled()) then return end
	EndWindowWatch()
	local window = kind
	for name, value in pairs(Enum.PlayerInteractionType) do
		if value == kind then window = name end
	end
	lib.windowWatch = { window = window, opened = GetTime(), frames = 0, seconds = 0, long = 0, worst = 0, addons = 0 }
	lib.windowFrame = lib.windowFrame or CreateFrame("Frame")
	lib.windowFrame:SetScript("OnUpdate", OnWindowFrame)
	lib.windowFrame:Show()
end

-- The listener's events in a full build, beside the blocks every working build hears.
local FULL_EVENTS = {
	GAME_PAD_ACTIVE_CHANGED = function() lib:OnDeviceChanged() end,
	PLAYER_INTERACTION_MANAGER_FRAME_SHOW = WatchWindow,
	-- Blizzard opens the trainer from its own event on this client (Blizzard_Game/Camelot/EventRouting.lua).
	TRAINER_SHOW = function() WatchWindow(Enum.PlayerInteractionType.Trainer) end,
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
	-- A tester build changes none of the player's settings and watches no d-pad.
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
		lib:OnBlocked(event, addon, action)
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
	-- An older copy that made the listener hooked the d-pad too; only a tester build leaves it for a full one.
	if not (first or lib.padHooked == false) then return end
	lib.padHooked = true
	-- The hook only calls the method, so a newer copy's line reaches a hook an older copy made.
	EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadSmartNavigation", function()
		hooksecurefunc(SmartNavigation, "HandleNavigationInput", function(nav, isDown, direction) lib:PadMove(nav, isDown, direction) end)
	end)
end

-- One line per d-pad release: where the cursor landed and who tainted its state, since SmartNavigation's
-- HandleNavigationInput calls EnsureIsSecure first and drops a tainted move. A fact at its default (no recipe, a clean
-- cursor) is left out: these lines were 24% of a full working log's bytes (decision 0101).
function lib:PadMove(nav, isDown, direction)
	if isDown then return end
	if not self.padDirections then
		self.padDirections = {}
		for name, value in pairs(SMART_NAV_INPUT_DIRECTION) do self.padDirections[value] = name end
	end
	local button = nav.currentButton
	-- The trade window has buttons the game forbids to addons: any other method on one raises an error.
	local forbidden = button and button:IsForbidden()
	local data = button and not forbidden and button.GetElementData and button:GetElementData()
	local recipe = type(data) == "table" and data.recipeInfo and data.recipeInfo.recipeID
	local secure, by = issecurevariable(nav, "currentButton")
	local target = forbidden and "forbidden" or button and button.GetDebugName and button:GetDebugName() or "nothing"
	local facts = { "dir", self.padDirections[direction] or "?", "to", target }
	if recipe then facts[#facts + 1], facts[#facts + 2] = "recipe", recipe end
	if not secure then facts[#facts + 1], facts[#facts + 2] = "cursor", "tainted" end
	if not secure and by ~= nil then facts[#facts + 1], facts[#facts + 2] = "tainted_by", by end
	self:LogAll("pad move", unpack(facts))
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

local Append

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

-- A dated line already carries its own date, so it is not stamped again. A held context line goes first (LogContext).
function lib:Log(module, line, dated)
	local log = self.logs[module.addon]
	if not log then return end
	if log.held and line ~= "" then
		local held = log.held
		log.held = nil
		Append(self, log, held)
	end
	Append(self, log, (dated or line == "") and line or date("%H:%M:%S ") .. line)
end

-- A context line (zone, input). Held, it is stamped now and written only just before the module's next line, in place of
-- any held before it, so a zone change with nothing after it writes nothing. Not held, it is written now, after a held one,
-- so the lines stay in time order.
function lib:LogContext(module, line, held)
	local log = self.logs[module.addon]
	if not log then return end
	local stamped = date("%H:%M:%S ") .. line
	if held then
		log.held = stamped
	else
		self:Log(module, stamped, true)
	end
end

-- Drops a held context line that nothing followed: at logout, before the session's closing lines.
function lib:DropContext(module)
	local log = self.logs[module.addon]
	if log then log.held = nil end
end

Append = function(self, log, text)
	local lines = log.saved.devLog
	lines[#lines + 1] = text
	local most, trim = LOG_LINES, LOG_TRIM
	if log.tester then most, trim = TESTER_LINES, TESTER_TRIM end
	if #lines > most then
		local over = #lines - (most - trim)
		-- Trimmed in one pass, not by removing the first line again and again.
		local total = #lines
		for index = 1, total - over do lines[index] = lines[index + over] end
		for index = total - over + 1, total do lines[index] = nil end
		log.saved.devLogRun = math.max((log.saved.devLogRun or 1) - over, 1)
		if log.viewStart then log.viewStart = math.max(log.viewStart - over, 1) end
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

-- The copy window: the current run, a command's own lines, or with all, everything kept.
function lib:ShowLog(module, all, refresh)
	local log = self.logs[module.addon]
	if not log then return end
	local lines = log.saved.devLog
	local first = all and 1 or math.min(log.viewStart or log.saved.devLogRun or 1, #lines + 1)
	self:ShowText(module.title .. ": Log", table.concat(lines, "\n", first), refresh)
	self.textFrame.log = log
end

-- /boltgrip log: every module's log in one copy window, a section per module under its title. Not merged
-- by time: lines carry only the time of day, so a merge across days or reloads would interleave wrongly.
function lib:ShowAllLogs(all, refresh)
	local sections = {}
	for _, addon in ipairs(self.logOrder) do
		local log = self.logs[addon]
		local lines = log.saved.devLog
		local first = all and 1 or math.min(log.viewStart or log.saved.devLogRun or 1, #lines + 1)
		sections[#sections + 1] = log.module.title .. "\n" .. table.concat(lines, "\n", first)
	end
	self:ShowText(self.title .. ": Log", table.concat(sections, "\n\n"), refresh)
	self.textFrame.log, self.textFrame.allLines = "all", all
end

-- The next lines are the ones a command's view starts from; a trim moves it with the lines.
function lib:StartView(module)
	local log = self.logs[module.addon]
	if log then log.viewStart = #log.saved.devLog + 1 end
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

-- One viewer for every module that started a log. Release builds start none, so it does nothing there and is not listed.
local WORKING_BUILD_ROWS = {
	"/boltgrip log [all|clear] - Show every addon's log; \"all\" shows everything kept, \"clear\" empties them",
}

local function KitCommand(name, word)
	if #lib.logOrder == 0 or name ~= "log" then
		return false
	end
	word = (word or ""):lower()
	if word == "clear" then
		for _, addon in ipairs(lib.logOrder) do
			local log = lib.logs[addon]
			log.saved.devLog, log.saved.devLogRun = {}, nil
			log.held, log.viewStart = nil, nil
		end
		RefreshLogWindow()
		lib:Print("Logs purged!")
	elseif word == "all" or word == "" then
		for _, addon in ipairs(lib.logOrder) do
			lib.logs[addon].viewStart = nil
		end
		lib:ShowAllLogs(word == "all")
	else
		lib:Debug(WORKING_BUILD_ROWS[1])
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
end

-- Registers the module's log in its saved table. The first call turns on the fault listeners and the toolkit page's
-- working rows. Returns whether this call started the log; a module with no saved table keeps none.
local LOG_KINDS = { working = 0, tester = 1, release = 2 }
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
		log = {}
		self.logs[module.addon] = log
		self.logOrder[#self.logOrder + 1] = module.addon
	end
	log.module, log.saved, log.tester = module, saved, tester or nil
	if not (tester or self.kitRows) then
		self.kitRows = true
		EventUtil.ContinueOnPlayerLogin(AddKitWorkingRows)
	end
	-- A hand-edited or damaged save must not stop a working build: every line written indexes the log and trims by its
	-- run start.
	if type(saved.devLog) ~= "table" then saved.devLog, saved.devLogRun = {}, nil end
	if type(saved.devLogRun) ~= "number" then saved.devLogRun = nil end
	-- Each kind of build keeps less than the one before it: a working build's lines name the character, a beta's may hold
	-- places. So a build empties a log that a fuller kind wrote; a log with no kind was a working build's.
	local kind = not tester and "working" or module.release and "release" or "tester"
	if LOG_KINDS[kind] > (LOG_KINDS[saved.devLogKind] or 0) then saved.devLog, saved.devLogRun = {}, nil end
	saved.devLogKind = kind
	-- A log is never switched off, so the switch an older build saved is cleared and nothing reads or writes it again.
	saved.watch = nil
	return fresh
end

function lib:StartRun(module)
	local log = self.logs[module.addon]
	if not log then return end
	log.saved.devLogRun = #log.saved.devLog + 1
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

-- Working builds name themselves in the top-left corner as "jbg57 / rv.a81c4ef@08 / sc.7bd31fa+@42": kit MINOR, then
-- each module's short name (module.short, else the capitals of its title) and the first word of its TOC Version.
function lib:ShowBuilds()
	local parts = { "jbg" .. MINOR }
	for _, name in ipairs(self.logOrder or {}) do
		local module = self.logs[name] and self.logs[name].module
		if module and module.workingSection then
			local short = module.short or (module.title or name):gsub("[^%u]", ""):lower()
			local stamp = (C_AddOns.GetAddOnMetadata(name, "Version") or "?"):match("^(%S+)") or "?"
			table.insert(parts, short .. "." .. stamp)
		end
	end
	if not self.buildText then
		self.buildText = UIParent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		self.buildText:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 4, -4)
	end
	self.buildText:SetText(table.concat(parts, " / "))
end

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
		for _, row in ipairs(WORKING_BUILD_ROWS) do
			table.insert(rows, row)
		end
	end
	lib:PrintBlock(lib.title .. ": /boltgrip <module> <command>", rows)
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
