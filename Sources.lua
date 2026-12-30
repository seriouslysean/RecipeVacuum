local _, ns = ...
local L = ns.L
local log = ns.module.log

-- After finds, whose recipes are already marked (ns.Touch): only those are worked out again. A redraw reads the names
-- and places a find moves without touching a recipe.
function ns.FindsChanged()
	ns.RedoTouched()
	if ns.panel then ns.panel:AskAgain() end
	if ns.RanksChanged then ns.RanksChanged() end -- a rank book's sellers are its sources
	if ns.RequestPanel then ns.RequestPanel() end -- the panel hides itself when empty, so it must hear of a find
end

-- After anything else that changes what is shown, an option among them: every recipe is worked out again.
function ns.SourcesChanged()
	ns.ClearUnlearnedCache()
	ns.FindsChanged()
end

local playerFaction -- kept once answered: a faction changes only with a new login
function ns.PlayerFaction()
	playerFaction = playerFaction or UnitFactionGroup("player")
	return playerFaction
end

-- "faction" is no kind of source: it marks a recipe only the other faction's vendors sell or quests give (ns.OtherFactionOnly).
ns.sourceOrder = { "trainer", "vendor", "quest", "drop", "faction" }

-- Labels are Blizzard's localized source names; size is the mark's drawn height.
ns.sourceTypes = {
	trainer = { label = L["Trainer"],                     atlas = "Class", size = 14 },
	vendor  = { label = BATTLE_PET_SOURCE_3 or "Vendor", atlas = "Auctioneer", size = 14 },
	quest   = { label = BATTLE_PET_SOURCE_2 or "Quest",  texture = "Interface\\GossipFrame\\AvailableQuestIcon", size = 16 },
	drop    = { label = BATTLE_PET_SOURCE_1 or "Drop",   atlas = "lootroll-icon-need", size = 14 },
	-- Read at use, as the player's faction is not known when the file loads: the other faction's name and quest crest.
	faction = setmetatable({ size = 14 }, { __index = function(_, key)
		local other = ns.PlayerFaction() == "Horde" and "Alliance" or "Horde"
		if key == "label" then return other == "Horde" and FACTION_HORDE or FACTION_ALLIANCE end
		if key == "atlas" then return "questlog-questtypeicon-" .. other:lower() end
	end }),
}

-- Self Found shows only the player's own finds, Friends adds the shared layer.
local function VisibleLayers()
	local db = ns.db
	if ns.toolkit.TakesFriends(ns.options) then
		return db.found, db.shared
	end
	return db.found
end
ns.VisibleLayers = VisibleLayers

function ns.GetNPC(npcID)
	return npcID and ns.db.npcs[npcID]
end

-- The NPC's name for display, nil when it may not be shown (ns.NameShown); one this client did not read in its
-- language, a fight's name among them, is asked for by ID (Record.lua).
function ns.NPCName(npcID)
	local npc = ns.GetNPC(npcID)
	if npc and ns.NameStanding(npc) ~= "own" then ns.QueueNameLookup(npcID) end
	return ns.NameShown(npc) and npc.name or nil
end

local OTHER_FACTION = { Alliance = "Horde", Horde = "Alliance" }

-- A quest read only at its turn-in has no giver, so its finisher speaks for it.
function ns.SourceNPC(observation)
	return observation.npc or observation.finisher
end

-- Whether a vendor is one a player places, such as a repair bot, which stands nowhere for long. Asked of vendors only: a
-- creature an item summons can still drop a recipe (docs/design.md, "Sources").
function ns.IsPlacedVendor(npcID)
	return ns.seed.placed[npcID] ~= nil
end

-- An NPC of the other faction: this character cannot buy from or train with them, so they are no source for it.
-- Their vendor or quest alone stands in when nothing else is known (OtherFactionSources).
function ns.IsOtherFactionNPC(observation)
	local npc, faction = ns.GetNPC(ns.SourceNPC(observation)), ns.PlayerFaction()
	-- A peer's word of the NPC's faction counts only while friends' finds show, and never against a character of this
	-- faction who dealt with them.
	if npc and npc.factionUnverified and (observation.faction == faction or not ns.toolkit.TakesFriends(ns.options)) then return false end
	return npc and npc.faction ~= nil and npc.faction == OTHER_FACTION[faction]
end

local function GetObject(objectID)
	return ns.db.objects[objectID]
end

-- A drop's own spot, where that creature was killed for this recipe; other sources use the NPC's.
local function OwnPosition(observation)
	if observation.kind == "drop" and observation.x and observation.map then
		return { [observation.map] = { x = observation.x, y = observation.y, seen = observation.seen } }
	end
end

-- Where an NPC or object stands, as the level shows it: a place only a friend read counts only while friends' finds show.
local function ShownPositions(entry)
	if not entry or ns.toolkit.TakesFriends(ns.options) then return entry and entry.positions end
	local own
	for mapID, position in pairs(entry.positions) do
		if not position.unverified then
			own = own or {}
			own[mapID] = position
		end
	end
	return own
end

-- The NPC a quest is pinned at, so the names said with the pin are that NPC's: the giver once read, else the finisher.
function ns.QuestNPC(observation)
	local giver = ns.GetNPC(observation.npc)
	local positions = ShownPositions(giver)
	return giver and (giver.name or positions and next(positions)) and observation.npc or observation.finisher or observation.npc
end

-- The client loads a quest's title only when asked. Each arrival redraws the sources once.
local awaitedQuests = {}

local function QuestTitle(questID)
	local title = C_QuestLog.GetTitleForQuestID(questID)
	if title then return title end
	if not awaitedQuests[questID] then
		awaitedQuests[questID] = true
		C_QuestLog.RequestLoadQuestByID(questID)
	end
	return UNKNOWN
end

-- Name, positions ({ [mapID] = { x, y, seen } }) and a map ID for a source with no position (instance drops).
function ns.SourceInfo(observation)
	if observation.quest then
		local giver = ns.GetNPC(ns.QuestNPC(observation))
		return QuestTitle(observation.quest), ShownPositions(giver), observation.map
	elseif observation.object then
		local object = GetObject(observation.object)
		local positions = OwnPosition(observation)
		if observation.kind ~= "drop" then positions = positions or ShownPositions(object) end
		return ns.NameShown(object) and object.name or nil, positions, observation.map
	elseif observation.container then
		return C_Item.GetItemNameByID(observation.container), nil, nil
	elseif observation.fishing then
		local positions = observation.x and { [observation.fishing] = { x = observation.x, y = observation.y, seen = observation.seen } }
		return C_Spell.GetSpellName(ns.FISHING_SPELL_ID), positions, observation.fishing
	elseif observation.zone then
		-- A group-roll drop: the zone is known, what dropped it is not.
		return UNKNOWN, nil, observation.zone
	end
	local npc = ns.GetNPC(observation.npc)
	-- A drop is pinned only at its own spot, never at its NPC's positions.
	local positions = OwnPosition(observation)
	if observation.kind ~= "drop" then positions = positions or ShownPositions(npc) end
	return ns.NPCName(observation.npc), positions, observation.map
end

-- A drop's creature side and place side each widen on their own count (docs/design.md, "Drops").
local SEVERAL_CREATURES = 2 -- creature types that read "Several"
local MANY_CREATURES = 5    -- creature types that read "Many"

local function DropZone(observation)
	if observation.instance then
		return "instance", observation.instance
	end
	local zone = observation.map or observation.zone
	return zone and "map", zone
end

-- The continent a map lies on, nil when its parents reach none.
local function ContinentOf(mapID)
	local info = mapID and C_Map.GetMapInfo(mapID)
	while info do
		if info.mapType == Enum.UIMapType.Continent then return info end
		info = info.parentMapID and info.parentMapID > 0 and C_Map.GetMapInfo(info.parentMapID) or nil
	end
	return nil
end

local DropPlaceName

-- One line for every creature drop: { label, place, note }. The label is the creature's name, else
-- "Several" or "Many". The place is the narrowest that holds every sighting: its area or dungeon, its zone, its continent,
-- else the world, and the note says how many places it stands for once it widens. nil with no creature drop.
-- Fishing and container drops keep their own lines and count toward neither side.
function ns.DropScope(entries)
	local sightings, creatures, creatureCount, firstCreature = {}, {}, 0, nil
	local dungeonMaps = {} -- a roll in a dungeon keeps no map; a kill there does
	for _, observation in ipairs(entries) do
		if observation.kind == "drop" and not observation.fishing and not observation.container then
			sightings[#sightings + 1] = observation
			local creature = observation.npc and ("npc" .. observation.npc) or observation.object and ("object" .. observation.object)
			if creature and not creatures[creature] then
				creatures[creature], creatureCount = true, creatureCount + 1
				firstCreature = firstCreature or observation
			end
			if observation.instance and observation.map then dungeonMaps[observation.instance] = observation.map end
		end
	end
	local first = sightings[1]
	if not first then
		return nil
	end
	local zones, zoneCount, zoneList, areas, areaCount, oneArea = {}, 0, {}, {}, 0, true
	for _, observation in ipairs(sightings) do
		local kind, place = DropZone(observation)
		local zone = kind and (kind .. place) or "none"
		if not zones[zone] then
			zones[zone], zoneCount = true, zoneCount + 1
			zoneList[#zoneList + 1] = { kind = kind, id = place,
				map = observation.map or dungeonMaps[observation.instance or 0] or (kind == "map" and place) or nil }
		end
		-- A sighting with no area read may lie anywhere in its zone.
		local area = kind == "instance" and zone or observation.area and (zone .. ":" .. observation.area)
		if area and not areas[area] then areas[area], areaCount = true, areaCount + 1 end
		if not area then oneArea = false end
	end
	local label = ns.SourceLabel(firstCreature or first)
	if creatureCount >= MANY_CREATURES then
		label = L["Many"]
	elseif creatureCount >= SEVERAL_CREATURES then
		label = L["Several"]
	end
	local scope = { label = label }
	if zoneCount == 1 and oneArea and areaCount == 1 then
		scope.place = ns.PlaceName(first, C_Map.GetMapInfo(first.map or first.zone or 0))
		return scope
	end
	if zoneCount == 1 then
		scope.place = DropPlaceName(zoneList[1].kind, zoneList[1].id)
		if areaCount > 1 then scope.note = L["Seen in %d areas"]:format(areaCount) end
		return scope
	end
	-- A zone whose continent is not read widens the place to the world but is not counted as a continent.
	local continents, continentCount, continent, unread = {}, 0, nil, false
	for _, zone in ipairs(zoneList) do
		local info = ContinentOf(zone.map)
		if not info then
			unread = true
		elseif not continents[info.mapID] then
			continents[info.mapID], continentCount, continent = true, continentCount + 1, info
		end
	end
	if continentCount == 1 and not unread then
		scope.place, scope.note = continent.name, L["Seen in %d zones"]:format(zoneCount)
	elseif continentCount > 1 and not unread then
		scope.place, scope.note = WORLD, L["Seen in %d zones on %d continents"]:format(zoneCount, continentCount)
	else
		scope.place, scope.note = WORLD, L["Seen in %d zones"]:format(zoneCount)
	end
	return scope
end

function DropPlaceName(kind, id)
	if not id then -- a sighting saved where the game gave no map
		return WORLD
	end
	if kind == "instance" then
		return GetRealZoneText(id)
	end
	local mapInfo = C_Map.GetMapInfo(id)
	return mapInfo and mapInfo.name or UNKNOWN
end

-- ownOnly leaves out the unverified ones: a peer gave them, or may have.
function ns.NewestPosition(positions, ownOnly)
	local newestMap, newest
	for mapID, position in pairs(positions or {}) do
		if not (ownOnly and position.unverified) and (not newest or (position.seen or 0) > (newest.seen or 0)) then
			newestMap, newest = mapID, position
		end
	end
	return newestMap, newest
end

local function SamePlace(a, b)
	return a.map == b.map and a.area == b.area and a.instance == b.instance
end

-- The one test of "the same source" for recording, merging and listing, so the three cannot drift
-- apart. A drop is one creature in one place: the same creature elsewhere is a separate sighting.
local function SameSource(a, b)
	if a.kind ~= b.kind then return false end
	if a.quest or b.quest then return a.quest == b.quest end
	return a.npc == b.npc and a.object == b.object and a.container == b.container and a.fishing == b.fishing
		and a.zone == b.zone and (a.kind ~= "drop" or SamePlace(a, b))
end

-- Also returns its place in the list.
function ns.FindSource(list, key)
	for index, existing in ipairs(list) do
		if SameSource(existing, key) then return existing, index end
	end
end

-- A source found by the player and a peer is in two layers. The first layer read wins,
-- unless only the other copy has a spot to show on the map. A quest the first copy knows only by its finisher takes the
-- other's giver, in a table of its own: a saved find holds only what its player read.
local function AppendOnce(list, observation)
	for index, listed in ipairs(list) do
		if SameSource(listed, observation) then
			if listed.x == nil and observation.x ~= nil then
				list[index] = observation
			elseif listed.quest and observation.npc and not listed.npc then
				local joined = CopyTable(observation)
				joined.finisher = listed.finisher or observation.finisher
				list[index] = joined
			end
			return
		end
	end
	table.insert(list, observation)
end

-- Whether the list shows this source to the player; an entry is traced by these alone (ns.Traces).
local function Listed(observation)
	return not ns.IsOtherFactionNPC(observation)
end

local function AppendLayer(list, layer, recipeID, itemIDs)
	if not layer then return end
	for _, observation in ipairs(recipeID and layer.recipes[recipeID] or {}) do
		if Listed(observation) then AppendOnce(list, observation) end
	end
	for _, itemID in ipairs(itemIDs or {}) do
		for _, observation in ipairs(layer.items[itemID] or {}) do
			if Listed(observation) then AppendOnce(list, observation) end
		end
	end
end

-- Trap: one drop is saved twice when one player loots the corpse (creature and place) and another rolls for it
-- (place alone: the dungeon, or the map and the area the roller stood in). While a drop naming its creature or object
-- in that place is listed, the place-only one is the same drop said less exactly, so it is left out of the list.
-- A roll with no area read is in any area of its map; one with an area is not the same drop as a creature elsewhere.
local function NamedDrop(observation)
	return observation.kind == "drop" and (observation.npc or observation.object) ~= nil
end

local function PlaceOnlyDrop(observation)
	return observation.kind == "drop" and not (observation.npc or observation.object or observation.container
		or observation.fishing) and (observation.instance == nil) ~= (observation.zone == nil)
end

local function SameDrop(placeOnly, named)
	if placeOnly.instance then
		return named.instance == placeOnly.instance
	end
	return named.instance == nil and named.map == placeOnly.zone and (placeOnly.area == nil or placeOnly.area == named.area)
end

local function DropPlaceOnly(list)
	local named
	for _, observation in ipairs(list) do
		if NamedDrop(observation) then
			named = named or {}
			table.insert(named, observation)
		end
	end
	if not named then
		return list
	end
	for index = #list, 1, -1 do
		local observation = list[index]
		if PlaceOnlyDrop(observation) then
			for _, held in ipairs(named) do
				if SameDrop(observation, held) then
					table.remove(list, index)
					break
				end
			end
		end
	end
	return list
end

-- One drop said with and without its creature, which DropPlaceOnly lists once.
local function Twins(a, b)
	return NamedDrop(a) and PlaceOnlyDrop(b) and SameDrop(b, a) or PlaceOnlyDrop(a) and NamedDrop(b) and SameDrop(a, b)
end

-- Two rolls on one map, one of them with no area read: each is kept as it was seen, and the second is no news.
local function SameRoll(a, b)
	return a.kind == "drop" and b.kind == "drop" and a.zone ~= nil and a.zone == b.zone and (a.area == nil or b.area == nil)
end

-- Whether the list holds another source that says this one.
function ns.HoldsTwin(list, observation)
	for _, held in ipairs(list or {}) do
		if held ~= observation and (Twins(held, observation) or SameRoll(held, observation)) then return true end
	end
	return false
end

-- Whether the list already says one of two sources with the other.
local function ListedAsOne(a, b)
	return SameSource(a, b) or Twins(a, b) or SameRoll(a, b)
end

-- Whether the given layers list a source other than added for its recipe, from any item that teaches it: any source,
-- or with test only one that passes it.
local function HasOther(bucket, id, added, test, ...)
	local recipeID = id
	if bucket == "items" then recipeID = ns.GetSeededRecipe(id) or ns.db.itemRecipe[id] end
	local function Holds(list)
		for _, other in ipairs(list or {}) do
			if other ~= added and Listed(other) and (not test or test(other, added)) then return true end
		end
		return false
	end
	for index = 1, select("#", ...) do
		local layer = select(index, ...)
		if Holds(layer[bucket][id]) or recipeID and Holds(layer.recipes[recipeID]) then return true end
		for _, itemID in ipairs(recipeID and ns.GetRecipeItems(recipeID) or {}) do
			if Holds(layer.items[itemID]) then return true end
		end
	end
	return false
end

-- Whether the list already showed the source of the player's own new record, added.
function ns.WasListed(bucket, id, added)
	return HasOther(bucket, id, added, ListedAsOne, ns.VisibleLayers())
end

-- Whether a source just saved, once its giver and place are on it, traces a recipe or recipe item come across:
-- it is listed, and no other source is listed from the given layers (docs/voice.md, rule 2). The one test for
-- the player's own records and friends' finds.
function ns.Traces(bucket, id, added, ...)
	if not Listed(added) or HasOther(bucket, id, added, nil, ...) then return false end
	local met = ns.db.met
	if bucket == "recipes" then return met.recipes[id] ~= nil end
	local recipeID = ns.GetSeededRecipe(id) or ns.db.itemRecipe[id]
	return met.items[id] ~= nil or (recipeID and met.recipes[recipeID] ~= nil) or false
end

-- The other faction's vendors and quests of a recipe with no source of the player's own: a copy that can be traded still
-- reaches them through another player. An item the seed does not name as tradable is left out.
local function OtherFactionSources(list, layer, itemIDs)
	if not layer then return end
	for _, itemID in ipairs(itemIDs or {}) do
		for _, observation in ipairs(ns.seed.tradable[itemID] and layer.items[itemID] or {}) do
			if (observation.kind == "vendor" or observation.kind == "quest") and ns.IsOtherFactionNPC(observation) then AppendOnce(list, observation) end
		end
	end
end

-- True when the recipe's only sources are the other faction's vendors or quests: GetSources adds them only to an empty list.
function ns.OtherFactionOnly(entries)
	return entries and entries[1] and ns.IsOtherFactionNPC(entries[1]) or false
end

local PLAYER_FACTIONS = { Alliance = true, Horde = true }

-- The source rows shown in place of the other faction's vendors and quests: one line, the auction house keyed Neutral, then a
-- pin-only row for each zone this player opened an auction house of no faction of theirs, at its lowest NPC ID, so the
-- same auctioneer wins whatever the order of visits. nil for any other recipe, and for a self-found character, whom the
-- game keeps out of every auction house.
function ns.AuctionRows(entries)
	if not ns.OtherFactionOnly(entries) or C_PlayerInfo.IsSelfFoundActive() then return nil end
	local name = BUTTON_LAG_AUCTIONHOUSE
	local chosen = {}
	for npcID, auctioneer in pairs(ns.db.auctioneers) do
		local mapID = auctioneer.map
		-- The account keeps every character's auctioneers: the other faction's own houses are not neutral.
		if not PLAYER_FACTIONS[auctioneer.faction] and mapID and not (chosen[mapID] and chosen[mapID] < npcID) then chosen[mapID] = npcID end
	end
	local towns = {}
	for mapID, npcID in pairs(chosen) do
		if C_Map.CanSetUserWaypointOnMap(mapID) then
			local auctioneer = ns.db.auctioneers[npcID]
			local town = ns.PlaceName(auctioneer, C_Map.GetMapInfo(mapID))
			towns[#towns + 1] = { label = name, place = town, pinOnly = true,
				target = { name = name, place = town, mapID = mapID, x = auctioneer.x, y = auctioneer.y } }
		end
	end
	table.sort(towns, function(left, right) return left.place < right.place end)
	local rows = { { label = ns.KeyText(name), place = FACTION_NEUTRAL } }
	for _, row in ipairs(towns) do rows[#rows + 1] = row end
	return rows
end

function ns.GetSources(recipeInfo)
	if not ns.db then
		return nil
	end
	if recipeInfo.isRank then return recipeInfo.entries end -- a rank row's own (Ranks.lua)
	local list = {}
	local itemIDs = ns.GetRecipeItems(recipeInfo.recipeID)
	local found, shared = VisibleLayers()
	AppendLayer(list, found, recipeInfo.recipeID, itemIDs)
	AppendLayer(list, shared, recipeInfo.recipeID, itemIDs)
	DropPlaceOnly(list)
	if #list == 0 then
		OtherFactionSources(list, found, itemIDs)
		OtherFactionSources(list, shared, itemIDs)
	end
	return #list > 0 and list or nil
end

function ns.GetItemSources(itemID)
	local list = {}
	local found, shared = VisibleLayers()
	AppendLayer(list, found, nil, { itemID })
	AppendLayer(list, shared, nil, { itemID })
	return DropPlaceOnly(list)
end

-- A class spell's book, such as a warlock's grimoire, is of the recipe class too. Of the 900 items filed as books, only the 11
-- whose spell asks for a skill can teach a craft (build 71619; docs/design.md, "Sources").
function ns.IsRecipeItem(item)
	local itemID, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(item)
	if classID ~= Enum.ItemClass.Recipe then return nil end
	if subclassID == Enum.ItemRecipeSubclass.Book and not ns.seed.learnSkill[ns.GetSeededRecipe(itemID) or 0] then return nil end
	return itemID
end

-- The nearest level at which a recipe, or an item that teaches it, was come across; nil if never. Only Self is written now,
-- but older saves hold farther ones.
local function MetLevel(recipeID)
	local met = ns.db.met
	local level = met.recipes[recipeID]
	for _, itemID in ipairs(ns.GetRecipeItems(recipeID) or {}) do
		local itemLevel = met.items[itemID]
		if itemLevel and (not level or itemLevel < level) then
			level = itemLevel
		end
	end
	return level
end

-- Zero is no requirement given, not a free recipe.
local function RequiredSkill(recipeID, entries)
	local skill = ns.seed and ns.seed.learnSkill and ns.seed.learnSkill[recipeID]
	for _, entry in ipairs(entries or {}) do
		local trainerSkill = entry.kind == "trainer" and tonumber(entry.skill)
		if trainerSkill and trainerSkill > 0 and (not skill or trainerSkill < skill) then
			skill = trainerSkill
		end
	end
	return skill
end

-- sourceTypes is nil when no source is known.
function ns.SummarizeSources(recipeInfo)
	recipeInfo.sourceTypes = nil
	recipeInfo.met = MetLevel(recipeInfo.recipeID)
	local entries = ns.GetSources(recipeInfo)
	recipeInfo.requiredSkill = RequiredSkill(recipeInfo.recipeID, entries)
	-- A self-found character cannot reach the other faction's goods: no source, as its tooltip says.
	if not entries or (ns.OtherFactionOnly(entries) and C_PlayerInfo.IsSelfFoundActive()) then
		return
	end
	local types = {}
	if ns.OtherFactionOnly(entries) then
		types.faction = true
	else
		for _, entry in ipairs(entries) do
			types[entry.kind] = true
		end
	end
	recipeInfo.sourceTypes = types
end

-- The game can report a child line with its parent third, and caps and the profession
-- window use the parent (Journeyman Mining gave 2946, "Mining", 186 on build 71091).
function ns.ProfessionLine(line, _, parent)
	return parent and parent > 0 and parent or line
end

-- The line a child line's ranks are kept and listed under, its parent's, in Blizzard's form for the window's own line
-- (Blizzard_ProfessionsTemplates/Blizzard_Professions.lua:1678-1681, GetEffectiveSkillLineID); the profession book
-- reads the same call away from the window (Camelot/Blizzard_ProfessionsBook.lua:30). A line it gives no parent is its own.
function ns.EffectiveLine(line)
	local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(line)
	return info and info.parentProfessionID or line
end

function ns.GetProfessionCaps()
	local caps = {}
	-- GetProfessions leaves nil for an empty slot, which pairs skips.
	for _, index in pairs({ GetProfessions() }) do
		local _, _, _, maxRank, _, _, skillLine = GetProfessionInfo(index)
		if skillLine then caps[skillLine] = maxRank end
	end
	return caps
end

-- The rank caps are 75, 150, 225 and 300; band 1 is skill 1 to 75.
ns.RANK_BAND = 75

-- The band whose rank a character learns next at this cap: the first band whose top the cap has not reached. Cap 75
-- learns band 2's, Journeyman; a cap that is no multiple of 75 still names the band of its next rank.
function ns.NextBand(cap)
	return math.floor(cap / ns.RANK_BAND) + 1
end

-- The cap a band's rank is learned from, the key its records are kept by: band 2's, Journeyman, is learned at 75.
function ns.BandCap(band)
	return (band - 1) * ns.RANK_BAND
end

-- [rank spell] = { line, band } from the seed's rank spells, each spell under one line; read once, at first use.
local seededRanks
function ns.SeededRank(spellID)
	if not seededRanks then
		if not (ns.seed and ns.seed.rankSpell) then return nil end
		seededRanks = {}
		for line, bands in pairs(ns.seed.rankSpell) do
			for band, spell in pairs(bands) do seededRanks[spell] = { line = line, band = band } end
		end
	end
	return seededRanks[spellID]
end

-- The line and band of the rank a book teaches, nil for any other item and while its data loads. The client gives the book's
-- own spell (16083 gives 19889, build 71091), and no call says which rank that one teaches: the seed does.
function ns.BookRank(itemID)
	local _, spellID = C_Item.GetItemSpell(itemID)
	local taughtID = spellID and ns.seed.rankTeach[spellID]
	return taughtID and ns.SeededRank(taughtID)
end

-- caps from ns.GetProfessionCaps, read once by a caller that asks for many recipes.
function ns.HasProfession(recipeID, caps)
	return (caps or ns.GetProfessionCaps())[ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID))] ~= nil
end

-- A recipe with no known source within the player's level, and not come across within it, is left out.
-- That drops the client's later-expansion recipes without a list of them.
function ns.IsListed(recipeInfo)
	if recipeInfo.otherFaction then return false end -- Blizzard never lists other-faction versions
	return recipeInfo.sourceTypes ~= nil or (recipeInfo.met ~= nil and recipeInfo.met <= ns.options.sourceLevel)
end

function ns.GetSeededRecipe(itemID)
	local scanned = ns.scanned and ns.scanned[itemID]
	return scanned or (ns.seed and ns.seed.taught[itemID]) or nil
end

-- A tooltip's lines, nil while the client has not filled them: no lines yet is not an answer.
local function TooltipLines(tooltip)
	return tooltip and tooltip.lines and tooltip.lines[1] and tooltip.lines
end
ns.TooltipLines = TooltipLines

-- The recipe ID, false when the item teaches nothing, nil while its data loads.
function ns.GetTaughtRecipe(itemID)
	if not C_Item.IsItemDataCachedByID(itemID) then
		C_Item.RequestLoadItemDataByID(itemID)
		return nil
	end
	local lines = TooltipLines(C_TooltipInfo.GetItemByID(itemID))
	if not lines then
		return nil
	end
	for _, line in ipairs(lines) do
		if line.type == Enum.TooltipDataLineType.ItemSpellTriggerLearn and line.spellID then
			return line.spellID
		end
	end
	return false
end

-- Items whose data was requested and has not answered, by the time of the request. Some items
-- never answer, so a request older than LOAD_TIMEOUT seconds counts as failed and is asked again
-- on a later LinkPending, up to MAX_ITEM_ATTEMPTS times a session. The timeout is unmeasured.
ns.MAX_ITEM_ATTEMPTS = 3 -- also the cap on Heard's re-reads of an item that never answers
local LOAD_TIMEOUT = 10
local awaitedItems, linkAttempts = {}, {}
local LINK_LOG_MS = 1 -- an item read at least this slow gets a trace line

ns.toolkit:EventFrame(ns.module, {
	QUEST_DATA_LOAD_RESULT = function(questID, success)
		if awaitedQuests[questID] then
			awaitedQuests[questID] = nil
			if success then ns.FindsChanged() end
		end
	end,
	ITEM_DATA_LOAD_RESULT = function(itemID, success)
		if awaitedItems[itemID] then
			awaitedItems[itemID] = nil
			if success then
				ns.SourcesChanged()
			end
		end
	end,
})

local seededItems -- [recipeID] = its one item, or a list once it has several or is asked for
local joinedItems = {}

function ns.ResetRecipeItems()
	seededItems = nil
	wipe(joinedItems)
end

-- Run as the saves load, behind the loading screen, not at the first new source in play (docs/data.md, "Recipe items").
function ns.IndexRecipeItems()
	if seededItems then return end -- a friend's find read with the saves needed it first
	seededItems = {}
	for _, source in ipairs({ ns.seed and ns.seed.taught or {}, ns.scanned or {} }) do
		for itemID, taughtID in pairs(source) do
			local held = seededItems[taughtID]
			if not held then
				seededItems[taughtID] = itemID
			elseif type(held) == "table" then
				if not tContains(held, itemID) then table.insert(held, itemID) end
			elseif held ~= itemID then
				seededItems[taughtID] = { held, itemID }
			end
		end
	end
	for _, items in pairs(seededItems) do
		if type(items) == "table" then table.sort(items) end
	end
end
ns.IndexRecipeItems = ns.toolkit:Timed(ns.module, "recipe items indexed", ns.IndexRecipeItems)

function ns.GetRecipeItems(recipeID)
	if not seededItems then ns.IndexRecipeItems() end
	if type(seededItems[recipeID]) == "number" then seededItems[recipeID] = { seededItems[recipeID] } end
	local seeded, saved = seededItems[recipeID], ns.db.recipeItems[recipeID]
	if not (seeded and saved) then
		return seeded or saved
	end
	local joined = joinedItems[recipeID]
	if not joined or #joined ~= #seeded + #saved then
		joined = {}
		for _, itemID in ipairs(seeded) do joined[#joined + 1] = itemID end
		for _, itemID in ipairs(saved) do joined[#joined + 1] = itemID end
		joinedItems[recipeID] = joined
	end
	return joined
end

-- True only when no item is outstanding: one whose data loads or is unanswered,
-- until it has been tried MAX_ITEM_ATTEMPTS times.
function ns.LinkPending(yield)
	local db = ns.db
	local complete = true
	-- A snapshot of the IDs: the read may yield between items, and a find can add one meanwhile.
	local ids = {}
	for itemID in pairs(db.pendingItems) do ids[#ids + 1] = itemID end
	for _, itemID in ipairs(ids) do
		local item = db.pendingItems[itemID]
		-- No item means it was linked or dropped while the read waited.
		if item and ns.GetSeededRecipe(itemID) then
			db.pendingItems[itemID] = nil
		elseif item and awaitedItems[itemID] and GetTime() - awaitedItems[itemID] < LOAD_TIMEOUT then
			complete = false
		elseif item and item.rank == nil and (linkAttempts[itemID] or 0) < ns.MAX_ITEM_ATTEMPTS then
			awaitedItems[itemID] = nil
			-- One item's tooltip cannot be split, so the read yields between items.
			local started = debugprofilestop()
			local recipeID = ns.GetTaughtRecipe(itemID)
			local ms = debugprofilestop() - started
			if ms >= LINK_LOG_MS then log.working("item linked", "id", itemID, "ms", ms) end
			if recipeID == nil then
				linkAttempts[itemID] = (linkAttempts[itemID] or 0) + 1
				-- Only a requested load answers with an event; cached
				-- data without a tooltip yet is asked again next time.
				awaitedItems[itemID] = not C_Item.IsItemDataCachedByID(itemID) and GetTime() or nil
				complete = false
			elseif recipeID then
				db.itemRecipe[itemID] = recipeID
				db.recipeItems[recipeID] = db.recipeItems[recipeID] or {}
				if not tContains(db.recipeItems[recipeID], itemID) then
					table.insert(db.recipeItems[recipeID], itemID)
				end
				db.pendingItems[itemID] = nil
			else
				-- Teaches no recipe; not asked again. An older save kept no rank with it, so it is asked once more.
				item.none, item.rank = true, ns.FileRankBook(itemID)
			end
		end
		if yield then yield() end
	end
	return complete
end

-- The client localizes this spell's name, which names fishing sources.
ns.FISHING_SPELL_ID = 7620

ns.COORDINATE_SCALE = 100 -- map coordinates are 0..1, given to /mappin as 0..100

-- Pixel sizes are set by eye: the Gossip files draw smaller than the atlases.
local marks = {
	-- The locked reagent slot's padlock (Blizzard_ProfessionsRecipeReagentSlotBase.xml).
	-- Its art has a clear edge, so 14 draws 11 tall.
	locked = { atlas = "AdventureMapIcon-Lock", size = 14 },
}

-- Fills out in display order and returns the count.
function ns.GetMarks(recipeInfo, out)
	wipe(out)
	-- The lock comes first so the source marks stay in line down the list.
	if recipeInfo.lockReason then
		out[1] = "locked"
	end
	if recipeInfo.sourceTypes then
		for _, sourceType in ipairs(ns.sourceOrder) do
			if recipeInfo.sourceTypes[sourceType] then
				out[#out + 1] = sourceType
			end
		end
	end
	return #out
end

local MARK_ALPHA = 0.5

local function SetArt(texture, info)
	if info.atlas then
		texture:SetAtlas(info.atlas)
	else
		texture:SetTexture(info.texture)
	end
end

local function GetMarkAspect(info)
	if not info.aspect then
		local atlas = info.atlas and C_Texture.GetAtlasInfo(info.atlas)
		info.aspect = atlas and atlas.width / atlas.height or 1
	end
	return info.aspect
end

-- size is the height; atlas art keeps its own shape (the padlock is not square).
function ns.MarkWidth(mark)
	local info = ns.sourceTypes[mark] or marks[mark]
	return info.size * GetMarkAspect(info)
end

function ns.ApplyMark(icon, mark)
	local info = ns.sourceTypes[mark] or marks[mark]
	icon.Texture:SetSize(ns.MarkWidth(mark), info.size)
	-- Compared by the art's own table, so replaced art redraws.
	if icon.markInfo ~= info then
		SetArt(icon.Texture, info)
		icon.markInfo = info
	end
end

function ns.SetMarkStrength(icon, full)
	icon.Texture:SetAlpha(full and 1 or MARK_ALPHA)
end

function ns.SourcePosition(observation)
	local _, positions, fallbackMap = ns.SourceInfo(observation)
	local here = C_Map.GetBestMapForUnit("player")
	if here and positions and positions[here] then
		return ns.ZonePosition(here, positions[here].x, positions[here].y)
	end
	local mapID, newest = ns.NewestPosition(positions)
	if newest then
		return ns.ZonePosition(mapID, newest.x, newest.y) -- also repairs positions saved on a continent
	end
	return fallbackMap
end

-- A source's name as shown to the player.
function ns.SourceLabel(observation)
	return ns.SourceInfo(observation) or UNKNOWN
end

-- "Vendor: Kendor Kabonka": the key in gold, as Blizzard's labelled tooltip lines read (Blizzard_FrameXMLUtil/CollectionsUtil.lua:327).
-- The value takes the line's own color.
-- With no value, the key alone and no colon, for a line whose value sits on the right, as an item's slot line.
function ns.KeyText(key, value)
	if not value then return NORMAL_FONT_COLOR:WrapTextInColorCode(key) end
	return NORMAL_FONT_COLOR:WrapTextInColorCode(key .. HEADER_COLON) .. " " .. value
end

function ns.KindText(kind, name)
	return ns.KeyText(ns.sourceTypes[kind].label, name)
end

-- Every source line: key and value on the left, a place or faction on the right, both in white
-- (docs/design.md, "Tooltips"). No marks: Blizzard's tooltips put none in such lines.
function ns.AddSourceLine(tooltip, left, place, over)
	local color = over and DISABLED_FONT_COLOR or HIGHLIGHT_FONT_COLOR
	GameTooltip_AddColoredDoubleLine(tooltip, over and ns.PlainText(left) or left, place or "", color, color, false)
end

-- The lines under a source's own: the event its vendor comes with, red as a requirement not met once that is over, then its
-- note.
function ns.AddSourceNotes(tooltip, source)
	if source.over then
		GameTooltip_AddErrorLine(tooltip, ITEM_REQ_SKILL:format(source.event), false)
	elseif source.event then
		GameTooltip_AddColoredLine(tooltip, source.event, GRAY_FONT_COLOR, false)
	end
	if source.note then GameTooltip_AddColoredLine(tooltip, source.note, GRAY_FONT_COLOR, false) end
end

-- source: { label, place, note, event, over }, as a row of ns.SourceRows.
function ns.AddSource(tooltip, source)
	ns.AddSourceLine(tooltip, source.label, source.place, source.over)
	ns.AddSourceNotes(tooltip, source)
end

-- The gray line under a source's own: a quest's giver, or that a vendor's stock runs out. nil for none, and for a vendor
-- only friends told of, as they do not send it.
function ns.SourceNote(observation)
	if observation.kind == "vendor" then return observation.limited and L["Limited stock"] or nil end
	local questNPC = observation.quest and ns.QuestNPC(observation)
	return questNPC and ns.NPCName(questNPC) or nil
end

-- A label without its color codes, for the log.
function ns.PlainText(text)
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- One name the player knows the place by: the dungeon, else the area, a town or subzone, else the zone. Map Pin
-- holds the exact spot.
function ns.PlaceName(observation, mapInfo)
	if observation.instance then
		return GetRealZoneText(observation.instance)
	end
	local area = observation.area and C_Map.GetAreaInfo(observation.area)
	if area and area ~= "" then return area end
	return mapInfo and mapInfo.name or UNKNOWN
end

local DROP_LINES = 6 -- fishing and container drops listed before "and N more"

local AddKindLines

ns.DropPlaceName = DropPlaceName

-- One line for the creature drops, then fishing and containers on their own.
local function AddDropLines(tooltip, entries)
	local scope = ns.DropScope(entries)
	if scope then
		ns.AddSource(tooltip, { label = ns.KindText("drop", scope.label), place = scope.place, note = scope.note })
	end
	local own = {}
	for _, observation in ipairs(entries) do
		if observation.kind == "drop" and (observation.fishing or observation.container) then own[#own + 1] = observation end
	end
	AddKindLines(tooltip, own, "drop", true)
end

function AddKindLines(tooltip, entries, kind, plain)
	if kind == "drop" and not plain then
		return AddDropLines(tooltip, entries)
	end
	local listed = 0
	for _, observation in ipairs(entries) do
		if observation.kind == kind then
			listed = listed + 1
			if kind == "drop" and listed > DROP_LINES then
				break
			end
			local name = ns.SourceLabel(observation)
			local mapID = ns.SourcePosition(observation)
			local event, over = ns.SourceEvent(observation)
			ns.AddSource(tooltip, { label = ns.KindText(kind, name), place = ns.PlaceName(observation, mapID and C_Map.GetMapInfo(mapID)),
				note = ns.SourceNote(observation), event = event, over = over })
		end
	end
	if kind == "drop" and listed > DROP_LINES then
		local total = 0
		for _, observation in ipairs(entries) do
			if observation.kind == "drop" then total = total + 1 end
		end
		GameTooltip_AddColoredLine(tooltip, L["and %d more"]:format(total - DROP_LINES), GRAY_FONT_COLOR, false)
	end
end


-- The source line of a recipe with no source whose item the seed names as tradable: a copy that does not bind on pickup
-- may be on any auction house. nil otherwise, and for a self-found character, whom the game keeps out of every auction house.
function ns.AnyAuctionText(recipeID)
	for _, itemID in ipairs(recipeID and ns.GetRecipeItems(recipeID) or {}) do
		if ns.seed.tradable[itemID] then
			if C_PlayerInfo.IsSelfFoundActive() then return nil end
			return ns.KeyText(BUTTON_LAG_AUCTIONHOUSE), CLUB_FINDER_ANY_FLAG
		end
	end
	return nil
end

-- Whether ns.AddSourceLines adds a line, so a caller adds no blank line before none.
function ns.HasSourceLines(recipeInfo)
	if recipeInfo.lockReason then return true end
	local entries = ns.GetSources(recipeInfo)
	if ns.OtherFactionOnly(entries) then
		if ns.AuctionRows(entries) then return true end
		entries = nil
	end
	if entries and entries[1] then return true end
	return ns.AnyAuctionText(recipeInfo.recipeID) ~= nil
end

-- appended: the tooltip already holds the game's tooltip for what the recipe makes,
-- so other addons' lines are in it and the title is not set again.
function ns.AddSourceLines(tooltip, recipeInfo, appended)
	if not appended then
		GameTooltip_SetTitle(tooltip, recipeInfo.name)
	end
	if recipeInfo.lockReason then
		GameTooltip_AddDisabledLine(tooltip, recipeInfo.lockReason)
	end
	local entries = ns.GetSources(recipeInfo)
	-- The other faction's vendors and quests are never listed: the auction house line stands for them.
	if ns.OtherFactionOnly(entries) then
		local rows = ns.AuctionRows(entries)
		if rows then
			for _, row in ipairs(rows) do
				if not row.pinOnly then ns.AddSourceLine(tooltip, row.label, row.place) end
			end
			return
		end
		entries = nil
	end
	if not entries then
		local auction, where = ns.AnyAuctionText(recipeInfo.recipeID)
		if auction then ns.AddSourceLine(tooltip, auction, where) end
		return
	end
	for _, kind in ipairs(ns.sourceOrder) do
		AddKindLines(tooltip, entries, kind)
	end
end

-- Faction comes from the recipe's tooltip, a specialization from the made item's.
-- recipeFacts keeps what is fixed for a game build.
local recipeFactions, recipeSpecs = {}, {}

local function Facts()
	local build = ns.BUILD
	local facts = ns.db.recipeFacts
	if not facts or facts.build ~= build then
		local again = facts and facts.again or {} -- [recipeID] = whether its specialization is read too
		for recipeID in pairs(facts and facts.faction or {}) do again[recipeID] = again[recipeID] or false end
		for recipeID in pairs(facts and facts.spec or {}) do again[recipeID] = true end
		facts = { build = build, faction = {}, spec = {}, again = next(again) and again or nil }
		ns.db.recipeFacts = facts
	end
	return facts
end

function ns.GetRecipeFaction(recipeID)
	local faction = recipeFactions[recipeID]
	if faction ~= nil then
		return faction
	end
	local facts = Facts()
	faction = facts.faction[recipeID]
	if faction == nil then
		local lines = TooltipLines(C_TooltipInfo.GetSpellByID(recipeID))
		if not lines then
			return nil
		end
		faction = false
		for _, line in ipairs(lines) do
			if line.type == Enum.TooltipDataLineType.UsageRequirement and line.leftText
				and line.requirementType == Enum.TooltipDataUsageRequirementType.Faction then
				faction = nil -- unreadable until a label matches
				for name, label in pairs(FACTION_LABELS_FROM_STRING) do
					if line.leftText:find(label, 1, true) then
						faction = name
						break
					end
				end
			end
		end
		if faction == nil then
			-- No label matches: shown as none for this session rather than read on every refresh,
			-- and not saved, so the next session reads it again.
			recipeFactions[recipeID] = false
			return false
		end
		facts.faction[recipeID] = faction
	end
	recipeFactions[recipeID] = faction
	return faction
end

-- Unmet requirements are drawn in the tooltip's own red, so the
-- test is low green (docs/design.md, "Requirements").
local UNMET_MAX_GREEN = 0.5

local function IsUnmet(color)
	return color ~= nil and color.g < UNMET_MAX_GREEN
end

local loadingItems = {}
-- [recipeID] = true while its made item is loaded but its tooltip came back without lines: no load is left to answer,
-- so the list's filters ask these again (ns.KnownRecipeLock).
local unfilled = {}

-- A made item's requirement of a skill with no number is a specialization.
function ns.IsSpecializationLine(line)
	return line.type == Enum.TooltipDataLineType.UsageRequirement and line.leftText ~= nil
		and line.requirementType == Enum.TooltipDataUsageRequirementType.Skill and not line.leftText:find("%d")
end

-- recipeSpecs: false for no specialization requirement, MET, or the requirement text when unmet.
-- specialized: [profession] = a recipe whose made item's line the character meets, the only sign of a picked
-- specialization; that recipe is read again to tell the pick still holds.
local MET = true
local specialized = {}

-- Row redraws ask often and it never changes.
local professions = {}

local function Profession(recipeID)
	local profession = professions[recipeID]
	if profession == nil then
		profession = ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID)) or false
		professions[recipeID] = profession
	end
	return profession
end

-- nil while the made item's data loads; recipes known to have none are skipped.
function ns.ReadSpecialization(recipeID)
	local state = recipeSpecs[recipeID]
	if state ~= nil then
		return state
	end
	local facts = Facts()
	if facts.spec[recipeID] == false then
		recipeSpecs[recipeID] = false
		return false
	end
	local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
	if not schematic then
		return nil -- not loaded is not "makes nothing": nothing is saved, and the next draw asks again
	end
	local itemID = schematic.outputItemID
	if not itemID then
		facts.spec[recipeID], recipeSpecs[recipeID] = false, false
		return false
	end
	if not C_Item.IsItemDataCachedByID(itemID) then
		local waiting = loadingItems[itemID]
		if not waiting then
			waiting = {}
			loadingItems[itemID] = waiting
			-- A failed load answers too. Reading again from here would ask again at once, forever;
			-- the recipe's next read asks.
			Item:CreateFromItemID(itemID):ContinueOnItemLoad(function(_, success)
				loadingItems[itemID] = nil
				if not success then return end
				for waitingRecipeID in pairs(waiting) do
					ns.ReadSpecialization(waitingRecipeID)
				end
				if ns.LocksRead then ns.LocksRead() end
			end)
		end
		waiting[recipeID] = true
		return nil
	end
	local lines = TooltipLines(C_TooltipInfo.GetItemByID(itemID))
	unfilled[recipeID] = not lines or nil
	if not lines then
		return nil
	end
	local hasLine
	state = false
	for _, line in ipairs(lines) do
		if ns.IsSpecializationLine(line) then
			hasLine = true
			-- The line's own flag when it has one, else its color; with neither it says nothing.
			if line.usable == false or IsUnmet(line.leftColor) then
				state = line.leftText
			elseif line.usable or line.leftColor then
				state = MET
			end
		end
	end
	local profession = Profession(recipeID)
	if state == MET and profession then
		specialized[profession] = recipeID
	elseif profession and specialized[profession] == recipeID then
		-- Its line no longer met: the pick was dropped or changed, whenever its item answered.
		specialized[profession] = nil
		ns.ForgetSpecialization()
	end
	facts.spec[recipeID], recipeSpecs[recipeID] = hasLine or false, state
	return state
end

-- A new game build drops the facts, and asking for them all in a profession's first open took 2 s (Tailoring, Deck,
-- 71619). So those kept for the last build are read again after login, a few a frame: about 0.4 ms a recipe there.
local AGAIN_DELAY, AGAIN_A_FRAME = 5, 4
local againRunning, againRead, againMs = false, 0, 0

local function ReadAgain()
	local facts = Facts()
	if not facts.again or InCombatLockdown() then
		againRunning = false
		return
	end
	local started = debugprofilestop()
	for _ = 1, AGAIN_A_FRAME do
		local recipeID, withSpec = next(facts.again)
		if not recipeID then break end
		facts.again[recipeID] = nil
		ns.GetRecipeFaction(recipeID)
		if withSpec then ns.ReadSpecialization(recipeID) end
		againRead = againRead + 1
	end
	againMs = againMs + debugprofilestop() - started
	ns.toolkit:Time(ns.module, "facts read again", started)
	if not next(facts.again) then
		facts.again, againRunning = nil, false
		log.working("facts read again", "recipes", againRead, "ms", againMs)
		return
	end
	RunNextFrame(ReadAgain)
end

local function QueueAgain()
	if againRunning or not Facts().again then return end
	againRunning = true
	C_Timer.After(AGAIN_DELAY, ReadAgain)
end
ns.toolkit:EventFrame(ns.module, { PLAYER_ENTERING_WORLD = QueueAgain, PLAYER_REGEN_ENABLED = QueueAgain })

function ns.HasSpecialization(recipeID)
	local profession = Profession(recipeID)
	return profession and specialized[profession] ~= nil or false
end

-- The requirement text when a specialization other than the made item's is picked;
-- false for no lock, nil while data loads. Nothing locks before a specialization is picked.
local function Lock(recipeID, state)
	if state == nil then
		return nil
	end
	local profession = Profession(recipeID)
	return state ~= MET and state and profession and specialized[profession] and state or false
end

function ns.GetRecipeLock(recipeID)
	return Lock(recipeID, ns.ReadSpecialization(recipeID))
end

-- The lock as last read: nil when not read since the last clear. The list's filters run in one call, so this reads an item
-- only for a recipe whose loaded item's tooltip came back empty (docs/design.md, "Filter arrow").
function ns.KnownRecipeLock(recipeID)
	if recipeSpecs[recipeID] == nil and unfilled[recipeID] then return ns.GetRecipeLock(recipeID) end
	return Lock(recipeID, recipeSpecs[recipeID])
end

-- keepPicked: a skill change reads each pick's recipe again, which drops the pick if it no longer reads met.
function ns.ClearRecipeLocks(keepPicked)
	wipe(recipeSpecs)
	if not keepPicked then
		wipe(specialized)
		return
	end
	for _, recipeID in pairs(specialized) do
		ns.ReadSpecialization(recipeID)
	end
end

-- The reputation a recipe item asks for before it teaches, by ID from the client's item table (docs/data.md, "Reputation").
local standings = {} -- [factionID] = the character's standing, 1 Hated to 8 Exalted; 0, short, until the client answers

local function ReadStanding(factionID)
	local data = C_Reputation.GetFactionDataByID(factionID)
	return data and data.reaction or 0
end

local function Standing(factionID)
	standings[factionID] = standings[factionID] or ReadStanding(factionID)
	return standings[factionID]
end

-- Whether the character may learn the recipe, then the faction and standing asked: nothing asked where a trainer teaches it
-- or one of its items asks for none. Of several, the one met, else the lowest.
function ns.ReputationMet(recipeInfo)
	local asked = ns.seed and ns.seed.reputation
	if not asked or recipeInfo.isRank or (recipeInfo.sourceTypes and recipeInfo.sourceTypes.trainer) then return true end
	local items = ns.GetRecipeItems(recipeInfo.recipeID)
	if not items then return true end
	local met, faction, standing = false, nil, nil
	for _, itemID in ipairs(items) do
		if not asked[itemID] then return true end
		local factionID, needs = math.floor(asked[itemID] / 10), asked[itemID] % 10
		local has = Standing(factionID) >= needs
		if not faction or (has and not met) or (has == met and needs < standing) then met, faction, standing = has, factionID, needs end
	end
	return met or not faction, faction, standing
end

-- Whether a standing read so far has changed: most reputation gains change none.
function ns.StandingsMoved()
	local moved = false
	for factionID, held in pairs(standings) do
		local now = ReadStanding(factionID)
		if now ~= held then standings[factionID], moved = now, true end
	end
	return moved
end

-- As the item's tooltip says it, in the client's words; a faction the client does not name reads as "Reputation".
function ns.ReputationText(factionID, standing)
	local data = C_Reputation.GetFactionDataByID(factionID)
	return ITEM_REQ_REPUTATION:format(data and data.name or REPUTATION, GetText("FACTION_STANDING_LABEL" .. standing, UnitSex("player")))
end
