-- Everything a module's own code calls: saved data, voice, options pages, commands, events, timing and the working-build log.
-- Sharing is in Share.lua. Each addon loads this file into its own namespace at the version it shipped with, and gets ns.toolkit.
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
		"Self Found", "Short range.", "Medium range.",
		"Also tracks what your party, guild and friends find.", "Boltgrip's %s %s.",
	}) do
		english[text] = true
	end
	L = AceLocale and AceLocale:GetLocale("JigBoltgripToolkit")
		or setmetatable({}, { __index = function(_, text) return text end })
end

work.shares = {} -- what NewShare made (Share.lua), by addon name; empty in a module that does not share
work.records = {} -- module records made by NewModule, by addon name, before settings load

-- The game charges work to the addon whose code path began it, so a timer started while another addon's code runs is
-- charged to that addon. An OnUpdate is charged to the addon that made its frame, whoever shows it, so a module's delayed
-- work runs from one made here, as the addon loads (docs/decisions/0119).
local RunAsOwn
do
	local runner = CreateFrame("Frame")
	local waiting = {}
	runner:Hide()
	runner:SetScript("OnUpdate", function()
		-- Only what was waiting when the frame began. An error leaves the rest, which the next frame runs.
		for _ = 1, #waiting do table.remove(waiting, 1)() end
		if #waiting == 0 then runner:Hide() end
	end)
	function RunAsOwn(fn)
		waiting[#waiting + 1] = fn
		runner:Show()
	end
end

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
-- A temporary value for a CVar, shared with the other modules that want it: returns the value before it was raised, if this
-- call raised it.
function work:HoldCVar(module, name, value)
	return core:HoldCVar(module, name, value)
end

function work:ReleaseCVar(module, name)
	core:ReleaseCVar(module, name)
end

-- Of the keys given, those for the device in use (decision 0106): toolkit.KeysHere(GetBindingKey(ns.BINDING)). A keyboard key
-- does not take the pad's default, nor a pad button the keyboard's.
function work.KeysHere(...)
	local keys, pad = {}, core.IsGamepadUI()
	for index = 1, select("#", ...) do
		local key = select(index, ...)
		if key and (IsBindingForGamePad(key) and true or false) == pad then keys[#keys + 1] = key end
	end
	return keys
end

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
work.EXPANDED_LIMIT = 65536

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
-- run and the old value can still be read from the file. Only a plain value is kept, a string up to work.EXPANDED_LIMIT bytes.
local function Repaired(globalName)
	local old, kept = _G[globalName], nil
	if type(old) == "number" or type(old) == "boolean" then kept = old end
	if type(old) == "string" then kept = old:sub(1, work.EXPANDED_LIMIT) end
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
	-- The core's addon menu handler opens the page through this, since the core calls only its own code.
	module.openOptions = function() work:OpenOptions(module) end
	self.records[addonName] = module
	module.class = class or module.class
	return module
end

-- Selecting the module's category from addon code is blocked under the gamepad interface; there the player is told where the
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
	["saved repaired"] = true }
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
local SHARE_BETA = { "request", "data sent", "loaded", "generation kept", "counter reset", "arrival shape", "own id",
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

-- Memory as Blizzard's AddOns list reads it (AddonList.lua: UpdateAddOnMemoryUsage, then GetAddOnMemoryUsage), at logout,
-- and in a working build MEMORY_SETTLE_SECONDS after login and every MEMORY_EVERY_SECONDS outside a fight too, so a
-- session's growth shows. The reading walks every addon in one frame, so a tester build takes none in play
-- (docs/decisions/0118, 0130).
local MEMORY_SETTLE_SECONDS = 10
local MEMORY_EVERY_SECONDS = 600
-- A walk this recent serves every module's tick, so each round makes one walk however many modules tick.
local MEMORY_SHARED_SECONDS = 60
local memoryAtLogin = {}

local function OwnMemory(addon)
	return GetAddOnMemoryUsage and GetAddOnMemoryUsage(addon) or nil
end

local function TimedMemoryWalk(module, fresh)
	local started = debugprofilestop()
	-- Only the module that made the walk times it: the others' calls cost nothing.
	if core:UpdateMemory(fresh) then
		local ms = debugprofilestop() - started
		work:TimeMs(module, "memory reading", ms)
		work:FrameWork(module, "memory reading", ms)
	end
end

local function MemoryLine(addon)
	local now, start = OwnMemory(addon), memoryAtLogin[addon]
	if not now then return nil end
	return core.LogLine("memory", "own_kb", math.floor(now + 0.5), "login_kb", start and math.floor(start + 0.5),
		"login_after_s", start and MEMORY_SETTLE_SECONDS, "growth_kb", start and math.floor(now - start + 0.5),
		"all_lua_mb", collectgarbage("count") / 1024)
end

-- A fight's frames are where a stutter costs most, so a round that falls in one is skipped.
local function SampleMemoryInPlay(module)
	if InCombatLockdown() then return end
	TimedMemoryWalk(module, MEMORY_SHARED_SECONDS)
	local line = MemoryLine(module.addon)
	if line then core:Log(module, line) end
end

local function SampleMemoryAtLogin(module)
	if UpdateAddOnMemoryUsage and not module.tester then
		TimedMemoryWalk(module)
		memoryAtLogin[module.addon] = OwnMemory(module.addon)
		C_Timer.NewTicker(MEMORY_EVERY_SECONDS, function() SampleMemoryInPlay(module) end)
	end
	-- The game's profiler runs on through a reload, so this reading less the session header's is the login's work.
	local cpu = ProfilerLine(module.addon)
	if cpu then core:Log(module, cpu) end
end

local function WriteTimings(module)
	work:FlushEvents(module)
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
		-- Timed like an event frame's handlers, so a slow frame can name the log's own work.
		local started = debugprofilestop()
		local ok, problem = pcall(handler, ...)
		work:FrameWork(module, "log " .. event, debugprofilestop() - started)
		if not ok then
			if module.tester then problem = core.Scrub(tostring(problem)) end
			local line = core.LogLine("handler error", "event", event, "message", problem)
			core:Log(module, line)
			core:LogState(module)
			if not module.tester then core:Debug(core.LogLine("handler error", "event", event, "message", problem, "module", module.title)) end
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
	for event, context in pairs(CONTEXT_EVENTS) do
		if Kept(module, context[1]) then frame:RegisterEvent(event) end
	end
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("PLAYER_LOGOUT")
end

-- A save is read, and a share loaded, before the log starts, so those lines wait for it. By addon; false once it has started.
local earlyTraces, EARLY_LINES = {}, 10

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
	-- The log's window opens on the run, so the run starts before the lines that say which build and device it is.
	if fresh then core:StartRun(module) end
	core:Log(module, date("%Y-%m-%d %H:%M:%S ") .. core.LogLine("session", "client", version, "build", build,
		"addon", C_AddOns.GetAddOnMetadata(module.addon, "Version") or "?", "character", self:CharacterLabel(module),
		"level", level, "class", class, "race", race,
		"build_kind", tester and "tester" or "working", LinePlace(module)), true)
	core:Log(module, DeviceLine())
	-- Read before the login's work: after a reload it still holds the session before, logout included.
	local cpu = ProfilerLine(module.addon)
	if cpu then core:Log(module, cpu) end
	local early = earlyTraces[module.addon]
	earlyTraces[module.addon] = false
	for _, line in ipairs(early or {}) do self:Trace(module, unpack(line, 1, line.count)) end
	-- A held save is a newer build's and is left unwritten, so this line is read in the log's window and never in the file.
	if module.savedHeld then self:Trace(module, "saved held", "reason", module.savedHeld, "sharing", false) end
	if module.savedRepaired then self:Trace(module, "saved repaired", "which", module.savedRepaired) end
end

-- Whether the module's log takes a line of this event, for a module to ask before work done only for that line.
function work:Keeps(module, event)
	return core:IsLogging(module) and Kept(module, event) or false
end

-- A line for the module's log while it is logging, built only then, and in a tester build only when its list keeps it.
function work:Trace(module, event, ...)
	if not core:IsLogging(module) then
		local early = earlyTraces[module.addon]
		if early == nil then
			early = {}
			earlyTraces[module.addon] = early
		end
		if early and #early < EARLY_LINES then early[#early + 1] = { count = select("#", ...) + 1, event, ... } end
		return
	end
	if not Kept(module, event) then return end
	if module.tester then return core:Log(module, core.LogLine(event, Labelled(...))) end
	core:Log(module, core.LogLine(event, ...))
end

-- Counts by name in one value, sorted, as name:count,... (the form of slow frame's ran=); nil for none. The names are strings
-- holding no "," or ":" (Ignored makes them so).
function work.CountList(counts)
	local list = {}
	for name in pairs(counts) do list[#list + 1] = name end
	if #list == 0 then return nil end
	table.sort(list)
	for index, name in ipairs(list) do list[index] = name .. ":" .. counts[name] end
	return table.concat(list, ",")
end

-- Every event a module's frames receive, counted and written as one line every 10 seconds, so the log shows what fired
-- around a problem without each handler tracing it. Every name and count is kept; a line a second filled most of the
-- log (cairn:tppeg). Logout writes what is left.
local EVENT_SECONDS = 10
work.eventCounts = {}
function work:FlushEvents(module)
	local state = self.eventCounts[module.addon]
	if not state or not next(state.counts) then return end
	local list = work.CountList(state.counts)
	state.counts = {}
	work:Trace(module, "events", "names", list)
end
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
		C_Timer.After(EVENT_SECONDS, function()
			state.flushing = false
			work:FlushEvents(module)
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
		state = { frame = { total = 0, topMs = 0, parts = {} }, lines = 0, since = GetTime(), seen = 0 }
		work.frameWork[module.addon] = state
	end
	return state
end

function work:FrameWork(module, name, ms)
	if not core:IsLogging(module) or module.tester then return end
	local state = FrameState(module)
	local now = GetTime()
	local frame = state.frame
	if frame.at ~= now then
		-- A frame whose line is still to be written keeps its sums; any other is used again, so a quiet frame makes no table.
		if frame.reported then
			frame = { parts = {} }
			state.frame = frame
		else
			for part in pairs(frame.parts) do frame.parts[part] = nil end
		end
		frame.at, frame.total, frame.topMs = now, 0, 0
	end
	local before, parts = frame.total, frame.parts
	frame.total = before + ms
	local partMs = (parts[name] or 0) + ms
	parts[name] = partMs
	if partMs > frame.topMs then frame.top, frame.topMs = name, partMs end
	-- The largest frame since the peak watch last looked, so a rise it finds reads beside what the kit timed.
	if frame.total > state.seen then state.seen, state.seenPart = frame.total, frame.top end
	if before >= SLOW_FRAME_MS or frame.total < SLOW_FRAME_MS then return end
	-- Login's frames are reported apart from play, so they are marked and do not use up the lines.
	local login = now - state.since < LOGIN_SECONDS
	if not login then
		if state.lines >= SLOW_FRAME_LINES then return end
		state.lines = state.lines + 1
	end
	frame.reported = true
	local stamp = date("%H:%M:%S")
	RunNextFrame(function()
		local names = {}
		for part in pairs(parts) do names[#names + 1] = part end
		table.sort(names, function(left, right) return parts[left] > parts[right] end)
		local ran = {}
		for index = 1, math.min(#names, SLOW_FRAME_PARTS) do ran[index] = ("%s:%.1f"):format(names[index], parts[names[index]]) end
		work:Trace(module, "slow frame", "at", stamp, "work_ms", frame.total, "tier", Tier(frame.total), "ran", table.concat(ran, ","),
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
-- waiting, with no run, so a later call starts a new burst with a new deadline. The run can come one frame after its
-- time, and a call in that frame joins it.
function work:Coalesce(module, fn, delay, name, maxWait)
	local pending, first, due, epoch = nil, nil, false, 0
	local function Run(mine)
		if mine ~= epoch then return end
		pending, due = nil, false
		-- A release keeps no timing.
		if module.release or not work:IsLogging(module) then return fn() end
		local started = debugprofilestop()
		fn()
		local spent = debugprofilestop() - started
		work:TimeMs(module, name or "coalesced", spent)
		work:FrameWork(module, "coalesced:" .. (name or "unnamed"), spent)
	end
	-- A timer is charged to whoever set off the burst, so it only hands the run to this addon's own frame.
	local function Due(mine)
		if mine ~= epoch then return end
		due = true
		RunAsOwn(function() Run(mine) end)
	end
	local function Call()
		if due then return end
		if maxWait then
			local now = GetTime()
			if pending then
				if now - first >= maxWait then return end
				pending:Cancel()
			else
				first = now
			end
			local mine = epoch
			pending = C_Timer.NewTimer(math.min(delay or 0, first + maxWait - now), function() Due(mine) end)
		elseif not pending then
			pending = true
			local mine = epoch
			C_Timer.After(delay or 0, function() Due(mine) end)
		end
	end
	local function Cancel()
		epoch = epoch + 1
		if type(pending) == "table" then pending:Cancel() end
		pending, due = nil, false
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
	-- Trial accounts, lapsed ones included, cannot send addon messages
	-- (https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage). Both calls, as Blizzard's
	-- GameLimitedMode_IsActive asks them (Blizzard_SharedXML/AccountUtil.lua).
	if IsTrialAccount and IsTrialAccount() or IsVeteranTrialAccount and IsVeteranTrialAccount() then return ERR_FEATURE_RESTRICTED_TRIAL end
	return nil
end

-- Tooltip text of a row: its tooltip, one line per option for a choice, then its note. The tooltip is the
-- only place addon text can sit beside a Blizzard control without a row of the module's own.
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
-- open Blizzard's Controls page have none (Controls.lua). A section still titled Keybindings comes after the rest, then
-- Commands, then a working build's own section at the very bottom (cairn:9yrkm).
local SECTION_PLACES = { lead = 0, sources = 1, features = 2, blizzard = 3, keys = 4, working = 5 }

-- Blizzard's sections in the order of its own Settings pages, read from the game's order table
-- (GameplaySettingsGroup.lua); a page not in it, such as Audio,
-- comes after those, in the order the module lists it.
local function BlizzardOrder(heading)
	local order = CUSTOM_GAMEPLAY_SETTINGS_ORDER
	return order and order[heading] or math.huge
end

local function OrderedSections(module, sections)
	local ordered, lead = {}, false
	for index, section in ipairs(sections) do
		local rank = assert(SECTION_PLACES[section.place],
			("section %q needs a place: lead, sources, features, blizzard or working"):format(tostring(section.heading)))
		-- Tester and player builds are what players see: a working build's rows stay in working builds.
		assert(section.place ~= "working" or not work.IsTester(module),
			("section %q: a working section is for working builds only"):format(tostring(section.heading)))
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

-- Two levels, both sharing: Self Found shows only the player's own finds, Friends adds what others send (decision 0126).
work.SOURCE_LEVEL = { SELF = 1, FRIENDS = 2 }
local SOURCE_CHOICES = {
	{ value = 1, name = L["Self Found"], opening = L["Short range."], text = function(spec) return spec.self end },
	{ value = 2, name = FRIENDS, opening = L["Medium range."],
		text = function(spec) return spec.friends and L["Also tracks what your party, guild and friends find."] end },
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

-- Whether a module shows friends' finds at the options' level. They are taken in at every level (decision 0126), so moving
-- up to Friends shows what came meanwhile.
function work.TakesFriends(options)
	return (options.sourceLevel or work.SOURCE_LEVEL.FRIENDS) >= work.SOURCE_LEVEL.FRIENDS
end

-- The row a module that keeps finds puts first in its sources section: whose finds show (sourceLevel), under the same key and
-- default in every module. It is the one place on the page that says finds are sent, so it carries the sentences.
-- spec: SourceChoices' fields, label ("Track Recipes From"), shareTooltip, shareNote and onChange.
function work:SourceRows(module, options, spec)
	local choices = self:SourceChoices(spec)
	-- A saved level the module does not offer becomes the nearest one below it that it does, or the lowest offered.
	if type(options.sourceLevel) == "number" then
		local nearest = choices[1].value
		for _, choice in ipairs(choices) do
			if choice.value <= options.sourceLevel then nearest = choice.value end
		end
		options.sourceLevel = nearest
	end
	local notes = {}
	notes[1] = spec.shareTooltip
	notes[#notes + 1] = spec.shareNote
	-- chat: the level stays changeable, as what is already here can still be shown; its tooltip says why nothing new comes
	-- while chat is unavailable.
	return { kind = "choice", key = "sourceLevel", label = spec.label, values = choices, chat = true,
		note = #notes > 0 and table.concat(notes, " ") or nil,
		default = spec.friends and work.SOURCE_LEVEL.FRIENDS or work.SOURCE_LEVEL.SELF,
		onChange = spec.onChange }
end

-- Greys a row while the checkbox it belongs to is off, the way Blizzard's child rows grey, without
-- SetParentInitializer: that writes a field Options search reads unprotected, and the taint reaches what search shows.
-- The change is heard by the parent setting's variable, the same event Blizzard's children listen for.
local function PutUnder(initializer, variable, parent)
	initializer:Indent()
	initializer:AddModifyPredicate(function() return parent:GetValue() end)
	initializer:AddEvaluateStateCVar(variable)
end

local function BuildRows(module, db, sections, settings, checkboxes)
	local category, layout = module.category, module.layout
	for _, section in ipairs(sections) do
		if section.heading then layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(section.heading, section.tooltip)) end
		for _, row in ipairs(section.rows) do
			local setting, initializer
			local store, default = db, row.default
			if row.kind == "choice" then store, default = ChoiceStore(store, row.values, row.default) end
			if row.key then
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
					-- No search tag of the module's either: one written by addon code taints the search that reads it.
					-- Not CreateKeybindingEntryInitializer: run by an addon, it leaves the module's functions on the row that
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
end

-- The page in its one order. A working section is held until FinishModule has added Commands, so it sits at the very
-- bottom; its settings join the returned table then.
function work:BuildOptions(module, db, sections)
	local settings, checkboxes, main, working = {}, {}, {}, {}
	for _, section in ipairs(OrderedSections(module, sections)) do
		table.insert(section.place == "working" and working or main, section)
	end
	BuildRows(module, db, main, settings, checkboxes)
	module.workingOptions = #working > 0 and { db = db, sections = working, settings = settings, checkboxes = checkboxes } or nil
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
	local held = module.workingOptions
	if held then
		module.workingOptions = nil
		BuildRows(module, held.db, held.sections, held.settings, held.checkboxes)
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
	local share = self.shares[module.addon]
	if share and not work.IsTester(module) then share:AddCommands(entries) end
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
