-- Everything a module's own code calls: saved data, voice, options pages, commands, events, timing, the working-build log
-- and sharing. Each addon loads this file into its own namespace at the version it shipped with, and gets ns.toolkit.
-- What must exist once per session is in JigBoltgripToolkit.lua, called only through `core`.
local _, ns = ...
local core = LibStub("JigBoltgripToolkit-2.0")
local work = {}
ns.toolkit = work

local L
do
	local AceLocale = LibStub("AceLocale-3.0", true)
	local english = AceLocale and AceLocale:NewLocale("JigBoltgripToolkit", "enUS", true) or {}
	for _, text in ipairs({
		"%s commands:", "Troubleshooting", "List these commands",
		"Prints these commands in your chat window, with what each one does.",
		"Commands", "Type these in chat, or run them here. /%s help lists them all.", "Run",
		"Find it in Options, then %s, %s, %s.",
		"Open the options", "Saved data is from a newer version of %s; it was left unchanged.",
		"Saved data for %s could not be read; it was set aside and started again.",
		"Self Found", "Public", "Short range.", "Medium range.", "Long range.", "Solo Self Found", "Close range.", "Share My Finds",
		"Also tracks what your party, guild and friends find.", "Boltgrip's %s %s.",
	}) do
		english[text] = true
	end
	L = AceLocale and AceLocale:GetLocale("JigBoltgripToolkit")
		or setmetatable({}, { __index = function(_, text) return text end })
end

work.records = {} -- module records made by NewModule, by addon name, before settings load

local ALIGN = "|TInterface\\Common\\spacer:0|t " -- Blizzard's inline spacer, so a sub-heading's rows sit one step in
local NAME_LINE_MIX = 0.25 -- share of the line color in a device's name, so the names sit together

-- The device's name, and its commands in help, in its class color mixed toward the line color.
local function InDeviceColor(module, text)
	local class = module and module.class and RAID_CLASS_COLORS[module.class]
	if not class then
		return text
	end
	local function Mix(channel)
		return math.floor((class[channel] * (1 - NAME_LINE_MIX) + core.LINE_COLOR[channel] * NAME_LINE_MIX) * 255 + 0.5)
	end
	return ("|cff%02x%02x%02x%s|r"):format(Mix("r"), Mix("g"), Mix("b"), text)
end

local function DeviceName(module)
	return InDeviceColor(module, module.title)
end

-- line is a Voice.lua entry ({ noise, report, reportOne }): the arguments format the report, and a first argument of 1
-- picks reportOne.
function work:Say(module, line, ...)
	local noise, report = line, ...
	if type(line) == "table" then
		noise = line.noise
		report = (... == 1 and line.reportOne) or line.report
		if type(report) == "string" and select("#", ...) > 0 then report = report:format(...) end
	end
	assert(type(noise) == "string" and noise ~= "" and type(report) == "string" and report ~= "",
		("%s: a voiced line needs a noise and a report (docs/rules.md, \"Voice\")"):format(tostring(module.title)))
	core:Print(("%s %s"):format(L["Boltgrip's %s %s."]:format(DeviceName(module), noise), report), core.LINE_COLOR)
end

-- An item in a chat line, as the game names items in chat: its link, else its name while it loads.
function work.ItemText(itemID)
	local name, link = C_Item.GetItemInfo(itemID)
	if link then return link end
	C_Item.RequestLoadItemDataByID(itemID)
	return name or C_Item.GetItemNameByID(itemID) or ("item:" .. tostring(itemID))
end

-- A voiced line said once ever: db[key] remembers it, for the first time a module changes something the
-- player did not set. Returns whether it spoke.
function work:SayOnce(module, db, key, line, ...)
	self:RememberOnce(module, db, key)
	if db[key] then
		return false
	end
	db[key] = true
	self:Say(module, line, ...)
	return true
end

-- Every once-ever flag a module keeps (SayOnce keys and any of its own, such as a tip shown), listed in its saved table
-- (module.once) so a working build can clear them all and say each line again.
function work:RememberOnce(module, db, key)
	db.onceKeys = db.onceKeys or {}
	db.onceKeys[key] = true
	module.once = db
end

-- Forwarders: a module reaches the core only through this file.
function work:Print(text)
	core:Print(text)
end

function work:Debug(text)
	core:Debug(text)
end

function work.LogLine(...)
	return core.LogLine(...)
end

function work.LogValue(value)
	return core.LogValue(value)
end

function work:ShowText(title, text, refresh)
	core:ShowText(title, text, refresh)
end

function work:ScanTaint()
	return core:ScanTaint()
end

function work:IsLogging(module)
	return core:IsLogging(module)
end

function work.IsGamepadUI()
	return core.IsGamepadUI()
end

function work.Readable(value)
	return core.Readable(value)
end

function work.Describe(value)
	if issecretvalue and issecretvalue(value) then
		return "<secret>"
	end
	return tostring(value)
end

-- An Item or Player GUID has no ID field, so its ID is nil.
function work.GUID(guid)
	if not core.Readable(guid) or type(guid) ~= "string" then
		return nil
	end
	local kind, _, _, _, _, id = strsplit("-", guid)
	return kind, tonumber(id)
end

-- A module's record exists from file load, so every file can name the module to the kit before the Settings
-- category does (RegisterModule fills it in later). command is the slash word, the addon's name in lower case unless given.
function work:NewModule(addonName, class, command)
	local module = self.records[addonName]
	if not module then
		module = { addon = addonName, title = C_AddOns.GetAddOnMetadata(addonName, "Title"),
			notes = C_AddOns.GetAddOnMetadata(addonName, "Notes") }
		self.records[addonName] = module
	end
	module.class = class or module.class
	module.command = command or module.command or addonName:lower()
	return module
end

local function CopyDefault(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, item in pairs(value) do copy[key] = CopyDefault(item) end
	return copy
end

-- A keyed table of defaults is filled key by key, so a key added to a nested table reaches saves that already have it; a list is
-- one value, as a player's shorter list must not be topped up.
local function FillDefaults(db, defaults)
	for key, value in pairs(defaults or {}) do
		if db[key] == nil then
			db[key] = CopyDefault(value)
		elseif type(value) == "table" and type(db[key]) == "table" and value[1] == nil then
			FillDefaults(db[key], value)
		end
	end
end

-- The most the kit takes in one piece: decompressed bytes accepted before CBOR decoding, and the longest string a repaired save
-- keeps of what it held.
local EXPANDED_LIMIT = 65536

-- The saved variable as a table to use, and nil or why it is not the saved one as it stands: a newer build's ("newer") is left
-- as it is and the module runs on an empty copy; a value that is not a table ("unreadable") is repaired by LoadSaved.
local function UsableSave(globalName, current)
	local saved = _G[globalName]
	if saved ~= nil and type(saved) ~= "table" then return {}, "unreadable" end
	local result = saved or {}
	if type(result.schema) == "number" and result.schema > current then return {}, "newer" end
	return result, nil
end

-- A fresh table for a saved variable that was not a table, holding what it was under setAside, so the module runs as on a first
-- run and the old value can still be read from the file. Only a plain value is kept, a string up to EXPANDED_LIMIT bytes.
local function Repaired(globalName)
	local old, kept = _G[globalName], nil
	if type(old) == "number" or type(old) == "boolean" then kept = old end
	if type(old) == "string" then kept = old:sub(1, EXPANDED_LIMIT) end
	local repaired = { setAside = kept }
	_G[globalName] = repaired
	return repaired
end

-- The player's line for a held or repaired save: a module's voiced line ({ noise, report }) in its voice, a string printed
-- plain (the form released kits take, docs/setup.md), anything else, a table without both strings included, the kit's own line,
-- so the load goes on.
local function TellSave(module, line, fallback)
	local voiced = type(line) == "table" and type(line.noise) == "string" and line.noise ~= "" and type(line.report) == "string"
		and line.report ~= ""
	if voiced then return work:Say(module, line) end
	work:Print(type(line) == "string" and line or fallback:format(module.title))
end

-- Each table runs the steps above its own schema number, so a character table is brought up on its own login, whatever the
-- account's table has already done.
local function Upgrade(target, steps, from, to, ...)
	for step = from + 1, to do
		if steps and steps[step] then steps[step](target, ...) end
		target.schema = step
	end
	target.schema = to
end

function work:LoadSaved(module, globalName, spec)
	local db, held = UsableSave(globalName, spec.schema)
	local characterDb, characterHeld
	if spec.character then
		characterDb, characterHeld = UsableSave(spec.character, spec.schema)
	end
	-- Both saved variables are written together or not at all: a step, a stamp or a default written into one while the other
	-- is left alone would pair data of two builds. Either one newer leaves both as they are, the other even when it is not a
	-- table, and the module runs on empty copies, which it does not share: their collection would be new each session, and
	-- every peer would be asked for everything again. The log has not started yet; StartLog writes the held line.
	if held == "newer" or characterHeld == "newer" then
		module.savedHeld, module.savedRepaired = "newer", nil
		db, characterDb = {}, characterDb and {}
		FillDefaults(db, spec.defaults)
		db.schema = spec.schema
		if characterDb then
			FillDefaults(characterDb, spec.characterDefaults)
			characterDb.schema = spec.schema
		end
		module.saved, module.characterSaved = db, characterDb
		TellSave(module, spec.newer, L["Saved data is from a newer version of %s; it was left unchanged."])
		return db, characterDb
	end
	module.savedHeld = nil
	-- A value that is not a table is set aside in a fresh table, which then loads as a first run's does, stamped current so
	-- no step runs on it; the player is told at this login only, as the next finds a table.
	local repaired = {}
	if held == "unreadable" then
		db = Repaired(globalName)
		db.schema = spec.schema
		repaired[#repaired + 1] = "account"
	end
	if characterHeld == "unreadable" then
		characterDb = Repaired(spec.character)
		characterDb.schema = spec.schema
		repaired[#repaired + 1] = "character"
	end
	module.savedRepaired = #repaired > 0 and table.concat(repaired, ",") or nil
	module.saved, module.characterSaved = db, characterDb
	_G[globalName] = db
	if characterDb then _G[spec.character] = characterDb end
	-- Told before any step, so a step that fails cannot leave the repair untold: the next login finds a table.
	if module.savedRepaired then
		TellSave(module, spec.unreadable, L["Saved data for %s could not be read; it was set aside and started again."])
	end
	local version = type(db.schema) == "number" and db.schema or (spec.legacy and spec.legacy(db)) or spec.schema
	-- A character table with no number is taken as current: it was made before the number was kept, and no step ran
	-- for it.
	local characterVersion = characterDb and (type(characterDb.schema) == "number" and characterDb.schema or spec.schema)
	-- The account's steps get the character table too, as the first character's login runs them (once, for the account).
	Upgrade(db, spec.migrations, version, spec.schema, characterDb)
	if characterDb then Upgrade(characterDb, spec.characterMigrations, characterVersion, spec.schema) end
	FillDefaults(db, spec.defaults)
	if characterDb then FillDefaults(characterDb, spec.characterDefaults) end
	return db, characterDb
end

-- class is a RAID_CLASS_COLORS key ("DRUID") for the device's name; without one the line color is used.
function work:RegisterModule(addonName, class)
	local module = self.records[addonName] or { addon = addonName }
	module.title, module.notes = C_AddOns.GetAddOnMetadata(addonName, "Title"), C_AddOns.GetAddOnMetadata(addonName, "Notes")
	module.class = class or module.class
	module = core:RegisterModule(module)
	self.records[addonName] = module
	module.class = class or module.class
	return module
end

-- Selecting our category from addon code is blocked under the gamepad interface; there the player is told where the
-- page is instead.
function work:OpenOptions(module)
	if core.IsGamepadUI() then
		core:Print(L["Find it in Options, then %s, %s, %s."]:format(ADDONS, core.title, module.title))
	else
		Settings.OpenToCategory(module.category:GetID())
	end
end

-- A tester build's log keeps only these and the module's own lines: a beta's listed in module.testerKeep, a release's in
-- module.releaseKeep, which a beta keeps too. A share line not listed is left out, so a new one cannot fill a player's log
-- unasked: one sync's routine lines filled the 4,000 (2,212 in 24 minutes from 3 peers; decision 0101 names the logs).
local RELEASE_KEEP = { input = true, ["handler error"] = true, state = true, character = true, ["saved held"] = true,
	["saved repaired"] = true, ["watch on"] = true }
-- The share's session counts, its failures (what went wrong, rare in a working sync) and the lines that say why sharing did
-- nothing: the switches, chat, the client's restrictions and the prefixes it took. And a validation on either side that resets
-- a cursor, the only line that says it went back to 0, the first from each sender (Resets).
-- A refusal a peer can repeat at will (a row, a whisper, an unasked batch refused) is written the first time for each reason,
-- then counted on the session line (Ignored).
local SHARE_RELEASE = { "session", "request dropped", "request capped", "no answer", "gave up", "send failed", "not sent",
	"batch rejected", "rows skipped", "reply missing", "wait dropped", "whisper paused", "lockdown",
	"disconnected", "connected", "chat", "restrictions", "prefixes", "validation", "validated", "request ignored",
	"validation ignored", "row rejected" }
-- A beta's too: each request answered, a send that took more than one message or failed, and the other lines written once a
-- session.
local SHARE_BETA = { "request", "data sent", "loaded", "generation kept", "counter reset", "way kept", "arrival shape", "own id",
	"arrival lookups" }
local TESTER_KEEP = {}
for event in pairs(RELEASE_KEEP) do TESTER_KEEP[event] = true end
for _, event in ipairs(SHARE_RELEASE) do RELEASE_KEEP["share " .. event], TESTER_KEEP["share " .. event] = true, true end
for _, event in ipairs(SHARE_BETA) do TESTER_KEEP["share " .. event] = true end

-- A fact a tester build's log takes only when the module asks for it (module.testerFacts): "place", the map and area on the
-- session and zone lines; "position", the spot on the module's own lines.
-- A release takes none.
local function Fact(module, name)
	return not module.release and module.testerFacts ~= nil and module.testerFacts[name] == true
end

function work.IsTester(module)
	return C_AddOns.GetAddOnMetadata(module.addon, "X-Toolkit-Build") == "tester"
end

-- A tester build is a beta when its version, the tag, holds "alpha" or "beta" in any case: the packager's rule for a
-- pre-release (BigWigsMods/packager release.sh, file_type). Any other, a missing version included, is a release, which keeps
-- less. A working build's stamp is never read here: the tester stamp is the gate.
function work.IsRelease(module)
	if not work.IsTester(module) then return false end
	local version = C_AddOns.GetAddOnMetadata(module.addon, "Version")
	version = type(version) == "string" and version:lower() or ""
	return not (version:find("alpha", 1, true) or version:find("beta", 1, true))
end

-- Whether a list a module may leave out names the event.
local function Listed(list, event)
	return list ~= nil and list[event] ~= nil and list[event] ~= false
end

-- A release keeps less than a beta, never something a beta lacks: a beta keeps the release's lists too.
local function Kept(module, event)
	if not module.tester then return true end
	if Listed(RELEASE_KEEP, event) or Listed(module.releaseKeep, event) then return true end
	if module.release then return false end
	return Listed(TESTER_KEEP, event) or (event == "zone" and Fact(module, "place")) or Listed(module.testerKeep, event)
end

-- This character's number on the account. The number is kept in the character's own saved table and the account's keeps
-- only how many were given, so the account's file, the one a player sends, names no character.
function work:Character(module)
	local own, account = module.characterSaved, module.saved
	if not (own and account) then return nil end
	if not own.character then
		account.characters = (account.characters or 0) + 1
		own.character = account.characters
	elseif (account.characters or 0) < own.character then
		-- An account table that lost its count takes it back, so the next new character is not given a number in use.
		account.characters = own.character
	end
	return own.character
end

-- What a find or a session says of the character in place of who it is: class and race IDs, level, and each
-- profession's skill line with its rank ("164:210,185:75"), sorted so equal skills read equal.
function work.CharacterFacts()
	local _, _, class = UnitClass("player")
	local _, _, race = UnitRace("player")
	local skills = {}
	for _, index in pairs({ GetProfessions() }) do
		local _, _, rank, _, _, _, line = GetProfessionInfo(index)
		if line then skills[#skills + 1] = ("%d:%d"):format(line, rank or 0) end
	end
	table.sort(skills)
	return class, race, UnitLevel("player") or 0, table.concat(skills, ",")
end

-- The player's own characters as me-1, me-2; other players as peer-1, peer-2, this session only. Real names are not kept.
function work:CharacterLabel(module)
	if not module.tester then return UnitName("player") or "?" end
	local number = self:Character(module)
	return number and "me-" .. number or "me"
end

local peerLabels = {}
local function PeerLabel(name)
	if not peerLabels[name] then
		local count = 0
		for _ in pairs(peerLabels) do count = count + 1 end
		peerLabels[name] = "peer-" .. (count + 1)
	end
	return peerLabels[name]
end

-- A line's key and value pairs with other players labelled: a module writes a player's name only under "name" or "target".
local function Labelled(...)
	local count, list = select("#", ...), { ... }
	for index = 1, count, 2 do
		local key, value = list[index], list[index + 1]
		if (key == "name" or key == "target") and type(value) == "string" and value ~= "-" then list[index + 1] = PeerLabel(value) end
	end
	return unpack(list, 1, count)
end

-- IDs first, since both addons place things by them; names follow for a reader.
local function ZoneLine()
	local mapID = C_Map.GetBestMapForUnit("player")
	local info = mapID and C_Map.GetMapInfo(mapID)
	local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
	local areas = position and C_MapExplorationInfo.GetExploredAreaIDsAtPosition(mapID, position)
	-- A dungeon or raid has no map on this client, so its ID is what places the player (docs/rules.md, "Working build helpers").
	local inInstance, kind = IsInInstance()
	if not inInstance then
		return "map", mapID, "areas", areas and table.concat(areas, ",") or nil, "zone", info and info.name or "?", "subzone", GetSubZoneText() or ""
	end
	return "map", mapID, "areas", areas and table.concat(areas, ",") or nil, "zone", info and info.name or "?",
		"subzone", GetSubZoneText() or "", "instance_type", kind, "instance_id", work.Describe((select(8, GetInstanceInfo())))
end

-- Context every log keeps while watching: the zone, the input in use, and each screenshot, the player's way to mark
-- a moment.
-- Each game event's line: its event name, then the function giving its pairs, called only for a line that is kept.
local CONTEXT_EVENTS = {
	ZONE_CHANGED_NEW_AREA = { "zone", ZoneLine },
	ZONE_CHANGED = { "zone", ZoneLine },
	ZONE_CHANGED_INDOORS = { "zone", ZoneLine },
	GAME_PAD_ACTIVE_CHANGED = { "input", function(isActive) return "device", isActive and "gamepad" or "mouse_keyboard" end },
	SCREENSHOT_SUCCEEDED = { "screenshot", function() return "file", "WoWScrnShot_" .. date("%m%d%y_%H%M%S") end },
}

-- The zone for a session or watch line: always in a working build, in a tester build only for a module that takes the place.
local function LinePlace(module)
	if module.tester and not Fact(module, "place") then return end
	return ZoneLine()
end

-- Where the player stands, as pairs, so every module says it one way; a tester build gives each fact only to a module
-- that takes it (module.testerFacts).
function work:Place(module)
	local tester = work.IsTester(module)
	local pairsList = {}
	local mapID = (not tester or Fact(module, "place")) and C_Map.GetBestMapForUnit("player") or nil
	if mapID then
		pairsList[#pairsList + 1], pairsList[#pairsList + 2] = "map", mapID
		local position = (not tester or Fact(module, "position")) and C_Map.GetPlayerMapPosition(mapID, "player")
		if position then pairsList[#pairsList + 1], pairsList[#pairsList + 2] = "pos", ("%.3f,%.3f"):format(position:GetXY()) end
	end
	pairsList[#pairsList + 1], pairsList[#pairsList + 2] = "instance", (IsInInstance()) and true or false
	return unpack(pairsList)
end

-- The character's level and profession ranks, which the game does not have yet when the session line is written.
local characterLines = {}
local function LogCharacter(module)
	if not core:IsLogging(module) then return end
	local _, _, level, skills = work.CharacterFacts()
	local line = core.LogLine("character", "level", level, "skills", skills ~= "" and skills or nil)
	if line == characterLines[module.addon] then return end
	characterLines[module.addon] = line
	core:Log(module, line)
end

-- The game's own CPU measurement, read as Blizzard's AddonList.lua (GetAddonMetricPercent) reads it.
local function ProfilerLine(addon)
	if not (C_AddOnProfiler and C_AddOnProfiler.IsEnabled()) then return nil end
	local metric = Enum.AddOnProfilerMetric
	local function Share(which)
		local app, overall = C_AddOnProfiler.GetApplicationMetric(which), C_AddOnProfiler.GetOverallMetric(which)
		local own = C_AddOnProfiler.GetAddOnMetric(addon, which)
		local total = app - overall + own
		return total > 0 and own / total * 100 or 0
	end
	return core.LogLine("cpu", "avg_ms", C_AddOnProfiler.GetAddOnMetric(addon, metric.SessionAverageTime),
		"share_pct", Share(metric.SessionAverageTime), "recent_pct", Share(metric.RecentAverageTime),
		"peak_ms", C_AddOnProfiler.GetAddOnMetric(addon, metric.PeakTime),
		"over_1ms", C_AddOnProfiler.GetAddOnMetric(addon, metric.CountTimeOver1Ms),
		"over_5ms", C_AddOnProfiler.GetAddOnMetric(addon, metric.CountTimeOver5Ms),
		"over_10ms", C_AddOnProfiler.GetAddOnMetric(addon, metric.CountTimeOver10Ms),
		"over_50ms", metric.CountTimeOver50Ms and C_AddOnProfiler.GetAddOnMetric(addon, metric.CountTimeOver50Ms) or nil,
		"over_100ms", metric.CountTimeOver100Ms and C_AddOnProfiler.GetAddOnMetric(addon, metric.CountTimeOver100Ms) or nil)
end

local function DeviceLine()
	local width, height = GetPhysicalScreenSize()
	local pad = C_GamePad and C_GamePad.IsEnabled()
	return core.LogLine("device", "locale", GetLocale(), "screen", ("%sx%s"):format(tostring(width), tostring(height)),
		"ui_scale", UIParent and UIParent:GetEffectiveScale(), "gamepad", pad and "on" or "off",
		"pad_device", pad and C_GamePad.GetActiveDeviceID() or nil)
end

-- Memory as Blizzard's AddOns list reads it (AddonList.lua: UpdateAddOnMemoryUsage, then GetAddOnMemoryUsage), once
-- MEMORY_SETTLE_SECONDS after login and once at logout, so a session's growth shows.
local MEMORY_SETTLE_SECONDS = 10
local memoryAtLogin = {}

local function OwnMemory(addon)
	return GetAddOnMemoryUsage and GetAddOnMemoryUsage(addon) or nil
end

local function SampleMemoryAtLogin(module)
	if not UpdateAddOnMemoryUsage then return end
	core:UpdateMemory()
	memoryAtLogin[module.addon] = OwnMemory(module.addon)
	-- The game's profiler runs on through a reload, so this reading less the session header's is the login's work.
	local cpu = ProfilerLine(module.addon)
	if cpu then core:Log(module, cpu) end
end

local function MemoryLine(addon)
	local now, start = OwnMemory(addon), memoryAtLogin[addon]
	if not now then return nil end
	return core.LogLine("memory", "own_kb", math.floor(now + 0.5), "login_kb", start and math.floor(start + 0.5),
		"login_after_s", MEMORY_SETTLE_SECONDS, "growth_kb", start and math.floor(now - start + 0.5),
		"all_lua_mb", collectgarbage("count") / 1024)
end

local function WriteTimings(module)
	-- A zone held at logout has nothing of the session after it.
	core:DropContext(module)
	core:UpdateMemory()
	-- A release keeps the CPU and memory lines but no timings, which are the beta's to measure.
	local lines = module.release and {} or work:TimingLines(module)
	local cpu, memory = ProfilerLine(module.addon), MemoryLine(module.addon)
	if #lines == 0 and not cpu and not memory then return end
	local version, build = GetBuildInfo()
	core:Log(module, "")
	core:Log(module, date("%Y-%m-%d %H:%M:%S ") .. core.LogLine("perf session", "client", version, "build", build,
		"character", work:CharacterLabel(module), "level", UnitLevel("player") or 0), true)
	if cpu then core:Log(module, cpu) end
	if memory then core:Log(module, memory) end
	for _, line in ipairs(lines) do
		core:Log(module, line)
	end
end

-- One frame per module for its watch and its logout lines: the context lines every log keeps, then the handlers the module
-- listed. A module's frame writes to its own log only.
local watchHandlers, watchFrames = {}, {}

-- A tester build holds the zone until a line it places follows; a working build writes every context line as it comes.
local function LogContext(module, event, ...)
	if module.tester then return core:LogContext(module, core.LogLine(event, ...), event == "zone") end
	core:Log(module, core.LogLine(event, ...))
end

local function WatchEvent(module, event, ...)
	if event == "PLAYER_LOGOUT" then return WriteTimings(module) end
	local context = CONTEXT_EVENTS[event]
	if context and Kept(module, context[1]) then LogContext(module, context[1], context[2](...)) end
	if event == "PLAYER_ENTERING_WORLD" then
		LogCharacter(module)
		core:LogState(module)
	end
	local handler = watchHandlers[module.addon][event]
	if handler then
		local ok, problem = pcall(handler, ...)
		if not ok then
			if module.tester then problem = core.Scrub(tostring(problem)) end
			local line = core.LogLine("handler error", "event", event, "message", problem)
			core:Log(module, line)
			core:LogState(module)
			core:Debug(core.LogLine("handler error", "event", event, "message", problem, "module", module.title))
		end
	end
end

local function WatchFrame(module, handlers)
	local frame = watchFrames[module.addon]
	if not frame then
		frame = CreateFrame("Frame")
		watchFrames[module.addon] = frame
		frame:SetScript("OnEvent", function(_, event, ...) WatchEvent(module, event, ...) end)
	end
	watchHandlers[module.addon] = handlers
	frame:UnregisterAllEvents()
	for event in pairs(handlers) do frame:RegisterEvent(event) end
	for event in pairs(CONTEXT_EVENTS) do frame:RegisterEvent(event) end
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("PLAYER_LOGOUT")
end

function work:StartLog(module, saved, handlers)
	local tester = work.IsTester(module)
	module.tester, module.release = tester, work.IsRelease(module) or nil
	local fresh = core:StartLog(module, saved)
	-- Without its saved table a module keeps no log; a working build must not break over it.
	if not core:IsLogging(module) then return end
	handlers = handlers or {}
	if tester then
		-- A tester build runs only the handlers the module lists, so nothing is read for a line that is dropped: a release
		-- those in module.releaseWatch, a beta those and module.testerWatch's.
		local listed = {}
		for event, handler in pairs(handlers) do
			local beta = not module.release and Listed(module.testerWatch, event)
			if beta or Listed(module.releaseWatch, event) then listed[event] = handler end
		end
		handlers = listed
	else
		self:AddWorkingSection(module)
		if module.workingSection then core:ShowBuilds() end
	end
	WatchFrame(module, handlers)
	self:StartPeakWatch(module)
	if fresh then
		EventUtil.ContinueOnPlayerLogin(function()
			C_Timer.After(MEMORY_SETTLE_SECONDS, function() SampleMemoryAtLogin(module) end)
		end)
	end
	local version, build = GetBuildInfo()
	local class, race, level = work.CharacterFacts()
	core:Log(module, "")
	core:Log(module, date("%Y-%m-%d %H:%M:%S ") .. core.LogLine("session", "client", version, "build", build,
		"addon", C_AddOns.GetAddOnMetadata(module.addon, "Version") or "?", "character", self:CharacterLabel(module),
		"level", level, "class", class, "race", race,
		"build_kind", tester and "tester" or "working", LinePlace(module)), true)
	core:Log(module, DeviceLine())
	-- Read before the login's work: after a reload it still holds the session before, logout included.
	local cpu = ProfilerLine(module.addon)
	if cpu then core:Log(module, cpu) end
	if fresh then
		core:StartRun(module)
		if Kept(module, "watch on") then
			core:Log(module, date("%Y-%m-%d %H:%M:%S ") .. core.LogLine("watch on", LinePlace(module)), true)
		end
	end
	-- A save held at load, and so a share that stays off, shows in every build's log.
	if module.savedHeld then self:Trace(module, "saved held", "reason", module.savedHeld, "sharing", false) end
	if module.savedRepaired then self:Trace(module, "saved repaired", "which", module.savedRepaired) end
end

-- A line for the module's log while it is logging, built only then, and in a tester build only when its list keeps it.
function work:Trace(module, event, ...)
	if not (core:IsLogging(module) and Kept(module, event)) then return end
	if module.tester then return core:Log(module, core.LogLine(event, Labelled(...))) end
	core:Log(module, core.LogLine(event, ...))
end

-- Counts by name in one value, sorted, as name:count,... (the form of slow frame's ran=); nil for none. The names are strings
-- holding no "," or ":" (Ignored makes them so).
local function CountList(counts)
	local list = {}
	for name in pairs(counts) do list[#list + 1] = name end
	if #list == 0 then return nil end
	table.sort(list)
	for index, name in ipairs(list) do list[index] = name .. ":" .. counts[name] end
	return table.concat(list, ",")
end

-- Every event a module's frames receive, counted and written once a second as one line, so the log shows what fired
-- around a problem without each handler tracing it.
work.eventCounts = {}
function work:CountEvent(module, event)
	if not core:IsLogging(module) or module.tester then return end
	local state = self.eventCounts[module.addon]
	if not state then
		state = { counts = {} }
		self.eventCounts[module.addon] = state
	end
	state.counts[event] = (state.counts[event] or 0) + 1
	if not state.flushing then
		state.flushing = true
		C_Timer.After(1, function()
			state.flushing = false
			work:Trace(module, "events", "names", CountList(state.counts))
			state.counts = {}
		end)
	end
end

-- A module's own work in one frame, in a working build: its event handlers, its coalesced functions and what it reports
-- here. A frame of 5 ms or more is one "slow frame" line naming what ran and its tier, written on the frame after and
-- asked for only when the bar is crossed.
local SLOW_FRAME_MS, SLOW_FRAME_LINES, SLOW_FRAME_PARTS, LOGIN_SECONDS = 5, 40, 6, 10
-- Tiers by milliseconds, largest first; they follow the game's profiler buckets.
local TIERS = { { 100, "freeze" }, { 50, "hitch" }, { 10, "slow" }, { SLOW_FRAME_MS, "watch" } }
local function Tier(ms)
	for _, tier in ipairs(TIERS) do
		if ms >= tier[1] then return tier[2] end
	end
end

work.frameWork = {}
-- A module's frame sums, made when its log starts so the login seconds count from there.
local function FrameState(module)
	local state = work.frameWork[module.addon]
	if not state then
		state = { total = 0, parts = {}, lines = 0, since = GetTime(), seen = 0 }
		work.frameWork[module.addon] = state
	end
	return state
end

function work:FrameWork(module, name, ms)
	if not core:IsLogging(module) or module.tester then return end
	local state = FrameState(module)
	local now = GetTime()
	if state.at ~= now then
		state.at, state.total, state.topMs = now, 0, 0
		for part in pairs(state.parts) do state.parts[part] = nil end
	end
	local before = state.total
	state.total = before + ms
	local partMs = (state.parts[name] or 0) + ms
	state.parts[name] = partMs
	if partMs > state.topMs then state.top, state.topMs = name, partMs end
	-- The largest frame since the peak watch last looked, so a rise it finds reads beside what the kit timed.
	if state.total > state.seen then state.seen, state.seenPart = state.total, state.top end
	if before >= SLOW_FRAME_MS or state.total < SLOW_FRAME_MS then return end
	-- Login's frames are reported apart from play, so they are marked and do not use up the lines.
	local login = now - state.since < LOGIN_SECONDS
	if not login then
		if state.lines >= SLOW_FRAME_LINES then return end
		state.lines = state.lines + 1
	end
	local total, parts, stamp = state.total, state.parts, date("%H:%M:%S")
	RunNextFrame(function()
		-- The frame's whole sum, unless a later frame has begun to fill the table: then what was known at the crossing.
		local names = {}
		for part in pairs(parts) do names[#names + 1] = part end
		table.sort(names, function(left, right) return parts[left] > parts[right] end)
		local ran = {}
		for index = 1, math.min(#names, SLOW_FRAME_PARTS) do ran[index] = ("%s:%.1f"):format(names[index], parts[names[index]]) end
		local frameMs = state.at == now and state.total or total
		work:Trace(module, "slow frame", "at", stamp, "work_ms", frameMs, "tier", Tier(frameMs), "ran", table.concat(ran, ","),
			"login", login or nil, "capped", (not login and state.lines >= SLOW_FRAME_LINES) or nil)
	end)
end

-- The profiler's peak, looked at once a second: the client has no event for a new peak. A rise of 10 ms or more is one
-- "peak rose" line beside the kit's largest timed frame since the last look, so a gap is code the kit does not time.
-- The peak carries over a reload: only one above the peak at the start is written.
local PEAK_WATCH_SECONDS, PEAK_WATCH_MS, PEAK_WATCH_LINES = 1, 10, 40
work.peakWatch = {}
local function PeakNow(addon)
	return C_AddOnProfiler.GetAddOnMetric(addon, Enum.AddOnProfilerMetric.PeakTime)
end

function work:LookAtPeak(module)
	local watch = self.peakWatch[module.addon]
	if not (watch and core:IsLogging(module)) then return end
	local peak, state = PeakNow(module.addon), FrameState(module)
	local timed, part = state.seen, state.seenPart
	state.seen, state.seenPart = 0, nil
	if peak <= watch.peak then return end
	watch.peak = peak
	if peak < PEAK_WATCH_MS or watch.lines >= PEAK_WATCH_LINES then return end
	watch.lines = watch.lines + 1
	self:Trace(module, "peak rose", "to_ms", peak, "tier", Tier(peak), "timed_ms", timed, "timed_part", part,
		"login", GetTime() - state.since < LOGIN_SECONDS, "capped", watch.lines >= PEAK_WATCH_LINES or nil)
end

function work:StartPeakWatch(module)
	if module.tester or self.peakWatch[module.addon] then return end
	if not (C_AddOnProfiler and C_AddOnProfiler.IsEnabled() and C_Timer.NewTicker) then return end
	FrameState(module)
	self.peakWatch[module.addon] = { peak = PeakNow(module.addon), lines = 0 }
	C_Timer.NewTicker(PEAK_WATCH_SECONDS, function() work:LookAtPeak(module) end)
end

function work:DispatchEvent(module, handlers, event, ...)
	self:CountEvent(module, event)
	local handler = handlers[event]
	if not handler then return end
	if not core:IsLogging(module) or module.tester then return handler(...) end
	local started = debugprofilestop()
	handler(...) -- an error leaves this frame's sum without the handler's time; it is not caught, so errors read as before
	self:FrameWork(module, event, debugprofilestop() - started)
end

-- The kit sets the frame's one OnEvent, which counts the event for the log and runs handlers[event](...).
-- options: unit = { EVENT = "player" }, later = { EVENT = true }.
function work:EventFrame(module, handlers, options)
	options = options or {}
	local frame = CreateFrame("Frame")
	for event in pairs(handlers) do
		local unit = options.unit and options.unit[event]
		-- A game update that drops an event makes the module slower, not broken (Blizzard_Console.lua guards the same way).
		if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then
			work:Trace(module, "event skipped", "name", event, "reason", "not_a_client_event")
		elseif unit then
			frame:RegisterUnitEvent(event, unit)
		elseif not (options.later and options.later[event]) then
			frame:RegisterEvent(event)
		end
	end
	frame:SetScript("OnEvent", function(_, event, ...)
		return work:DispatchEvent(module, handlers, event, ...)
	end)
	return frame
end

-- Wraps a working-build command: a header with the module's own lines from details(), the command, then its lines shown.
function work:LoggedCommand(module, action, run, details)
	return function(text)
		if not core:IsLogging(module) then return run(text) end
		local version, build = GetBuildInfo()
		local _, faction = UnitFactionGroup("player")
		core:Log(module, "")
		core:StartView(module)
		core:Log(module, date("%Y-%m-%d %H:%M:%S ") .. core.LogLine("command", "name",
			"/" .. (module.command or module.addon:lower()) .. " " .. action), true)
		core:Log(module, core.LogLine("context", "client", version, "build", build,
			"addon", C_AddOns.GetAddOnMetadata(module.addon, "Version") or "?", "character", self:CharacterLabel(module),
			"faction", faction, "level", UnitLevel("player")))
		for _, line in ipairs(details and details() or {}) do
			core:Log(module, line)
		end
		run(text)
		core:ShowLog(module)
	end
end

work.timings = {}

function work:TimeMs(module, name, ms)
	-- A release writes no timings, so it keeps none.
	if module.release then return end
	local record = self.timings[module.addon]
	if not record then
		record = { order = {} }
		self.timings[module.addon] = record
	end
	local entry = record[name]
	if not entry then
		entry = { count = 0, total = 0, max = 0 }
		record[name] = entry
		record.order[#record.order + 1] = name
	end
	entry.count, entry.total = entry.count + 1, entry.total + ms
	if ms > entry.max then entry.max = ms end
end

-- Times a call that began at started (from debugprofilestop()).
function work:Time(module, name, started)
	self:TimeMs(module, name, debugprofilestop() - started)
end

function work:TimingLines(module)
	local lines, record = {}, self.timings[module.addon]
	for _, name in ipairs(record and record.order or {}) do
		local entry = record[name]
		lines[#lines + 1] = core.LogLine("timing", "name", name, "runs", entry.count, "avg_ms", entry.total / entry.count,
			"max_ms", entry.max, "total_ms", entry.total)
	end
	return lines
end

-- Any number of calls run fn once, with no arguments: on the next frame, as Blizzard's RunNextFrame does, or after
-- delay seconds. A burst of events then costs one run. With maxWait set, each call restarts the wait, so fn runs once
-- the calls have stopped for delay seconds, and never later than maxWait seconds after the first call of the burst. While
-- the module logs, each run is timed under name. It returns the function to call and a second one that ends the burst
-- waiting, with no run, so a later call starts a new burst with a new deadline.
function work:Coalesce(module, fn, delay, name, maxWait)
	local pending, first, epoch = nil, nil, 0
	local function Run(mine)
		if mine ~= epoch then return end
		pending = nil
		if not work:IsLogging(module) then return fn() end
		local started = debugprofilestop()
		fn()
		work:Time(module, name or "coalesced", started)
		work:FrameWork(module, "coalesced:" .. (name or "unnamed"), debugprofilestop() - started)
	end
	local function Call()
		if maxWait then
			local now = GetTime()
			if pending then
				if now - first >= maxWait then return end
				pending:Cancel()
			else
				first = now
			end
			local mine = epoch
			pending = C_Timer.NewTimer(math.min(delay or 0, first + maxWait - now), function() Run(mine) end)
		elseif not pending then
			pending = true
			local mine = epoch
			C_Timer.After(delay or 0, function() Run(mine) end)
		end
	end
	local function Cancel()
		epoch = epoch + 1
		if type(pending) == "table" then pending:Cancel() end
		pending = nil
	end
	return Call, Cancel
end

-- Options pages are data built from Blizzard's controls, so every page matches. The data shape follows
-- AceConfig's options tables; the row kinds and fields are in docs/rules.md, "Options".

-- Why the player cannot chat, in Blizzard's words, or nil while chat is open. Disabled chat, a muted account and an age
-- verification restriction all count, as Blizzard's Social settings page counts them
-- (Blizzard_SettingsDefinitions_Frame/Social.lua, GetDisableChatValue); the strings are that page's and the Communities
-- Chat tab's (Blizzard_Communities/CommunitiesFrame.lua, ValidateDisplayMode). A client without the calls reads as open.
function work.ChatBlock()
	local social = C_SocialRestrictions
	if not social then return nil end
	if social.IsAgeVerificationRestricted and social.IsAgeVerificationRestricted() == true then
		return social.IsAgeVerificationRestrictedMinor and social.IsAgeVerificationRestrictedMinor()
			and OPTION_TOOLTIP_DISABLE_CHAT_AGE_RESTRICTED_MINOR
			or OPTION_TOOLTIP_DISABLE_CHAT_AGE_RESTRICTED_UNVERIFIED
	end
	if social.IsMuted and social.IsMuted() == true then return ERR_PARENTAL_CONTROLS_CHAT_MUTED end
	if social.IsChatDisabled and social.IsChatDisabled() == true then return RESTRICT_CHAT_MESSAGE_SUPPRESSED end
	return nil
end

-- Tooltip text of a row: its tooltip, one line per option for a choice, then its note. The tooltip is the
-- only place addon text can sit beside a Blizzard control without a row of our own.
local function RowTooltip(row)
	local lines = { row.tooltip }
	for _, choice in ipairs(row.kind == "choice" and row.values or {}) do
		-- Each option as a gold heading over its sentence, the way Blizzard's tooltips set a name over its text;
		-- settings text takes no colons.
		if choice.description then
			lines[#lines + 1] = "\n" .. NORMAL_FONT_COLOR:WrapTextInColorCode(choice.label)
			lines[#lines + 1] = choice.description
		end
	end
	lines[#lines + 1] = row.note
	return #lines > 0 and table.concat(lines, "\n") or nil
end

-- A row the share's chat decides (row.chat) takes its tooltip from a function, which Blizzard's settings accept: the row's
-- text, then the reason in red while chat is unavailable, as Blizzard's Disable Chat row sets it.
local function ChatTooltip(row)
	local text = RowTooltip(row)
	if not row.chat then return text end
	return function()
		local reason = work.ChatBlock()
		if not reason then return text or "" end
		return (text and text .. "\n\n" or "") .. RED_FONT_COLOR:WrapTextInColorCode(reason)
	end
end

-- A choice is Blizzard's slider whose value is the option's position. The setting reads and writes
-- through this table, so the module's saved value stays its own and an unknown saved value reads as the default.
local function ChoiceStore(db, values, default)
	local function position(value)
		for index, choice in ipairs(values) do
			if choice.value == value then return index end
		end
	end
	local defaultPosition = assert(position(default), "a choice row's default must be one of its values")
	return setmetatable({}, {
		__index = function(_, key) return position(db[key]) or defaultPosition end,
		__newindex = function(_, key, index) db[key] = values[index].value end,
	}), defaultPosition
end

local VAR_TYPES = { boolean = "Boolean", number = "Number", string = "String" }

-- One order on every page; each section says its place. The lead block is first and has no header, as the rows that
-- open Blizzard's Controls page have none (Controls.lua). A section still titled Keybindings comes last.
local SECTION_PLACES = { lead = 0, sources = 1, features = 2, blizzard = 3, keys = 4 }

-- Blizzard's sections in the order of its own Settings pages, read from the game's order table
-- (GameplaySettingsGroup.lua); a page not in it, such as Audio,
-- comes after those, in the order the module lists it.
local function BlizzardOrder(heading)
	local order = CUSTOM_GAMEPLAY_SETTINGS_ORDER
	return order and order[heading] or math.huge
end

local function OrderedSections(sections)
	local ordered, lead = {}, false
	for index, section in ipairs(sections) do
		local rank = assert(SECTION_PLACES[section.place], ("section %q needs a place: lead, sources, features or blizzard"):format(
			tostring(section.heading)))
		-- One lead block at most, and only it goes without a header: a second unheaded block would read as part of the section above.
		if section.place == "lead" then
			assert(not section.heading and not section.tooltip and not lead, "one lead section at most, with no heading")
			lead = true
		else
			assert(section.heading, "only the lead section has no heading")
		end
		-- A sources section is exactly one row of the kit's source choices, plus any rows under it (sharing).
		if section.place == "sources" then
			assert(section.rows[1] and section.rows[1].kind == "choice",
				("section %q: the source choice comes first"):format(section.heading))
			local choices = 0
			for _, row in ipairs(section.rows) do
				if row.kind == "choice" then
					assert(work.sourceChoiceSets[row.values], ("section %q: the choice must come from SourceChoices"):format(section.heading))
					choices = choices + 1
				end
			end
			assert(choices == 1, ("section %q needs exactly one source choice"):format(section.heading))
		end
		if section.place == "blizzard" and section.heading == SETTINGS_KEYBINDINGS_LABEL then rank = SECTION_PLACES.keys end
		ordered[#ordered + 1] = { section = section, rank = rank, index = index,
			blizzard = section.place == "blizzard" and BlizzardOrder(section.heading) or 0 }
	end
	table.sort(ordered, function(left, right)
		if left.rank ~= right.rank then return left.rank < right.rank end
		if left.blizzard ~= right.blizzard then return left.blizzard < right.blizzard end
		return left.index < right.index
	end)
	for index, entry in ipairs(ordered) do ordered[index] = entry.section end
	return ordered
end

-- Source choices are the kit's: names, openings and the friends line, so every module reads the same.
-- The module gives its own whole sentences, since a sentence built around a slotted word cannot be
-- translated well.

-- Solo is below Self Found: this character alone, where Self Found is every character of the player's.
work.SOURCE_LEVEL = { SOLO = 0, SELF = 1, FRIENDS = 2, PUBLIC = 3 }
local SOURCE_CHOICES = {
	{ value = 0, name = L["Solo Self Found"], opening = L["Close range."], text = function(spec) return spec.solo end },
	{ value = 1, name = L["Self Found"], opening = L["Short range."], text = function(spec) return spec.self end },
	{ value = 2, name = FRIENDS, opening = L["Medium range."],
		text = function(spec) return spec.friends and L["Also tracks what your party, guild and friends find."] end },
	{ value = 3, name = L["Public"], opening = L["Long range."], text = function(spec) return spec.public end },
}

-- Values from here are marked, so BuildOptions can refuse source choices built by hand.
work.sourceChoiceSets = setmetatable({}, { __mode = "k" })

function work:SourceChoices(spec)
	assert(type(spec.self) == "string", "SourceChoices needs spec.self, the module's sentence for what it tracks alone")
	local choices = {}
	self.sourceChoiceSets[choices] = true
	for _, choice in ipairs(SOURCE_CHOICES) do
		local text = choice.text(spec)
		if text then
			choices[#choices + 1] = { value = choice.value, label = choice.name,
				description = spec.openings == false and text or (choice.opening .. " " .. text) }
		end
	end
	return choices
end

-- Whether friends' finds count at the options' level: one rule for what the share takes in and what a module shows.
function work.TakesFriends(options)
	return (options.sourceLevel or work.SOURCE_LEVEL.FRIENDS) >= work.SOURCE_LEVEL.FRIENDS
end

-- Share My Finds is one switch for the account, as the finds are the account's: kept per character, a character with it on
-- sent what one with it off had found. A character's own older answer is taken once: off turns the account's off.
function work:SharesFinds(module)
	local account, character = module.saved, module.characterSaved
	if not account then return true end
	if character and character.shareFinds ~= nil then
		if character.shareFinds == false then account.shareFinds = false end
		character.shareFinds = nil
	end
	return account.shareFinds ~= false
end

-- The Share My Finds row alone, for a module whose finds have no levels. spec: shareTooltip, shareNote.
function work:ShareRow(module, spec)
	return { kind = "checkbox", key = "shareFinds", account = true, label = L["Share My Finds"], default = true, tooltip = spec.shareTooltip,
		note = spec.shareNote, chat = "unavailable", onChange = function()
			local share = self.shares[module.addon]
			if share then share:Update() end
		end }
end

-- The two rows a module that keeps finds puts first in its sources section: whose finds show (sourceLevel) and whether its
-- own are sent (shareFinds), under the same keys, defaults and label in every module.
-- spec: SourceChoices' fields, label ("Track Recipes From"), shareTooltip, shareNote and onChange for the level.
function work:SourceRows(module, options, spec)
	local choices = self:SourceChoices(spec)
	-- A saved level the module does not offer (Public, while no data ships) becomes the nearest one below it that it does.
	if type(options.sourceLevel) == "number" then
		local nearest = choices[1].value
		for _, choice in ipairs(choices) do
			if choice.value <= options.sourceLevel then nearest = choice.value end
		end
		options.sourceLevel = nearest
	end
	local shareRow = self:ShareRow(module, spec)
	-- chat = "note": the Solo and Self steps need no chat and stay changeable, so the row is not greyed; its tooltip says why
	-- the Friends and Public steps do nothing while chat is unavailable.
	return { kind = "choice", key = "sourceLevel", label = spec.label, values = choices, chat = "note",
		default = spec.friends and work.SOURCE_LEVEL.FRIENDS or work.SOURCE_LEVEL.SELF,
		onChange = function()
			shareRow.onChange()
			if spec.onChange then spec.onChange() end
		end }, shareRow
end

-- Greys a row while the checkbox it belongs to is off, the way Blizzard's child rows grey, without
-- SetParentInitializer: that writes a field Options search reads unprotected, and the taint reaches what search shows.
-- The change is heard by the parent setting's variable, the same event Blizzard's children listen for.
local function PutUnder(initializer, variable, parent)
	initializer:Indent()
	initializer:AddModifyPredicate(function() return parent:GetValue() end)
	initializer:AddEvaluateStateCVar(variable)
end

function work:BuildOptions(module, db, sections)
	local category, layout, settings, checkboxes = module.category, module.layout, {}, {}
	for _, section in ipairs(OrderedSections(sections)) do
		if section.heading then layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(section.heading, section.tooltip)) end
		for _, row in ipairs(section.rows) do
			local setting, initializer
			local store, default = db, row.default
			-- A row for the whole account is kept in the account's table, whichever character's page this is.
			if row.account and module.saved then
				if row.key == "shareFinds" then work:SharesFinds(module) end
				store = module.saved
			end
			if row.kind == "choice" then store, default = ChoiceStore(store, row.values, row.default) end
			if row.key and row.chat == "unavailable" then
				-- Defaults ignores a modify predicate, so the setter refuses it while chat is unavailable; Blizzard calls getter
				-- and setter under securecallfunction (Blizzard_Setting.lua, SecureGetValueDerived). Trap: never a function as
				-- default or name. ProxySettingMixin:Init calls it unprotected, tainting the SettingsPanel.settings entry that
				-- every action button's click walks (Settings.GetValue("lockActionBars")): UseAction blocked, Deck, 71309.
				setting = Settings.RegisterProxySetting(category, module.addon .. "_" .. row.key,
					Settings.VarType[VAR_TYPES[type(default)]], row.label, default,
					function()
						if store[row.key] == nil then return default end
						return store[row.key]
					end,
					function(value)
						if not work.ChatBlock() then store[row.key] = value end
					end)
				settings[row.key] = setting
			elseif row.key then
				setting = Settings.RegisterAddOnSetting(category, module.addon .. "_" .. row.key, row.key, store,
					Settings.VarType[VAR_TYPES[type(default)]], row.label, default)
				settings[row.key] = setting
			end
			if row.kind == "checkbox" then
				initializer = Settings.CreateCheckbox(category, setting, ChatTooltip(row))
			elseif row.kind == "choice" then
				-- Blizzard's standard slider: addon-owned dropdowns and rows taint the Gamepad UI.
				local options = Settings.CreateSliderOptions(1, #row.values, 1)
				options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(index)
					return row.values[index] and row.values[index].label or ""
				end)
				initializer = Settings.CreateSlider(category, setting, options, ChatTooltip(row))
			elseif row.kind == "keybinding" then
				-- Blizzard's own key binding row, as the Controls page shows the Interact Key (Controls.lua).
				local bindingIndex = C_KeyBindings.GetBindingIndex(row.binding)
				if bindingIndex then
					-- No search tag of ours either: one written by addon code taints the search that reads it.
					-- Not CreateKeybindingEntryInitializer: run by an addon, it leaves functions of ours on the row that
					-- Options search calls unprotected. The template and data are the ones it passes.
					initializer = Settings.CreateElementInitializer("KeyBindingFrameBindingTemplate",
						{ bindingIndex = bindingIndex, search = true })
					layout:AddInitializer(initializer)
				else
					-- A binding the game does not know leaves no row; say so rather than lose it unseen.
					work:Print(("%s: no key binding %s, so its row is left out."):format(module.title, tostring(row.binding)))
				end
			end
			if row.chat then
				-- Re-read when the game says chat was turned on or off, as Blizzard's own settings rows are (Social.lua).
				initializer:AddEvaluateStateFrameEvent("CHAT_DISABLED_CHANGED")
				initializer:AddEvaluateStateFrameEvent("CHAT_DISABLED_CHANGE_FAILED")
				if row.chat == "unavailable" then
					initializer:AddModifyPredicate(function() return work.ChatBlock() == nil end)
				end
			end
			if setting and row.onChange then
				setting:SetValueChangedCallback(function(_, value)
					row.onChange(row.kind == "choice" and row.values[value].value or value)
				end)
			end
			if row.under then
				-- A child built before its parent would silently stay a top-level, always-clickable row.
				local parent = assert(checkboxes[row.under], ("row %q: under %q must name a checkbox listed above it"):format(
					tostring(row.key), tostring(row.under)))
				PutUnder(initializer, module.addon .. "_" .. row.under, parent)
			end
			if row.kind == "checkbox" then checkboxes[row.key] = setting end
		end
	end
	return settings
end

-- A working build turns on the toolkit page's Working Build rows. Its own development commands are typed in chat
-- (`/command help` lists them), with no rows on its page.
function work:AddWorkingSection(module)
	if module.workingSection or not module.finished then return end
	local command = self.commands[module.command or ""]
	local hasCommands = false
	for _, entry in ipairs(command and command.entries or {}) do
		if entry.troubleshooting then hasCommands = true end
	end
	if not (hasCommands or core:IsLogging(module)) then return end
	module.workingSection = true
	core:ShowBuilds()
end

function work:FinishModule(module)
	local command = self.commands[module.command or ""]
	if command then
		local rows = {}
		for _, entry in ipairs(command.entries) do
			-- help has no row: a row never shows a slash command, and typing it still works.
			if entry.action ~= "" and entry.action ~= "help" and not entry.troubleshooting then
				table.insert(rows, entry)
			end
		end
		if #rows > 0 then
			module.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L["Commands"],
				L["Type these in chat, or run them here. /%s help lists them all."]:format(command.name)))
			for _, entry in ipairs(rows) do
				-- The button's click handler gets the button, not typed words: run it as the bare command.
				module.layout:AddInitializer(CreateSettingsButtonInitializer(
					entry.label or ("/" .. command.name .. " " .. entry.action), entry.button or L["Run"], function() entry.run("") end,
					entry.note and (entry.description .. "\n" .. entry.note) or entry.description, false))
			end
		end
	end
	module.finished = true
	work:AddWorkingSection(module)
end

-- One table of entries drives the chat help and the Commands rows; troubleshooting entries show in chat help only. Full
-- slash names, not aliases, since clashes resolve unpredictably (ChatFrameUtil.lua imports SlashCmdList).
work.commands = {}

-- Rows in Blizzard's own help shape, "/command <arguments> - What it does", with the command in the
-- device's color. help itself is not listed. The chat frame indents a wrapped line on its own.
local function AddEntries(rows, command, troubleshooting)
	local any = false
	for _, entry in ipairs(command.entries) do
		if (entry.troubleshooting or false) == troubleshooting and entry.action ~= "help" then
			if troubleshooting and not any then
				table.insert(rows, NORMAL_FONT_COLOR:WrapTextInColorCode(L["Troubleshooting"]))
			end
			any = true
			local slash = "/" .. command.name .. (entry.action ~= "" and " " .. entry.action or "")
				.. (entry.usage and " " .. entry.usage or "")
			table.insert(rows, ("%s%s - %s"):format(troubleshooting and ALIGN or "", InDeviceColor(command.module, slash), entry.description))
		end
	end
end

function work:PrintHelp(name)
	local command = self.commands[name]
	local rows = {}
	AddEntries(rows, command, false)
	AddEntries(rows, command, true)
	core:PrintBlock(L["%s commands:"]:format(command.title), rows)
end

function work:Dispatch(name, message)
	local command = self.commands[name]
	local action, arguments = strtrim(message or ""):match("^(%S*)%s*(.-)$")
	action = action:lower()
	for _, entry in ipairs(command.entries) do
		if entry.action == action then
			entry.run(arguments)
			return
		end
	end
	self:PrintHelp(name)
end

local function SetSlashHandler(name)
	local key = "BOLTGRIP_" .. name:upper()
	_G["SLASH_" .. key .. "1"] = "/" .. name
	SlashCmdList[key] = function(message)
		work:Dispatch(name, message)
	end
end

-- name is optional: without it the slash word is the module's command (NewModule). The kit adds the
-- "open the options" entry first and "help" last, unless the table has its own.
function work:RegisterCommands(module, name, entries)
	if type(name) == "table" then
		name, entries = nil, name
	end
	name = (name or module.command or module.addon):lower()
	module.command = name
	if work.IsTester(module) then
		-- Development commands are the developer's own: a tester build has none. What a report needs of a module's
		-- state is in its log (LogState).
		for index = #entries, 1, -1 do
			if entries[index].troubleshooting then table.remove(entries, index) end
		end
	end
	local hasHelp, hasOptions = false, false
	for _, entry in ipairs(entries) do
		hasHelp = hasHelp or entry.action == "help"
		hasOptions = hasOptions or entry.action == ""
	end
	if not hasOptions then
		table.insert(entries, 1, { action = "", description = L["Open the options"], run = function()
			work:OpenOptions(module)
		end })
	end
	if not hasHelp then
		table.insert(entries, { action = "help", description = L["List these commands"],
			note = L["Prints these commands in your chat window, with what each one does."], run = function()
			work:PrintHelp(name)
		end })
	end
	self.commands[name] = { name = name, title = module.title, entries = entries, module = module }
	SetSlashHandler(name)
	core:RegisterCommand(module, name, function(rest) work:Dispatch(name, rest) end)
end

-- Sharing between players who run the same module (docs/sharing.md). The library owns the transport, the
-- batch checks and the log lines; a module supplies its row shape. Each share has its own frame and its own AceComm object.
local MAX_WIRE_NUMBER = 2 ^ 32 -- IDs, revisions and times on the wire are unsigned 32 bit
local RECEIVE_LIMIT = 6000 -- larger replies are rejected before decoding
local MAX_ROWS = 64
local REQUEST_TIMEOUT = 30
local REQUEST_RETRIES = 2 -- re-asks after a timeout
local MAX_CHAIN_REPLIES = 64 -- replies taken for one request; then the peer waits its turn again (a probe, before MINOR 134)
local NO_COLLECTION_ID = "0-0" -- what a player who does not share sends in place of their collection's ID
local MAX_COLLECTION_ID_LENGTH = 32
local COLLECTION_ID_RANGE = 1000000000 -- a collection ID is its creation time and a random number below this
local MAX_CACHED_REPLIES = 4
local REPLY_DELAY = 3 -- seconds a channel's probes are collected before one answer goes out
-- Seconds the group or guild must stay unchanged before a hello goes out. A party forms in a burst of roster events, and
-- a hello sent before the other player is in it reaches no one. The number is common practice for this handshake, not
-- measured here.
local HELLO_HOLD_OFF = 3
-- The longest a hello waits for the changes to stop, so a roster that never settles (a raid) still gets one. Five times
-- the hold-off; a chosen number, not measured.
local HELLO_MAX_WAIT = 15
-- Which friends already known to be online a forced refresh greets: every one, or those heard from this session.
local FRIENDS_ALL, FRIENDS_ANSWERED = "all", "answered"
local WHISPER_ERROR_WINDOW = 10 -- seconds after a send in which the game's "no such player" line counts
local CLOCK_SKEW = 300 -- seconds a peer's clock may run ahead
local MAX_PREFIX_LENGTH = 16 -- the client's limit for an addon message prefix
-- Message kinds, the first letter of every message. The letters are the wire format.
local KIND = { HELLO = "H", ANSWER = "A", OFFER = "O", GET = "G", DATA = "D", VALIDATE = "V", RESULT = "R" }
local DISCOVERY_CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }
local SHARE_EVENTS = {
	"GROUP_ROSTER_UPDATE", "GROUP_JOINED", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
	"FRIENDLIST_UPDATE", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED",
	"BN_CONNECTED", "BN_DISCONNECTED", "CHAT_SERVER_RECONNECTED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_SYSTEM",
}
-- AceComm-3.0 (MINOR 14, SendCommMessage) sends a text of up to 255 bytes as one message and splits a longer one into
-- chunks of 254 bytes after a control byte: first, next or last, with no number. A lost middle chunk leaves a shorter
-- message glued around the gap, so a reply is sized to one message.
local ONE_MESSAGE = 255
local CHUNK_BYTES = ONE_MESSAGE - 1
local CHUNK_FIRST, CHUNK_NEXT, CHUNK_LAST = "\001", "\002", "\003"
-- Group delivery, beside whisper delivery so the two can be compared in play (docs/sharing.md, "Group delivery").
local GROUP_KIND = { WAY = "W", FOLLOW = "F", GET = "Q", DATA = "B" }
local GROUP_VERSION = 1
local WAY_WHISPER, WAY_GROUP = "whisper", "group"
-- A peer that follows on several channels is sent to on the first it shares: the smallest audience first.
local GROUP_CHANNELS = { "PARTY", "RAID", "INSTANCE_CHAT", "GUILD" }
-- Generations: each session numbers its rows under one of its own (docs/sharing.md, "Generations").
local BASE64URL = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_" -- RFC 4648, section 5
local GENERATION_LENGTH = 16 -- 12 bytes of base64url, unpadded
local GENERATION_FIELD = "^ (" .. ("[%w%-_]"):rep(GENERATION_LENGTH) .. ")(.*)$"
-- Time 0 in the first word: no session makes it.
local NO_GENERATION = ("A"):rep(GENERATION_LENGTH)
-- The transport's version, after the module's protocol in both prefixes. A letter, so no prefix of a released kit,
-- which ends in the protocol's digits, is one of these: the two never hear each other.
local TRANSPORT = "g"
local MAX_RANDOM = 2 ^ 31 - 1
-- A chosen bound, not a measured one: one entry for each session whose generation peers heard.
local MAX_LEDGER = 4096

work.shares = {} -- by addon name
local Share = {}

work.wire = {}
local wire = work.wire
wire.MAX = MAX_WIRE_NUMBER
wire.CLOCK_SKEW = CLOCK_SKEW

function wire.ID(value)
	return type(value) == "number" and value > 0 and value < MAX_WIRE_NUMBER and value == math.floor(value)
end

function wire.Number(value)
	return type(value) == "number" and value >= 0 and value < MAX_WIRE_NUMBER
end

function wire.Coordinate(value)
	return type(value) == "number" and value >= 0 and value <= 1
end

function wire.Flag(value)
	return type(value) == "boolean"
end

-- A time a peer reports: not further ahead than a skewed clock explains.
function wire.Time(value)
	return wire.ID(value) and value <= GetServerTime() + CLOCK_SKEW
end

function wire.Name(value, maxLength)
	return type(value) == "string" and #value <= maxLength and not value:find("[%c|]")
end

function wire.Optional(check, value, ...)
	return value == nil or check(value, ...)
end

local function Trace(share, event, ...)
	work:Trace(share.module, "share " .. event, ...)
end

-- Counts for the one share session line at logout.
local function Count(share, key, amount)
	share.counts[key] = share.counts[key] + (amount or 1)
end

-- A message ignored or a row refused, counted by reason for the session line. A sender can repeat one at will, enough to fill a
-- tester build's 4,000 lines, so a tester build writes only the first of each reason a session, which a copy taken mid-session
-- or a crash still holds; a working build writes each.
-- A module's reason is meant to be a fixed literal (sharing.md, "The module's part"), but may be anything. Anything but a string
-- or number is NOT_TEXT; a control character, "|" or a separator of the session line's list is written ";" before counting, so
-- two reasons are never one name and none splits a line; it is cut to MAX_COLLECTION_ID_LENGTH bytes, the longest name the
-- wire takes for an ID, as the log does not bound a value. Past MAX_ROWS reasons for one event, the most one batch can give,
-- the rest count as OTHER_REASONS with no line in any build: literals never reach it, and reasons built from rows stop at one
-- batch's worth.
local NOT_TEXT, OTHER_REASONS = "not_text", "other"
local function Ignored(share, event, reason, ...)
	local kind = type(reason)
	reason = (kind == "string" or kind == "number") and tostring(reason):sub(1, MAX_COLLECTION_ID_LENGTH):gsub("[%c|,:]", ";")
		or NOT_TEXT
	local reasons = share.ignored[event]
	local first = reasons[reason] == nil
	if first then
		share.reasonCount[event] = (share.reasonCount[event] or 0) + 1
		if share.reasonCount[event] > MAX_ROWS then reason, first = OTHER_REASONS, false end
	end
	reasons[reason] = (reasons[reason] or 0) + 1
	if first or not share.module.tester and reason ~= OTHER_REASONS then Trace(share, event, "reason", reason, ...) end
end

-- A validation, on either side: a peer can bring one again as each answer lands, or by changing generation. A confirmation explains
-- nothing later, and a reset, the cause of a re-ask from 0, needs only its first from each sender: a tester build writes that and
-- counts the rest by outcome on the session line. One key per trusted sender reset, which the guild roster, the friends list and
-- the session's groups bound.
local function Resets(share, event, sender, reset, ...)
	if share.module.tester then
		local written = share.resetsWritten[event]
		if not reset or written[sender] then
			local counted, outcome = share.resetCounts[event], reset and "reset" or "kept"
			counted[outcome] = (counted[outcome] or 0) + 1
			return
		end
		written[sender] = true
	end
	Trace(share, event, ...)
end

-- The messages AceComm makes of a text (SendCommMessage).
local function Chunks(bytes)
	return bytes <= ONE_MESSAGE and 1 or math.ceil(bytes / CHUNK_BYTES)
end

local function NewCollectionID()
	return ("%d-%d"):format(GetServerTime(), math.random(COLLECTION_ID_RANGE))
end

-- The words go in one by one: three 32-bit words as one Lua number would lose the low bits to the double's 53. The time
-- only makes a generation unlikely to repeat; it orders nothing.
local function NewGeneration()
	local bytes = {}
	for _, word in ipairs({ GetServerTime(), math.random(MAX_RANDOM), math.random(MAX_RANDOM) }) do
		for shift = 3, 0, -1 do bytes[#bytes + 1] = math.floor(word / 256 ^ shift) % 256 end
	end
	local text = {}
	for index = 1, #bytes, 3 do
		local group = bytes[index] * 65536 + bytes[index + 1] * 256 + bytes[index + 2]
		for shift = 3, 0, -1 do
			local digit = math.floor(group / 64 ^ shift) % 64 + 1
			text[#text + 1] = BASE64URL:sub(digit, digit)
		end
	end
	return table.concat(text)
end

-- Made at file load, so a crash and relaunch, which roll the saved counter back, always give a new one.
local GENERATION = NewGeneration()

local function Encode(rows)
	local bytes = C_EncodingUtil.SerializeCBOR(rows)
	local compressed = bytes and C_EncodingUtil.CompressString(bytes, Enum.CompressionMethod.Deflate)
	return compressed and C_EncodingUtil.EncodeBase64(compressed)
end

local function Decode(text)
	if #text > RECEIVE_LIMIT then return nil end
	local compressed = C_EncodingUtil.DecodeBase64(text)
	local bytes = compressed and C_EncodingUtil.DecompressString(compressed, Enum.CompressionMethod.Deflate)
	if not bytes or #bytes > EXPANDED_LIMIT then return nil end
	return C_EncodingUtil.DeserializeCBOR(bytes)
end

-- The step a reply that did not decode to a table failed at, for the log. Apart from Decode, which must read as the
-- released kit's (tests/wire_spec.lua); each client call is guarded, as a peer's bytes can make one raise.
local function FailedStep(text)
	if #text > RECEIVE_LIMIT then return "too_big" end
	local ok, compressed = pcall(C_EncodingUtil.DecodeBase64, text)
	if not (ok and compressed) then return "base64" end
	local bytes
	ok, bytes = pcall(C_EncodingUtil.DecompressString, compressed, Enum.CompressionMethod.Deflate)
	if not (ok and bytes) then return "inflate" end
	if #bytes > EXPANDED_LIMIT then return "too_big" end
	local value
	ok, value = pcall(C_EncodingUtil.DeserializeCBOR, bytes)
	return (not ok or value == nil) and "cbor" or "not_table"
end

-- Every kind but the way and follow messages names a generation after the collection ID: the sender's own, or for a
-- request the one asked of. A validation request names the saved generation after it.
local function ParseHeader(message)
	local kind, id, rest = message:match("^(%u) (%d+%-%d+)(.*)$")
	if not kind or #id > MAX_COLLECTION_ID_LENGTH then return nil end
	local generation, saved
	if kind ~= GROUP_KIND.WAY and kind ~= GROUP_KIND.FOLLOW then
		generation, rest = rest:match(GENERATION_FIELD)
		if kind == KIND.VALIDATE and generation then saved, rest = rest:match(GENERATION_FIELD) end
		if not rest then return nil end
	end
	local number
	number, rest = rest:match("^ (%d+)(.*)$")
	number = tonumber(number)
	if not number or number >= MAX_WIRE_NUMBER then return nil end
	return kind, id, generation, number, rest, saved
end

-- A client call read for the log: "n/a" where this client lacks it or the value is secret.
local function Reading(fn, ...)
	if type(fn) ~= "function" then return "n/a" end
	local value = fn(...)
	if issecretvalue(value) then return "n/a" end
	return value
end

-- Whether a sender is this player, by Blizzard's rule (NameUtil.IsPlayerMe, Blizzard_FrameXMLUtil/Camelot/NameUtil.lua): the
-- unmodified name and the second part both equal. A chat sender holds them joined by a hyphen (NameUtil.SplitPlayerNameIntoParts).
-- A sender with no second part has nothing to compare ours with, so it is ours when it equals our first part, as it was
-- before this client's second part was known. The one test for every sender the share compares with itself.
local NAME_SEPARATOR = "-"
local function SplitSender(sender)
	local head, tail = sender:match("^([^" .. NAME_SEPARATOR .. "]+)" .. NAME_SEPARATOR .. "(.*)$")
	return head or sender, tail
end
local function OwnParts()
	local name, second = (UnitNameUnmodified or UnitName)("player")
	if issecretvalue(name) or issecretvalue(second) or not name then return nil end
	-- UnitName may already hold the two parts joined.
	if not second or second == "" then
		local head, tail = SplitSender(name)
		return head, tail
	end
	return name, second
end
-- The two parts of a character's name are joined by the client's own separator (NameUtil.GetUnmodifiedUnitFullName); in this
-- client a chat sender holds them joined by a space, measured in game. The client's constant is read; a space is the fallback.
local function SurnameSeparator()
	local separators = Constants and Constants.CharacterNameSeparatorConsts
	return separators and separators.CHARACTERNAME_SURNAME_SEPARATOR or " "
end
local function IsOwnSender(sender)
	if issecretvalue(sender) then return false end
	local name, second = OwnParts()
	if not name then return false end
	if second and sender == name .. SurnameSeparator() .. second then return true end
	local head, tail = SplitSender(sender)
	return head == name and (tail == nil or tail == second)
end

local function IsGroupMember(name)
	if UnitInParty(name) then return true end
	local index = UnitInRaid(name)
	return not issecretvalue(index) and index ~= nil
end

local function IsGuildMemberByName(name)
	return IsInGuild() and C_GuildInfo.MemberExistsByName(name)
end

-- spec: protocol (a number in both prefixes), kinds (set of row kinds this version reads), wire(entry, context)
-- -> row, validate(row) -> ok[, reason], merge(rows) -> whether anything changed, sending(), receiving(), and
-- optionally changed() after a request's rows were merged and prefix, a shorter name when the addon's is too long.
function work:NewShare(module, spec)
	-- With options (a function returning the table SourceRows writes) the rules are the kit's: own finds are sent while
	-- the account's Share My Finds is on, and friends' are taken at Friends and above.
	if spec.options then
		-- A module with no saved table of the kit's keeps its answer where its options are.
		spec.sending = spec.sending or function()
			if module.saved then return work:SharesFinds(module) end
			return spec.options().shareFinds ~= false
		end
		spec.receiving = spec.receiving or function() return work.TakesFriends(spec.options()) end
	end
	assert(type(spec.protocol) == "number" and type(spec.kinds) == "table" and type(spec.wire) == "function"
		and type(spec.validate) == "function" and type(spec.merge) == "function"
		and type(spec.sending) == "function" and type(spec.receiving) == "function",
		"NewShare: protocol, kinds, wire, validate, merge, sending and receiving are required (docs/sharing.md)")
	-- A module loaded again in the same Lua state replaces its share; the old one stops listening.
	local existing = self.shares[module.addon]
	if existing then
		existing:Connect(false)
		existing.frame:UnregisterAllEvents()
	end
	assert(spec.prefix == nil or type(spec.prefix) == "string", "NewShare: prefix must be a string")
	local prefix = (spec.prefix or module.addon) .. spec.protocol .. TRANSPORT
	assert(#prefix + 1 <= MAX_PREFIX_LENGTH, ("NewShare: the prefix %sD is over %d characters"):format(prefix, MAX_PREFIX_LENGTH))
	local share = setmetatable({
		module = module, spec = spec, prefix = prefix, dataPrefix = prefix .. "D", testPrefix = prefix .. "T",
		revisions = {}, ledger = {}, friends = {}, waiting = {}, replied = {}, cachedReplies = {}, whispered = {}, unreachable = {},
		replyTimers = {}, replying = {}, bnetPresence = {}, changedFriends = {}, inWorld = IsLoggedIn() == true, peersSeen = {},
		chains = {}, chunks = {}, catchUp = {}, follows = {}, groupPeers = {}, offeredBy = {}, groupSends = {}, flights = {},
		validated = {}, helloDue = {}, announced = {}, announcing = {}, announceGeneration = {},
		counts = { hellos_sent = 0, hellos_heard = 0, offers_sent = 0, offers_heard = 0, requests_answered = 0,
			batches_received = 0, batches_changed = 0, rows_received = 0, rows_rejected = 0, gave_up = 0, dropped = 0,
			group_sent = 0, group_joined = 0, passive_received = 0, group_ignored = 0,
			data_arrived = 0, sends_refused = 0,
			probe_party = 0, probe_raid = 0, probe_instance = 0, probe_guild = 0, probe_whisper = 0,
			own_party = 0, own_raid = 0, own_instance = 0, own_guild = 0 },
		ignored = { ["probe ignored"] = {}, ["data ignored"] = {}, ["request ignored"] = {}, ["validation ignored"] = {},
			["row rejected"] = {}, ["batch rejected"] = {}, ["request dropped"] = {} },
		resetsWritten = { validation = {}, validated = {} }, resetCounts = { validation = {}, validated = {} }, reasonCount = {},
	}, { __index = Share })
	self.shares[module.addon] = share
	-- The connection events are registered while the share is connected (Share:UpdateEvents).
	local handlers, later = {
		PLAYER_ENTERING_WORLD = function(...) share:OnEvent("PLAYER_ENTERING_WORLD", ...) end,
		PLAYER_LOGOUT = function() share:LogSession() end,
		CHAT_MSG_ADDON = function(...) share:OnChunk(...) end,
		CHAT_DISABLED_CHANGED = function() share:OnChatChanged() end,
		CHAT_DISABLED_CHANGE_FAILED = function() share:OnChatChanged() end,
	}, { CHAT_MSG_ADDON = true }
	for _, event in ipairs(SHARE_EVENTS) do
		handlers[event] = function(...) share:OnEvent(event, ...) end
		later[event] = true
	end
	share.frame = self:EventFrame(module, handlers, { later = later })
	return share
end

function Share:UpdateEvents()
	for _, event in ipairs(SHARE_EVENTS) do
		if self.enabled then self.frame:RegisterEvent(event) else self.frame:UnregisterEvent(event) end
	end
	-- Every addon's messages reach it, so it listens only while the log is on, to count the ones on our prefixes. A
	-- release keeps a log too, and does not listen.
	if self.enabled and work:IsLogging(self.module) and not self.module.release then
		self.frame:RegisterEvent("CHAT_MSG_ADDON")
	else
		self.frame:UnregisterEvent("CHAT_MSG_ADDON")
	end
end

-- Loads the saved exchange (db.exchange: collection ID, revision counter, the revision received from each peer)
-- and the session's revision log. each(add) calls add(entry, context) for every entry of the module's own
-- found layer; an entry with no revision gets the next one.
function Share:Load(db, each)
	if not db.exchange then
		db.exchange = { id = NewCollectionID(), revision = 0, received = {} }
	end
	local exchange = db.exchange
	self.exchange = exchange
	-- A cursor saved without `reread` may sit past an unreadable reply that was never read; rows already held merge to nothing.
	if exchange.reread ~= 1 then
		exchange.received, exchange.reread = {}, 1
	end
	-- The generation each cursor in `received` was taken under.
	exchange.receivedGeneration = exchange.receivedGeneration or {}
	-- The save holds the generation of the last session that saved, at the tip it saved. A crashed session saved
	-- nothing, so its generation never enters the ledger and a receiver holding it starts again.
	if exchange.generation ~= GENERATION then
		if exchange.generation and exchange.exposed then
			exchange.ledger = exchange.ledger or {}
			table.insert(exchange.ledger, { exchange.generation, exchange.revision })
			if #exchange.ledger > MAX_LEDGER then table.remove(exchange.ledger, 1) end
			Trace(self, "generation kept", "generation", exchange.generation, "tip", exchange.revision, "ledger", #exchange.ledger)
		end
		exchange.generation, exchange.exposed = GENERATION, nil
	end
	wipe(self.ledger)
	for _, kept in ipairs(exchange.ledger or {}) do self.ledger[kept[1]] = kept[2] end
	wipe(self.revisions)
	local unrevised, added, held, shared = {}, {}, {}, 0
	each(function(entry, context)
		if added[entry] then return end
		added[entry] = true
		-- A row is one revision: a reply with more rows than revisions is refused by every receiver, which moves past it.
		-- Two saves merged by hand, each numbered from 1, hold one revision twice; the later entry is numbered again.
		if entry.rev and held[entry.rev] then
			entry.rev, shared = nil, shared + 1
		end
		if entry.rev then held[entry.rev] = true end
		local row = { rev = entry.rev, entry = entry, context = context }
		table.insert(entry.rev and self.revisions or unrevised, row)
	end)
	table.sort(self.revisions, function(a, b) return a.rev < b.rev end)
	local highest = self.revisions[#self.revisions] and self.revisions[#self.revisions].rev or 0
	-- Renumbered under a new ID, so every peer asks again from 0: a peer's cursor may sit past replies it refused.
	if highest > exchange.revision or shared > 0 then
		exchange.id, exchange.revision = NewCollectionID(), math.max(highest, exchange.revision)
		Trace(self, "counter reset", "collection", exchange.id, "revision", exchange.revision,
			"reason", shared > 0 and "shared_revisions" or "behind_revisions", "renumbered", shared)
	end
	for _, row in ipairs(unrevised) do
		exchange.revision = exchange.revision + 1
		row.entry.rev, row.rev = exchange.revision, exchange.revision
		table.insert(self.revisions, row)
	end
	Trace(self, "loaded", "collection", exchange.id, "revision", exchange.revision, "entries", #self.revisions, "newly_numbered", #unrevised)
end

function Share:Mark(entry, context)
	local exchange = self.exchange
	exchange.revision = exchange.revision + 1
	entry.rev = exchange.revision
	table.insert(self.revisions, { rev = entry.rev, entry = entry, context = context })
	self:ScheduleOffer()
end

-- An entry the module dropped from its found layer: its row goes stale, so no reply holds it again.
function Share:Forget(entry)
	entry.rev = nil
	wipe(self.cachedReplies)
end

-- Rows after revision `after`, oldest first, up to `limit`; returns the rows and the revision they cover.
function Share:Since(after, limit)
	local rows, through = {}, after
	for _, row in ipairs(self.revisions) do
		-- Stale: the entry changed again and a newer row covers it.
		if row.rev > after and row.entry.rev == row.rev then
			if #rows >= limit then
				return rows, through
			end
			table.insert(rows, self.spec.wire(row.entry, row.context))
			through = row.rev
		end
	end
	return rows, self.exchange.revision
end

-- A refused batch. Group data no one asked for (passive) can come again at will, and may leave the position, so it is counted
-- by reason (Ignored), an unreadable one by its step; the reply to this player's own request is written each time, its tries
-- bounding it.
local function Rejected(share, passive, reason, step, ...)
	if passive then return Ignored(share, "batch rejected", step and (reason .. "_" .. step) or reason, ...) end
	Trace(share, "batch rejected", "reason", reason, ...)
end

-- Checks a received batch and hands the valid rows of known kinds to the module. Returns whether anything
-- changed and how many rows were dropped as invalid; nil for a batch that is not a list of rows (nothing written).
function Share:Merge(rows, maxRows, passive)
	local spec = self.spec
	if type(rows) ~= "table" then
		Rejected(self, passive, "not_a_list")
		return nil
	end
	if #rows > (maxRows or MAX_ROWS) then
		Rejected(self, passive, "too_many_rows", nil, "rows", #rows, "limit", maxRows or MAX_ROWS)
		return nil
	end
	local count, skipped, unknown = 0, 0, 0
	local known = {}
	for index, row in pairs(rows) do
		if not wire.ID(index) or index > #rows or type(row) ~= "table" then
			Rejected(self, passive, "not_a_table", nil, "row", index)
			return nil
		end
		-- One bad row is dropped, not the batch: the same batch would be refused every time it is asked for.
		if spec.kinds[row.k] then
			local ok, reason = spec.validate(row)
			if ok then
				known[#known + 1] = row
			else
				skipped = skipped + 1
				Ignored(self, "row rejected", reason or "failed_checks", "index", index, "kind", row.k)
			end
		else
			-- A kind a newer version added: skipped, not a reason to refuse the batch.
			unknown = unknown + 1
		end
		count = count + 1
	end
	if count ~= #rows then
		Rejected(self, passive, "gaps")
		return nil
	end
	if unknown > 0 then Trace(self, "rows skipped", "count", unknown, "reason", "unknown_kind") end
	local changed = spec.merge(known) and true or false
	Trace(self, "merged", "rows", #known, "of", #rows, "rejected", skipped, "changed", changed and true or false)
	return changed, skipped
end

-- The one gate: nothing connects while the player cannot chat, whatever the saved settings say. They are not touched, so
-- sharing resumes when chat is turned on (OnChatChanged).
function Share:Wanted()
	local open = work.ChatBlock() == nil
	if open ~= self.chatOpen then
		self.chatOpen = open
		Trace(self, "chat", "chat_available", open)
	end
	return open and not self.module.savedHeld and (self.spec.sending() or self.spec.receiving())
end

-- The game turned chat on or off (or failed to): read it again, connect or disconnect, and say what the client reports.
function Share:OnChatChanged()
	if not self.inWorld then return end
	self:TraceRestrictions(true)
	self:Update()
end

function Share:IsTrusted(name)
	return self.friends[name] or IsGuildMemberByName(name) or IsGroupMember(name)
end

function Share:Ready()
	if not self.enabled then return false end
	if C_ChatInfo.InChatMessagingLockdown() then
		self.deferred = true
		return false
	end
	return true
end

-- A whisper to someone the game cannot reach is answered with the system line ERR_CHAT_PLAYER_NOT_FOUND_S;
-- it is only read, so a failed name is not whispered again until it comes online or is heard from.
function Share:WhisperSent(target)
	self.whispered[target] = GetTime()
end

-- A watcher for one message's chunks: AceComm (MINOR 14) hands on ChatThrottleLib's didSend as a boolean and drops
-- the client's SendAddonMessageResult (ChatThrottleLib passes it as a third argument), so a chunk not sent is known but not why. One line per chunk not sent, found by
-- the bytes sent so far; returns whether this was the last chunk, whether every chunk was sent and how many there are.
function Share:SendWatch(text, channel, target)
	local chunks, notSent, failedChunk = Chunks(#text), 0, nil
	return function(sent, total, didSend)
		if didSend == false then
			local chunk = chunks == 1 and 1 or math.ceil(sent / CHUNK_BYTES)
			if chunk ~= failedChunk then
				failedChunk, notSent = chunk, notSent + 1
				Count(self, "sends_refused")
				Trace(self, "send failed", "kind", text:sub(1, 1), "channel", channel, "target", target, "chunk", chunk,
					"chunks", chunks, "sent_bytes", sent, "total_bytes", total)
			end
		end
		return sent >= total, notSent == 0, chunks
	end
end

-- A generation is in the ledger next session only if peers may have heard it, so the flag is saved before the first
-- message that carries it is queued, and a session that sent none adds nothing.
function Share:Expose(text)
	if not self.exchange.exposed and text:find(GENERATION, 1, true) then self.exchange.exposed = true end
end

-- done(allSent), if given, runs once the message's last chunk has gone.
function Share:Send(text, channel, target, done)
	if channel == "WHISPER" and self.unreachable[target] then
		Trace(self, "not sent", "target", target, "reason", "unreachable")
		return
	end
	self:Expose(text)
	Trace(self, "sent", "message", text, "channel", channel, "target", target)
	if text:sub(1, 1) == KIND.HELLO then Count(self, "hellos_sent") end
	local watch = self:SendWatch(text, channel, target)
	if channel == "WHISPER" then
		self.comm:SendCommMessage(self.prefix, text, channel, target, "BULK", function(name, sent, total, didSend)
			self:WhisperSent(name)
			local last, allSent = watch(sent, total, didSend)
			if last and done then done(allSent) end
		end, target)
	else
		self.comm:SendCommMessage(self.prefix, text, channel, target, "BULK", function(_, sent, total, didSend)
			local last, allSent = watch(sent, total, didSend)
			if last and done then done(allSent) end
		end)
	end
end

-- One message on the data prefix, by whisper (target) or to a channel (no target). Its queued line and its sent line, once
-- the last chunk has gone (AceComm's callback: bytes sent, bytes in all), give each way's rate and loss from the two logs.
-- done(allSent) runs then.
function Share:Transmit(text, channel, target, done)
	local started, watch = GetTime(), self:SendWatch(text, channel, target)
	local way = channel == "WHISPER" and WAY_WHISPER or WAY_GROUP
	local logging = work:IsLogging(self.module)
	self:Expose(text)
	-- A tester build drops the queued line, so it reads the header only for a sent line it keeps.
	if logging and not self.module.tester then
		local id, generation, after, through = text:match("^%u (%S+) (%S+) (%d+) ?(%d*)")
		Trace(self, "data queued", "kind", text:sub(1, 1), "way", way, "channel", channel, "name", target, "collection", id,
			"generation", generation, "from", tonumber(after), "to", tonumber(through), "bytes", #text)
	end
	self.comm:SendCommMessage(self.dataPrefix, text, channel, target, "BULK", function(name, sent, total, didSend)
		if target then self:WhisperSent(name) end
		local last, allSent, chunks = watch(sent, total, didSend)
		if not last then return end
		-- A tester build keeps only a send that failed or took more than one message: the rest are its routine.
		if logging and not (self.module.tester and allSent and chunks <= 1) then
			local id, generation, after, through = text:match("^%u (%S+) (%S+) (%d+) ?(%d*)")
			Trace(self, "data sent", "kind", text:sub(1, 1), "way", way, "channel", channel, "name", target, "collection", id,
				"generation", generation, "from", tonumber(after), "to", tonumber(through), "bytes", total, "chunks", chunks, "all_sent", allSent,
				"wait_ms", (GetTime() - started) * 1000)
		end
		done(allSent)
	end, target)
end

-- A reply is in flight for its sender until its last chunk has gone out. sentAll runs once every chunk was sent.
function Share:SendData(text, target, isReply, sentAll)
	if self.unreachable[target] then
		Trace(self, "not sent", "target", target, "reason", "unreachable")
		return
	end
	local flight = {}
	if isReply then self.replying[target], self.flights[target] = GetTime(), flight end
	self:Transmit(text, "WHISPER", target, function(allSent)
		-- Only its own send: a reply that outlasts REQUEST_TIMEOUT finishes after a newer one has started.
		if isReply then self:Land(target, flight) end
		if allSent and sentAll then sentAll() end
	end)
end

function Share:Land(name, flight)
	if self.flights[name] == flight then self.replying[name], self.flights[name] = nil, nil end
end

-- A group-eligible request answered on a channel: one send for each channel and range while it waits in the send queue,
-- which every request for that range joins. Each requester is in flight until it has gone, then gets its chain offer.
function Share:SendGroup(reply, channel, requester, after, chain)
	local key = ("%s %s %d"):format(channel, self.exchange.id, after)
	local flight = self.groupSends[key]
	self.replying[requester] = GetTime()
	if flight then
		flight.requesters[requester] = chain or false
		self.flights[requester] = flight
		flight.count = flight.count + 1
		Count(self, "group_joined")
		Trace(self, "group joined", "name", requester, "channel", channel, "from", after, "requesters", flight.count)
		return
	end
	flight = { requesters = { [requester] = chain or false }, count = 1 }
	self.groupSends[key], self.flights[requester] = flight, flight
	Count(self, "group_sent")
	self:Transmit(GROUP_KIND.DATA .. reply:sub(2), channel, nil, function(allSent)
		if self.groupSends[key] == flight then self.groupSends[key] = nil end
		for name, offer in pairs(flight.requesters) do
			self:Land(name, flight)
			if allSent and offer then offer() end
		end
		Trace(self, "group served", "channel", channel, "from", after, "requesters", flight.count, "all_sent", allSent)
	end)
end

function Share:OnSystem(message)
	if not next(self.whispered) or issecretvalue(message) then return end
	if not work.notFoundPattern then
		work.notFoundPattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$"
	end
	local now = GetTime()
	for target, sent in pairs(self.whispered) do
		if now - sent > WHISPER_ERROR_WINDOW then self.whispered[target] = nil end
	end
	local name = message:match(work.notFoundPattern)
	local sent = name and self.whispered[name]
	if sent then
		self.whispered[name] = nil
		self.unreachable[name] = true
		-- Whether the name came from a Battle.net friend, whose characterName is not yet seen to take a whisper here.
		local battleNet = false
		for _, names in pairs(self.bnetPresence) do
			if (names .. "\n"):find("\n" .. name .. "\n", 1, true) then battleNet = true end
		end
		Trace(self, "whisper paused", "name", name, "reason", "not_playing", "battle_net", battleNet)
		-- Asked again it would be sent nothing, while every player waiting stood behind its timeouts. It waits instead:
		-- the line can be late, for a whisper from before they came back, and the next message from them asks again.
		local peer = self.active
		if peer and peer.sender == name then
			self:FinishRequest()
			self:QueuePeer(name, peer.id, peer.generation, peer.tip)
		end
	end
end

-- A player who does not share offers revision 0, so no one asks for their finds, and no collection ID: the ID
-- is one per account, so it would tell a guild or group which characters are the same player.
function Share:Offer(kind)
	local exchange = self.exchange
	if not self.spec.sending() then return ("%s %s %s 0"):format(kind, NO_COLLECTION_ID, NO_GENERATION) end
	return ("%s %s %s %d"):format(kind, exchange.id, GENERATION, exchange.revision)
end

function Share:Broadcast(kind)
	local message = self:Offer(kind)
	local sent = 0
	if self.guild then self:Send(message, "GUILD") sent = sent + 1 end
	if self.home then self:Send(message, self.home) sent = sent + 1 end
	if self.instance then self:Send(message, "INSTANCE_CHAT") sent = sent + 1 end
	for name in pairs(self.friends) do
		if self.replied[name] and not IsGuildMemberByName(name) and not IsGroupMember(name) then
			self:Send(message, "WHISPER", name)
			sent = sent + 1
		end
	end
	Trace(self, "offer", "message", message, "targets", sent)
	Count(self, "offers_sent")
end

function Share:ScheduleOffer()
	wipe(self.cachedReplies)
	if not self.enabled then return end
	-- A trainer or merchant visit finds entries over many frames; one offer goes out once they stop, as answers do (REPLY_DELAY).
	if self.offerTimer then self.offerTimer:Cancel() end
	self.offerTimer = C_Timer.NewTimer(REPLY_DELAY, function()
		self.offerTimer = nil
		if self:Ready() then self:Broadcast(KIND.OFFER) end
	end)
end

-- The way this player sends: group only where a working build switched it (SetWay), never in a tagged build.
function Share:Way()
	if self.exchange and self.exchange.delivery == WAY_GROUP and not work.IsTester(self.module) then return WAY_GROUP end
	return WAY_WHISPER
end

-- Switches the way this player sends, for the account, and tells every channel joined. Call it from the module's
-- debug-only command. Returns the way now used.
function Share:SetWay(way)
	assert(way == WAY_WHISPER or way == WAY_GROUP, "SetWay: the way is \"whisper\" or \"group\"")
	if work.IsTester(self.module) then
		Trace(self, "way kept", "way", WAY_WHISPER, "reason", "tagged_build")
		return WAY_WHISPER
	end
	self.exchange.delivery = way == WAY_GROUP and WAY_GROUP or nil
	Trace(self, "way set", "way", way)
	if self:Ready() then
		for _, channel in ipairs(GROUP_CHANNELS) do
			if self:Joined(channel) then self:Announce(channel, way) end
		end
	end
	-- Not Ready: the hello that follows lockdown or connecting announces it, since the way last announced differs.
	return way
end

-- `announced[channel]` is the way of the last announce the client confirmed sent there, not queued: a refused send leaves
-- it owed. Sends on a channel finish in the order they were queued, so each success records its own way over an earlier
-- one, whatever is still waiting. A callback from before the channel was left or the share disconnected records nothing
-- (announceGeneration). `announcing` only stops the same way being queued twice in a row.
function Share:Announce(channel, way)
	if not self.spec.sending() then return end
	local last = self.announcing[channel]
	if last and last.way == way then return end
	local mine, generation = { way = way }, self.announceGeneration[channel] or 0
	self.announcing[channel] = mine
	self:Send(("%s %s %d %s"):format(GROUP_KIND.WAY, self.exchange.id, GROUP_VERSION, way), channel, nil, function(allSent)
		if self.announcing[channel] == mine then self.announcing[channel] = nil end
		if allSent and generation == (self.announceGeneration[channel] or 0) then self.announced[channel] = way end
	end)
end

-- Whether a hello to a channel carries the way: always for group, so a player who joined since hears it, and for whisper
-- when the last announce there said group. A channel never announced on reads as whisper, the way of every kit before.
-- Only a send changes what was announced, so nothing that drops a pending hello can lose the obligation.
function Share:AnnounceOwed(channel)
	local way = self:Way()
	return way == WAY_GROUP or way ~= (self.announced[channel] or WAY_WHISPER)
end

function Share:Joined(channel)
	if channel == "GUILD" then return self.guild and true or false end
	if channel == "INSTANCE_CHAT" then return self.instance and true or false end
	return channel == self.home
end

-- This player and name are both on the channel now.
function Share:Shares(channel, name)
	if not self:Joined(channel) then return false end
	if channel == "GUILD" then return IsGuildMemberByName(name) and true or false end
	return IsGroupMember(name)
end

-- What was agreed on a channel ends when this player leaves it.
function Share:Prune()
	for _, agreed in ipairs({ self.follows, self.groupPeers }) do
		for name, channels in pairs(agreed) do
			for channel in pairs(channels) do
				if not self:Joined(channel) then channels[channel] = nil end
			end
			if not next(channels) then agreed[name] = nil end
		end
	end
	-- What was announced on a channel ends when this player leaves it.
	for _, channel in ipairs(GROUP_CHANNELS) do
		if not self:Joined(channel) then
			self.announced[channel], self.announcing[channel] = nil, nil
			self.announceGeneration[channel] = (self.announceGeneration[channel] or 0) + 1
		end
	end
end

-- Whether this player follows sender's group sends on a channel they share now.
function Share:FollowsGroup(sender)
	local channels = self.follows[sender]
	if not channels then return false end
	for channel in pairs(channels) do
		if self:Shares(channel, sender) then return true end
	end
	return false
end

-- The channel a group send for name goes on: one it answered the announce on with group, and still shares.
function Share:GroupChannel(name)
	local channels = self:Way() == WAY_GROUP and self.groupPeers[name]
	if not channels then return nil end
	for _, channel in ipairs(GROUP_CHANNELS) do
		if channels[channel] and self:Shares(channel, name) then return channel end
	end
end

local function Agree(agreed, name, channel, value)
	agreed[name] = agreed[name] or {}
	agreed[name][channel] = value or nil
	if not next(agreed[name]) then agreed[name] = nil end
end

-- A sender's way on a channel (W), and a peer's whispered answer naming the way and version it follows there (F).
function Share:OnWay(kind, id, version, rest, channel, sender)
	local way, on = rest:match("^ (%l+) ?([%u_]*)$")
	if kind == GROUP_KIND.WAY then
		if channel == "WHISPER" or not way or on ~= "" then
			Ignored(self, "probe ignored", "bad_header", "name", sender)
			return
		end
		if id == self.exchange.id or IsOwnSender(sender) then return end
		local follows = way == WAY_GROUP and version == GROUP_VERSION and self.spec.receiving() and true or false
		Agree(self.follows, sender, channel, follows)
		local answer = follows and WAY_GROUP or WAY_WHISPER
		Trace(self, "way heard", "name", sender, "channel", channel, "way", way, "version", version, "follows", answer)
		self:Send(("%s %s %d %s %s"):format(GROUP_KIND.FOLLOW, id, GROUP_VERSION, answer, channel), "WHISPER", sender)
		return
	end
	if channel ~= "WHISPER" or not way or not DISCOVERY_CHANNELS[on] then
		Ignored(self, "probe ignored", "bad_header", "name", sender)
		return
	end
	local refused = id ~= self.exchange.id and "other_collection" or not self:Shares(on, sender) and "channel_not_shared"
	Trace(self, "way answer", "name", sender, "channel", on, "way", way, "version", version, "refused", refused or nil)
	if not refused then Agree(self.groupPeers, sender, on, way == WAY_GROUP and version == GROUP_VERSION) end
end

-- Builds the reply for one request: the most rows whose message fits ONE_MESSAGE, found by doubling the count from
-- one row, then halving the gap. A row too large for one message goes alone, split by AceComm. Cached per starting
-- revision, so a new entry clears it.
function Share:Reply(after)
	local cached = self.cachedReplies[after]
	if cached then return cached end
	local started = debugprofilestop()
	local message, through, fit, over, count = nil, nil, 0, MAX_ROWS + 1, 1
	while count > fit and count < over do
		local rows, covered = self:Since(after, count)
		local encoded = Encode(rows)
		if not encoded then return nil end
		local text = ("%s %s %s %d %d %s"):format(KIND.DATA, self.exchange.id, GENERATION, after, covered, encoded)
		if #text <= ONE_MESSAGE or count == 1 then
			message, through, fit = text, covered, count
			-- Every row left is in, or one row alone is over: no larger count fits.
			if #rows < count or #text > ONE_MESSAGE then break end
		else
			over = count
		end
		count = over > MAX_ROWS and math.min(count * 2, MAX_ROWS) or math.floor((fit + over) / 2)
	end
	if #message > ONE_MESSAGE then
		Trace(self, "reply split", "from", after, "to", through, "bytes", #message, "chunks", Chunks(#message))
	end
	-- A peer asking from every revision cannot grow the cache past a few replies.
	local held = 0
	for _ in pairs(self.cachedReplies) do held = held + 1 end
	if held >= MAX_CACHED_REPLIES then wipe(self.cachedReplies) end
	self.cachedReplies[after] = message
	work:Time(self.module, "share reply", started)
	return message
end

-- A receiver takes MAX_CHAIN_REPLIES replies for one request, then waits for a probe. One-message replies make a first
-- sync longer than that, so each requester's chain is counted and an offer whispered once the reply that ends one has
-- gone. A request from the same revision again is a retry and keeps the count.
function Share:ChainOffer(sender, after, through)
	local chain = self.chains[sender]
	if chain and after == chain.through then
		chain.count = chain.count + 1
	elseif not (chain and after == chain.after) then
		chain = { count = 1 }
		self.chains[sender] = chain
	end
	chain.after, chain.through = after, through
	if chain.count % MAX_CHAIN_REPLIES ~= 0 or through >= self.exchange.revision then return nil end
	return function() self:Send(self:Offer(KIND.OFFER), "WHISPER", sender) end
end

-- A receiver whose cursor was saved under an earlier generation asks whether it still holds. A ledger entry's revisions
-- up to its tip were saved, and every later session loaded them, so they still name the same rows. A generation not
-- in the ledger ended in a crash before it saved, or was evicted: its receiver starts again from 0.
function Share:AnswerValidation(sender, id, target, saved, cursor, rest)
	local exchange = self.exchange
	local inFlight = self.replying[sender]
	local refused = not self.spec.sending() and "sending_off" or rest ~= "" and "malformed"
		or id ~= exchange.id and "other_collection" or target ~= GENERATION and "other_generation"
		or inFlight and GetTime() - inFlight < REQUEST_TIMEOUT and "reply_in_flight"
	if refused then
		Ignored(self, "validation ignored", refused, "name", sender)
		return
	end
	local tip = self.ledger[saved]
	local accepted = tip and cursor <= tip and cursor or 0
	Resets(self, "validation", sender, accepted ~= cursor, "name", sender, "collection", id, "saved", saved, "cursor", cursor,
		"tip", tip, "accepted", accepted)
	self:SendData(("%s %s %s %d"):format(KIND.RESULT, id, GENERATION, accepted), sender, true)
end

function Share:FinishRequest()
	if self.active and self.active.timer then self.active.timer:Cancel() end
	self.active = nil
	if self.changedDirty then
		self.changedDirty = nil
		if self.spec.changed then self.spec.changed() end
	end
	self:NextPeer()
end

function Share:Ask(peer)
	-- Group delivery is asked for on a range's first try only: a retry, a timeout or an unreadable reply asks by whisper.
	local group = peer.retries == REQUEST_RETRIES and not peer.repair and not peer.validate and self:FollowsGroup(peer.sender)
	Trace(self, "asked", "name", peer.sender, "collection", peer.id, "generation", peer.generation, "from", peer.after,
		"to", peer.tip, "tries_left", peer.retries, "way", group and WAY_GROUP or WAY_WHISPER, "validate", peer.validate)
	self:WatchChunks(true)
	if peer.timer then peer.timer:Cancel() end
	local exchange = self.exchange
	if peer.validate then
		self:SendData(("%s %s %s %s %d"):format(KIND.VALIDATE, peer.id, peer.generation, exchange.receivedGeneration[peer.id],
			exchange.received[peer.id]), peer.sender)
	else
		self:SendData(("%s %s %s %d"):format(group and GROUP_KIND.GET or KIND.GET, peer.id, peer.generation, peer.after), peer.sender)
	end
	peer.timer = C_Timer.NewTimer(REQUEST_TIMEOUT, function()
		if self.active ~= peer then return end
		Trace(self, "no answer", "name", peer.sender)
		self:Retry(peer)
	end)
end

-- Asked again while tries remain; then given up, with the cursor where it was, until the peer's next probe.
function Share:Retry(peer)
	if peer.retries > 0 and self:Ready() and self:IsTrusted(peer.sender) then
		peer.retries = peer.retries - 1
		self:Ask(peer)
	else
		Trace(self, "gave up", "name", peer.sender)
		Count(self, "gave_up")
		self:FinishRequest()
	end
end

-- Where this player stands in a collection under a generation: the saved cursor when it was taken under that
-- generation, the cursor that generation's sender vouched for this session, or 0 for a collection with no cursor or one
-- saved before generations. Nil when the saved cursor must be validated first.
function Share:Position(id, generation)
	local exchange = self.exchange
	local cursor, under = exchange.received[id] or 0, exchange.receivedGeneration[id]
	if under == generation then return cursor end
	local validated = self.validated[id]
	if validated and validated.generation == generation then return validated.after end
	if cursor == 0 or not under then return 0 end
	return nil
end

-- A cursor and its generation are saved together, and only with the rows they cover.
function Share:Receive(id, generation, through)
	local exchange = self.exchange
	exchange.received[id], exchange.receivedGeneration[id] = through, generation
end

-- The sender's answer to a validation request: the saved cursor, or 0. Any other number is refused as 0, since one
-- past the cursor would skip rows.
function Share:Validated(peer, accepted)
	local cursor = self.exchange.received[peer.id] or 0
	local after = accepted == cursor and cursor or 0
	self.validated[peer.id] = { generation = peer.generation, after = after }
	Resets(self, "validated", peer.sender, after ~= cursor, "name", peer.sender, "collection", peer.id, "generation", peer.generation,
		"saved", self.exchange.receivedGeneration[peer.id], "cursor", cursor, "from", after)
	peer.validate, peer.after, peer.retries = nil, after, REQUEST_RETRIES
	if after < peer.tip then
		self:Ask(peer)
	else
		self:FinishRequest()
	end
end

-- One request at a time; the rest wait.
function Share:NextPeer()
	if self.active or not self:Ready() then return end
	-- The longest waiting first: a sender queued again at its cap goes behind every player already waiting, so two long
	-- syncs cannot keep a third out. A player the game says is not playing is passed over until heard from.
	while true do
		local sender, peer
		for name, waiting in pairs(self.waiting) do
			if not self.unreachable[name] and (not peer or waiting.order < peer.order) then sender, peer = name, waiting end
		end
		if not peer then return end
		self.waiting[sender] = nil
		local position = self:Position(peer.id, peer.generation)
		peer.after, peer.validate = position or 0, position == nil or nil
		if (peer.validate or peer.after < peer.tip) and self:IsTrusted(sender) then
			self.active = peer
			self:Ask(peer)
			return
		end
		Trace(self, "wait dropped", "name", sender, "reason", "nothing_to_ask_or_untrusted")
	end
end

function Share:QueuePeer(sender, id, generation, tip, repair)
	-- Revision 0 is a peer that does not share (Offer); it says nothing about our cursor for it.
	if tip == 0 then return end
	-- A catch-up set under the sender's earlier generation would ask under it.
	local catchUp = self.catchUp[sender]
	if catchUp and catchUp.generation ~= generation then
		catchUp.timer:Cancel()
		self.catchUp[sender] = nil
	end
	-- Group data is taken only from the first player heard offering a collection, while that player is still a friend,
	-- guild or group member, under the generation it offers now: another member offering the same ID cannot take it over.
	local bound = self.offeredBy[id]
	if not bound or not self:IsTrusted(bound.sender) then
		self.offeredBy[id] = { sender = sender, generation = generation }
	elseif bound.sender == sender then
		bound.generation = generation
	end
	-- A cursor under another generation is validated before any number is compared: after a crash the same revisions
	-- name other rows.
	local position = self:Position(id, generation)
	if position and position >= tip then return end
	local active = self.active
	local peer = active and active.sender == sender and active or self.waiting[sender]
	if peer and peer.id == id and peer.generation == generation then
		peer.tip = math.max(peer.tip, tip)
		return self:NextPeer()
	end
	self.queued = (self.queued or 0) + 1
	self.waiting[sender] = { sender = sender, id = id, generation = generation, tip = tip, retries = REQUEST_RETRIES, repair = repair,
		order = self.queued }
	Trace(self, "peer queued", "name", sender, "collection", id, "generation", generation, "tip", tip, "have", position,
		"behind_request", active and true or false)
	-- A request open under the sender's earlier generation can only be refused now.
	if peer and peer == active and peer.id == id then
		-- A peer can change generation at will: counted, the first written.
		Ignored(self, "request dropped", "new_generation", "name", sender)
		return self:FinishRequest()
	end
	self:NextPeer()
end

-- One answer per channel, REPLY_DELAY after the first probe, so probes that arrive together get one reply. A later probe
-- does not put it off: hellos that kept coming would leave every one of them unanswered.
function Share:ScheduleChannelReply(channel)
	if self.replyTimers[channel] then return end
	self.replyTimers[channel] = C_Timer.NewTimer(REPLY_DELAY, function()
		self.replyTimers[channel] = nil
		if self:Ready() then
			self:Send(self:Offer(KIND.ANSWER), channel)
			-- A player who joined since the channel's announce learns the way with the answer to its hello.
			if self:Way() == WAY_GROUP then self:Announce(channel, WAY_GROUP) end
		end
	end)
end

-- A message the client held back (chat lockdown) or hid (a secret sender) is dropped unread; only counted. A probe by
-- whisper is a friend's, so the lockdown's end greets every friend: which one it was may be secret.
function Share:Dropped(probeChannel)
	if not self.enabled then return end
	Count(self, "dropped")
	if probeChannel and not self:Ready() and (issecretvalue(probeChannel) or probeChannel == "WHISPER") then self.missedWhisper = true end
end

-- A message from a player shows they are playing, which ends a pause on whispers to them.
-- The pause is kept under the name as it was whispered, which is the sender as chat gave it or its short form.
function Share:Heard(sender, channel)
	local short = Ambiguate(sender, "none")
	if not (self.unreachable[sender] or self.unreachable[short]) then return end
	self.unreachable[sender], self.unreachable[short] = nil, nil
	-- Asked on at once only for a whisper. One heard on a channel may still be out of a whisper's reach, and each ask
	-- would raise the game's line again; their next offer asks.
	if channel == "WHISPER" then self:NextPeer() end
end

function Share:OnProbe(message, channel, sender)
	if issecretvalue(sender) or issecretvalue(message) then return self:Dropped(channel) end
	self:Heard(sender, channel)
	if not self:Ready() then return self:Dropped(self:IsTrusted(sender) and channel) end
	if channel == "WHISPER" then
		if not self:IsTrusted(sender) then
			Ignored(self, "probe ignored", "not_friend_guild_or_group", "name", sender)
			return
		end
	elseif not DISCOVERY_CHANNELS[channel] then
		Ignored(self, "probe ignored", "channel", "name", sender, "channel", channel)
		return
	end
	local kind, id, generation, revision, rest = ParseHeader(message)
	if kind == GROUP_KIND.WAY or kind == GROUP_KIND.FOLLOW then return self:OnWay(kind, id, revision, rest, channel, sender) end
	if not kind or rest ~= "" then
		Ignored(self, "probe ignored", "bad_header", "name", sender)
		return
	end
	-- Our own probe comes back on a group or guild channel; with sharing off it carries no ID to know it by.
	if id == self.exchange.id then self:TraceOwnID(sender) end
	if id == self.exchange.id or (id == NO_COLLECTION_ID and IsOwnSender(sender)) then return end
	Trace(self, "heard", "kind", kind, "name", sender, "channel", channel, "collection", id, "generation", generation, "revision", revision,
		"have", self:Position(id, generation))
	self.peersSeen[sender] = true
	if kind == KIND.HELLO then Count(self, "hellos_heard") elseif kind == KIND.OFFER then Count(self, "offers_heard") end
	if kind == KIND.HELLO then
		if channel == "WHISPER" then
			-- Friends outside guild and group: answer the prober directly.
			local now = GetTime()
			if not self.replied[sender] or now - self.replied[sender] >= REPLY_DELAY then
				self.replied[sender] = now
				self:Send(self:Offer(KIND.ANSWER), "WHISPER", sender)
			else
				Trace(self, "reply missing", "name", sender, "within_s", REPLY_DELAY)
			end
		else
			self:ScheduleChannelReply(channel)
		end
	elseif kind == KIND.ANSWER then
		self.replied[sender] = GetTime()
	elseif kind ~= KIND.OFFER then
		Ignored(self, "probe ignored", "unknown_kind", "name", sender, "kind", kind)
		return
	end
	if self.spec.receiving() then
		self:QueuePeer(sender, id, generation, revision)
	else
		Trace(self, "entries refused", "name", sender, "reason", "receiving_off")
	end
end

function Share:OnData(message, channel, sender)
	if issecretvalue(sender) or issecretvalue(message) then return self:Dropped() end
	self:Heard(sender, channel)
	if not self:Ready() then return self:Dropped() end
	local started = debugprofilestop()
	self:HandleData(message, channel, sender)
	work:Time(self.module, "share data", started)
end

function Share:HandleData(message, channel, sender)
	if channel ~= "WHISPER" then
		if message:sub(1, 1) == GROUP_KIND.DATA and DISCOVERY_CHANNELS[channel] then
			return self:HandleGroupData(message, channel, sender)
		end
		Ignored(self, "data ignored", "not_whisper", "name", sender, "channel", channel)
		return
	end
	if not self:IsTrusted(sender) then
		Ignored(self, "data ignored", "not_friend_guild_or_group", "name", sender)
		return
	end
	local kind, id, generation, after, rest, saved = ParseHeader(message)
	local exchange = self.exchange
	if kind == KIND.VALIDATE then
		self:AnswerValidation(sender, id, generation, saved, after, rest)
	elseif kind == KIND.GET or kind == GROUP_KIND.GET then
		local refused = not self.spec.sending() and "sending_off" or rest ~= "" and "malformed"
			or id ~= exchange.id and "other_collection" or generation ~= GENERATION and "other_generation"
			or after >= exchange.revision and "nothing_newer"
		if refused then
			Ignored(self, "request ignored", refused, "name", sender, "after", after or -1)
			return
		end
		-- One reply in flight per sender: each costs a few encodes and a place in the send queue, so a peer that
		-- asks faster than replies leave is not answered. A reply that never reports back stops counting after REQUEST_TIMEOUT.
		local inFlight = self.replying[sender]
		if inFlight and GetTime() - inFlight < REQUEST_TIMEOUT then
			Ignored(self, "request ignored", "reply_in_flight", "name", sender, "after", after)
			return
		end
		local reply = self:Reply(after)
		local through = reply and tonumber(reply:match("^%u %S+ %S+ %d+ (%d+)"))
		-- A plain request is always answered by whisper; a group-eligible one only from a peer that answered the announce.
		local channelTo = kind == GROUP_KIND.GET and self:GroupChannel(sender) or nil
		Trace(self, "request", "name", sender, "collection", id, "after", after, "to", through, "reply_bytes", reply and #reply or 0,
			"asked", kind == GROUP_KIND.GET and WAY_GROUP or WAY_WHISPER, "way", channelTo and WAY_GROUP or WAY_WHISPER)
		if reply then
			Count(self, "requests_answered")
			local chain = self:ChainOffer(sender, after, through)
			if channelTo then
				self:SendGroup(reply, channelTo, sender, after, chain)
			else
				self:SendData(reply, sender, true, chain)
			end
		end
	elseif (kind == KIND.DATA or kind == KIND.RESULT) and self.spec.receiving() then
		-- Accept only the answer to our own request, under the generation asked of: an older one's rows may be others.
		local peer = self.active
		if not peer or peer.sender ~= sender or peer.id ~= id or peer.generation ~= generation
			or (kind == KIND.RESULT) ~= (peer.validate or false) or (kind == KIND.DATA and peer.after ~= after)
			or (kind == KIND.RESULT and rest ~= "") then
			Ignored(self, "data ignored", "not_our_request", "name", sender, "kind", kind, "generation", generation)
			return
		end
		if kind == KIND.RESULT then return self:Validated(peer, after) end
		self:TakeReply(peer, sender, WAY_WHISPER, channel, id, after, rest)
	else
		Ignored(self, "data ignored", self.spec.receiving() and "other_kind" or "receiving_off", "name", sender, "kind", kind,
			"receiving", self.spec.receiving() and true or false)
	end
end

-- Group data is taken only from the sender that offered the collection, on a channel this player follows it on, at this
-- player's position. Any other is logged and left: the normal timers ask by plain request, so a lost message cannot set
-- off a burst of whispers across a guild.
function Share:HandleGroupData(message, channel, sender)
	local kind, id, generation, after, rest = ParseHeader(message)
	-- Our own group send comes back on the channel.
	if IsOwnSender(sender) or (kind and id == self.exchange.id) then return end
	local peer, bound = self.active, kind and self.offeredBy[id]
	local own = kind and peer and peer.sender == sender and peer.id == id and peer.generation == generation and not peer.validate
	local position = own and peer.after or kind and self:Position(id, generation)
	local refused = not kind and "bad_header" or not self.spec.receiving() and "receiving_off"
		or not (bound and bound.sender == sender) and "not_offering_sender"
		or bound.generation ~= generation and "other_generation"
		or not (self.follows[sender] and self.follows[sender][channel]) and "not_followed"
		or not self:IsTrusted(sender) and "not_friend_guild_or_group"
		or after ~= position and "other_position"
	if refused then
		Count(self, "group_ignored")
		Ignored(self, "data ignored", refused, "way", WAY_GROUP, "channel", channel, "name", sender,
			"collection", id, "from", after, "have", kind and position or nil)
		if refused == "other_position" and not own then self:CatchUp(sender, id, generation, tonumber(rest:match("^ (%d+)")) or 0) end
		return
	end
	if own then return self:TakeReply(peer, sender, WAY_GROUP, channel, id, after, rest) end
	self:TakePassive(sender, channel, id, generation, after, rest)
end

-- Reads one batch as every receiver does: the header, the size limits, the decode, rows against revisions, then the
-- module's checks and merge. Returns through, the step that failed to decode, and whether anything changed (nil: refused,
-- moved past); nothing for a bad header.
function Share:ReadBatch(sender, way, channel, id, after, rest, passive)
	local through, encoded = rest:match("^ (%d+) (%S+)$")
	through = tonumber(through)
	if not through or through <= after or through >= MAX_WIRE_NUMBER then
		Ignored(self, "data ignored", "bad_header", "name", sender, "way", way, "channel", channel)
		return nil
	end
	local ok, rows = pcall(Decode, encoded)
	local step = not (ok and type(rows) == "table") and FailedStep(encoded) or nil
	local count = not step and #rows or nil
	local changed, skipped
	-- A row is one revision, so a reply never holds more rows than the revisions it covers; one that does is refused.
	if step then
		-- A failure every build keeps; "received" below is the routine line.
		Rejected(self, passive, "unreadable", step, "step", step, "name", sender, "collection", id, "from", after, "to", through)
	elseif count > through - after then
		Rejected(self, passive, "more_rows_than_revisions", nil, "rows", count, "revisions", through - after)
	else
		changed, skipped = self:Merge(rows, nil, passive)
	end
	Trace(self, "received", "bytes", #encoded, "name", sender, "collection", id, "from", after, "to", through,
		"result", step and "unreadable" or changed == nil and "rejected" or changed and "merged" or "nothing_new",
		"rows", count, "skipped", skipped, "step", step, "way", way, "channel", channel, "passive", passive)
	Count(self, "batches_received")
	Count(self, "rows_received", count or 0)
	Count(self, "rows_rejected", skipped or 0)
	if changed then Count(self, "batches_changed") end
	return through, step, changed
end

-- The answer to this player's own request, by whisper or on a followed channel.
function Share:TakeReply(peer, sender, way, channel, id, after, rest)
	local through, step, changed = self:ReadBatch(sender, way, channel, id, after, rest, false)
	if not through then return end
	if step then
		-- The cause is unknown on this side and may be the transport, so it is asked for again and never skipped.
		self:Retry(peer)
		return
	end
	if changed == nil then
		-- A peer's malformed batch: asked for again it would fail the same way, so the cursor moves past it.
		self:Receive(id, peer.generation, through)
		self:FinishRequest()
		return
	end
	-- The sender may have found more since its probe.
	peer.tip = math.max(peer.tip, through)
	self.changedDirty = self.changedDirty or changed
	self:Receive(id, peer.generation, through)
	peer.replies = (peer.replies or 0) + 1
	if through < peer.tip and peer.replies < MAX_CHAIN_REPLIES then
		peer.after, peer.retries, peer.repair = through, REQUEST_RETRIES, nil
		self:Ask(peer)
	else
		-- The tip is the peer's own claim, so it cannot be what ends a request.
		if through < peer.tip then
			Trace(self, "request capped", "name", sender, "replies", peer.replies, "at", through)
			-- The sender's chain offer counts requests, which miss the batches a follower took from others' requests, so a
			-- follower asks for a fresh offer: the sender answers a whispered hello with one.
			if self:FollowsGroup(sender) then
				self:Send(self:Offer(KIND.HELLO), "WHISPER", sender)
				self:FinishRequest()
				self:CatchUp(sender, id, peer.generation, peer.tip)
				return
			end
			-- The sender's next offer may never come: it counts its replies from before a reload of ours, so the offer
			-- can arrive while this request is open, and a steady group sends no other. The peer waits its turn again
			-- behind anyone already waiting.
			self:FinishRequest()
			return self:QueuePeer(sender, id, peer.generation, peer.tip)
		end
		self:FinishRequest()
	end
end

-- A follower behind a sender with no request open to it asks again by plain request once a request would have timed
-- out, so a lost group batch or an unanswered hello never leaves it waiting. One timer for each sender; it asks nothing
-- when a request or a wait for that sender is already open, or the collection has caught up.
function Share:CatchUp(sender, id, generation, tip)
	local active = self.active
	if self.catchUp[sender] or self.waiting[sender] or (active and active.sender == sender) then return end
	local position = self:Position(id, generation)
	if position and position >= tip then return end
	local catchUp = { generation = generation }
	catchUp.timer = C_Timer.NewTimer(REQUEST_TIMEOUT, function()
		if self.catchUp[sender] ~= catchUp then return end
		self.catchUp[sender] = nil
		-- The sender has offered a newer generation since, whose request owns the collection now.
		local bound = self.offeredBy[id]
		if bound and bound.sender == sender and bound.generation ~= generation then return end
		if self:Ready() and self.spec.receiving() then self:QueuePeer(sender, id, generation, tip, true) end
	end)
	self.catchUp[sender] = catchUp
end

-- Group data this player did not ask for: the collection's position moves, and only this player's own pending request
-- for it is touched, never a request active with another sender. An unreadable one leaves the position for the timers.
function Share:TakePassive(sender, channel, id, generation, after, rest)
	local through, step, changed = self:ReadBatch(sender, WAY_GROUP, channel, id, after, rest, true)
	if step then self:CatchUp(sender, id, generation, through) end
	if not through or step then return end
	Count(self, "passive_received")
	self:Receive(id, generation, through)
	if changed then
		if self.active then
			self.changedDirty = true
		elseif self.spec.changed then
			self.spec.changed()
		end
	end
	local waiting = self.waiting[sender]
	if waiting and waiting.id == id and waiting.generation == generation then
		waiting.tip = math.max(waiting.tip, through)
		if through >= waiting.tip then
			self.waiting[sender] = nil
			Trace(self, "wait dropped", "name", sender, "reason", "caught_up")
		end
	end
end

-- While a request is out in a working build, the data prefix's chunks are read as they arrive, beside AceComm on the same
-- event, so the log can say how many came. The first event after the request ends stops it: the reply's last chunk may
-- reach AceComm first and end the request. A tester build reads none: any trusted player's split messages, a guild sync's
-- included, would give a line each.
function Share:OnChunk(prefix, message, channel, sender)
	self:CountArrival(prefix, channel, sender)
	if not self.readChunks then return end
	self:ReadChunk(prefix, message, channel, sender)
	if not self.active then self:WatchChunks(false) end
end

function Share:WatchChunks(on)
	self.readChunks = on and not self.module.tester and work:IsLogging(self.module) or nil
	if not self.readChunks then wipe(self.chunks) end
end

-- The session line's arrival counts, by the channel a message came on: other players' probe-prefix messages, then our own
-- coming back on a group or guild channel. Whisper has no echo of our own.
local ARRIVAL_KEYS = {
	PARTY = { "probe_party", "own_party" }, RAID = { "probe_raid", "own_raid" },
	INSTANCE_CHAT = { "probe_instance", "own_instance" }, GUILD = { "probe_guild", "own_guild" }, WHISPER = { "probe_whisper" },
}

-- A message on one of our prefixes, counted as the client delivers it, before AceComm, any parse or any trust check. Probe
-- messages count by channel, since guild traffic must not stand for a silent party; data messages count together, and a
-- split one counts each chunk.
function Share:CountArrival(prefix, channel, sender)
	if issecretvalue(prefix) or (prefix ~= self.prefix and prefix ~= self.dataPrefix) or issecretvalue(channel) then return end
	local own = IsOwnSender(sender)
	if not self.shapeTraced and not issecretvalue(sender) then
		self.shapeTraced = true
		self:TraceSenderShape(sender, own)
	end
	if not own and not issecretvalue(sender) then self:TraceLookups(channel, sender) end
	local key
	if prefix == self.prefix then
		key = ARRIVAL_KEYS[channel] and ARRIVAL_KEYS[channel][own and 2 or 1]
	elseif not own then
		key = "data_arrived"
	end
	if key then Count(self, key) end
end

-- Once a session, the shape of the first sender seen, with no name in it: which parts a sender has and which of them match
-- ours, so a sender form the comparison misses can be told from one it reads.
function Share:TraceSenderShape(sender, own)
	local name, second = OwnParts()
	local head, tail = SplitSender(sender)
	local realm = Reading(GetNormalizedRealmName)
	local headIsName, tailIsSecond = "n/a", "n/a"
	if name then headIsName, tailIsSecond = head == name, tail ~= nil and tail == second end
	-- Which of the client's own forms of the player's name the sender equals, as booleans, "n/a" where the call is missing or secret.
	local function Is(value) return value == "n/a" and "n/a" or sender == value end
	local unmodified, unmodifiedSecond = "n/a", nil
	if UnitNameUnmodified then
		unmodified, unmodifiedSecond = UnitNameUnmodified("player")
		if issecretvalue(unmodified) or issecretvalue(unmodifiedSecond) then unmodified, unmodifiedSecond = "n/a", nil end
	end
	local joined = "n/a"
	if unmodified ~= "n/a" and unmodifiedSecond and unmodifiedSecond ~= "" then joined = unmodified .. " " .. unmodifiedSecond end
	Trace(self, "arrival shape", "has_separator", tail ~= nil, "head_is_name", headIsName, "tail_is_second_part", tailIsSecond,
		"tail_is_realm", realm == "n/a" and "n/a" or (tail ~= nil and tail == realm), "ambiguate_changed", Ambiguate(sender, "none") ~= sender,
		"has_space", sender:find(" ", 1, true) ~= nil, "is_unit_name", Is(Reading(UnitName, "player")), "is_unmodified", Is(unmodified),
		"is_first_space_second", Is(joined), "is_full_name", Is(Reading(UnitFullName, "player")), "own", own)
end

-- Once a session, when a probe carries our own collection ID: whether the sender test also took it for ours. Together
-- they say if the test misses the form a sender takes when the message is certainly ours.
function Share:TraceOwnID(sender)
	if self.ownIDTraced or not work:IsLogging(self.module) then return end
	self.ownIDTraced = true
	Trace(self, "own id", "own_id", true, "own_sender", IsOwnSender(sender))
end

-- Whether a lookup of the game's accepts a name, for the log.
local function Accepts(lookup, name)
	local value = lookup(name)
	if issecretvalue(value) then return "n/a" end
	return value ~= nil and value ~= false
end

-- Once a session for the group channels and once for the guild, the first sender that is another player: whether the party,
-- raid and guild lookups behind IsTrusted accept the sender as received, as Ambiguate gives it, and by its first part alone.
function Share:TraceLookups(channel, sender)
	local kind = channel == "GUILD" and "guild" or (channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT") and "group"
	if not kind or self.lookupsTraced and self.lookupsTraced[kind] then return end
	self.lookupsTraced = self.lookupsTraced or {}
	self.lookupsTraced[kind] = true
	local forms = { received = sender, plain = Ambiguate(sender, "none"), head = (SplitSender(sender)) }
	local fields = { "channel", channel }
	for _, form in ipairs({ "received", "plain", "head" }) do
		local name = forms[form]
		if kind == "guild" then
			fields[#fields + 1], fields[#fields + 2] = "guild_" .. form, Accepts(IsGuildMemberByName, name)
		else
			fields[#fields + 1], fields[#fields + 2] = "party_" .. form, Accepts(UnitInParty, name)
			fields[#fields + 1], fields[#fields + 2] = "raid_" .. form, "n/a"
			if IsInRaid() then fields[#fields] = Accepts(UnitInRaid, name) end
		end
	end
	Trace(self, "arrival lookups", unpack(fields))
end

-- One line per split message put together, one per message AceComm drops: a next or last chunk with no first, or a
-- first chunk that replaces an unfinished message. AceComm numbers no chunk, so a lost middle chunk shows only as
-- fewer chunks than the sender's line says. A single-chunk message is logged where it is read.
function Share:ReadChunk(prefix, message, channel, sender)
	if prefix ~= self.dataPrefix or issecretvalue(message) or issecretvalue(sender) then return end
	local control = message:sub(1, 1)
	if control ~= CHUNK_FIRST and control ~= CHUNK_NEXT and control ~= CHUNK_LAST then return end
	sender = Ambiguate(sender, "none")
	local key = channel .. "\t" .. sender
	local open = self.chunks[key]
	if control == CHUNK_FIRST then
		if open and self:IsTrusted(sender) then
			Trace(self, "chunks dropped", "name", sender, "reason", open.noFirst and "no_first" or "first_again",
				"chunks_seen", open.seen, "bytes", open.bytes)
		end
		self.chunks[key] = { seen = 1, bytes = #message - 1 }
		return
	end
	if not open then
		open = { seen = 0, bytes = 0, noFirst = true }
		self.chunks[key] = open
	end
	open.seen, open.bytes = open.seen + 1, open.bytes + #message - 1
	if control ~= CHUNK_LAST then return end
	self.chunks[key] = nil
	if not self:IsTrusted(sender) then return end
	if open.noFirst then
		Trace(self, "chunks dropped", "name", sender, "reason", "no_first", "chunks_seen", open.seen, "bytes", open.bytes)
	else
		Trace(self, "chunks heard", "name", sender, "chunks_seen", open.seen, "bytes", open.bytes)
	end
end

-- A hello goes out once the group or guild has stopped changing (HELLO_HOLD_OFF), never later than HELLO_MAX_WAIT after
-- the first change. Only events about the group or guild restart the wait; the channels and friends are read at once.
function Share:HoldHello()
	if not self.helloSoon then
		self.helloSoon, self.helloCancel = work:Coalesce(self.module, function() self:SendHellos() end, HELLO_HOLD_OFF,
			"share hello", HELLO_MAX_WAIT)
	end
	self.helloSoon()
end

-- The channels still joined that were marked for a hello, each with its way announce where one was asked for.
function Share:SendHellos()
	if not self:Ready() then return end
	local probe = self:Offer(KIND.HELLO)
	for _, channel in ipairs(GROUP_CHANNELS) do
		local due = self.helloDue[channel]
		self.helloDue[channel] = nil
		if due and self:Joined(channel) then
			self:Send(probe, channel)
			if self:AnnounceOwed(channel) then self:Announce(channel, self:Way()) end
		end
	end
end

-- Event driven: broadcast once on joining each channel, whisper only newly online friends who won't get the group or guild probe.
function Share:RefreshChannels(force)
	local group = IsInGroup(LE_PARTY_CATEGORY_HOME) and
		(IsInRaid(LE_PARTY_CATEGORY_HOME) and "RAID" or "PARTY")
	local instanced = IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
	local inGuild = IsInGuild()
	local guildReady = inGuild and GetNumGuildMembers() > 0
	if inGuild and not guildReady then
		if not self.rosterRequested then
			self.rosterRequested = true
			C_GuildInfo.GuildRoster()
		end
	else
		self.rosterRequested = nil
	end
	local joined = {}
	if guildReady and (not self.guild or force) then joined[#joined + 1] = "GUILD" end
	if group and (group ~= self.home or force) then joined[#joined + 1] = group end
	if instanced and (not self.instance or force) then joined[#joined + 1] = "INSTANCE_CHAT" end
	for _, channel in ipairs(joined) do self.helloDue[channel] = true end
	if #joined > 0 then self:HoldHello() end
	self.home, self.instance, self.guild = group, instanced, guildReady
	self:Prune()
end

-- BN_FRIEND_INFO_CHANGED also fires for zone or status changes, so reachable character names are compared before the roster is rebuilt.
-- This client gives realm 0 for the player, so realm IDs cannot be compared. Blizzard's friends tooltip asks the client
-- instead, for a character of this game (Blizzard_FriendsFrame/Camelot/FriendsFrame.lua:2062-2063). The call is not yet
-- seen from an addon, so an error or a secret answer counts as another realm and the refresh goes on. Returns whether
-- the character is on our realm, and whether the call failed.
local function SameRealm(game)
	local id = game.gameAccountID
	if type(C_BattleNet.IsGameAccountOnSameRealm) ~= "function" or issecretvalue(id) or type(id) ~= "number" then return false, true end
	local ok, same = pcall(C_BattleNet.IsGameAccountOnSameRealm, id)
	if not ok or issecretvalue(same) then return false, true end
	return same == true, false
end

-- `realms` counts the characters of this game, and how many give realm 0, ours, or the client's same-realm answer, for
-- the log.
local function BattleNetCharacters(index, online, realms)
	local names = ""
	local own = realms and GetRealmID()
	for j = 1, C_BattleNet.GetFriendNumGameAccounts(index) do
		local game = C_BattleNet.GetFriendGameAccountInfo(index, j)
		local same, failed = false, false
		if game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID then
			same, failed = SameRealm(game)
		end
		if realms and game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID
			and not issecretvalue(game.realmID) and not issecretvalue(own) then
			realms.accounts = realms.accounts + 1
			if game.realmID == 0 then realms.zero = realms.zero + 1 end
			if game.realmID == own then realms.equal = realms.equal + 1 end
			if same then realms.same = realms.same + 1 end
			if failed then realms.failed = realms.failed + 1 end
		end
		-- A whisper only goes to a character it can reach: online in this game, on this realm, same faction.
		if game and game.isOnline and game.isInCurrentRegion and game.clientProgram == BNET_CLIENT_WOW
			and game.wowProjectID == WOW_PROJECT_ID and game.characterName and game.characterName ~= ""
			and same and game.factionName == UnitFactionGroup("player") then
			local name = Ambiguate(game.characterName, "none")
			names = names .. "\n" .. name
			if online then online[name] = true end
		end
	end
	return names
end

-- Once a session, and once more when a Battle.net friend is first seen in this game: whether the client gives realm 0
-- for us and for them, and for how many the client says same realm (game.md, "Names, loot and places"). The friends
-- test goes by the last. Counts only, no name.
function Share:TraceRealm(realms)
	local seen = realms.accounts > 0 and "accounts" or "none"
	if self.realmTraced == "accounts" or self.realmTraced == seen or not work:IsLogging(self.module) then return end
	self.realmTraced = seen
	local own = Reading(GetRealmID)
	Trace(self, "realm", "own_zero", own == "n/a" and own or own == 0, "accounts", realms.accounts,
		"account_zero", realms.zero, "account_equal", realms.equal, "account_same", realms.same,
		"same_failed", realms.failed)
end

function Share:RefreshFriends(force)
	local online = {}
	for i = 1, C_FriendList.GetNumFriends() do
		local info = C_FriendList.GetFriendInfoByIndex(i)
		if info and info.connected then online[Ambiguate(info.name, "none")] = true end
	end
	wipe(self.bnetPresence)
	local realms = { accounts = 0, zero = 0, equal = 0, same = 0, failed = 0 }
	for i = 1, BNGetNumFriends() do self.bnetPresence[i] = BattleNetCharacters(i, online, realms) end
	self:TraceRealm(realms)
	-- A friend the game could not reach is tried again when the list shows them come online. Anyone else, and a friend
	-- the list never showed offline, is tried again once they are heard from (Share:Heard).
	local back = false
	for name in pairs(self.unreachable) do
		if online[name] and not self.friends[name] then self.unreachable[name], self.whispered[name], back = nil, nil, true end
	end
	local probe = self:Offer(KIND.HELLO)
	local previous = self.friends
	self.friends = online
	for name in pairs(online) do
		if (not previous[name] or force == FRIENDS_ALL or force and self.replied[name]) and not IsGuildMemberByName(name) and not IsGroupMember(name) then
			self:Send(probe, "WHISPER", name)
		end
	end
	-- One who is also in the guild or group gets no hello here, and may be waiting to be asked.
	if back then self:NextPeer() end
end

function Share:Refresh()
	if not self:Ready() then return end
	if self.channelDirty then self:RefreshChannels(self.forceChannels) end
	if not self.friendDirty then
		for index in pairs(self.changedFriends) do
			if self.bnetPresence[index] ~= BattleNetCharacters(index) then
				self.friendDirty = true
				break
			end
		end
	end
	wipe(self.changedFriends)
	if self.friendDirty then self:RefreshFriends(self.forceFriends) end
	self.channelDirty, self.friendDirty, self.forceChannels, self.forceFriends = nil, nil, nil, nil
end

function Share:ScheduleRefresh()
	self.refreshSoon = self.refreshSoon or work:Coalesce(self.module, function() self:Refresh() end, nil, "share refresh")
	self.refreshSoon()
end

function Share:OnEvent(event, index)
	if event == "PLAYER_ENTERING_WORLD" and not self.inWorld then
		self.inWorld = true
		if self:Wanted() then self:Connect(true) end
		return
	end
	if not self.enabled then return end
	if event == "CHAT_MSG_SYSTEM" then
		self:OnSystem(index)
		return
	end
	local lifted = self.deferred and not C_ChatInfo.InChatMessagingLockdown()
	if event == "CHAT_SERVER_RECONNECTED" or lifted then
		if lifted then
			Trace(self, "lockdown", "dropped", self.counts.dropped - (self.droppedLogged or 0))
			self.droppedLogged = self.counts.dropped
		end
		local all = event == "CHAT_SERVER_RECONNECTED" or self.missedWhisper
		self.deferred, self.missedWhisper = nil, nil
		-- A player heard from during it may be waiting to be asked.
		self:NextPeer()
		return self:Hello(not all)
	elseif event == "GROUP_JOINED" then
		self.home, self.instance = nil, nil
		self:Prune()
		self.channelDirty = true
	elseif event == "GROUP_ROSTER_UPDATE" or event == "GUILD_ROSTER_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
		self.channelDirty = true
		-- The refresh starts the wait when a channel is joined; a later change restarts it only while a hello is due.
		if next(self.helloDue) then self:HoldHello() end
	elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
		return
	elseif event == "BN_FRIEND_INFO_CHANGED" and index then
		self.changedFriends[index] = true
	else
		self.friendDirty = true
	end
	self:ScheduleRefresh()
end

-- Every channel and friend is probed again: peers answer a hello with what they hold. A lockdown can lift many times a
-- session, so after one that dropped no friend's probe only the friends who have the addon are (`answered`), and any who
-- came online during it.
function Share:Hello(answered)
	self.channelDirty, self.friendDirty, self.forceChannels = true, true, true
	self.forceFriends = answered and (self.forceFriends or FRIENDS_ANSWERED) or FRIENDS_ALL
	self:ScheduleRefresh()
end

-- After a sharing setting changes: the connection follows whether either direction is wanted, a player who starts
-- sharing advertises, one who starts receiving says hello (an idle peer answers only that), and one who stops
-- receiving drops pending requests. The client calls a setting's changed callback on every set, the same value
-- included, so a call that changes nothing says no hello.
function Share:Update()
	local connected = self.enabled
	self:Connect(self:Wanted())
	if not self.enabled then return end
	if connected then self:TraceConnection() end
	local receiving = self.spec.receiving() and true or false
	if receiving then
		if not self.receiving then self:Hello() end
	else
		if self.active and self.active.timer then self.active.timer:Cancel() end
		self.active = nil
		self:WatchChunks(false)
		wipe(self.waiting)
	end
	self.receiving = receiving
	self:ScheduleOffer()
end

function Share:TraceConnection()
	-- The switches are the module's own functions; asked only for a line that is kept.
	if not work:IsLogging(self.module) then return end
	local sending, receiving = self.spec.sending() and true or false, self.spec.receiving() and true or false
	if self.enabled then
		Trace(self, "connected", "prefix", self.prefix, "data_prefix", self.dataPrefix, "sending", sending, "receiving", receiving)
	else
		Trace(self, "disconnected", "prefix", self.prefix, "data_prefix", self.dataPrefix, "sending", sending, "receiving", receiving)
	end
end

function Share:LogSession()
	-- Logout: a held zone has nothing of the session after it, and the share's frame may hear logout first.
	core:DropContext(self.module)
	local counts, peers = self.counts, 0
	for _ in pairs(self.peersSeen) do peers = peers + 1 end
	Trace(self, "session", "hellos_sent", counts.hellos_sent, "hellos_heard", counts.hellos_heard,
		"offers_sent", counts.offers_sent, "offers_heard", counts.offers_heard, "requests_answered", counts.requests_answered,
		"batches_received", counts.batches_received, "batches_changed", counts.batches_changed,
		"rows_received", counts.rows_received, "rows_rejected", counts.rows_rejected, "peers", peers,
		"gave_up", counts.gave_up, "dropped", counts.dropped, "way", self:Way(), "group_sent", counts.group_sent,
		"group_joined", counts.group_joined, "passive_received", counts.passive_received, "group_ignored", counts.group_ignored,
		"probe_party", counts.probe_party, "probe_raid", counts.probe_raid, "probe_instance", counts.probe_instance,
		"probe_guild", counts.probe_guild, "probe_whisper", counts.probe_whisper, "own_party", counts.own_party,
		"own_raid", counts.own_raid, "own_instance", counts.own_instance, "own_guild", counts.own_guild,
		"data_arrived", counts.data_arrived, "sends_refused", counts.sends_refused,
		"probe_ignored", CountList(self.ignored["probe ignored"]), "data_ignored", CountList(self.ignored["data ignored"]),
		"request_ignored", CountList(self.ignored["request ignored"]), "validation_ignored", CountList(self.ignored["validation ignored"]),
		"row_rejected", CountList(self.ignored["row rejected"]), "validations_counted", CountList(self.resetCounts.validation),
		"validated_counted", CountList(self.resetCounts.validated), "request_dropped", CountList(self.ignored["request dropped"]),
		"passive_rejected", CountList(self.ignored["batch rejected"]))
end

-- Once a session, and again each time chat changes, what the client says about restrictions that could stop a message.
function Share:TraceRestrictions(again)
	if (self.restrictionsTraced and not again) or not work:IsLogging(self.module) then return end
	self.restrictionsTraced = true
	local social = C_SocialRestrictions or {}
	Trace(self, "restrictions", "chat_disabled", Reading(social.IsChatDisabled), "can_send_chat", Reading(social.CanSendChat),
		"can_receive_chat", Reading(social.CanReceiveChat), "muted", Reading(social.IsMuted), "silenced", Reading(social.IsSilenced),
		"squelched", Reading(social.IsSquelched), "lockdown", Reading(C_ChatInfo.InChatMessagingLockdown),
		"trial", Reading(IsTrialAccount), "veteran_trial", Reading(IsVeteranTrialAccount),
		"restricted", Reading(IsRestrictedAccount), "level", Reading(UnitLevel, "player"))
end

-- Once a session: whether the client took each prefix. AceComm drops the result of registering one.
function Share:TracePrefixes()
	if self.prefixesTraced or not work:IsLogging(self.module) then return end
	self.prefixesTraced = true
	Trace(self, "prefixes", "prefix", self.prefix, "prefix_registered", C_ChatInfo.IsAddonMessagePrefixRegistered(self.prefix),
		"data_prefix", self.dataPrefix, "data_prefix_registered", C_ChatInfo.IsAddonMessagePrefixRegistered(self.dataPrefix))
end

function Share:Connect(value)
	if not self.inWorld or (self.enabled or false) == value then return end
	self.enabled = value
	self:TraceConnection()
	self:UpdateEvents()
	if value then
		if not self.comm then
			self.comm = {}
			LibStub("AceComm-3.0"):Embed(self.comm)
		end
		self.comm:RegisterComm(self.prefix, function(_, message, channel, sender) self:OnProbe(message, channel, sender) end)
		self.comm:RegisterComm(self.dataPrefix, function(_, message, channel, sender) self:OnData(message, channel, sender) end)
		self:TracePrefixes()
		self:TraceRestrictions()
		C_FriendList.ShowFriends()
		self.receiving = self.spec.receiving() and true or false
		self:Hello()
	else
		self.receiving = nil
		self.comm:UnregisterComm(self.prefix)
		self.comm:UnregisterComm(self.dataPrefix)
		if self.active and self.active.timer then self.active.timer:Cancel() end
		self.active = nil
		self:WatchChunks(false)
		wipe(self.waiting)
		wipe(self.chains)
		for channel, timer in pairs(self.replyTimers) do
			timer:Cancel()
			self.replyTimers[channel] = nil
		end
		wipe(self.friends)
		wipe(self.whispered)
		wipe(self.replied)
		wipe(self.bnetPresence)
		wipe(self.changedFriends)
		wipe(self.cachedReplies)
		wipe(self.replying)
		wipe(self.follows)
		wipe(self.groupPeers)
		wipe(self.offeredBy)
		wipe(self.groupSends)
		wipe(self.helloDue)
		wipe(self.announcing)
		for _, channel in ipairs(GROUP_CHANNELS) do self.announceGeneration[channel] = (self.announceGeneration[channel] or 0) + 1 end
		if self.helloCancel then self.helloCancel() end
		wipe(self.flights)
		for sender, catchUp in pairs(self.catchUp) do
			catchUp.timer:Cancel()
			self.catchUp[sender] = nil
		end
		self.missedWhisper = nil
		self.home, self.instance, self.guild, self.deferred, self.rosterRequested, self.changedDirty = nil, nil, nil, nil, nil, nil
	end
end

-- One-account check: every reply is built by the real code, checked against the limits, decoded, handed to
-- merge(rows) (the module's, onto a scratch copy of its data) and whispered back over a test prefix.
-- summary() adds the module's own line. Not covered: choosing who to share with, and the probe exchange.
local TEST_TIMEOUT = 60

function Share:SelfTest(report, merge, summary)
	local exchange = self.exchange
	local messages, after, rowsSent, largest = {}, 0, 0, 0
	wipe(self.cachedReplies)
	while after < exchange.revision do
		local message = self:Reply(after)
		if not message then return report("FAIL: the reply after revision " .. after .. " could not be encoded") end
		local kind, id, generation, replyAfter, rest = ParseHeader(message)
		local through, encoded = (rest or ""):match("^ (%d+) (%S+)$")
		through = tonumber(through)
		if kind ~= KIND.DATA or id ~= exchange.id or generation ~= GENERATION or replyAfter ~= after or not through or through <= after then
			return report("FAIL: the reply after revision " .. after .. " has a header the receiver would reject")
		end
		if #message > ONE_MESSAGE then
			report(("WARN: a reply is %d bytes, over the %d of one message (one row too large; it goes in %d chunks)"):format(
				#message, ONE_MESSAGE, Chunks(#message)))
		end
		local ok, rows = pcall(Decode, encoded)
		if not (ok and rows) then return report("FAIL: the reply after revision " .. after .. " does not decode") end
		local merged, changed, skipped = pcall(merge, rows)
		if not merged or changed == nil or skipped > 0 then
			return report("FAIL: the receiver's validation rejects the reply after revision " .. after)
		end
		messages[#messages + 1], rowsSent, largest = message, rowsSent + #rows, math.max(largest, #message)
		after = through
	end
	wipe(self.cachedReplies)
	report(("Encode and decode: %d replies, %d rows, largest %d bytes%s"):format(#messages, rowsSent, largest,
		summary and ("; " .. summary()) or ""))
	report(("Generation %s, %s; %d earlier generations kept"):format(GENERATION,
		exchange.exposed and "heard by peers" or "not yet heard", #(exchange.ledger or {})))
	if #messages == 0 then return report("Nothing to send: nothing recorded yet") end
	if not self.comm then
		self.comm = {}
		LibStub("AceComm-3.0"):Embed(self.comm)
	end
	local comm, received, started = self.comm, 0, GetTime()
	local timeout = C_Timer.NewTimer(TEST_TIMEOUT, function()
		comm:UnregisterComm(self.testPrefix)
		report(("FAIL: %d of %d replies came back within %d s (the game may not deliver a whisper to yourself)"):format(
			received, #messages, TEST_TIMEOUT))
	end)
	comm:RegisterComm(self.testPrefix, function(_, message, channel)
		received = received + 1
		if channel ~= "WHISPER" or message ~= messages[received] then
			timeout:Cancel()
			comm:UnregisterComm(self.testPrefix)
			return report("FAIL: reply " .. received .. " arrived changed")
		end
		if received == #messages then
			timeout:Cancel()
			comm:UnregisterComm(self.testPrefix)
			report(("Through the game and back: %d of %d replies arrived unchanged in %.1f s"):format(
				received, #messages, GetTime() - started))
		end
	end)
	local me = UnitName("player")
	for _, message in ipairs(messages) do
		comm:SendCommMessage(self.testPrefix, message, "WHISPER", me, "BULK")
	end
	report(("Whispering %d replies to %s; the result follows"):format(#messages, me))
end
