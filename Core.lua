local addonName, ns = ...
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local toolkit = ns.toolkit

-- "DRUID": the class color the addon's name takes in chat.
ns.module = toolkit:NewModule(addonName, "DRUID")
local log = ns.module.log

-- OLDEST: beta 9's, the oldest save still read.
local SCHEMA, OLDEST = 34, 26

ns.BUILD = tonumber((select(2, GetBuildInfo())))
ns.INTERFACE = (select(4, GetBuildInfo()))
-- The tag alone: a working build's stamp goes on past it.
ns.VERSION = (C_AddOns.GetAddOnMetadata(addonName, "Version") or ""):match("^%S+")

-- How far the player listens for sources; each level includes the ones before it.
ns.LEVEL = toolkit.SOURCE_LEVEL

function ns.NewLayer()
	return { recipes = {}, items = {} }
end

-- What Chat Alerts speaks of; each level includes the ones before it.
ns.ALERT = { OFF = 0, SOURCES = 1, SIGHTINGS = 2, ALL = 3 }

local defaults = {
	sourceLevel = ns.LEVEL.FRIENDS,
	alertLevel = ns.ALERT.SOURCES,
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
	pendingItems = {},     -- [recipe itemID] = {} until its data loads and names the recipe it teaches; { none, rank } if it teaches none
	-- Read from each trainer service's tooltip once: [service name][skill it requires, else 0] = spellID
	trainerSpells = {},
	-- Trainers whose whole list was read, learned services too: [npcID] = true
	learnedReads = {},
	-- Auctioneers this player opened: [npcID] = { faction = the game's reading or false, map, x, y, area, seen }
	auctioneers = {},
	-- Seasonal events' names as the calendar gave them: [event ID] = { name, locale }
-- recipeFacts: per-build facts from recipe tooltips, read again on a new game build.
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
	log.working("zone position", "from", mapID, "to", zone.mapID)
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
-- map, which no friend was sent. A later own reading a step away is not. A peer's seen is no time but the order read
-- (Finds.lua), which no save holds.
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
		-- Either replaces an unverified one; only this client's own replaces its own.
		if not position or position.unverified or (not fromPeer and age >= 0) then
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

-- A peer only fills in a faction this client has not read itself, and the peer read last wins. Returns whether it is news:
-- another faction, or the first read here, which no friend was sent.
function ns.NoteNPCFaction(npcID, faction, fromPeer)
	local npc = ns.db.npcs[npcID]
	if not (npc and faction) then return false end
	local held, unverified = npc.faction, npc.factionUnverified
	if fromPeer and held and (not unverified or faction == held) then return false end
	npc.faction, npc.factionUnverified = faction, fromPeer
	-- It decides which of the NPC's sources are shown, a friend's word of it confirmed too; the caller asks once, at its end.
	ns.Touch("npcs", npcID)
	if held == faction then return not fromPeer and unverified == true end
	return true
end

-- Friends' finds, and what only friends told of NPCs, leave the saved table. An NPC or object stays when a find or a rank of
-- the player's own names it, or by a name, which is always this client's own reading.
function ns.DropTold(db)
	db.shared = nil
	local npcs, objects = {}, {}
	for _, bucket in pairs(db.found or {}) do
		for _, observations in pairs(bucket) do
			for _, observation in ipairs(observations) do
				npcs[observation.npc or false], npcs[observation.finisher or false] = true, true
				objects[observation.object or false] = true
			end
		end
	end
	for _, byCap in pairs(db.ranks or {}) do
		for _, sources in pairs(byCap) do
			for npcID in pairs(sources.npcs) do npcs[npcID] = true end
			for _, giver in pairs(sources.quests) do npcs[giver] = true end
		end
	end
	for entries, own in pairs({ [db.npcs or {}] = npcs, [db.objects or {}] = objects }) do
		for id, entry in pairs(entries) do
			for mapID, position in pairs(entry.positions) do
				if position.unverified then entry.positions[mapID] = nil end
			end
			if entry.factionUnverified then entry.faction, entry.factionUnverified = nil, nil end
			if entry.eventUnverified then entry.event, entry.eventUnverified = nil, nil end
			if not (own[id] or entry.name) then entries[id] = nil end
		end
	end
end

-- The options, on the account unless a character keeps its own (docs/data.md, "Layers"). A later step that changes one
-- changes characterDb.settings in characterMigrations too.
local ACCOUNT_OPTIONS = { "sourceLevel", "selfFound", "alertLevel", "openMap" }

-- What finds held that only building the addon needs: a working build keeps it apart (Gather.lua), a player's build not at all.
ns.GATHERED_FIELDS = { "price", "cost", "count", "choice", "missed", "finderClass", "finderRace", "finderLevel",
	"finderSkills", "build", "interface", "version" }

-- One step per schema number above OLDEST. An account's step also gets the table of the character logging in.
local migrations = {}

-- Schema 27 adds the auctioneers. The defaults make them; the step keeps the order.
migrations[27] = function(db) db.auctioneers = db.auctioneers or {} end

-- Schema 29 drops the first choice and moves every beta save to Friends, the account's start options too. Schema 28 was a
-- working build's narrower step, so a save stamped 28 still takes this one.
migrations[29] = function(db) if db.newCharacter then db.newCharacter.sourceLevel = nil end end

-- Schema 30 keeps a trainer's spells by service name and skill, which the old entries did not hold, so they are read again;
-- a read trainer was marked with part of its list hidden too, so each is read once more; and what each character knew
-- without a source goes.
migrations[30] = function(db)
	db.trainerSpells, db.learnedReads, db.unsourcedKnown = {}, {}, nil
end

-- Schema 31 moves the options to the account: the answers of the character logging in, or for one with none, what a new
-- character started from. The character's own steps run after this one, so a level from before schema 29 is left behind here,
-- and the default is Friends.
migrations[31] = function(db, character)
	local answers = next(character) ~= nil and character or db.newCharacter or {}
	for _, key in ipairs(ACCOUNT_OPTIONS) do db[key] = answers[key] end
	if (character.schema or SCHEMA) < 29 then db.sourceLevel = nil end
	-- Answers from before the alert levels keep the window lines they had.
	if db.alertLevel == nil and next(answers) ~= nil then db.alertLevel = ns.ALERT.SIGHTINGS end
	db.newCharacter = nil
end

-- Schema 32 drops friends' finds and all they brought, which come again as plain text (Finds.lua), with who reported what and
-- when each field was learned. The toolkit drops the exchange they came through. The fields that only build the addon leave the finds.
migrations[32] = function(db)
	if ns.TakeGathered then ns.TakeGathered(db) end -- first: a vendor only friends told of can hold a read of the player's own
	ns.DropTold(db)
	for _, bucket in pairs(db.found or {}) do
		for _, observations in pairs(bucket) do
			for _, observation in ipairs(observations) do
				observation.at, observation.reports, observation.spellID, observation.giverItem = nil, nil, nil, nil
				for _, field in ipairs(ns.GATHERED_FIELDS) do observation[field] = nil end
			end
		end
	end
	for _, npc in pairs(db.npcs or {}) do npc.factionSeen, npc.reads = nil, nil end
end

-- Schema 33 drops the class spell books taken for recipe items. An item this client does not know stays.
migrations[33] = function(db)
	for _, items in ipairs({ db.found and db.found.items or {}, db.met and db.met.items or {}, db.pendingItems or {} }) do
		for itemID in pairs(items) do
			if C_Item.GetItemInfoInstant(itemID) and not ns.IsRecipeItem(itemID) then items[itemID] = nil end
		end
	end
end

-- Schema 34 drops the finds at a vendor a player placed, and the vendor's spot with them.
migrations[34] = function(db)
	local items = db.found and db.found.items or {}
	for itemID, observations in pairs(items) do
		for index = #observations, 1, -1 do
			local npcID = observations[index].kind == "vendor" and observations[index].npc
			if npcID and ns.IsPlacedVendor(npcID) then
				table.remove(observations, index)
				db.npcs[npcID] = nil
			end
		end
		if #observations == 0 then items[itemID] = nil end
	end
end

-- Each character's own table comes up to the schema on that character's login.
local characterMigrations = {
	[29] = function(character) character.levelPicked = nil end,
	[31] = function(character) for _, key in ipairs(ACCOUNT_OPTIONS) do character[key] = nil end end,
}

EventUtil.ContinueOnAddOnLoaded(addonName, function()
	local db, character = toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, oldest = OLDEST, migrations = migrations,
		defaults = defaults, character = addonName .. "CharDB", characterMigrations = characterMigrations,
		fresh = ns.voice.savedFresh, newer = ns.voice.savedNewer })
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
	if ns.ReturnLimited then ns.ReturnLimited(db) end
	ns.db, ns.options, ns.character = db, toolkit:CharacterSettings(ns.module, db), character
	ns.InitFinds()
	ns.InitSettings()
	if ns.UseKeptScan then ns.UseKeptScan() end -- Troubleshooting.lua, as ns.workingEvents
	ns.IndexRecipeItems()
	toolkit:StartLog(ns.module, db, { working = ns.workingEvents })
end)
