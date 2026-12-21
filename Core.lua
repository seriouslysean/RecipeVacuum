local addonName, ns = ...
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local toolkit = ns.toolkit

-- "DRUID": the class color the addon's name takes in chat.
ns.module = toolkit:NewModule(addonName, "DRUID")

local SCHEMA = 29

ns.BUILD = tonumber((select(2, GetBuildInfo())))
ns.INTERFACE = (select(4, GetBuildInfo()))
-- The tag alone: a working build's stamp goes on past it.
ns.VERSION = (C_AddOns.GetAddOnMetadata(addonName, "Version") or ""):match("^%S+")

-- How far the player listens for sources; each level includes the ones before it.
ns.LEVEL = toolkit.SOURCE_LEVEL

-- Below Self Found: not offered, so a character saved on it loads on Self Found.

-- This character's number on the account, which keys what is kept per character.
-- Never a GUID, and never in a shared row or an export, so the saved file names no character.
local function Me()
	return toolkit:Character(ns.module)
end
ns.Me = Me

function ns.NewLayer()
	return { recipes = {}, items = {} }
end

-- Saved per character; everything else in the saved data is the account's.
local optionDefaults = {
	sourceLevel = ns.LEVEL.FRIENDS,
}
-- The options schema 15 moved.
local SCHEMA_15_OPTIONS = { "sourceLevel", "selfFound", "announceNewFinds", "alertLevel", "openMap" }
-- What Chat Alerts speaks of; each level includes the ones before it.
ns.ALERT = { OFF = 0, SOURCES = 1, SIGHTINGS = 2, ALL = 3 }

local defaults = {
	met = { recipes = {}, items = {} }, -- come across without a source: [recipeID or recipe itemID] = ns.LEVEL
	npcs = {},
	objects = {},
	-- Profession rank sources: [skill line][cap it raises from] = { npcs = { [npcID] = seen },
	-- items = { [book itemID] = seen }, quests = { [questID] = giver npcID }, spell = rank spell,
	-- level = trainer's required level, skill = trainer's required skill }
	ranks = {},
	-- Links made in play, only for recipe items the seed does not have:
	itemRecipe = {},       -- [recipe itemID] = recipeID
	recipeItems = {},      -- [recipeID] = { recipe itemIDs }
	pendingItems = {},     -- [recipe itemID] = {} until its data loads and names the recipe it teaches
	-- Read from each trainer service's tooltip once: [trainer npcID][service name] = spellID
	trainerSpells = {},
	-- Trainers whose learned services were read to the end: [npcID] = { line = skill line,
	-- revs = { [character number] = that character's unsourced count when it was read } }
	learnedReads = {},
	-- Auctioneers this player opened: [npcID] = { faction = the game's reading or false, map, x, y, area, seen }
	auctioneers = {},
	-- Known recipes with no trainer source: [character number][skill line] = { rev = count, ids = { [recipeID] = true } }
	unsourcedKnown = {},
-- recipeFacts: per-build facts from recipe tooltips, rebuilt on a new game build.
}

-- The game can place the player on a continent map with no zone (Odd Child, map 1415).
-- Move such a position to the zone under it, so the pin and the map open on the zone.
function ns.ZonePosition(mapID, x, y)
	local mapInfo = mapID and x and C_Map.GetMapInfo(mapID)
	if not (mapInfo and mapInfo.mapType and mapInfo.mapType <= Enum.UIMapType.Continent) then
		return mapID, x, y
	end
	local zone = C_Map.GetMapInfoAtPosition(mapID, x, y)
	local minX, maxX, minY, maxY
	if zone and zone.mapID ~= mapID then
		minX, maxX, minY, maxY = C_Map.GetMapRectOnMap(zone.mapID, mapID)
	end
	if not (minX and maxX > minX and maxY > minY) then
		return mapID, x, y
	end
	ns.toolkit:Trace(ns.module, "zone position", "from", mapID, "to", zone.mapID)
	return zone.mapID, (x - minX) / (maxX - minX), (y - minY) / (maxY - minY)
end

-- Whether a name may be shown: known to be in this client's language. A name of another or unknown language
-- is kept, never shown; what shows instead is what an unnamed source shows. A fight's name held for a creature
-- shows only once its lookups end with no name (docs/data.md, "Observations").
function ns.NameShown(entry)
	local standing = ns.NameStanding(entry)
	return standing == "own" or standing == "fallback"
end

-- What finds changed since the lists were last made right (Unlearned.lua, RedoTouched): recipes, recipe items, and NPCs
-- whose faction decides which of their sources show.
ns.touched = { recipes = {}, items = {}, npcs = {} }
function ns.Touch(bucket, id)
	ns.touched[bucket][id] = true
end

-- Returns whether its place is news: for a peer's, one that moves what is shown; for our own, the first read here on that
-- map, which no friend was sent. A later own reading a step away is not.
function ns.NoteNPC(npcs, npcID, name, mapID, x, y, seen, fromPeer)
	local npc = npcs[npcID]
	if not npc then
		npc = { positions = {} }
		npcs[npcID] = npc
	end
	-- A name is this client's own reading, kept with the language it was read in; a peer brings none
	-- (docs/data.md, "Observations").
	if name and not fromPeer then
		npc.name, npc.locale, npc.peer, npc.fight = name, GetLocale(), nil, nil
	end
	if mapID and x and y then
		mapID, x, y = ns.ZonePosition(mapID, x, y) -- a peer's or an older build's continent position
		local position = npc.positions[mapID]
		local age = position and (seen or 0) - (position.seen or 0)
		-- A peer's replaces only an older unverified one; this client's own replaces any unverified one.
		if not position or (fromPeer and position.unverified and age > 0) or (not fromPeer and (position.unverified or age >= 0)) then
			npc.positions[mapID] = { x = x, y = y, seen = seen, unverified = fromPeer }
			if not position then return true end
			if fromPeer then return position.x ~= x or position.y ~= y end
			return position.unverified == true
		end
	end
	return false
end

-- A fight's name stands in for a dungeon creature the client would not name: `fight` marks the entry's name as one,
-- "held" until the creature's lookups outside end with no name, then "shown". The client's own reading replaces it.
local FIGHT_HELD, FIGHT_SHOWN = "held", "shown"

-- "own": read by this client in its language, as is a name saved before names were marked;
-- "held" and "fallback": a fight's name, not yet shown and shown; "other_locale": read in another language; "none": no name.
function ns.NameStanding(entry)
	if not (entry and entry.name) then return "none" end
	if entry.locale and entry.locale ~= GetLocale() then return "other_locale" end
	if entry.fight then return entry.fight == FIGHT_SHOWN and "fallback" or "held" end
	return "own"
end

-- True when the fight's name is now held for the creature: one with no name, or with a fight's name not shown here.
function ns.NoteFightName(npcs, npcID, name)
	local npc = npcs[npcID]
	if not npc or (npc.name and not (npc.fight and ns.NameStanding(npc) ~= "fallback")) then return false end
	npc.name, npc.locale, npc.fight = name, GetLocale(), FIGHT_HELD
	return true
end

-- The creature's lookups ended with no name: a held fight's name is shown from now on.
function ns.ShowFightName(npc)
	if ns.NameStanding(npc) == "held" then npc.fight = FIGHT_SHOWN end
end

-- A peer only fills in a faction this client has not read itself. Between peers the newest sighting wins, and at equal
-- times the higher value, so every player settles on the same one. Returns whether it is news: another faction, or the
-- first read here, which no friend was sent.
function ns.NoteNPCFaction(npcID, faction, fromPeer, seen)
	local npc = ns.db.npcs[npcID]
	if not (npc and faction) then return false end
	local held, unverified = npc.faction, npc.factionUnverified
	if fromPeer and held then
		local learned = npc.factionSeen or 0
		seen = seen or 0
		if not unverified or seen < learned or (seen == learned and faction <= held) then return false end
	end
	npc.faction, npc.factionUnverified, npc.factionSeen = faction, fromPeer, fromPeer and seen or nil
	-- It decides which of the NPC's sources are shown, a friend's word of it confirmed too; the caller asks once, at its end.
	ns.Touch("npcs", npcID)
	if held == faction then return not fromPeer and unverified == true end
	return true
end

-- One migration per schema number; never remove one.
local migrations = {}

-- Schema 2 reads schema 1 vendors and trainers keyed by lowercased recipe name.
migrations[2] = function(db)
	local sources, pending = {}, {}
	for name, entries in pairs(db.sources or {}) do
		for _, entry in ipairs(entries) do
			local key
			if entry.type == "vendor" and entry.itemID then
				key = "item:" .. entry.itemID
				entry.recipeName = entry.recipeName or name
				pending[entry.itemID] = { name = name:lower(), spellID = entry.spellID }
			else
				key = "name:" .. name:lower()
			end
			sources[key] = sources[key] or {}
			table.insert(sources[key], entry)
		end
	end
	db.sources, db.pendingItems = sources, pending
end

-- Schema 3 splits self-found and shared layers and keeps each NPC once.
-- Renumbered revisions get a new collection ID so peers resync.
migrations[3] = function(db)
	local found, shared, npcs = ns.NewLayer(), ns.NewLayer(), db.npcs or {}
	for key, entries in pairs(db.sources or {}) do
		for _, entry in ipairs(entries) do
			local layer = entry.origin == "shared" and shared or found
			local observation = {
				kind = entry.type, npc = entry.npcID, faction = entry.faction, seen = entry.seen,
				skill = entry.skill, cost = entry.cost, price = entry.price, limited = entry.limited,
				spellID = entry.spellID,
			}
			if entry.npcID then
				ns.NoteNPC(npcs, entry.npcID, entry.npcName, entry.mapID, entry.x, entry.y, entry.seen)
			end
			local bucket, id
			if type(key) == "number" then
				bucket, id = layer.recipes, key
			elseif type(key) == "string" and key:match("^item:%d+$") then
				bucket, id = layer.items, tonumber(key:sub(6))
			end
			if bucket and entry.type and entry.npcID then
				bucket[id] = bucket[id] or {}
				table.insert(bucket[id], observation)
			end
		end
	end
	db.found, db.shared, db.npcs = found, shared, npcs
	db.sources, db.exchange, db.probe = nil, nil, nil
end

-- Schema 4 drops trainer finds keyed by name; revisiting the trainer records them by recipe ID.
migrations[4] = function(db)
	for _, layer in ipairs({ db.found, db.shared }) do
		if layer then layer.trainerNames = nil end
	end
end

-- Schema 5 keeps only the NPCs and objects a saved source names.
migrations[5] = function(db)
	local used = { npcs = {}, objects = {} }
	for _, layer in ipairs({ db.found, db.shared }) do
		for _, bucket in ipairs({ layer.recipes, layer.items }) do
			for _, observations in pairs(bucket) do
				for _, observation in ipairs(observations) do
					if observation.npc then used.npcs[observation.npc] = true end
					if observation.finisher then used.npcs[observation.finisher] = true end
					if observation.object then used.objects[observation.object] = true end
				end
			end
		end
	end
	for kind, keep in pairs(used) do
		for id in pairs(db[kind] or {}) do
			if not keep[id] then db[kind][id] = nil end
		end
	end
end

-- Schema 6 links recipe items by the ID in the item's tooltip data, so every link is made again.
migrations[6] = function(db)
	for itemID in pairs(db.itemRecipe or {}) do
		db.pendingItems[itemID] = {}
	end
	for _, pending in pairs(db.pendingItems) do
		pending.name, pending.spellID = nil, nil
	end
	db.itemRecipe, db.recipeItems = {}, {}
end

-- Schema 7 drops the Full Color Source Icons option.
migrations[7] = function(db)
	db.fullColorIcons = nil
end

-- Schema 8 replaces the two source modes with three levels; an earlier Self Found choice is kept.
migrations[8] = function(db)
	db.sourceLevel = db.shareWithFriends == false and ns.LEVEL.SELF or ns.LEVEL.FRIENDS
	db.shareWithFriends = nil
end

-- Schemas 9 and 18 change nothing.
migrations[9] = function() end

-- Old trainer rank records may name a rank already known. They cannot be told apart,
-- so all go and the next visits record them again.
migrations[10] = function(db)
	for skillLine, byCap in pairs(db.ranks or {}) do
		for cap, sources in pairs(byCap) do
			sources.npcs, sources.spell = {}, nil
			if not (next(sources.items) or next(sources.quests)) then byCap[cap] = nil end
		end
		if not next(byCap) then db.ranks[skillLine] = nil end
	end
end

-- Schema 11 drops the options and first-run flag of the rows once added to Blizzard's recipe list.
migrations[11] = function(db)
	db.showUnlearned, db.showUnavailable, db.sourceFilter, db.levelTipSeen = nil, nil, nil, nil
end

-- Schema 12 drops the panel's step choice; the panel groups by rank band instead.
migrations[12] = function(db)
	db.panelStep = nil
end

-- Schema 13 adds the trainer spell cache. The defaults make it; the step keeps the order.
migrations[13] = function(db)
	db.trainerSpells = db.trainerSpells or {}
end

-- Schema 14 adds the saved learned-read records. The defaults make them; the step keeps the order.
migrations[14] = function(db)
	db.learnedReads, db.unsourcedKnown = db.learnedReads or {}, db.unsourcedKnown or {}
end

-- Schema 16 keys everything kept for one character by its number, and drops what was kept by GUID:
-- every trainer is read again once, and the marks kept by GUID are dropped.
migrations[16] = function(db)
	db.unsourcedKnown, db.learnedReads, db.metBy, db.testerCharacters = {}, {}, { recipes = {}, items = {} }, nil
	for _, bucket in pairs(db.found or {}) do
		for _, observations in pairs(bucket) do
			for _, observation in pairs(observations) do observation.by = nil end
		end
	end
end

-- Schema 15 moves the options to each character. The account's values stay as newCharacter,
-- the start of every character's first load.
migrations[15] = function(db)
	db.newCharacter = db.newCharacter or {}
	for _, key in ipairs(SCHEMA_15_OPTIONS) do
		if db[key] ~= nil then db.newCharacter[key] = db[key] end
		db[key] = nil
	end
end

-- Schema 17 marks what was found or come across before characters were told apart; schema 22 removes the marks.
-- No character's number, as the kit's start at 1: the mark for every character that existed then.
local BEFORE_MARKS = 0
migrations[17] = function(db)
	for _, bucket in pairs(db.found or {}) do
		for _, observations in pairs(bucket) do
			for _, observation in pairs(observations) do
				if not observation.by then observation.by = { [BEFORE_MARKS] = true } end
			end
		end
	end
	db.metBy = db.metBy or { recipes = {}, items = {} }
	for bucket, met in pairs(db.met or {}) do
		db.metBy[bucket] = db.metBy[bucket] or {}
		for id in pairs(met) do
			db.metBy[bucket][id] = db.metBy[bucket][id] or {}
			db.metBy[bucket][id][BEFORE_MARKS] = true
		end
	end
end

migrations[18] = migrations[9]

-- Schema 19: a build before it refused a drop placed by its dungeon alone and moved past it,
-- so every peer is asked again from the start. Rows already held merge to nothing.
migrations[19] = function(db)
	if db.exchange then db.exchange.received = {} end
end

-- Schema 20 drops every name a peer sent: a name is this client's own reading, and builds before 20 saved a
-- peer's unmarked beside the player's. A creature or object none of the player's own finds or rank sources
-- refers to can only have been named by a peer; one the player met is read again at the next meeting or lookup.
migrations[20] = function(db)
	local own = {}
	for _, bucket in pairs(db.found or {}) do
		for _, observations in pairs(bucket) do
			for _, observation in pairs(observations) do
				for _, key in ipairs({ "npc", "finisher" }) do
					if observation[key] then own[observation[key]] = true end
				end
				if observation.object then own["object:" .. observation.object] = true end
			end
		end
	end
	for _, byLine in pairs(db.ranks or {}) do
		for _, sources in pairs(byLine) do
			for npcID in pairs(type(sources) == "table" and sources.npcs or {}) do own[npcID] = true end
			for _, npcID in pairs(type(sources) == "table" and sources.quests or {}) do own[npcID] = true end
		end
	end
	for npcID, npc in pairs(db.npcs or {}) do
		if npc.peer or not (npc.locale or own[npcID]) then npc.name, npc.locale, npc.peer = nil, nil, nil end
	end
	for objectID, object in pairs(db.objects or {}) do
		if object.peer or not (object.locale or own["object:" .. objectID]) then object.name, object.locale, object.peer = nil, nil, nil end
	end
end

-- Schema 21 files each rank record by its spell where the seed names it: builds before 21 kept a trainer's rank on the
-- line the client gave, a child line among them, at the cap read for that line, 0 when the caps lacked it. Book and quest
-- credits at cap 0 are dropped: they were credited to a rise from a cap the last read lacked, not known to be 0.
migrations[21] = function(db)
	-- Built apart and assigned once: a step that stops partway is run again on the next load, on what it left.
	local ranks, moved = {}, {}
	local function File(line, cap, sources)
		ranks[line] = ranks[line] or {}
		local into = ranks[line][cap]
		if not into then
			ranks[line][cap] = sources
			return
		end
		-- The later meeting of a source wins, and the lowest requirement, as Ranks.lua reads them.
		for _, key in ipairs({ "npcs", "items" }) do
			for id, at in pairs(sources[key]) do into[key][id] = math.max(into[key][id] or 0, at) end
		end
		for questID, giver in pairs(sources.quests) do into.quests[questID] = into.quests[questID] or giver end
		into.spell = sources.spell
		for _, key in ipairs({ "level", "skill" }) do
			if sources[key] and not (into[key] and into[key] <= sources[key]) then into[key] = sources[key] end
		end
	end
	for line, byCap in pairs(db.ranks or {}) do
		for cap, saved in pairs(byCap) do
			local sources = {}
			for key, value in pairs(saved) do sources[key] = value end
			for _, key in ipairs({ "npcs", "items", "quests" }) do
				sources[key] = {}
				for id, value in pairs(saved[key] or {}) do sources[key][id] = value end
			end
			local seeded = sources.spell and ns.SeededRank(sources.spell)
			if cap == 0 then sources.items, sources.quests = {}, {} end
			if seeded and (seeded.line ~= line or ns.NextBand(cap) ~= seeded.band) then
				moved[#moved + 1] = { line = seeded.line, cap = ns.BandCap(seeded.band), sources = sources }
			elseif sources.spell or next(sources.npcs) or next(sources.items) or next(sources.quests) then
				File(line, cap, sources)
			end
		end
	end
	for _, move in ipairs(moved) do File(move.line, move.cap, move.sources) end
	db.ranks = ranks
end

-- Schema 22 removes the per-character marks on finds and sightings: Solo Self Found, the level they served, is not offered.
-- It also removes the map a peer's trainer or vendor row was given: only a drop's and a quest's own rows hold one (Finds.lua).
migrations[22] = function(db)
	for _, bucket in pairs(db.found or {}) do
		for _, observations in pairs(bucket) do
			for _, observation in pairs(observations) do observation.by = nil end
		end
	end
	db.metBy = nil
	for _, bucket in pairs(db.shared or {}) do
		for _, observations in pairs(bucket) do
			for _, observation in pairs(observations) do
				if observation.kind ~= "drop" and observation.kind ~= "quest" then
					observation.map = nil
					if observation.at then observation.at.map = nil end
				end
			end
		end
	end
end

-- Schema 23 folds Show Chat Alerts into Chat Alerts: alerts turned off are its None stop.
local function FoldAlerts(options)
	if options.announceNewFinds == false then options.alertLevel = ns.ALERT.OFF end
	options.announceNewFinds = nil
end
migrations[23] = function(db)
	if db.newCharacter then FoldAlerts(db.newCharacter) end
end

-- Schema 24 marks as unverified what may be a peer's: a position without the time of one of the account's finds there,
-- and the faction of an NPC a peer's row names.
migrations[24] = function(db)
	local own, named = { npc = {}, object = {} }, {}
	local function Each(layer, visit)
		for _, bucket in pairs(layer or {}) do
			for _, observations in pairs(bucket) do
				for _, observation in pairs(observations) do visit(observation) end
			end
		end
	end
	Each(db.found, function(observation)
		for field, times in pairs(own) do
			local id = observation[field]
			if id and observation.seen then
				times[id] = times[id] or {}
				times[id][observation.seen] = true
			end
		end
	end)
	Each(db.shared, function(observation) if observation.npc then named[observation.npc] = true end end)
	for field, entries in pairs({ npc = db.npcs or {}, object = db.objects or {} }) do
		for id, entry in pairs(entries) do
			for _, position in pairs(entry.positions or {}) do
				if not (own[field][id] and own[field][id][position.seen or 0]) then position.unverified = true end
			end
			if field == "npc" and entry.faction and named[id] then entry.factionUnverified = true end
		end
	end
end

-- Schema 25 asks every peer from the start again, so finds already held get their reports.
migrations[25] = migrations[19]

-- Schema 26 reads every trainer once more, for the known rank its step shows.
migrations[26] = function(db) db.learnedReads = {} end

-- Schema 27 adds the auctioneers. The defaults make them; the step keeps the order.
migrations[27] = function(db) db.auctioneers = db.auctioneers or {} end

-- Schema 29 drops the first choice and moves every beta save to Friends, the account's start options too. Schema 28 was a
-- working build's narrower step, so a save stamped 28 still takes this one.
migrations[29] = function(db) if db.newCharacter then db.newCharacter.sourceLevel = nil end end

local function StartOnFriends(options)
	options.sourceLevel = ns.LEVEL.FRIENDS
	options.levelPicked = nil
end

-- Each character's own table comes up to the schema on that character's login.
local characterMigrations = {
	[22] = function(character) character.fromBefore = nil end,
	[23] = FoldAlerts,
	[29] = StartOnFriends,
}

EventUtil.ContinueOnAddOnLoaded(addonName, function()
	-- A character with no saved table yet starts from the account's options;
	-- the migration alone would serve only the first character to log in.
	-- Read before the load: one that is not a table is set aside there and loads as a first run.
	local firstLoad = type(_G[addonName .. "CharDB"]) ~= "table"
	local db, options = toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, migrations = migrations,
		defaults = defaults, legacy = function(saved) return saved.sources and 1 end,
		character = addonName .. "CharDB", characterDefaults = optionDefaults, characterMigrations = characterMigrations,
		unreadable = ns.voice.savedRepaired, newer = ns.voice.savedNewer })
	local newInstall = firstLoad and next(db.newCharacter or {}) == nil
	if firstLoad then
		for key, value in pairs(db.newCharacter or {}) do options[key] = value end
	end
	-- A character from before the alert levels keeps the window
	-- lines it had; a new install starts on sources alone.
	if options.alertLevel == nil then options.alertLevel = newInstall and ns.ALERT.SOURCES or ns.ALERT.SIGHTINGS end
	-- A newer seed can take over saved links and waiting items, so each load drops the ones it covers.
	local seeded = ns.seed and ns.seed.taught or {}
	for itemID, recipeID in pairs(db.itemRecipe) do
		if seeded[itemID] then
			db.itemRecipe[itemID] = nil
			local items = db.recipeItems[recipeID]
			if items then
				tDeleteItem(items, itemID)
				if #items == 0 then db.recipeItems[recipeID] = nil end
			end
		end
	end
	for itemID in pairs(db.pendingItems) do
		if seeded[itemID] then db.pendingItems[itemID] = nil end
	end
	db.found = db.found or ns.NewLayer()
	db.shared = db.shared or ns.NewLayer()
	ns.db, ns.options = db, options
	ns.InitFinds()
	ns.InitSettings()
	if ns.StartWorkingLog then ns.StartWorkingLog() end -- nil when the debug blocks are stripped
end)
