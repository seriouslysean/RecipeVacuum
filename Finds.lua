local _, ns = ...
local L = ns.L
local wire = ns.toolkit.wire

-- Recipe Vacuum's row shape for the toolkit's share: what a row says, what makes it valid,
-- how it merges. The share keeps the collection ID, its revision counter and the transport.

function ns.MarkFind(observation, ref, id)
	ns.Touch(ref == "item" and "items" or "recipes", id)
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

-- Wire rows carry IDs and no names: each client reads a name itself, in its own language. Older builds
-- send NPC and object names, which are checked and then left unused.
local MAX_NAME_LENGTH = 64 -- caps what a peer can send
local MAX_SKILLS_LENGTH = 96
local MAX_VERSION_LENGTH = 32

-- A place and a finder go out as one whole number each: CBOR spends 9 bytes on a fraction, and a fraction hardly compresses.
-- Places are saved in thousandths (Record.lua, Round), so nothing is lost.
local THOUSANDTHS, PLACE_STEP = 1000, 10000
local CLASS_STEP, RACE_STEP = 1000000, 1000

local function PackPlace(position)
	if not (position and position.x and position.y) then return nil end
	local x, y = math.floor(position.x * THOUSANDTHS + 0.5), math.floor(position.y * THOUSANDTHS + 0.5)
	return x + y > 0 and x * PLACE_STEP + y or nil
end

local function PackFinder(observation)
	if not observation.finderClass then return nil end
	return observation.finderClass * CLASS_STEP + (observation.finderRace or 0) * RACE_STEP + (observation.finderLevel or 0)
end

-- Fills the plain fields from the packed ones. Builds to 0.1.0-beta.7 send the plain ones themselves.
local function Unpack(row)
	if row.h then
		row.x, row.y = math.floor(row.h / PLACE_STEP) / THOUSANDTHS, row.h % PLACE_STEP / THOUSANDTHS
	end
	if row.w then
		local race, level = math.floor(row.w / RACE_STEP) % RACE_STEP, row.w % RACE_STEP
		row.wc, row.wr, row.wl = math.floor(row.w / CLASS_STEP), race > 0 and race or nil, level > 0 and level or nil
	end
end

local function WireRow(observation, context)
	local db = ns.db
	local named = observation.object and db.objects[observation.object] or db.npcs[ns.SourceNPC(observation)] or {}
	local mapID, position = ns.NewestPosition(named.positions, true)
	if observation.fishing then
		mapID, position = observation.fishing, { x = observation.x, y = observation.y }
	elseif observation.kind == "drop" then
		-- A drop carries its own spot or none, never the creature's latest one elsewhere.
		mapID, position = observation.map, observation.x and { x = observation.x, y = observation.y } or nil
	end
	return {
		k = observation.kind, r = context.ref == "recipe" and context.id or nil, i = context.ref == "item" and context.id or nil,
		n = observation.npc, nf = not (observation.object or named.factionUnverified) and named.faction or nil,
		o = observation.object,
		ci = observation.container, fi = observation.fishing, z = observation.zone, q = observation.quest,
		m = mapID or observation.map, h = PackPlace(position),
		f = observation.faction, s = observation.seen, b = observation.build, v = observation.version,
		sk = observation.skill, c = observation.cost, p = observation.price, l = observation.limited,
		sp = observation.spellID, ch = observation.choice, fn = observation.finisher, gi = observation.giverItem,
		a = observation.area, di = observation.instance, cn = observation.count,
		w = PackFinder(observation),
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
-- Number fields, each with its own refusal: a reason is a fixed snake_case code, never built from the row (kit docs/sharing.md).
local NUMBER_FIELDS = { b = "bad_field_b", sk = "bad_field_sk", c = "bad_field_c", p = "bad_field_p", sp = "bad_field_sp" }

-- The client gives no line for a recipe only the other faction's races can learn, but still its reagents, and none for a
-- spell that makes nothing (Deck, 71346: 1229504 and 133).
local function IsRecipe(recipeID)
	if C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID) then return true end
	local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
	return schematic ~= nil and schematic.reagentSlotSchematics ~= nil and #schematic.reagentSlotSchematics > 0
end

local function ValidRow(row)
	if not SourceField(row) then return false, "no_valid_source" end
	-- An ID that is not a recipe item would wait in pendingItems for good.
	if row.i and not ns.IsRecipeItem(row.i) then return false, "item_not_recipe_item" end
	if row.r and not IsRecipe(row.r) then return false, "recipe_unknown" end
	-- Each kind carries only its own identity: a quest ID on quests, a drop's origin on drops.
	-- Absent means nil: false is a value a peer can send, and it would be saved as the source.
	if row.k ~= "quest" and row.q ~= nil then return false, "carries_quest_id" end
	for _, field in ipairs({ "o", "ci", "fi", "z", "a", "di", "cn" }) do
		if row.k ~= "drop" and row[field] ~= nil then return false, "carries_drop_fields" end
	end
	if not (OptionalID(row.a) and OptionalID(row.di) and OptionalID(row.cn)) then return false, "bad_area_instance_or_count" end
	if (row.x == nil) ~= (row.y == nil) then return false, "one_coordinate" end
	if not (wire.Optional(wire.Name, row.nm, MAX_NAME_LENGTH) and wire.Optional(wire.Name, row.on, MAX_NAME_LENGTH)) then return false, "bad_name" end
	if not (OptionalID(row.n) and OptionalID(row.fn) and OptionalID(row.gi)) then return false, "bad_npc_finisher_or_giver_item" end
	if row.m ~= nil and not (PositiveID(row.m) and C_Map.GetMapInfo(row.m)) then return false, "unknown_map" end
	if row.fi ~= nil and not (PositiveID(row.fi) and C_Map.GetMapInfo(row.fi)) then return false, "unknown_fishing_zone" end
	if row.z ~= nil and not (PositiveID(row.z) and C_Map.GetMapInfo(row.z)) then return false, "unknown_roll_zone" end
	if not (wire.Optional(wire.Coordinate, row.x) and wire.Optional(wire.Coordinate, row.y)) then return false, "coordinate_out_of_range" end
	if row.h ~= nil and not (PositiveID(row.h) and row.h <= THOUSANDTHS * PLACE_STEP + THOUSANDTHS and row.h % PLACE_STEP <= THOUSANDTHS) then
		return false, "bad_place"
	end
	if row.f ~= nil and not FACTIONS[row.f] then return false, "bad_faction" end
	if row.nf ~= nil and not NPC_FACTIONS[row.nf] then return false, "bad_npc_faction" end
	if row.s ~= nil and not wire.Time(row.s) then return false, "seen_not_past" end
	if not wire.Optional(wire.Name, row.v, MAX_VERSION_LENGTH) then return false, "bad_version" end
	for field, reason in pairs(NUMBER_FIELDS) do
		if not wire.Optional(wire.Number, row[field]) then return false, reason end
	end
	if row.sp ~= nil and not PositiveID(row.sp) then return false, "bad_spell" end
	if not (wire.Optional(wire.Flag, row.l) and wire.Optional(wire.Flag, row.ch)) then return false, "bad_flag" end
	if row.w ~= nil and not (PositiveID(row.w) and row.w >= CLASS_STEP) then return false, "bad_finder" end
	if not (OptionalID(row.wc) and OptionalID(row.wr) and OptionalID(row.wl)) then return false, "bad_finder" end
	-- Skill line and rank pairs, "164:210,185:75": digits
	-- only, and at most as long as a character's professions.
	if row.wp ~= nil and not (type(row.wp) == "string" and #row.wp <= MAX_SKILLS_LENGTH and row.wp:find("^%d+:%d+[%d:,]*$")) then
		return false, "bad_finder_skills"
	end
	return true
end

local IDENTITY = { n = "npc", o = "object", ci = "container", fi = "fishing", z = "zone", di = "instance", q = "quest" }

local MERGED_FIELDS = {
	npc = "n", object = "o", container = "ci", fishing = "fi", zone = "z", quest = "q", faction = "f",
	skill = "sk", cost = "c", price = "p", limited = "l", spellID = "sp", choice = "ch", finisher = "fn",
	giverItem = "gi", map = "m", x = "x", y = "y", area = "a", instance = "di", count = "cn",
}

-- The rows whose own map is kept (Record.lua): a drop's place and a quest's giving. A trainer's, a vendor's or a finisher's
-- m is only that NPC's position.
local function HoldsMap(row)
	return row.k == "drop" or (row.k == "quest" and (row.n ~= nil or row.fn == nil))
end

-- The toolkit skips the rest.
local KNOWN_KINDS = { trainer = true, vendor = true, quest = true, drop = true }
-- A peer's rows cannot be checked against the game, so they cannot grow a recipe without end.
local MAX_SHARED_SOURCES = 64

-- Sources other players' finds added to the shared layer, from every batch since the last
-- transition, said as one line at the next (Heard.lua, SayHeard); kept only until then, as its counts are.
local news = { sources = 0, traced = 0, batches = 0 }

-- "v0.1.0-beta.8" as numbers that compare in order, a full release after its betas; nil for a working build's stamp.
local function ReleaseNumbers(version)
	local major, minor, patch, rest = (version or ""):match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
	local beta = rest == "" and math.huge or rest and tonumber(rest:match("^%-beta%.(%d+)$"))
	if not beta then return nil end
	return { tonumber(major), tonumber(minor), tonumber(patch), beta }
end

local function IsNewerRelease(version)
	local theirs, ours = ReleaseNumbers(version), ReleaseNumbers(ns.VERSION)
	if not (theirs and ours) then return false end
	for index, number in ipairs(theirs) do
		if number ~= ours[index] then return number > ours[index] end
	end
	return false
end

local checkedVersion -- the last one compared: a batch mostly holds one
local newerRelease, newerSaid = false, false

local function SayNewerRelease()
	if not newerRelease or newerSaid then return end
	newerSaid = true
	ns.toolkit:Say(ns.module, ns.voice.newerRelease)
end

function ns.SayShared()
	SayNewerRelease()
	local sources, traced, batches = news.sources, news.traced, news.batches
	news.sources, news.traced, news.batches = 0, 0, 0
	-- Friends' finds the list does not show are kept without a word.
	if sources == 0 or ns.options.alertLevel == ns.ALERT.OFF or not ns.toolkit.TakesFriends(ns.options) then return end
	ns.toolkit:Trace(ns.module, "share alert", "sources", sources, "traced", traced, "batches", batches)
	local voice = ns.voice
	if traced > 0 then
		ns.toolkit:Say(ns.module, traced == 1 and sources > 1 and voice.sharedLocatedOne or voice.sharedLocated, sources, traced)
	else
		ns.toolkit:Say(ns.module, voice.shared, sources)
	end
end

-- Keeps what each player reported apart, by collection ID, so one report can be dropped without the rest. Price and cost
-- are the fields that differ between players, by a reputation's discount.
local function NoteReport(observation, row, reporter)
	local reports = observation.reports or {}
	observation.reports = reports
	local held = reports[reporter.id]
	-- One account's characters need not all be on the friends list.
	local friend = reporter.friend or held and held.friend or nil
	if held and held.seen > (row.s or 0) then
		held.friend = friend
		return
	end
	reports[reporter.id] = { friend = friend, seen = row.s or 0, build = row.b, version = row.v, price = row.p, cost = row.c }
end

-- Returns whether anything changed on the list: a report alone does not.
local function MergeFinds(rows, reporter)
	local db, changed, capped = ns.db, false, 0
	local sources, traced = 0, 0
	for _, row in ipairs(rows) do
		local before = changed
		changed = false
		Unpack(row)
		if row.v and row.v ~= checkedVersion then
			checkedVersion = row.v
			newerRelease = newerRelease or IsNewerRelease(row.v)
		end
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
			-- The row's place and faction are its giver's, else its finisher's (WireRow).
			local npcID = row.n or row.k == "quest" and row.fn or nil
			if npcID then
				changed = ns.NoteNPC(db.npcs, npcID, nil, not row.o and row.m, row.x, row.y, row.s, true) or changed
				changed = ns.NoteNPCFaction(npcID, row.nf, true, row.s) or changed
			end
			if row.o then changed = ns.NoteNPC(db.objects, row.o, nil, row.m, row.x, row.y, row.s, true) or changed end
			local added = false
			if not observation then
				added = true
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
				if incoming ~= nil and name ~= "x" and name ~= "y" and (name ~= "map" or HoldsMap(row)) then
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
			if reporter then NoteReport(observation, row, reporter) end
			if seen > (observation.seen or 0) then
				observation.seen, observation.build = seen, row.b or observation.build
			end
			-- Every source new to the shared layer counts, whatever the profession (docs/voice.md, "Counting"); compared
			-- once the row's place and giver are on it, as a drop whose twin is already shared is listed as one.
			if added and not ns.HoldsTwin(bucket[id], observation) then
				sources = sources + 1
				if ns.Traces(which, id, observation, ns.VisibleLayers()) then traced = traced + 1 end
			end
			if row.i and not db.itemRecipe[row.i] and not ns.GetSeededRecipe(row.i) then
				db.pendingItems[row.i] = db.pendingItems[row.i] or {}
			end
			if changed then ns.Touch(which, id) end
		end
		changed = changed or before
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
	for _, row in ipairs(rows) do
		Unpack(row)
		row.h, row.w = nil, nil
	end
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
	changed = function()
		if ns.toolkit.TakesFriends(ns.options) then ns.FindsChanged() end -- else nothing that came in shows
	end,
})
