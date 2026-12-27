-- What only building the addon needs of a visit, kept apart from the finds friends are told of (docs/data.md, "Gathered").
-- Only a checkout or a test copy loads this file (docs/dev.md, "Working build").
local _, ns = ...
local GUID, Readable = ns.toolkit.GUID, ns.toolkit.Readable

local function Within(parent, key)
	local child = parent[key]
	if not child then
		child = {}
		parent[key] = child
	end
	return child
end

local function Gathered(db, key)
	return Within(Within(db, "devFinds"), key)
end

-- As ns.FindSource tells sources apart: a drop is one creature in one place.
local SOURCE_FIELDS = { "quest", "npc", "object", "container", "fishing", "zone", "instance" }
local function SourceKey(observation)
	for _, field in ipairs(SOURCE_FIELDS) do
		if observation[field] then
			local key = ("%s %s %d"):format(observation.kind, field, observation[field])
			if observation.kind ~= "drop" then return key end
			return ("%s map %s area %s instance %s"):format(key, tostring(observation.map), tostring(observation.area), tostring(observation.instance))
		end
	end
	return tostring(observation.kind) -- a damaged find with no source
end

-- The highest seen on each game build: a reputation discount only lowers it.
local function NoteBase(db, bucket, id, amount, build)
	if not (amount and amount > 0 and build) then return end
	local byBuild = Within(Within(Gathered(db, "base"), bucket), id)
	byBuild[build] = math.max(byBuild[build] or 0, amount)
end

-- What a trainer asks for a recipe or a rank, by its spell. 0 is not shown, never "nothing asked".
local function NoteRequired(db, spellID, skill, level)
	if not (skill and skill > 0 or level) then return end
	local required = Within(Gathered(db, "required"), spellID)
	if skill and skill > 0 then required.skill = skill end
	required.level = level or required.level
end

function ns.GatherRank(rank)
	NoteRequired(ns.db, rank.spell, rank.skill, rank.level)
end

function ns.GetGathered(observation, id)
	local bySource = Gathered(ns.db, "sources")[SourceKey(observation)]
	return bySource and bySource[id] or {}
end

local droppers -- [creature ID] = true for one an own find names, NEW until the window that first showed it is over
local NEW = "new"
-- added: the find just saved, which the first call would otherwise take for an old one.
local function Droppers(added)
	if not droppers then
		droppers = {}
		for _, observations in pairs(ns.db.found.items) do
			for _, observation in ipairs(observations) do
				if observation.kind == "drop" and observation.npc and observation ~= added then droppers[observation.npc] = true end
			end
		end
	end
	return droppers
end

-- Called by Save (Record.lua) before the find's seen time moves. facts: what this sighting read that no friend is told and
-- nothing shows.
function ns.GatherFind(observation, bucket, id, visit, isNew, facts)
	local db = ns.db
	local record = Within(Within(Gathered(db, "sources"), SourceKey(observation)), id)
	for field, value in pairs(facts) do record[field] = value end
	if isNew then
		visit.finder = visit.finder or { ns.toolkit.CharacterFacts() } -- read once a visit
		local class, race, level, skills = unpack(visit.finder)
		record.finderClass, record.finderRace, record.finderLevel = class, race, level > 0 and level or nil
		record.finderSkills = skills ~= "" and skills or nil
	end
	if observation.kind == "drop" then
		record.count = (record.count or 0) + 1 -- each loot window is one more time seen
		if isNew and observation.npc and not Droppers(observation)[observation.npc] then droppers[observation.npc] = NEW end
	elseif observation.kind == "vendor" then
		-- Back after a whole read without it: stock that comes and goes. This sighting would hide that read.
		local reads = Gathered(db, "reads")[observation.npc]
		local read = reads and reads[GetMerchantFilter()]
		if read and observation.seen and observation.seen < read.seen then record.missed = read.seen end
	elseif observation.kind == "trainer" then
		NoteRequired(db, id, observation.skill)
	end
	NoteBase(db, bucket, id, facts.price or facts.cost, ns.BUILD)
	record.build, record.interface, record.version = ns.BUILD, ns.INTERFACE, ns.VERSION
end

-- Every row of the vendor's window was read. By filter, as one can hide stock: the client resets it on each opening to a value
-- no source gives.
function ns.GatherRead(visit)
	Within(Gathered(ns.db, "reads"), visit.npcID)[GetMerchantFilter()] = { seen = visit.seen, build = ns.BUILD, version = ns.VERSION }
end

-- A drop rate: how many bodies of a creature known to drop a recipe were looted, and how many held each. The window that first
-- showed a creature drops one is left out, as it is only known for the recipe in it.
local bodies = {} -- [GUID] = true, this session: a body opened again is the same body
function ns.GatherLoot()
	if IsFishingLoot() then return end
	local known = Droppers()
	local opened = {} -- [GUID] = its creature, new bodies in this window
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotType(slot) == Enum.LootSlotType.Item and GetLootSlotLink(slot)
		local itemID = link and ns.IsRecipeItem(link)
		local sources = { GetLootSourceInfo(slot) }
		for index = 1, #sources, 2 do
			local guid = sources[index]
			local unitType, npcID = GUID(guid)
			if (unitType == "Creature" or unitType == "Vehicle") and npcID and known[npcID] == true then
				local looted = Within(Gathered(ns.db, "looted"), npcID)
				if not bodies[guid] then
					bodies[guid], opened[guid] = true, {}
					looted.bodies = (looted.bodies or 0) + 1
				end
				if itemID and opened[guid] and not opened[guid][itemID] then
					opened[guid][itemID] = true
					local held = Within(looted, "held")
					held[itemID] = (held[itemID] or 0) + 1
				end
			elseif npcID and known[npcID] == NEW and Readable(guid) then
				bodies[guid] = true
			end
		end
	end
	for npcID, state in pairs(known) do
		if state == NEW then known[npcID] = true end
	end
end

-- Schema 32's step in a working build (Core.lua): what finds and vendors held before moves here, nothing dropped.
function ns.TakeGathered(db)
	for bucket, byID in pairs(db.found or {}) do
		for id, observations in pairs(byID) do
			for _, observation in ipairs(observations) do
				local record
				for _, field in ipairs(ns.GATHERED_FIELDS) do
					if observation[field] ~= nil then
						record = record or Within(Within(Gathered(db, "sources"), SourceKey(observation)), id)
						record[field], observation[field] = observation[field], nil
					end
				end
				-- A trainer's cost can be older than its build: a learned row shows none and still moved the build.
				if record then NoteBase(db, bucket, id, record.price, record.build) end
				if observation.kind == "trainer" then NoteRequired(db, id, tonumber(observation.skill)) end
			end
		end
	end
	for npcID, npc in pairs(db.npcs or {}) do
		if npc.reads then Gathered(db, "reads")[npcID], npc.reads = npc.reads, nil end
	end
	for _, byCap in pairs(db.ranks or {}) do
		for _, sources in pairs(byCap) do
			if sources.spell then NoteRequired(db, sources.spell, sources.skill, sources.level) end
		end
	end
end

-- Test builds of schema 32 took `limited` off the finds, before the tooltip read it. Remove this once their saves have it back.
function ns.ReturnLimited(db)
	local sources = db.devFinds and db.devFinds.sources
	if not sources then return end
	for itemID, observations in pairs(db.found.items) do
		for _, observation in ipairs(observations) do
			local record = observation.kind == "vendor" and (sources[SourceKey(observation)] or {})[itemID]
			if record and record.limited ~= nil then
				if observation.limited == nil then observation.limited = record.limited end
				record.limited = nil
			end
		end
	end
end
