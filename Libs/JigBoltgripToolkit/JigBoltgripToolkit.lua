-- GPL-3.0 with additional terms under section 7: the toolkit's README.md, "License".

-- What exists once per game session: the module registry and the toolkit's settings page, /boltgrip, the copy window,
-- log storage and views, the fault listeners and the corner label. LibStub keeps the newest copy.

-- A module's own code is Work.lua, loaded into the module's namespace. It calls only the calls declared here
-- (tests/public-api.txt) and never reaches into this file's tables.

-- The module record's fields this file reads: addon, title, short, workingSection, tester, state and stateCVars. It
-- writes category and layout (RegisterModule). A field it reads is part of the contract between the two files.
local MAJOR, MINOR = "JigBoltgripToolkit-2.0", 113
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then
	return
end

lib.title = "Jig Boltgrip's Toolkit"

-- Player-facing text goes through AceLocale-3.0 so other languages can register; without it English stands
-- (docs/standards.md, "Translations").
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

-- A value in a log line, logfmt style (docs/standards.md, "Working build"): bare, or quoted when it holds a space, a quote
-- or an equals sign.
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

-- One log line, built here so every module writes the one form: an event of one to three lowercase words, then ordered
-- key=value pairs (docs/standards.md, "Working build"). nil is "-", booleans read true or false, and a value with a space,
-- quote or equals sign is quoted (LogValue).
function lib.LogLine(event, ...)
	local parts = { event }
	for index = 1, select("#", ...), 2 do
		local key, value = select(index, ...)
		assert(type(key) == "string" and key:match("^[a-z][a-z0-9_]*$"),
			("log key %s after %q is not snake_case"):format(tostring(key), tostring(event)))
		local kind = type(value)
		local text = value == nil and "-" or kind == "number" and LogNumber(key, value) or kind == "boolean" and tostring(value)
			or lib.LogValue(value)
		parts[#parts + 1] = key .. "=" .. text
	end
	return table.concat(parts, " ")
end

-- Header for modules' key bindings: a module's Bindings.xml uses category="BINDING_HEADER_JIGBOLTGRIPTOOLKIT".
BINDING_HEADER_JIGBOLTGRIPTOOLKIT = lib.title

-- Every page, the toolkit's own included, uses only Blizzard's vertical-layout initializers: a canvas page came up
-- empty and broke the controller on the Deck (docs/options.md, "Toolkit page").
local function GetCategory()
	if not lib.category then
		lib.category, lib.layout = Settings.RegisterVerticalLayoutCategory(lib.title)
		-- Open in the AddOns list, so the modules show; Blizzard reads the flag securely (Blizzard_Category.lua:114-123).
		lib.category:SetExpanded(true)
		Settings.RegisterAddOnCategory(lib.category)
	end
	return lib.category, lib.layout
end

-- One subcategory per module, once per addon: a second copy loading the same module cannot add a second page. The record
-- comes from the module's work file with its title; the first record registered for an addon is the one kept.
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

-- Chat. The family's lines go through the module's work file; the plain lines here are the library's own
-- (docs/standards.md, "Voice").
local MARK = "|TInterface\\WorldMap\\GEAR_64GREY:0|t" -- the world map's gear, at the line's height
-- A blank the gear's size (Blizzard's inline spacer), so rows under a marked line start where its text
-- does, as a tooltip's lines sit under its heading.
local ALIGN = "|TInterface\\Common\\spacer:0|t "
-- The family's own line color: a teal that matches none of the game's chat colors.
lib.LINE_COLOR = { r = 0x5B / 255, g = 0xD9 / 255, b = 0xDE / 255 }

local function AddLine(text, color)
	color = color or lib.LINE_COLOR
	DEFAULT_CHAT_FRAME:AddMessage(text, color.r, color.g, color.b)
end

-- A plain line with the mark: a notice, an error's text, a development command's answer. Blizzard's light grey sets it
-- apart from the device's voice and is lighter than the working build's GRAY_FONT_COLOR (decision 0091). A voiced line
-- passes the family's color.
function lib:Print(text, color)
	AddLine(MARK .. " " .. text, color or LIGHTGRAY_FONT_COLOR)
end

-- A working-build line, never a player's: grey with a [Debug] tag, so it reads apart from the module's own lines in chat
-- and in a screenshot (docs/standards.md, "Working build"). Blizzard's grey, GRAY_FONT_COLOR (SharedColorConstants.lua).
function lib:Debug(text)
	AddLine(MARK .. " " .. GRAY_FONT_COLOR:WrapTextInColorCode("[Debug] " .. text))
end

-- Several lines that belong together: the header carries the mark, the rows sit under its text.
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

-- False for nil and for a value the client hides from addons (issecretvalue).
function lib.Readable(value)
	return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- Working builds. A module calls these through its work file from its own debug-only block, so a release never does.
-- One listener and one record serve every module.

-- Temporary values, never saved (docs/standards.md, "Game settings"): asked on only, and put back when something reverts them.
local WORKING_CVARS = {
	scriptErrors = "1",
	-- Logs/taint.log names the access that tainted a blocked call, which no event or stack shows; level 2
	-- is what Forever addon maintainers ask for when the gamepad UI blames an addon.
	taintLog = "2",
}

-- The log lives in the module's own saved table, since the library has none (docs/standards.md, "Working build
-- helpers"). Trimming LOG_TRIM at once means a full log is not shifted on every new line.
local LOG_LINES, LOG_TRIM = 20000, 1000
local LOG_REFRESH_SECONDS = 0.25 -- an open log window rebuilds at most this often
lib.LOG_LINES, lib.LOG_TRIM = LOG_LINES, LOG_TRIM
lib.logs = lib.logs or {}
lib.logOrder = lib.logOrder or {} -- addon names in the order their logs started, for /boltgrip log

-- A tester build, handed to players by hand, is stamped in the copy's TOC (docs/standards.md, "Tester build"); its log is capped lower.
local TESTER_LINES, TESTER_TRIM = 4000, 500

-- A line for every log that takes a build's own lines: the library's own context, such as a setting it changed. A tester's
-- log keeps none of these.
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

-- Gamepad tables on paths blocked on the Deck. taintLog names only globals read, so a blocked action also lists each
-- field here an addon wrote (issecurevariable), naming the writer; bounded, working builds only (client-notes.md).
local TAINT_ROOTS = { "GamepadSharedUtility", "GamepadMainActionBarFrame", "SmartNavigation", "GamepadMode", "CVarCallbackRegistry" }
local TAINT_DEPTH, TAINT_MAX = 4, 40

local function TaintedFields(path, t, depth, seen, out)
	if type(t) ~= "table" or seen[t] or depth > TAINT_DEPTH or #out >= TAINT_MAX then return end
	seen[t] = true
	for key, value in pairs(t) do
		if #out >= TAINT_MAX then return end
		if type(key) == "string" then
			local secure, addon = issecurevariable(t, key)
			if not secure then out[#out + 1] = lib.LogLine("tainted field", "path", path .. "." .. key, "addon", addon) end
		end
		if type(value) == "table" then TaintedFields(path .. "." .. tostring(key), value, depth + 1, seen, out) end
	end
end

function lib:ScanTaint()
	local out, seen = {}, {}
	for _, root in ipairs(TAINT_ROOTS) do
		local t = _G[root]
		if type(t) == "table" then TaintedFields(root, t, 1, seen, out) end
	end
	return out
end

-- The player's own name out of free text, such as an error's message; other names in it cannot be known.
local function Scrub(text)
	local name = UnitName("player")
	if not lib.Readable(name) or name == "" then return text end
	return (text:gsub(name:gsub("%p", "%%%0"), "me"))
end

-- The module an error or block belongs to, from its stack: the game blames whichever module's kit copy ran. Returns the
-- module (first frame in a module's own file; else the module whose kit copy ran it; else the game's pick) and a tag
-- (docs/client-notes.md, taint blame).
local function BlameFromStack(stack, gameAddon)
	local kitVia
	for folder, rest in tostring(stack or ""):gmatch("AddOns[/\\]([^/\\]+)[/\\]([^\n:\"]*)") do
		if lib.logs[folder] then
			if rest:find("^Libs[/\\]JigBoltgripToolkit") then
				kitVia = kitVia or folder
			else
				return folder, " " .. lib.LogLine("x", "owner", folder):sub(3)
			end
		end
	end
	if kitVia then return kitVia, " " .. lib.LogLine("x", "owner", "kit", "copy", kitVia):sub(3) end
	if gameAddon and lib.logs[gameAddon] then return gameAddon, " " .. lib.LogLine("x", "owner", gameAddon, "source", "game"):sub(3) end
	return lib.logOrder[1], " " .. lib.LogLine("x", "owner", "unknown", "blamed", gameAddon):sub(3)
end

-- One error or block, written once, to the log of the module its stack names, with the stack under it.
local function LogBlamed(line, stack, gameAddon, extra)
	local owner, tag = BlameFromStack(stack, gameAddon)
	local log = owner and lib.logs[owner]
	if log and log.tester then
		-- A tester's log holds our own faults only: nothing from other addons, and only our lines of the stack.
		if tag:find("owner=unknown", 1, true) then return end
		lib:Log(log.module, Scrub(line) .. tag)
		for part in tostring(stack or ""):gmatch("[^\n]+") do
			local folder = part:match("AddOns[/\\]([^/\\]+)")
			if folder and lib.logs[folder] then lib:Log(log.module, Scrub(part)) end
		end
		lib:LogState(log.module)
		return
	end
	lib:Debug(("%s%s"):format(line, tag))
	if not log then return end
	lib:Log(log.module, line .. tag)
	if stack then lib:Log(log.module, stack) end
	for _, more in ipairs(extra or {}) do lib:Log(log.module, more) end
	lib:LogState(log.module)
end

-- Methods, so a newer copy's handler replaces an older copy's on the one listener.
function lib:OnBlocked(event, addon, action)
	local line = lib.LogLine("blocked", "event", event, "addon", addon, "call", action)
	local fields = lib.fullBuild and self:ScanTaint() or {}
	local extra = { lib.LogLine("tainted fields", "count", #fields, "capped", #fields >= TAINT_MAX) }
	for _, field in ipairs(fields) do extra[#extra + 1] = field end
	LogBlamed(line, debugstack(3, 12, 0), addon, extra)
end

function lib:OnInterfaceBlocked(text, stack)
	LogBlamed(lib.LogLine("interface blocked", "text", text), stack)
end

function lib:OnLuaError(message, stack)
	LogBlamed(lib.LogLine("lua error", "message", message), stack or tostring(message))
end

function lib:EnableWorkingBuild(tester)
	-- A tester build changes none of the player's settings and watches no d-pad (docs/standards.md, "Tester build").
	if not tester then
		lib.fullBuild = true
		ApplyWorkingCVars()
	end
	local first = not self.blockedListener
	if first then
		self.blockedListener = CreateFrame("Frame")
		self.blockedListener:RegisterEvent("ADDON_ACTION_BLOCKED")
		self.blockedListener:RegisterEvent("ADDON_ACTION_FORBIDDEN")
		self.blockedListener:RegisterEvent("CVAR_UPDATE")
	end
	self.blockedListener:SetScript("OnEvent", function(_, event, addon, action)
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
					lib:OnInterfaceBlocked(text, debugstack(3, 12, 0))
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
	if tester then
		if first then lib.padHooked = false end
		return
	end
	-- An older copy that made the listener hooked the d-pad too; only a tester build leaves it for a full one.
	if not (first or lib.padHooked == false) then return end
	lib.padHooked = true
	-- Gamepad navigation, one line per d-pad release: where the cursor landed, and whether its state is
	-- tainted and by which addon (issecurevariable), since tainted state makes it drop the move
	-- (SmartNavigation.lua, HandleNavigationInput calls EnsureIsSecure first).
	EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadSmartNavigation", function()
		local directions = {}
		for name, direction in pairs(SMART_NAV_INPUT_DIRECTION) do directions[direction] = name end
		local function Taint(t, key)
			local secure, addon = issecurevariable(t, key)
			if secure then return "clean" end
			return "tainted", addon
		end
		hooksecurefunc(SmartNavigation, "HandleNavigationInput", function(nav, isDown, direction)
			if isDown then return end
			local button = nav.currentButton
			local data = button and button.GetElementData and button:GetElementData()
			local recipe = type(data) == "table" and data.recipeInfo and data.recipeInfo.recipeID
			local state, by = Taint(nav, "currentButton")
			lib:LogAll("pad move", "dir", directions[direction] or "?",
				"to", button and button.GetDebugName and button:GetDebugName() or "nothing", "recipe", recipe, "cursor", state,
				"tainted_by", by)
		end)
	end)
end

-- The game's memory figures are read after one walk of every addon, which costs a frame: however many modules ask, it
-- runs at most once in a frame (docs/standards.md, "Performance").
function lib:UpdateMemory()
	if not UpdateAddOnMemoryUsage then return end
	local now = GetTime()
	if self.memoryUpdatedAt == now then return end
	self.memoryUpdatedAt = now
	UpdateAddOnMemoryUsage()
end

-- Whether the module started a log, so a caller can skip building a line.
function lib:IsLogging(module)
	return self.logs[module.addon] ~= nil
end

-- A dated line already carries its own date, so it is not stamped again.
function lib:Log(module, line, dated)
	local log = self.logs[module.addon]
	if not log then return end
	local lines = log.saved.devLog
	lines[#lines + 1] = (dated or line == "") and line or date("%H:%M:%S ") .. line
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
			local shown = lib.textFrame:IsShown() and lib.textFrame.log
			if shown == "all" then
				lib:ShowAllLogs(lib.textFrame.allLines, true)
			elseif shown then
				lib:ShowLog(shown.module, nil, true)
			end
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
	if not ok then line = lib.LogLine("handler error", "event", "state", "message", line) end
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
			local saved = lib.logs[addon].saved
			saved.devLog, saved.devLogRun = {}, nil
		end
		lib:Debug("Logs purged!")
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

-- Working builds get buttons, since a gamepad has no keyboard. The toolkit's page holds only the log viewer and the
-- once-only reset, named with the verb on the button as Blizzard's rows are; no reload row, the game menu has one
-- (docs/options.md, "Toolkit page"). A module's own development commands go on its own page.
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
function lib:StartLog(module, saved)
	local tester = module.tester == true
	self:EnableWorkingBuild(tester)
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
	saved.devLog = saved.devLog or {}
	-- A working build always logs: there is no switch to turn it off (docs/standards.md, "Working build").
	saved.watch = nil
	return fresh
end

-- The next line starts a new run, which the saved flag marks as running.
function lib:StartRun(module)
	local log = self.logs[module.addon]
	if not log then return end
	log.saved.devLogRun, log.saved.watch = #log.saved.devLog + 1, true
end

-- Every once-ever flag a module keeps is listed in its saved table (module.once is that table), so a working build can clear
-- them all and say each line again (docs/standards.md, "Working build").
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

-- Movable window with selectable text for copying out of the game. Blizzard parts only; Escape closes
-- it through UISpecialFrames.
-- refresh: replace the text of a window already open, without taking focus or reselecting.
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
