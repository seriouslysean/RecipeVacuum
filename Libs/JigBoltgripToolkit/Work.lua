-- Everything a module's own code calls: saved data, voice, options pages, commands, events, timing and the log.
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
		"Open the options", "%s is out of date. Update it to use your saved data.", "Your %s data has been reset.",
		"Self Found", "Boltgrip's %s %s.",
	}) do
		english[text] = true
	end
	L = AceLocale and AceLocale:GetLocale("JigBoltgripToolkit")
		or setmetatable({}, { __index = function(_, text) return text end })
end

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

-- line is a Voice.lua entry ({ noise, report, reportOne, notice }): the arguments format the report, and a first argument
-- of 1 picks reportOne. The notice, the game's side of it, ends the line in light grey parentheses (toolkit decision 0146).
function work:Say(module, line, ...)
	local noise, words, notice = line, (...), nil
	local report = words
	if type(line) == "table" then
		noise, notice = line.noise, line.notice
		words = (... == 1 and line.reportOne) or line.report
		report = type(words) == "string" and select("#", ...) > 0 and words:format(...) or words
	end
	assert(type(noise) == "string" and noise ~= "" and type(report) == "string" and report ~= "",
		("%s: a voiced line needs a noise and a report (docs/rules.md, \"Voice\")"):format(tostring(module.title)))
	local text = ("%s %s"):format(L["Boltgrip's %s %s."]:format(DeviceName(module), noise), report)
	if notice then text = ("%s %s"):format(text, LIGHTGRAY_FONT_COLOR:WrapTextInColorCode(("(%s)"):format(notice))) end
	core:Print(text, core.LINE_COLOR)
	-- The words before the arguments go in, so no player's name reaches the log.
	if module.log then module.log.beta("said", "line", words, "notice", notice) end
end

-- An item in a chat line, as the game names items in chat: its link, else its name while it loads.
function work.ItemText(itemID)
	local name, link = C_Item.GetItemInfo(itemID)
	if link then return link end
	C_Item.RequestLoadItemDataByID(itemID)
	return name or C_Item.GetItemNameByID(itemID) or ("item:" .. tostring(itemID))
end

-- A small picture on one of Blizzard's buttons, with a black outline so it reads on any icon. Its textures are the button's
-- own, Blizzard's form for an item overlay (Blizzard_ItemButton, IconOverlay), so they hide, clip, fade and layer with it. The
-- caller places and sizes mark.Icon, which the outline follows, and keeps the mark in a table of its own, never on the button.
local OUTLINE = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } -- a black copy one unit off each diagonal
local Mark = {}
Mark.__index = Mark

function Mark:SetAtlas(atlas)
	for _, texture in ipairs(self) do texture:SetAtlas(atlas) end
end

function Mark:SetShown(shown)
	for _, texture in ipairs(self) do texture:SetShown(shown) end
end

function work.NewMark(button)
	local icon = button:CreateTexture(nil, "OVERLAY", nil, 7)
	local mark = setmetatable({ icon, Icon = icon }, Mark)
	for _, shift in ipairs(OUTLINE) do
		local shadow = button:CreateTexture(nil, "OVERLAY", nil, 6)
		shadow:SetPoint("TOPLEFT", icon, "TOPLEFT", shift[1], shift[2])
		shadow:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", shift[1], shift[2])
		shadow:SetVertexColor(0, 0, 0)
		mark[#mark + 1] = shadow
	end
	return mark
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
function work:HoldCVar(module, name, value, kind)
	return core:HoldCVar(module, name, value, kind)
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
	if self.speaker then self.speaker.log.beta("said", "notice", text) end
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

function work.IsGamepadUI()
	return core.IsGamepadUI()
end

function work.GamepadMenuOpen()
	return core.GamepadMenuOpen()
end

function work:SetPadChoice(module, direction, button, onHold)
	return core:SetPadChoice(module, direction, button, onHold)
end

function work.PadKey(slot)
	return core:PadKey(slot)
end

function work:QuietVendor(module, wanted)
	core:QuietVendor(module, wanted)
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

-- A game object's ID, nil for anything else.
function work.ObjectID(guid)
	local kind, id = work.GUID(guid)
	return kind == "GameObject" and id or nil
end
work.BOBBER_ID = 35591 -- the fishing bobber's object ID, read in game

-- What a build logs, read once from the TOC's Version. A tag that names an alpha or a beta is a beta, the packager's own rule
-- for a pre-release (BigWigsMods/packager release.sh, file_type), and any other tag is a release. The packager's token unfilled,
-- as in a checkout, and the commit a copy is stamped with (tests/deploy.sh) are a working build.
local function LevelOf(addon)
	local version = C_AddOns.GetAddOnMetadata(addon, "Version")
	version = type(version) == "string" and version:lower() or ""
	if not version:find("^v?%d+%.%d") then return "working" end
	return (version:find("alpha", 1, true) or version:find("beta", 1, true)) and "beta" or "release"
end

-- module.log.release, .beta and .working each write a line, ("event", key, value, ...), in a build of that level or a fuller
-- one: a release keeps the least and a working build everything. Below its level a call does nothing. BETA and WORKING are
-- for work done only for a line: if log.WORKING then log.working("bars read", "count", Count()) end.
local function Nothing() end
local function SetLevel(module)
	local level = LevelOf(module.addon)
	local function Write(event, ...) work:Write(module, event, ...) end
	module.tester, module.release = level ~= "working" or nil, level == "release" or nil
	module.log = { release = Write, beta = module.release and Nothing or Write, working = module.tester and Nothing or Write,
		BETA = not module.release, WORKING = not module.tester }
end

-- A module's record exists from file load, so every file can name the module to the kit before the Settings
-- category does (RegisterModule fills it in later). command is the slash word, the addon's name in lower case unless given.
function work:NewModule(addonName, class, command)
	local module = self.records[addonName]
	if not module then
		module = { addon = addonName, title = C_AddOns.GetAddOnMetadata(addonName, "Title"),
			notes = C_AddOns.GetAddOnMetadata(addonName, "Notes") }
		SetLevel(module)
		self.records[addonName] = module
	end
	self.speaker = module -- whose log a plain notice goes in, LoadSaved's before RegisterModule too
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

-- The saved variable as a table to use, and why it is not the saved one: a newer build's ("newer"), one from before the
-- oldest shape the steps reach ("old") or not a table ("unreadable").
local function UsableSave(globalName, spec)
	local saved = _G[globalName]
	if saved == nil then return {} end
	if type(saved) ~= "table" then return {}, "unreadable" end
	if next(saved) == nil then return saved end
	-- A save with no number was made before the kit kept one. It counts as current unless the module says how far back it reads.
	local schema = type(saved.schema) == "number" and saved.schema or spec.oldest and 0 or spec.schema
	if schema > spec.schema then return {}, "newer" end
	if schema < (spec.oldest or 0) then return {}, "old" end
	return saved
end

local function IsBehind(target, spec)
	return target ~= nil and target.schema ~= nil and target.schema < spec.schema
end

-- The player's line for a save that was not used: a module's voiced line ({ noise, report }) in its voice, else the kit's.
local function TellSave(module, line, fallback)
	if line then return work:Say(module, line) end
	work:Print(fallback:format(module.title))
end

-- Each table runs the steps above its own number, so a character's is brought up on its own login, whatever the account's
-- has already done.
local function Upgrade(target, steps, schema, ...)
	for step = (target.schema or schema) + 1, schema do
		if steps and steps[step] then steps[step](target, ...) end
		target.schema = step
	end
	target.schema = schema
end

-- The account's saved table, and the character's when spec.character names one.
-- spec: schema, the number of the shape now; oldest, the lowest number still read, below which a save starts fresh (without it
-- nothing does); migrations and characterMigrations, a step for each number above it; defaults and characterDefaults; newer and
-- fresh, the module's own lines for a save that was not used.
function work:LoadSaved(module, globalName, spec)
	local db, why = UsableSave(globalName, spec)
	local characterDb, characterWhy
	if spec.character then characterDb, characterWhy = UsableSave(spec.character, spec) end
	-- A newer build's save is left as it is, so going back to that build finds everything. Both tables are written together or
	-- not at all, since one left alone would pair data of two builds: the module runs on empty copies, which it does not share.
	-- The log has not started yet; StartLog writes the line.
	module.savedHeld = (why == "newer" or characterWhy == "newer") and "newer" or nil
	if module.savedHeld then db, characterDb = {}, characterDb and {} end
	-- The steps work on copies of both, since the account's may move data out of the character's, so one that fails leaves both
	-- saves whole for the next login.
	if IsBehind(db, spec) or IsBehind(characterDb, spec) then db, characterDb = CopyDefault(db), characterDb and CopyDefault(characterDb) end
	module.saved, module.characterSaved = db, characterDb
	if module.savedHeld then
		TellSave(module, spec.newer, L["%s is out of date. Update it to use your saved data."])
	elseif why or characterWhy then
		module.log.release("saved fresh", "account", why, "character", characterWhy)
		-- A module's own line names what the account held, so it is not said when only this character's table was reset.
		if why or not spec.fresh then TellSave(module, spec.fresh, L["Your %s data has been reset."]) end
	end
	-- The account's steps get the character's table too, as the first character's login runs them, once for the account.
	Upgrade(db, spec.migrations, spec.schema, characterDb)
	if characterDb then Upgrade(characterDb, spec.characterMigrations, spec.schema) end
	FillDefaults(db, spec.defaults)
	if characterDb then FillDefaults(characterDb, spec.characterDefaults) end
	if not module.savedHeld then
		_G[globalName] = db
		if characterDb then _G[spec.character] = characterDb end
	end
	return db, characterDb
end

-- class is a RAID_CLASS_COLORS key ("DRUID") for the device's name; without one the line color is used.
function work:RegisterModule(addonName, class)
	local module = self.records[addonName] or { addon = addonName }
	module.title, module.notes = C_AddOns.GetAddOnMetadata(addonName, "Title"), C_AddOns.GetAddOnMetadata(addonName, "Notes")
	module.class = class or module.class
	if not module.log then SetLevel(module) end
	module = core:RegisterModule(module)
	-- The core's addon menu handler opens the page through this, since the core calls only its own code.
	module.openOptions = function() work:OpenOptions(module) end
	self.records[addonName] = module
	self.speaker = module
	module.class = class or module.class
	return module
end

-- Selecting the module's category from addon code is blocked under the gamepad interface; there the player is told where the
-- page is instead.
function work:OpenOptions(module)
	if core.IsGamepadUI() then
		self:Print(L["Find it in Options, then %s, %s, %s."]:format(ADDONS, core.title, module.title))
	else
		Settings.OpenToCategory(module.category:GetID())
	end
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

-- What a find says of the character in place of who it is: class and race IDs, level, and each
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
	if module.log.WORKING then return UnitName("player") or "?" end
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
		if (key == "name" or key == "target") and type(value) == "string" and core.Readable(value) and value ~= "-" then list[index + 1] = PeerLabel(value) end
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

-- What every log hears of the game around the module, by level: the input in use, the zone, and each screenshot, the player's
-- way to mark a moment.
local CONTEXT = {
	release = {
		GAME_PAD_ACTIVE_CHANGED = function(log, isActive) log.release("input", "device", isActive and "gamepad" or "mouse_keyboard") end,
	},
	beta = {
		SCREENSHOT_SUCCEEDED = function(log) log.beta("screenshot", "file", "WoWScrnShot_" .. date("%m%d%y_%H%M%S")) end,
	},
}
for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
	CONTEXT.beta[event] = function(log) log.beta("zone", ZoneLine()) end
end

-- Where the player stands, as pairs, so every module says it one way. A release's log says only whether it is an instance.
function work:Place(module)
	local pairsList = {}
	local mapID = module.log.BETA and C_Map.GetBestMapForUnit("player")
	if mapID then
		pairsList[1], pairsList[2] = "map", mapID
		local position = C_Map.GetPlayerMapPosition(mapID, "player")
		if position then pairsList[3], pairsList[4] = "pos", ("%.3f,%.3f"):format(position:GetXY()) end
	end
	pairsList[#pairsList + 1], pairsList[#pairsList + 2] = "instance", (IsInInstance()) and true or false
	return unpack(pairsList)
end

-- The character's level and profession ranks and the UI scale, which the game does not have yet when the session line is
-- written: it reads no ranks and a scale of 1.
local characterLines = {}
local function LogCharacter(module)
	if not core:IsLogging(module) then return end
	local _, _, level, skills = work.CharacterFacts()
	local line = core.LogLine("character", "level", level, "skills", skills ~= "" and skills or nil,
		"ui_scale", UIParent and UIParent:GetEffectiveScale())
	if line == characterLines[module.addon] then return end
	characterLines[module.addon] = line
	core:Log(module, line)
end

-- The game's own CPU measurement, read as Blizzard's AddonList.lua (GetAddonMetricPercent) reads it. Its counts run on through
-- a reload, so the ones at the log's start are taken off. The game_ values are the whole game's frames, in every addon's log,
-- since a player may send only one.
local COUNTS = { { "over_1ms", "CountTimeOver1Ms" }, { "over_5ms", "CountTimeOver5Ms" }, { "over_10ms", "CountTimeOver10Ms" },
	{ "over_50ms", "CountTimeOver50Ms", game = true }, { "over_100ms", "CountTimeOver100Ms", game = true } }
local countsAtStart = {}
local function ProfilerCounts(addon)
	local counts = {}
	if C_AddOnProfiler and C_AddOnProfiler.IsEnabled() then
		for _, count in ipairs(COUNTS) do
			local metric = Enum.AddOnProfilerMetric[count[2]]
			counts[count[1]] = metric and C_AddOnProfiler.GetAddOnMetric(addon, metric)
			if count.game then counts["game_" .. count[1]] = metric and C_AddOnProfiler.GetApplicationMetric(metric) end
		end
	end
	return counts
end

local function LogProfiler(module)
	if not (C_AddOnProfiler and C_AddOnProfiler.IsEnabled()) then return end
	local addon, metric = module.addon, Enum.AddOnProfilerMetric
	local function Share(which)
		local app, overall = C_AddOnProfiler.GetApplicationMetric(which), C_AddOnProfiler.GetOverallMetric(which)
		local own = C_AddOnProfiler.GetAddOnMetric(addon, which)
		local total = app - overall + own
		return total > 0 and own / total * 100 or 0
	end
	local facts = { "avg_ms", C_AddOnProfiler.GetAddOnMetric(addon, metric.SessionAverageTime),
		"share_pct", Share(metric.SessionAverageTime), "recent_pct", Share(metric.RecentAverageTime),
		"peak_ms", C_AddOnProfiler.GetAddOnMetric(addon, metric.PeakTime) }
	local now, start = ProfilerCounts(addon), countsAtStart[addon] or {}
	local function Add(name, value) facts[#facts + 1], facts[#facts + 2] = name, value end
	local function AddCount(name) if now[name] then Add(name, now[name] - (start[name] or 0)) end end
	for _, count in ipairs(COUNTS) do AddCount(count[1]) end
	Add("game_avg_ms", C_AddOnProfiler.GetApplicationMetric(metric.SessionAverageTime))
	Add("game_peak_ms", C_AddOnProfiler.GetApplicationMetric(metric.PeakTime))
	for _, count in ipairs(COUNTS) do AddCount("game_" .. count[1]) end
	module.log.release("cpu", unpack(facts))
end

-- The machine, as pairs for the session line.
local function Device()
	local width, height = GetPhysicalScreenSize()
	local pad = C_GamePad and C_GamePad.IsEnabled()
	return "locale", GetLocale(), "screen", ("%sx%s"):format(tostring(width), tostring(height)), "gamepad", pad and "on" or "off",
		"pad_device", pad and C_GamePad.GetActiveDeviceID() or nil
end

-- Memory as Blizzard's AddOns list reads it (AddonList.lua: UpdateAddOnMemoryUsage, then GetAddOnMemoryUsage). The reading walks
-- every addon in one frame, 41 ms on the Deck, so only a working build takes it, as the player leaves.
local function LogMemory(module)
	if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return end
	core:UpdateMemory()
	module.log.working("memory", "own_kb", math.floor(GetAddOnMemoryUsage(module.addon) + 0.5),
		"all_lua_mb", collectgarbage("count") / 1024)
end

local function WriteClosing(module)
	if module.log.WORKING then
		work:FlushEvents(module)
		core:LogLines(module, work:TimingLines(module))
		LogMemory(module)
	end
	LogProfiler(module)
end

-- One frame per module for its log: the context lines every log keeps, the handlers the module listed and the closing lines.
local watchHandlers, watchFrames = {}, {}

local function WatchEvent(module, event, ...)
	if event == "PLAYER_LOGOUT" then return WriteClosing(module) end
	if event == "PLAYER_ENTERING_WORLD" then
		local state = work.frameWork[module.addon]
		local atLogin, afterReload = ...
		if state and (atLogin or afterReload) then state.since = GetTime() end
		LogCharacter(module)
		core:LogState(module)
	end
	for _, handler in ipairs(watchHandlers[module.addon][event] or {}) do
		-- Timed like an event frame's handlers, so a slow frame can name the log's own work.
		local started = debugprofilestop()
		local ok, problem = pcall(handler, ...)
		work:FrameWork(module, "log " .. event, started)
		if not ok then
			if module.tester then problem = core.Scrub(tostring(problem)) end
			module.log.release("handler error", "event", event, "message", problem)
			core:LogState(module)
			if not module.tester then core:Debug(core.LogLine("handler error", "event", event, "message", problem, "module", module.title)) end
		end
	end
end

-- handlers: { release = { EVENT = function }, beta = ..., working = ... }. A level the build does not reach is not listened for.
local function WatchFrame(module, handlers)
	local frame = watchFrames[module.addon]
	if not frame then
		frame = CreateFrame("Frame")
		watchFrames[module.addon] = frame
		frame:SetScript("OnEvent", function(_, event, ...) WatchEvent(module, event, ...) end)
	end
	local log, byEvent = module.log, {}
	local function Add(events, wrap)
		for event, handler in pairs(events or {}) do
			byEvent[event] = byEvent[event] or {}
			table.insert(byEvent[event], wrap and function(...) handler(log, ...) end or handler)
		end
	end
	for level in pairs(handlers) do
		assert(type(log[level]) == "function", ("StartLog: %q is not release, beta or working"):format(tostring(level)))
	end
	for _, level in ipairs({ "release", "beta", "working" }) do
		if log[level] ~= Nothing then
			Add(CONTEXT[level], true)
			Add(handlers[level])
		end
	end
	watchHandlers[module.addon] = byEvent
	frame:UnregisterAllEvents()
	for event in pairs(byEvent) do frame:RegisterEvent(event) end
	frame:RegisterEvent("PLAYER_ENTERING_WORLD")
	frame:RegisterEvent("PLAYER_LOGOUT")
end

-- A save is read before the log starts, so its lines wait for it. By addon; false once it has started.
local earlyLines, EARLY_LINES = {}, 10

function work:StartLog(module, saved, handlers)
	local fresh = core:StartLog(module, saved)
	-- Without its saved table a module keeps no log; a working build must not break over it.
	if not core:IsLogging(module) then return end
	if module.log.WORKING then
		self:AddWorkingSection(module)
		if module.workingSection then core:ShowBuilds() end
	end
	WatchFrame(module, handlers or {})
	self:StartPeakWatch(module)
	if fresh then countsAtStart[module.addon] = ProfilerCounts(module.addon) end
	local version, build = GetBuildInfo()
	local class, race, level = select(3, UnitClass("player")), select(3, UnitRace("player")), UnitLevel("player") or 0
	local facts = { "client", version, "build", build, "addon", C_AddOns.GetAddOnMetadata(module.addon, "Version") or "?",
		"character", self:CharacterLabel(module), "level", level, "class", class, "race", race,
		"build_kind", module.log.WORKING and "working" or module.log.BETA and "beta" or "release" }
	local count = #facts
	local function Add(...)
		for index = 1, select("#", ...) do facts[count + index] = (select(index, ...)) end
		count = count + select("#", ...)
	end
	Add(Device())
	if module.log.BETA then Add(ZoneLine()) end
	core:Log(module, date("%Y-%m-%d %H:%M:%S ") .. core.LogLine("session", unpack(facts, 1, count)), true)
	local early = earlyLines[module.addon]
	earlyLines[module.addon] = false
	for _, line in ipairs(early or {}) do self:Write(module, unpack(line, 1, line.count)) end
	-- A held save is a newer build's and is left unwritten, so this line is read in the log's window and never in the file.
	if module.savedHeld then module.log.release("saved held", "reason", module.savedHeld, "sharing", false) end
end

-- Which moment shows each test step, in a working build: rows of { "step", "event", key = value, ... }. The kit takes a
-- picture named for the step, once a session, as the log writes that event with those values.
work.pictureRows, work.pictured = {}, {}
function work:PictureWhen(module, rows)
	if module.log.WORKING then self.pictureRows[module.addon] = rows end
end

local function HoldsAll(row, ...)
	for key, wanted in pairs(row) do
		local found = type(key) == "number"
		for index = 1, found and 0 or select("#", ...), 2 do
			local name, value = select(index, ...)
			if name == key and core.Readable(value) and value == wanted then found = true end
		end
		if not found then return false end
	end
	return true
end

-- A picture the kit holds back, as in a fight, leaves its row for the next time.
function work:LookForPicture(module, event, ...)
	local rows = self.pictureRows[module.addon]
	if not rows then return end
	for _, row in ipairs(rows) do
		if row[2] == event and not self.pictured[row] and HoldsAll(row, ...) then
			core:TakePicture(module, row[1], function() self.pictured[row] = true end)
		end
	end
end

-- One line in the module's log, for module.log's three calls.
function work:Write(module, event, ...)
	if not core:IsLogging(module) then
		local early = earlyLines[module.addon]
		if early == nil then
			early = {}
			earlyLines[module.addon] = early
		end
		if early and #early < EARLY_LINES then early[#early + 1] = { count = select("#", ...) + 1, event, ... } end
		return
	end
	if module.tester then return core:Log(module, core.LogLine(event, Labelled(...))) end
	core:Log(module, core.LogLine(event, ...))
	self:LookForPicture(module, event, ...)
end

-- Counts by name in one value, sorted, as name:count,... (the form of slow frame's ran=); nil for none.
local function CountList(counts)
	local list = {}
	for name in pairs(counts) do list[#list + 1] = name end
	if #list == 0 then return nil end
	table.sort(list)
	for index, name in ipairs(list) do list[index] = name .. ":" .. counts[name] end
	return table.concat(list, ",")
end

-- How often each event came to a module's frames, one line at logout, in a working build.
work.eventCounts = {}
function work:FlushEvents(module)
	local list = CountList(self.eventCounts[module.addon] or {})
	if list then module.log.working("events", "names", list) end
	self.eventCounts[module.addon] = nil
end
local function CountEvent(module, event)
	local counts = work.eventCounts[module.addon]
	if not counts then
		counts = {}
		work.eventCounts[module.addon] = counts
	end
	counts[event] = (counts[event] or 0) + 1
end

-- A module's own work in one frame, in a working build and a beta: its event handlers, its coalesced functions and what it
-- times (work:Time). A frame over the bar is one "slow frame" line naming what ran and its tier, written on the frame after.
-- A working build looks for what to improve and a beta for what a player felt, so a beta's bar is higher and its lines fewer.
local SLOW_FRAME_PARTS, LOGIN_SECONDS = 6, 10
local SLOW_FRAME = { working = { ms = 5, lines = 40 }, beta = { ms = 10, lines = 10 } }
-- Tiers by milliseconds, largest first; they follow the game's profiler buckets.
local TIERS = { { 100, "freeze" }, { 50, "hitch" }, { 10, "slow" }, { 5, "watch" } }
local function Tier(ms)
	for _, tier in ipairs(TIERS) do
		if ms >= tier[1] then return tier[2] end
	end
end

work.frameWork = {}
-- A module's frame sums, made when its log starts. Login's seconds count from the world's first load (WatchEvent), which a slow
-- one reaches 10 seconds after the addons, or from the start of a log begun later.
local function FrameState(module)
	local state = work.frameWork[module.addon]
	if not state then
		state = { frame = { total = 0, topMs = 0, parts = {}, starts = {}, sizes = {}, count = 0 }, lines = 0, seen = 0,
			since = IsLoggedIn() and GetTime() or math.huge }
		work.frameWork[module.addon] = state
	end
	return state
end
local function AtLogin(state) return GetTime() - state.since < LOGIN_SECONDS end

-- Work that began at started, from debugprofilestop(), and has just ended.
function work:FrameWork(module, name, started)
	if not (module.log.BETA and core:IsLogging(module)) then return end
	local ms = debugprofilestop() - started
	local bar = module.log.WORKING and SLOW_FRAME.working or SLOW_FRAME.beta
	local state = FrameState(module)
	local now = GetTime()
	local frame = state.frame
	if frame.at ~= now then
		-- A frame whose line is still to be written keeps its sums; any other is used again, so a quiet frame makes no table.
		if frame.reported then
			frame = { parts = {}, starts = {}, sizes = {} }
			state.frame = frame
		else
			for part in pairs(frame.parts) do frame.parts[part] = nil end
		end
		frame.at, frame.total, frame.topMs, frame.count = now, 0, 0, 0
	end
	-- What began after this did ran inside it, such as an event a call here set off, and is counted already.
	local own, count, starts, sizes = ms, frame.count, frame.starts, frame.sizes
	while count > 0 and starts[count] >= started do
		own, count = own - sizes[count], count - 1
	end
	count = count + 1
	frame.count, starts[count], sizes[count] = count, started, ms
	own = math.max(own, 0)
	local before, parts = frame.total, frame.parts
	frame.total = before + own
	local partMs = (parts[name] or 0) + own
	parts[name] = partMs
	if partMs > frame.topMs then frame.top, frame.topMs = name, partMs end
	-- The largest frame since the peak watch last looked, so a rise it finds reads beside what the kit timed.
	if frame.total > state.seen then state.seen, state.seenPart = frame.total, frame.top end
	if before >= bar.ms or frame.total < bar.ms then return end
	-- Login's frames are reported apart from play, so they are marked and do not use up the lines.
	local login = AtLogin(state)
	if not login then
		if state.lines >= bar.lines then return end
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
		module.log.beta("slow frame", "at", stamp, "work_ms", frame.total, "tier", Tier(frame.total), "ran", table.concat(ran, ","),
			"login", login or nil, "capped", (not login and state.lines >= bar.lines) or nil)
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
	module.log.working("peak rose", "to_ms", peak, "tier", Tier(peak), "timed_ms", timed, "timed_part", part,
		"login", AtLogin(state), "capped", watch.lines >= PEAK_WATCH_LINES or nil)
end

function work:StartPeakWatch(module)
	if module.log.BETA then FrameState(module) end
	if not module.log.WORKING or self.peakWatch[module.addon] then return end
	if not (C_AddOnProfiler and C_AddOnProfiler.IsEnabled() and C_Timer.NewTicker) then return end
	self.peakWatch[module.addon] = { peak = PeakNow(module.addon), lines = 0 }
	C_Timer.NewTicker(PEAK_WATCH_SECONDS, function() work:LookAtPeak(module) end)
end

function work:DispatchEvent(module, handlers, event, ...)
	if module.log.WORKING then CountEvent(module, event) end
	local handler = handlers[event]
	if not handler then return end
	local started = debugprofilestop()
	handler(...) -- an error leaves this frame's sum without the handler's time; it is not caught, so errors read as before
	self:FrameWork(module, event, started)
end

-- The kit sets the frame's one OnEvent, which runs handlers[event](...) and, above a release, times it for the log.
-- options: unit = { EVENT = "player" }, later = { EVENT = true }.
function work:EventFrame(module, handlers, options)
	options = options or {}
	local frame = CreateFrame("Frame")
	for event in pairs(handlers) do
		local unit = options.unit and options.unit[event]
		-- A game update that drops an event makes the module slower, not broken (Blizzard_Console.lua guards the same way).
		if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then
			module.log.release("event skipped", "event", event, "reason", "not_a_client_event")
		elseif unit then
			frame:RegisterUnitEvent(event, unit)
		elseif not (options.later and options.later[event]) then
			frame:RegisterEvent(event)
		end
	end
	if module.log.BETA then
		frame:SetScript("OnEvent", function(_, event, ...) work:DispatchEvent(module, handlers, event, ...) end)
	else
		frame:SetScript("OnEvent", function(_, event, ...)
			local handler = handlers[event]
			if handler then handler(...) end
		end)
	end
	return frame
end

-- Wraps a working-build command: a header with the module's own lines from details(), the command, then its lines shown.
function work:LoggedCommand(module, action, run, details)
	return function(text)
		if not core:IsLogging(module) then return run(text) end
		local version, build = GetBuildInfo()
		local _, faction = UnitFactionGroup("player")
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
	if not module.log.WORKING then return end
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

-- Times a call that began at started (from debugprofilestop()): for the timings at logout, and for a slow frame's line.
function work:Time(module, name, started)
	self:TimeMs(module, name, debugprofilestop() - started)
	self:FrameWork(module, name, started)
end

-- call, timed under name as Time does. A release gets call itself back, so timing a hot function costs its players nothing.
function work:Timed(module, name, call)
	if not module.log.BETA then return call end
	local function Done(started, ...)
		self:Time(module, name, started)
		return ...
	end
	return function(...) return Done(debugprofilestop(), call(...)) end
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
	delay = delay or 0
	local pending, due, epoch, first, last = false, false, 0, nil, nil
	local function Run(mine)
		if mine ~= epoch then return end
		pending, due = false, false
		if not module.log.BETA then return fn() end
		local started = debugprofilestop()
		fn()
		work:TimeMs(module, name or "coalesced", debugprofilestop() - started)
		work:FrameWork(module, "coalesced:" .. (name or "unnamed"), started)
	end
	-- One timer for a burst: when calls have moved the run on, it waits for the rest.
	local function Wait(seconds, mine)
		C_Timer.After(seconds, function()
			if mine ~= epoch then return end
			local rest = maxWait and math.min(last + delay, first + maxWait) - GetTime() or 0
			if rest > 0 then return Wait(rest, mine) end
			due = true
			-- A timer is charged to whoever set off the burst, so it only hands the run to this addon's own frame.
			RunAsOwn(function() Run(mine) end)
		end)
	end
	local function Call()
		if due then return end
		if maxWait then last = GetTime() end
		if pending then return end
		pending, first = true, last
		Wait(maxWait and math.min(delay, maxWait) or delay, epoch)
	end
	local function Cancel()
		epoch, pending, due = epoch + 1, false, false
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

-- A tooltip's note, a blank line under the text and green, as Blizzard sets the extra line of its own rows
-- (Blizzard_Settings.lua, CreateOptionsInitTooltip).
local function WithNote(text, note)
	if not note then return text end
	return (text and text .. "\n\n" or "") .. GREEN_FONT_COLOR:WrapTextInColorCode(note)
end

-- Tooltip text of a row: its tooltip, one line per option for a choice or per entry of a checkbox's lines ({ label,
-- description }, the game's own text), then its note. The tooltip is the only place addon text can sit beside a Blizzard
-- control without a row of the module's own.
local function RowTooltip(row)
	local lines = { row.tooltip }
	for _, named in ipairs(row.kind == "choice" and row.values or row.lines or {}) do
		-- Each a blank line below the last, its name in white before its sentence, as the same function lists a dropdown's.
		if named.description then
			lines[#lines + 1] = ("\n%s: %s"):format(HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(named.label), named.description)
		end
	end
	return WithNote(#lines > 0 and table.concat(lines, "\n") or nil, row.note)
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
-- Commands, then a working build's own section at the very bottom.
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
		-- A working build's rows are not for players.
		assert(section.place ~= "working" or module.log.WORKING,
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

-- Source choices are the kit's: names, order and default, so every module reads the same. The module gives a whole
-- sentence for each, since a sentence built around a slotted word cannot be translated well.

-- Two levels, both sharing: Self Found shows only the player's own finds, Friends adds what others send (decision 0126).
work.SOURCE_LEVEL = { SELF = 1, FRIENDS = 2 }
local SOURCE_CHOICES = {
	{ value = 1, name = L["Self Found"], text = "self" },
	{ value = 2, name = FRIENDS, text = "friends" },
}

-- Values from here are marked, so BuildOptions can refuse source choices built by hand.
work.sourceChoiceSets = setmetatable({}, { __mode = "k" })

function work:SourceChoices(spec)
	assert(type(spec.self) == "string", "SourceChoices needs spec.self, the module's sentence for what it tracks alone")
	assert(spec.friends == nil or type(spec.friends) == "string", "SourceChoices takes spec.friends as the module's sentence")
	local choices = {}
	self.sourceChoiceSets[choices] = true
	for _, choice in ipairs(SOURCE_CHOICES) do
		local text = spec[choice.text]
		if text then choices[#choices + 1] = { value = choice.value, label = choice.name, description = text } end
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
	-- A saved level the module does not offer becomes the nearest one below it that it does, or the lowest offered. Both sets
	-- where a character can have its own, since either can come into use without a new login.
	local character = module.characterOptions
	for _, store in ipairs(character and { character.account, character.own.settings } or { options }) do
		if type(store.sourceLevel) == "number" then
			local nearest = choices[1].value
			for _, choice in ipairs(choices) do
				if choice.value <= store.sourceLevel then nearest = choice.value end
			end
			store.sourceLevel = nearest
		end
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
-- A row under the addon's own Enable checkbox greys and stays in line, as Blizzard greys a row that is no child
-- (Audio.lua, Use Discord Client Settings). A row under another option greys with that option's parent too.
local ENABLE_KEY = "enabled"
local function PutUnder(initializer, module, checkboxes, key)
	if key ~= ENABLE_KEY then initializer:Indent() end
	while key do
		local parent = checkboxes[key]
		initializer:AddModifyPredicate(function() return parent.setting:GetValue() end)
		initializer:AddEvaluateStateCVar(module.addon .. "_" .. key)
		key = parent.under
	end
end

local function BuildRows(module, db, sections, settings, checkboxes)
	local category, layout = module.category, module.layout
	for _, section in ipairs(sections) do
		if section.heading then layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(section.heading, section.tooltip)) end
		for _, row in ipairs(section.rows) do
			local setting, initializer
			local store, default = row.store or db, row.default
			if row.kind == "choice" then store, default = ChoiceStore(store, row.values, row.default) end
			if row.key then
				-- Only CharacterRow has no default; its value is always there to take the type from.
				local sample = default
				if sample == nil then sample = store[row.key] end
				setting = Settings.RegisterAddOnSetting(category, module.addon .. "_" .. row.key, row.key, store,
					Settings.VarType[VAR_TYPES[type(sample)]], row.label, default)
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
			if setting then
				local was = setting:GetValue()
				setting:SetValueChangedCallback(function(_, value)
					local changed = value ~= was -- the page's Defaults button calls this for every row
					was = value
					if row.kind == "choice" then value = row.values[value].value end
					if row.onChange then row.onChange(value) end
					-- The state line has the options at world entry only. A row with its own store writes its own line (CharacterRow).
					if changed and not row.store then module.log.beta("setting changed", "key", row.key, "value", value) end
				end)
			end
			if row.under then
				-- A child built before its parent would silently stay a top-level, always-clickable row.
				assert(checkboxes[row.under], ("row %q: under %q must name a checkbox listed above it"):format(
					tostring(row.key), tostring(row.under)))
				PutUnder(initializer, module, checkboxes, row.under)
			end
			if row.kind == "checkbox" then checkboxes[row.key] = { setting = setting, under = row.under } end
		end
	end
end

-- A character's own options on a page that saves on the account (decision 0144). The two sets stay apart, each in its own
-- saved table. The module reads and writes its options through the table returned here, which goes to the set in use, as
-- ChoiceStore does for one row. A write goes there whether or not the set holds the key yet; a read of one it lacks, such
-- as an option added since, gives the account's. A working build's rows are always the account's (`shared`).
function work:CharacterSettings(module, account)
	local own = assert(module.characterSaved, "CharacterSettings needs LoadSaved's spec.character")
	own.characterSettings = own.characterSettings == true
	if own.characterSettings then own.settings = own.settings or {} end
	module.log.release("character settings", "on", own.characterSettings)
	local shared = {}
	local function InUse(key) return own.characterSettings and not shared[key] and own.settings or account end
	local options = setmetatable({}, {
		__index = function(_, key)
			local value = InUse(key)[key]
			if value == nil then return account[key] end
			return value
		end,
		__newindex = function(_, key, value) InUse(key)[key] = value end,
	})
	module.characterOptions = { options = options, account = account, own = own, shared = shared }
	return options
end

-- The character's set holds a value for every row, so the account's never shows through. One it lacks, at the first
-- turn-on or for an option added since, starts from the account's; one whose row is gone goes.
local function FillOwn(own, account, rows)
	local kept = {}
	for key, row in pairs(rows) do
		if own.settings then kept[key] = own.settings[key] end
		if kept[key] == nil then kept[key] = account[key] end
		if kept[key] == nil then kept[key] = row.default end
	end
	own.settings = kept
end

-- The checkbox, in Blizzard's words (ChatConfigFrame.lua, text to speech). It has no default, so the page's Defaults
-- button resets the set in use and never swaps the two.
local function CharacterRow(module, sections, settings)
	local character, rows = module.characterOptions, {}
	local account, own = character.account, character.own
	for _, section in ipairs(sections) do
		for _, row in ipairs(section.rows) do
			if row.key and section.place == "working" then
				character.shared[row.key] = true
			elseif row.key then
				rows[row.key] = row
				-- Blizzard writes a checkbox's default only in the set in use, and its panel fails on a setting with no value.
				if row.kind == "checkbox" and account[row.key] == nil then account[row.key] = row.default end
			end
		end
	end
	if own.characterSettings then FillOwn(own, account, rows) end
	return { kind = "checkbox", key = "characterSettings", store = own, label = CHARACTER_SPECIFIC_SETTINGS,
		tooltip = CHARACTER_SPECIFIC_SETTINGS_TOOLTIP, onChange = function(on)
			if on then FillOwn(own, account, rows) end
			module.log.release("character settings", "on", on)
			-- The rows on the page and the module both hear each value that differs, as they do when the player changes it.
			for key, row in pairs(rows) do
				local accounts = account[key]
				if accounts == nil then accounts = row.default end
				if own.settings and own.settings[key] ~= accounts then settings[key]:NotifyUpdate() end
			end
		end }
end

-- First on the page, as Blizzard's is on Keybindings (Keybindings.lua:303), because the Enable checkbox is in the set too.
local function AddCharacterRow(module, ordered, settings)
	local row = CharacterRow(module, ordered, settings)
	local lead = ordered[1] and ordered[1].place == "lead" and table.remove(ordered, 1)
	table.insert(ordered, 1, { place = "lead", rows = { row, unpack(lead and lead.rows or {}) } })
end

-- The page in its one order. A working section is held until FinishModule has added Commands, so it sits at the very
-- bottom; its settings join the returned table then.
function work:BuildOptions(module, db, sections)
	local settings, checkboxes, main, working = {}, {}, {}, {}
	local ordered = OrderedSections(module, sections)
	if module.characterOptions then
		assert(module.characterOptions.options == db, "BuildOptions needs the table CharacterSettings returned")
		AddCharacterRow(module, ordered, settings)
	end
	for _, section in ipairs(ordered) do
		table.insert(section.place == "working" and working or main, section)
	end
	BuildRows(module, db, main, settings, checkboxes)
	module.workingOptions = #working > 0 and { db = db, sections = working, settings = settings, checkboxes = checkboxes } or nil
	return settings
end

-- A working build turns on the toolkit page's Working Build rows. Its own development commands are typed in chat
-- (`/command help` lists them), with no rows on its page.
function work:AddWorkingSection(module)
	-- A player's build that starts its log before its page is built is logging here too.
	if module.workingSection or not (module.finished and module.log.WORKING) then return end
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
				-- The button's click handler gets the button, not typed words: run it as the bare command. The tooltip is the chat
				-- help's line with the period a tooltip ends in.
				module.layout:AddInitializer(CreateSettingsButtonInitializer(
					entry.label or ("/" .. command.name .. " " .. entry.action), entry.button or L["Run"], function() entry.run("") end,
					WithNote(entry.description .. ".", entry.note), false))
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
	local header = L["%s commands:"]:format(command.title)
	core:PrintBlock(header, rows)
	if self.speaker then self.speaker.log.beta("said", "notice", header) end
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
	if not module.log.WORKING then
		-- Development commands are the developer's own: a player's build has none. What a report needs of a module's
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
