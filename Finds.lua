local _, ns = ...
local L = ns.L
local log = ns.module.log
local Base36, FromBase36 = ns.toolkit.Base36, ns.toolkit.FromBase36

-- What Recipe Vacuum's finds say to friends and what it makes of theirs (docs/data.md, "Sharing"). The toolkit keeps the
-- numbers, the messages and the friends' texts. A source is one text and each recipe from it another:
--   <kind><id>.<map>.<place>.<side>.<a quest's NPC, a drop's area or a vendor's event>.<dungeon> : <recipe or recipe item>[.<skill>]
-- with the empty fields at its end left out, and every number in base 36.

-- A letter's kind and the field its ID goes to. A drop's says what dropped it, the first of DROPS it has. "e" is a quest known
-- only by its finisher: its map is where that NPC stands, never where the quest is given.
local KINDS = { t = { "trainer", "npc" }, v = { "vendor", "npc" }, q = { "quest", "quest" }, e = { "quest", "quest" } }
local DROPS = { { "d", "npc" }, { "o", "object" }, { "c", "container" }, { "f", "fishing" }, { "z", "zone" }, { "i", "instance" } }
for _, drop in ipairs(DROPS) do KINDS[drop[1]] = { "drop", drop[2] } end
-- The side of the NPC, read by the finder, or in capitals the finder's own where the NPC's was not read.
local NPC_SIDES = { a = "Alliance", h = "Horde", n = "Neutral" }
local FINDER_SIDES = { A = "Alliance", H = "Horde" }
-- Places are saved in thousandths (Record.lua, Round), and go as one whole number.
local THOUSANDTHS, PLACE_STEP = 1000, 1001
-- A friend's finds cannot be checked against the game, so they cannot grow a recipe without end.
local MAX_SHARED_SOURCES = 64

local function Text(number) return number and Base36(number) or "" end

local function PackPlace(position)
	local x, y = position and position.x, position and position.y
	if not (x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) or x + y == 0 then return nil end
	return math.floor(x * THOUSANDTHS + 0.5) * PLACE_STEP + math.floor(y * THOUSANDTHS + 0.5)
end

local function UnpackPlace(place)
	if not place then return nil end
	return math.floor(place / PLACE_STEP) / THOUSANDTHS, place % PLACE_STEP / THOUSANDTHS
end

local function SideLetter(sides, faction)
	for letter, side in pairs(sides) do
		if side == faction then return letter end
	end
end

local function KindLetter(observation)
	local kind = observation.kind
	if kind == "quest" then return not observation.npc and observation.finisher and "e" or "q", observation.quest end
	if kind ~= "drop" then return kind:sub(1, 1), observation.npc end
	for _, drop in ipairs(DROPS) do
		if observation[drop[2]] then return drop[1], observation[drop[2]] end
	end
end

-- The toolkit's spec.write: the source and the find as texts, nil for a find with no source. What only a friend read of an NPC is
-- left out.
local function Write(observation, id)
	local letter, from = KindLetter(observation)
	if not from then return nil end
	local npcID = ns.SourceNPC(observation)
	local npc = ns.GetNPC(npcID) or {}
	local mapID, position, more, instance
	if observation.kind == "drop" then
		-- A drop carries its own spot or none, never the creature's latest one elsewhere. A zone is its own map.
		if not (observation.fishing or observation.zone) then mapID = observation.map end
		position, more = observation, observation.area
		if letter ~= "i" then instance = observation.instance end
	else
		mapID, position = ns.NewestPosition(npc.positions, true)
		if letter == "q" then mapID = mapID or observation.map end
		if observation.quest then more = npcID end
		if letter == "v" and not npc.eventUnverified then more = npc.event end
	end
	local side = not npc.factionUnverified and SideLetter(NPC_SIDES, npc.faction) or SideLetter(FINDER_SIDES, observation.faction)
	local source = table.concat({ letter .. Base36(from), Text(mapID), Text(PackPlace(position)), side or "", Text(more),
		Text(instance) }, "."):gsub("%.+$", "")
	local skill = observation.kind == "trainer" and tonumber(observation.skill) or 0
	return source, skill > 0 and Base36(id) .. "." .. Base36(skill) or Base36(id)
end

-- What a friend is told of a find, as one text to compare.
function ns.FindText(observation, id)
	local source, find = Write(observation, id)
	return source and source .. ":" .. find
end

local refused = {} -- [reason] = true once its line is written this session
local function Refuse(reason, text)
	if refused[reason] then return end
	refused[reason] = true
	log.beta("shared find refused", "reason", reason, "text", text)
end

local known = {} -- [map ID] = whether this client has it: an unknown one would fail where the map is shown
local function KnownMap(mapID)
	if known[mapID] == nil then known[mapID] = C_Map.GetMapInfo(mapID) ~= nil end
	return known[mapID]
end

-- A number field: nil for one left empty, false for one that holds no ID.
local function Field(text)
	if not text or text == "" then return nil end
	local number = FromBase36(text)
	return number and number > 0 and number or false
end

-- A source's text as an observation, then its NPC, as { id, map, x, y, faction, event }. nil for a text with a field missing, bad or
-- out of place, or an event this client does not know: nothing of it is taken.
local function ReadSource(source)
	local first, map, place, side, more, instance, extra = strsplit(".", source)
	local letter, id = first:sub(1, 1), Field(first:sub(2))
	local kind, field = unpack(KINDS[letter] or {})
	map, place, more, instance = Field(map), Field(place), Field(more), Field(instance)
	if not (kind and id) or extra or map == false or place == false or more == false or instance == false then return nil end
	if side == "" then side = nil end
	local npcSide, finderSide = NPC_SIDES[side], FINDER_SIDES[side]
	if side and not (npcSide or finderSide) then return nil end
	local isDrop, isQuest = kind == "drop", kind == "quest"
	local event = kind == "vendor" and more or nil
	if event and not ns.seed.events[event] or more and not (isDrop or isQuest or event) or instance and (not isDrop or letter == "i") or letter == "e" and not more then return nil end
	if field == "fishing" or field == "zone" then
		if map then return nil end
		map = id
	end
	if map and not KnownMap(map) or place and (not map or place > THOUSANDTHS * PLACE_STEP + THOUSANDTHS) then return nil end
	local x, y = UnpackPlace(place)
	local observation = { kind = kind, [field] = id, faction = finderSide }
	if isDrop then
		observation.map, observation.x, observation.y, observation.area = map, x, y, more
		observation.instance = instance or observation.instance
		-- The creature's own places are no source of the drop.
		return observation, observation.npc and { id = id, faction = npcSide }
	end
	if letter == "q" then
		observation.npc, observation.map = more, map
	elseif letter == "e" then
		observation.finisher = more
	end
	local npcID = isQuest and more or observation.npc
	return observation, npcID and { id = npcID, map = map, x = x, y = y, faction = npcSide, event = event }
end

-- The client gives no line for a recipe only the other faction's races can learn, but still its reagents, and none for a
-- spell that makes nothing (Deck, 71346: 1229504 and 133).
local function IsRecipe(recipeID)
	if C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID) then return true end
	local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
	return schematic ~= nil and schematic.reagentSlotSchematics ~= nil and #schematic.reagentSlotSchematics > 0
end

-- "id" or, for a trainer's recipe, "id.skill"; nil for any other text.
local function ReadFind(find, isTrainer)
	local id, skill, extra = strsplit(".", find)
	id, skill = Field(id), Field(skill)
	if not id or extra or skill == false or skill and not isTrainer then return nil end
	return id, skill
end

local reads = 0 -- a friend's text holds no time: the later read is the newer

-- What a friend says of an NPC shows where this client read nothing itself. Returns whether that changed.
local function NoteTold(npc)
	reads = reads + 1
	local placed = ns.NoteNPC(ns.db.npcs, npc.id, nil, npc.map, npc.x, npc.y, reads, true)
	local dated = ns.NoteNPCEvent(npc.id, npc.event, true)
	return ns.NoteNPCFaction(npc.id, npc.faction, true) or placed or dated
end

-- held with what added says, itself when added says nothing else. What added leaves out is kept: friends differ in what they
-- read. Never written in place, since the finds of one source share a table.
local function Joined(held, added)
	local joined = held
	for field, value in pairs(added) do
		if held[field] ~= value then
			if joined == held then joined = CopyTable(held) end
			joined[field] = value
		end
	end
	return joined
end

-- The toolkit's spec.read: whether anything changed, how many sources are new to the shared layer and how many of those trace a
-- recipe come across.
local function Read(source, finds, saved)
	local observation, npc = ReadSource(source)
	if not observation then
		Refuse("source", source)
		return false
	end
	if observation.kind == "vendor" and ns.IsPlacedVendor(observation.npc) then
		Refuse("placed", source)
		return false
	end
	local isTrainer = observation.kind == "trainer"
	local which, IsKnown = isTrainer and "recipes" or "items", isTrainer and IsRecipe or ns.IsRecipeItem
	local db, changed, sources, traced = ns.db, false, 0, 0
	local shared = db.shared[which]
	for _, find in ipairs(finds) do
		local id, skill = ReadFind(find, isTrainer)
		local list = id and shared[id]
		-- An item that is no recipe would wait in pendingItems for good. A saved text is read before the client may know every
		-- recipe, and one that is none is never looked up.
		if not (list or id and (saved and isTrainer or IsKnown(id))) then
			Refuse("find", source .. ":" .. find)
		else
			if skill ~= observation.skill then
				observation = CopyTable(observation)
				observation.skill = skill
			end
			local held, index = ns.FindSource(list or {}, observation)
			if not held and list and #list >= MAX_SHARED_SOURCES then
				Refuse("sources_capped", source .. ":" .. find)
			else
				-- Before the find is weighed: the NPC's faction decides whether its source is listed.
				if npc then changed, npc = NoteTold(npc) or changed, nil end
				local joined = held and Joined(held, observation) or observation
				if joined ~= held then
					list = list or {}
					shared[id], list[index or #list + 1], changed = list, joined, true
					ns.Touch(which, id)
				end
				-- Every source new to the shared layer counts, whatever the profession (docs/voice.md, "Counting"). The toolkit takes
				-- no count of a saved text.
				if not (held or saved or ns.HoldsTwin(list, observation)) then
					sources = sources + 1
					if ns.Traces(which, id, observation, ns.VisibleLayers()) then traced = traced + 1 end
				end
				if not (isTrainer or db.itemRecipe[id] or ns.GetSeededRecipe(id)) then db.pendingItems[id] = db.pendingItems[id] or {} end
			end
		end
	end
	return changed, sources, traced
end

local function EachFind(visit)
	for ref, bucket in pairs({ recipe = ns.db.found.recipes, item = ns.db.found.items }) do
		for id, observations in pairs(bucket) do
			for _, observation in ipairs(observations) do visit(observation, id, ref) end
		end
	end
end

function ns.MarkFind(observation, ref, id)
	ns.Touch(ref == "item" and "items" or "recipes", id)
	ns.share:Mark(observation, id)
end

function ns.InitFinds()
	ns.db.shared = ns.NewLayer() -- filled again from the friends' texts the toolkit saved
	ns.share:Load(ns.db, EachFind)
end

-- The save holds friends' finds once, as the texts they came in.
ns.toolkit:EventFrame(ns.module, { PLAYER_LOGOUT = function()
	if ns.db then ns.DropTold(ns.db) end
end })

-- Friends' finds since the last transition, said as one line at the next (Heard.lua, SayHeard).
function ns.SayShared()
	local sources, traced, newer = ns.share:News()
	local voice = ns.voice
	if newer then ns.toolkit:Say(ns.module, voice.newerRelease) end
	-- Friends' finds the list does not show are kept without a word.
	if sources == 0 or ns.options.alertLevel == ns.ALERT.OFF or not ns.toolkit.TakesFriends(ns.options) then return end
	log.working("share alert", "sources", sources, "traced", traced)
	if traced > 0 then
		ns.toolkit:Say(ns.module, traced == 1 and sources > 1 and voice.sharedLocatedOne or voice.sharedLocated, sources, traced)
	else
		ns.toolkit:Say(ns.module, voice.shared, sources)
	end
end

-- An export holds what is saved about the player's own finds, more than a friend is sent, and a working build adds what it
-- gathered (docs/data.md, "Export").
local function ExportRow(observation, id, ref)
	local db, gathered = ns.db, ns.GetGathered and ns.GetGathered(observation, id) or {}
	local named = observation.object and db.objects[observation.object] or ns.GetNPC(ns.SourceNPC(observation)) or {}
	local mapID, position = ns.NewestPosition(named.positions, true)
	if observation.kind == "drop" then mapID, position = observation.fishing or observation.map, observation end
	local x, y = UnpackPlace(PackPlace(position))
	return {
		k = observation.kind, r = ref == "recipe" and id or nil, i = ref == "item" and id or nil,
		n = observation.npc, nf = not (observation.object or named.factionUnverified) and named.faction or nil,
		o = observation.object, ci = observation.container, fi = observation.fishing, z = observation.zone, q = observation.quest,
		m = mapID or observation.map, x = x, y = y,
		f = observation.faction, s = observation.seen, b = gathered.build, v = gathered.version,
		sk = observation.skill, c = gathered.cost, p = gathered.price, l = observation.limited,
		ch = gathered.choice, fn = observation.finisher,
		ev = not named.eventUnverified and named.event or nil,
		a = observation.area, di = observation.instance, cn = gathered.count,
		wc = gathered.finderClass, wr = gathered.finderRace, wl = gathered.finderLevel,
	}
end

local EXPORT_FORMAT_VERSION = 3
local EXPORT_FORMAT = "RecipeVacuum" -- readers match on this name

function ns.ExportFinds()
	-- An array, not a table with sparse numeric keys: C_EncodingUtil.SerializeJSON rejects those.
	local rows, order = {}, {}
	EachFind(function(observation, id, ref)
		local row = ExportRow(observation, id, ref)
		rows[#rows + 1], order[row] = row, observation.rev or 0
	end)
	table.sort(rows, function(a, b) return order[a] < order[b] end)
	local json = C_EncodingUtil.SerializeJSON({
		format = EXPORT_FORMAT, version = EXPORT_FORMAT_VERSION, exportBuild = ns.BUILD, locale = GetLocale(),
		observations = rows,
	})
	ns.toolkit:ShowText(ns.module.title .. ": " .. L["Recipe Sources"], json)
end

-- format is in the prefix, so copies of another one are never heard: raise it when what a text means changes.
ns.share = ns.toolkit:NewShare(ns.module, {
	format = 3,
	write = Write,
	read = Read,
	changed = function()
		if ns.toolkit.TakesFriends(ns.options) then ns.FindsChanged() end -- else nothing that came in shows
	end,
})
