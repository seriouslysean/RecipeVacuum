-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L
local wire = ns.toolkit.wire

-- Recipe Vacuum's row shape for the toolkit's share: what a row says, what makes it valid,
-- how it merges. The share keeps the collection ID, its revision counter and the transport.

function ns.MarkFind(observation, ref, id)
	ns.share:Mark(observation, { ref = ref, id = id })
end

function ns.InitFinds()
	local db = ns.db
	ns.share:Load(db, function(add)
		for ref, bucket in pairs({ recipe = db.found.recipes, item = db.found.items }) do
			for id, observations in pairs(bucket) do
				for _, observation in ipairs(observations) do
					add(observation, { ref = ref, id = id })
				end
			end
		end
	end)
end

-- Wire rows carry IDs; names are sent only for NPCs and objects.
local MAX_NAME_LENGTH = 64 -- caps what a peer can send
local MAX_SKILLS_LENGTH = 96

-- Names a receiver would reject are left out, so one long name never stalls a peer's sync.
local function WireName(name)
	return name and wire.Name(name, MAX_NAME_LENGTH) and name or nil
end

local function WireRow(observation, context)
	local db = ns.db
	local named = observation.object and db.objects[observation.object] or db.npcs[observation.npc] or {}
	local mapID, position = ns.NewestPosition(named.positions)
	if observation.fishing then
		mapID, position = observation.fishing, { x = observation.x, y = observation.y }
	elseif observation.kind == "drop" then
		-- A drop carries its own spot or none, never the creature's latest one elsewhere.
		mapID, position = observation.map, observation.x and { x = observation.x, y = observation.y } or nil
	end
	return {
		k = observation.kind, r = context.ref == "recipe" and context.id or nil, i = context.ref == "item" and context.id or nil,
		n = observation.npc, nm = not observation.object and WireName(named.name) or nil,
		nf = not observation.object and named.faction or nil,
		o = observation.object, on = observation.object and WireName(named.name) or nil,
		nl = WireName(named.name) and named.locale or nil, -- the language of nm or on, when known (docs/data.md, "Sharing")
		ci = observation.container, fi = observation.fishing, z = observation.zone, q = observation.quest,
		m = mapID or observation.map, x = position and position.x, y = position and position.y,
		f = observation.faction, s = observation.seen, b = observation.build,
		sk = observation.skill, c = observation.cost, p = observation.price, l = observation.limited,
		sp = observation.spellID, ch = observation.choice, fn = observation.finisher, gi = observation.giverItem,
		a = observation.area, di = observation.instance, cn = observation.count,
		wc = observation.finderClass, wr = observation.finderRace, wl = observation.finderLevel, wp = observation.finderSkills,
	}
end

-- Received data is parsed, never run as code, and every row is validated before it is saved.
local PositiveID, OptionalID = wire.ID, function(value) return wire.Optional(wire.ID, value) end

local FACTIONS = { Alliance = true, Horde = true }
local NPC_FACTIONS = { Alliance = true, Horde = true, Neutral = true }

local function SourceField(row)
	if row.k == "trainer" then
		return PositiveID(row.r) and row.i == nil and PositiveID(row.n) and "n"
	elseif row.k == "vendor" then
		return PositiveID(row.i) and row.r == nil and PositiveID(row.n) and "n"
	elseif row.k == "quest" then
		return PositiveID(row.i) and row.r == nil and PositiveID(row.q) and "q"
	elseif row.k == "drop" and PositiveID(row.i) and row.r == nil then
		local field
		for _, key in ipairs({ "n", "o", "ci", "fi", "z" }) do
			if row[key] ~= nil then
				if field or not PositiveID(row[key]) then return nil end
				field = key
			end
		end
		-- A dungeon roll names no creature: the dungeon alone places it.
		if not field and PositiveID(row.di) then return "di" end
		return field
	end
end

-- Called by the toolkit for each row of a kind this
-- version reads; false carries the reason the log shows.
local function ValidRow(row)
	if not SourceField(row) then return false, "has no valid source" end
	-- An ID that is not a recipe item would wait in pendingItems for good.
	if row.i and not ns.IsRecipeItem(row.i) then return false, "item is not a recipe item" end
	if row.r and not C_TradeSkillUI.GetTradeSkillLineForRecipe(row.r) then return false, "recipe is unknown" end
	-- Each kind carries only its own identity: a quest ID on quests, a drop's origin on drops.
	-- Absent means nil: false is a value a peer can send, and it would be saved as the source.
	if row.k ~= "quest" and row.q ~= nil then return false, "carries a quest ID" end
	for _, field in ipairs({ "o", "ci", "fi", "z", "a", "di", "cn" }) do
		if row.k ~= "drop" and row[field] ~= nil then return false, "carries a drop's fields" end
	end
	if not (OptionalID(row.a) and OptionalID(row.di) and OptionalID(row.cn)) then return false, "bad area, instance or count" end
	if (row.x == nil) ~= (row.y == nil) then return false, "position has one coordinate" end
	if not (wire.Optional(wire.Name, row.nm, MAX_NAME_LENGTH) and wire.Optional(wire.Name, row.on, MAX_NAME_LENGTH)) then return false, "bad name" end
	if row.nl ~= nil and not (type(row.nl) == "string" and row.nl:find("^%l%l%u%u$")) then return false, "bad name language" end
	if not (OptionalID(row.n) and OptionalID(row.fn) and OptionalID(row.gi)) then return false, "bad NPC, finisher or giver item" end
	if row.m ~= nil and not (PositiveID(row.m) and C_Map.GetMapInfo(row.m)) then return false, "unknown map" end
	if row.fi ~= nil and not (PositiveID(row.fi) and C_Map.GetMapInfo(row.fi)) then return false, "unknown fishing zone" end
	if row.z ~= nil and not (PositiveID(row.z) and C_Map.GetMapInfo(row.z)) then return false, "unknown roll zone" end
	if not (wire.Optional(wire.Coordinate, row.x) and wire.Optional(wire.Coordinate, row.y)) then return false, "coordinate out of range" end
	if row.f ~= nil and not FACTIONS[row.f] then return false, "bad faction" end
	if row.nf ~= nil and not NPC_FACTIONS[row.nf] then return false, "bad NPC faction" end
	if row.s ~= nil and not wire.Time(row.s) then return false, "seen time is not a past time" end
	for _, field in ipairs({ "b", "sk", "c", "p", "sp" }) do
		if not wire.Optional(wire.Number, row[field]) then return false, "bad " .. field end
	end
	if row.sp ~= nil and not PositiveID(row.sp) then return false, "bad spell" end
	if not (wire.Optional(wire.Flag, row.l) and wire.Optional(wire.Flag, row.ch)) then return false, "bad flag" end
	if not (OptionalID(row.wc) and OptionalID(row.wr) and OptionalID(row.wl)) then return false, "bad finder" end
	-- Skill line and rank pairs, "164:210,185:75": digits
	-- only, and at most as long as a character's professions.
	if row.wp ~= nil and not (type(row.wp) == "string" and #row.wp <= MAX_SKILLS_LENGTH and row.wp:find("^%d+:%d+[%d:,]*$")) then
		return false, "bad finder skills"
	end
	return true
end

local IDENTITY = { n = "npc", o = "object", ci = "container", fi = "fishing", z = "zone", di = "instance", q = "quest" }

local MERGED_FIELDS = {
	npc = "n", object = "o", container = "ci", fishing = "fi", zone = "z", quest = "q", faction = "f",
	skill = "sk", cost = "c", price = "p", limited = "l", spellID = "sp", choice = "ch", finisher = "fn",
	giverItem = "gi", map = "m", x = "x", y = "y", area = "a", instance = "di", count = "cn",
}

-- The toolkit skips the rest.
local KNOWN_KINDS = { trainer = true, vendor = true, quest = true, drop = true }
-- A peer's rows cannot be checked against the game, so they cannot grow a recipe without end.
local MAX_SHARED_SOURCES = 64

-- Sources other players' finds brought that the player did not hold, from every batch since the last
-- transition, said as one line at the next (Heard.lua, SayHeard); kept only until then, as its counts are.
local news = { sources = 0, traced = 0, batches = 0 }

function ns.SayShared()
	local sources, traced, batches = news.sources, news.traced, news.batches
	news.sources, news.traced, news.batches = 0, 0, 0
	if sources == 0 or not ns.options.announceNewFinds then return end
	ns.toolkit:Trace(ns.module, "share alert", "sources", sources, "traced", traced, "batches", batches)
	local voice = ns.voice
	if traced > 0 then
		ns.toolkit:Say(ns.module, traced == 1 and sources > 1 and voice.sharedLocatedOne or voice.sharedLocated, sources, traced)
	else
		ns.toolkit:Say(ns.module, voice.shared, sources)
	end
end

-- Whether a source new to the shared layer can be news to the player: its recipe is known, as a
-- sighting's must be (Heard.lua), and of the character's professions. Also whether it is the first
-- source the player can see for a recipe they came across (an entry traced), and the player's own
-- sources to compare it with. The share's self test merges onto a scratch copy with no own layer: no news.
local function MayBeNews(row, which, id, caps)
	local db = ns.db
	local recipeID = row.r or ns.GetSeededRecipe(row.i) or db.itemRecipe[row.i]
	if not (db.found and recipeID and ns.HasProfession(recipeID, caps)) then return false end
	return true, ns.OnlySeen(which, id, ns.VisibleLayers()), db.found[which][id]
end

-- Returns whether anything changed.
local function MergeFinds(rows)
	local db, changed, capped = ns.db, false, 0
	local sources, traced, caps = 0, 0, nil
	for _, row in ipairs(rows) do
		local wireField = SourceField(row)
		local field, value = IDENTITY[wireField], row[wireField]
		local which, id = row.r and "recipes" or "items", row.r or row.i
		local bucket = db.shared[which]
		bucket[id] = bucket[id] or {}
		local observation = ns.FindSource(bucket[id], { kind = row.k, [field] = value, map = row.m, area = row.a,
			instance = row.di })
		if not observation and #bucket[id] >= MAX_SHARED_SOURCES then
			capped = capped + 1
		else
			if row.n then
				ns.NoteNPC(db.npcs, row.n, row.nm, not row.o and row.m, row.x, row.y, row.s, true, not row.o and row.nl or nil)
				-- A peer only fills in a faction we have not seen ourselves.
				if not db.npcs[row.n].faction then ns.NoteNPCFaction(row.n, row.nf) end
				ns.QueueNameLookup(row.n) -- a peer's name is in the peer's language
			end
			if row.o then ns.NoteNPC(db.objects, row.o, row.on, row.m, row.x, row.y, row.s, true, row.nl) end
			-- Asked before the source joins the shared layer, which the first-source test reads.
			local candidate, first, own = false, false, nil
			if not observation then
				caps = caps or ns.GetProfessionCaps() -- read once a batch
				candidate, first, own = MayBeNews(row, which, id, caps)
				observation = { kind = row.k, [field] = value, map = row.k == "drop" and row.m or nil }
				table.insert(bucket[id], observation)
				changed = true
			end
			-- Per field, by the time it was learned (observation.at): fill what is
			-- missing, let a newer sighting correct, never clear. Reports reach the
			-- same result in any order, and repeating one changes nothing.
			local at = observation.at
			if not at then
				at = {}
				for name in pairs(MERGED_FIELDS) do
					if observation[name] ~= nil then at[name] = observation.seen or 0 end
				end
				observation.at = at
			end
			local seen = row.s or 0
			for name, key in pairs(MERGED_FIELDS) do
				local incoming = row[key]
				if incoming ~= nil and name ~= "x" and name ~= "y" then
					local current, learned = observation[name], at[name]
					-- Equal times: the higher value wins, so every player settles on the same one.
					local tie = seen == learned and incoming ~= current and tostring(incoming) > tostring(current)
					if current == nil or seen > learned or tie then
						if incoming ~= current then
							observation[name] = incoming
							changed = true
						end
						at[name] = seen
					end
				end
			end
			-- A fishing spot and a creature or object drop keep their own position, merged as one pair so two
			-- reports never combine into a spot nobody stood at; other sources use the NPC's.
			if row.x and (row.fi or (row.k == "drop" and (row.n or row.o))) then
				local learned = at.x
				local incoming, current = ("%s,%s"):format(row.x, row.y), observation.x and ("%s,%s"):format(observation.x, observation.y)
				local tie = seen == learned and incoming ~= current and incoming > current
				if current == nil or seen > learned or tie then
					if incoming ~= current then
						observation.x, observation.y = row.x, row.y
						changed = true
					end
					at.x, at.y = seen, seen
				end
			end
			-- The finder is one person, merged whole like a position:
			-- fields never mix two reports, and a missing one is cleared.
			if row.wc or row.wr or row.wl or row.wp then
				local learned = at.finder
				local incoming = ("%s,%s,%s,%s"):format(tostring(row.wc), tostring(row.wr), tostring(row.wl), tostring(row.wp))
				local current = ("%s,%s,%s,%s"):format(tostring(observation.finderClass), tostring(observation.finderRace),
					tostring(observation.finderLevel), tostring(observation.finderSkills))
				if learned == nil or seen > learned or (seen == learned and incoming > current) then
					if incoming ~= current then
						observation.finderClass, observation.finderRace = row.wc, row.wr
						observation.finderLevel, observation.finderSkills = row.wl, row.wp
						changed = true
					end
					at.finder = seen
				end
			end
			if seen > (observation.seen or 0) then
				observation.seen, observation.build = seen, row.b or observation.build
			end
			-- Compared once the row's place and giver are on it; another faction's NPC is no source the player sees.
			if candidate and not ns.IsOtherFactionNPC(observation) and not ns.HoldsSource(own, observation) then
				sources = sources + 1
				if first then traced = traced + 1 end
			end
			if row.i and not db.itemRecipe[row.i] and not ns.GetSeededRecipe(row.i) then
				db.pendingItems[row.i] = db.pendingItems[row.i] or {}
			end
		end
	end
	if capped > 0 then ns.toolkit:Trace(ns.module, "sources capped", "rows", capped, "limit", MAX_SHARED_SOURCES) end
	if sources > 0 then
		news.sources, news.traced, news.batches = news.sources + sources, news.traced + traced, news.batches + 1
	end
	return changed
end

-- Export an array, not a table with sparse numeric keys: C_EncodingUtil.SerializeJSON rejects those.
local EXPORT_FORMAT_VERSION = 3
local EXPORT_FORMAT = "RecipeVacuum" -- readers match on this name

function ns.ExportFinds()
	local rows = ns.share:Since(0, math.huge)
	local json = C_EncodingUtil.SerializeJSON({
		format = EXPORT_FORMAT, version = EXPORT_FORMAT_VERSION, exportBuild = ns.BUILD, locale = GetLocale(),
		observations = rows,
	})
	ns.toolkit:ShowText(
		ns.module.title .. ": " .. L["Recipe Sources"], json)
end

-- Protocol 2 is the prefix RecipeVacuum2: raise it only when a row's meaning changes.
ns.share = ns.toolkit:NewShare(ns.module, {
	protocol = 2,
	kinds = KNOWN_KINDS,
	wire = WireRow,
	validate = ValidRow,
	merge = MergeFinds,
	options = function() return ns.options end, -- sent while Share My Finds is on, taken in at Friends and above
	changed = function() ns.SourcesChanged() end,
})
