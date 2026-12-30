-- Offline specs for the current schema, drop and quest recording, and sharing of the new kinds.
-- RV_SAVE=<a RecipeVacuum saved-variables file> busted        (defaults to tests/fixtures/current.lua; RV_REPO defaults to .)
-- The specs build one addon instance step by step: `it` blocks run in file order and later ones read
-- what earlier ones set up.
local repo = os.getenv("RV_REPO") or "."
-- A build's level comes from the TOC's Version (toolkit, Work.lua): RV_BUILD=release runs the specs as a player's build.
local WORKING = os.getenv("RV_BUILD") ~= "release"
local VERSION = WORKING and "@project-version@" or "v1.0.0"
local function Metadata(_, field) return field == "Version" and VERSION or "Recipe Vacuum" end
local savedFile = os.getenv("RV_SAVE") or repo .. "/tests/fixtures/current.lua"
-- The real clock: a fixed one falls behind the saves, and their finds then read as from the future.
local now = os.time()

-- The client's globals must be the real ones: the addon files read them from there, while busted gives
-- each spec function a private environment that would hide them.
local G = getfenv(0)
local function real(fn)
	return function(...) setfenv(fn, G); return fn(...) end
end

describe("simulation", function()
	local busted_it, busted_setup = it, setup
	local function it(name, fn) busted_it(name, real(fn)) end
	local function setup(fn) busted_setup(real(fn)) end

	local loaded, frames = {}, {}
	local UNKNOWN_MAP = 999999
	local TAILORING, TAILORING_PATTERN = 7, 2
	local nonRecipes = { [5] = true, [7] = true, [777] = true, [10456] = true } -- every other item is a recipe item
	local books = { [97101] = true, [97102] = true, [97103] = true } -- of the recipe class, filed as books
	-- Places: outdoors unless a test sets an instance; the subzone at any spot is area 40 unless set.
	local place = { instance = nil, area = 40 }
	local itemNames = { [10456] = "A Bulging Coin Purse" } -- names the client has loaded
	local target = { player = "Player-1-00000001" }
	local messages = {}
	local clock = 1000
	local rollLinks = {}
	local tooltipPostCalls
	local loot = {}
	local fishing = false
	local quest = {}
	local Base36, Hear, Give, TextOf, Copy, Differs, load, boot, relog, count -- defined in setup, where the client's globals are the real ones

	setup(function()
		-- A friend's next message, saved and read as the toolkit takes it. Returns whether the list changed.
		function Hear(ns, text, friend)
			friend = friend or "friend"
			local changed, spec = false, ns.share.spec
			local read = spec.read
			spec.read = function(...)
				local moved, new, apart = read(...)
				changed = changed or moved
				return moved, new, apart
			end
			ns.share:Take("Friend", friend, ns.share:Reached(friend), ns.share:Reached(friend) + 1, text)
			spec.read = read
			return changed
		end
		-- Every find numbered after what the friend holds, message by message. Returns the texts, and whether the friend's list changed.
		function Give(from, to)
			local texts, changed, id, last = {}, false, from.db.exchange.id, from.db.exchange.last
			from.share.list = nil
			while to.share:Reached(id) < last do
				local page, reached = from.share:Page(to.share:Reached(id), from.share:List())
				local text = page:match("^%S+ %S+ %S+ (.*)$")
				if text ~= "" then texts[#texts + 1] = text end
				changed = Hear(to, text, id) or changed
				to.db.exchange.players[id].last = reached
			end
			return table.concat(texts, ";"), changed
		end
		-- A source's text and one item's: TextOf("v", 9310, 2310, "13p") is a vendor on map 1429.
		function TextOf(letter, from, item, rest)
			return letter .. Base36(from) .. (rest and "." .. rest or "") .. ":" .. Base36(item)
		end
		function Copy(value)
			if type(value) ~= "table" then return value end
			local copy = {}
			for key, inner in pairs(value) do copy[key] = Copy(inner) end
			return copy
		end
		-- Where two values first differ, nil when they are the same.
		function Differs(one, two, at)
			if type(one) ~= "table" or type(two) ~= "table" then
				return one ~= two and ("%s: %s, not %s"):format(at or "", tostring(one), tostring(two)) or nil
			end
			for key in pairs(two) do if one[key] == nil then return ("%s.%s is missing"):format(at or "", tostring(key)) end end
			for key, inner in pairs(one) do
				local where = Differs(inner, two[key], (at or "") .. "." .. tostring(key))
				if where then return where end
			end
		end

		EventUtil = { ContinueOnAddOnLoaded = function(name, fn) loaded[#loaded + 1] = { name, fn } end }
		C_AddOns = { GetAddOnMetadata = Metadata }
		GetServerTime = function() return now end
		GetMerchantFilter = function() return 1 end
		GetBuildInfo = function() return "1.60.1", "71037", "", 16001 end
		HEADER_COLON = ":"
		NORMAL_FONT_COLOR = NORMAL_FONT_COLOR or { GetRGB = function() return 1, 0.82, 0 end, WrapTextInColorCode = function(_, text) return text end }
		HIGHLIGHT_FONT_COLOR = HIGHLIGHT_FONT_COLOR or { GetRGB = function() return 1, 1, 1 end, WrapTextInColorCode = function(_, text) return text end }
		C_Map = { GetMapInfo = function(id) return id and id > 0 and id ~= UNKNOWN_MAP and { name = "Map" .. id } or nil end,
		  GetBestMapForUnit = function() return 1429 end,
		  GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.25 end } end }
		wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
		function tDeleteItem(t, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end
		function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end end
		function CopyTable(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
		function strsplit(sep, s) local out = {} for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end return unpack(out) end
		issecretvalue = function() return false end
		Enum = { TooltipDataType = { Item = 0, Spell = 1 }, ItemClass = { Recipe = 9, Miscellaneous = 15 }, ItemMiscellaneousSubclass = { Holiday = 3 }, LootSlotType = { Item = 1 }, Profession = { Tailoring = TAILORING },
		  ItemRecipeSubclass = { Book = 0, Tailoring = TAILORING_PATTERN },
		  TooltipDataLineType = {}, TooltipDataUsageRequirementType = {}, UIMapType = { Continent = 2 } }
		C_TradeSkillUI = { GetTradeSkillLineForRecipe = function() return 1 end, GetRecipeInfo = function() return nil end,
			GetProfessionInfoBySkillLineID = function(line) return { professionID = line } end }
		IsInInstance = function() return place.instance ~= nil, place.instance and "party" or "none" end
		GetInstanceInfo = function() return "Dungeon", "party", 1, "", 5, 0, false, place.instance end
		C_MapExplorationInfo = { GetExploredAreaIDsAtPosition = function() return place.area and { place.area } or nil end }
		CreateVector2D = function(x, y) return { x = x, y = y } end
		GetRealZoneText = function(id) return id and "Instance" .. id or "Zone text" end -- with no ID, the zone the player is in
		C_Map.GetAreaInfo = function(id) return "Area" .. id end
		BATTLE_PET_SOURCE_1, TRANSMOG_SOURCE_4, WORLD = "Drop", "World Drop", "World"
		strcmputf8i = strcmputf8i or function(a, b) return a < b and -1 or (a > b and 1 or 0) end
		function tostringall(...) local out = {} for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end return unpack(out) end
		function strjoin(sep, ...) return table.concat({ ... }, sep) end
		C_Item = { GetItemInfoInstant = function(x) local id = tonumber(x) or tonumber(tostring(x):match("item:(%d+)"))
		    return id, nil, nil, nil, nil, nonRecipes[id] and 7 or 9, books[id] and 0 or TAILORING_PATTERN end,
		  GetItemIDByGUID = function(guid) return guid == "Item-1-0-ABC" and 10456 or nil end,
		  GetItemNameByID = function(id) return itemNames[id] end,
		  GetItemSpell = function() return "Learning", 402265 end,
		  RequestLoadItemDataByID = function() end }
		tooltipPostCalls = {}
		-- Every post call of a kind runs, in the order registered, as the game runs them.
		TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
			local earlier = tooltipPostCalls[kind]
			tooltipPostCalls[kind] = earlier and function(...) earlier(...); fn(...) end or fn
		end }
		C_Spell = { GetSpellName = function() return "Fishing" end }
		C_QuestLog = { GetTitleForQuestID = function(id) return "Quest Title " .. id end, RequestLoadQuestByID = function() end }
		UnitFactionGroup = function() return "Alliance", "Alliance" end
		FACTION_HORDE, FACTION_ALLIANCE = "Horde", "Alliance"
		BUTTON_LAG_AUCTIONHOUSE, CLUB_FINDER_ANY_FLAG, FACTION_NEUTRAL, UNKNOWN = "Auction House", "Any", "Neutral", UNKNOWN or "Unknown"
		UnitGUID = function(unit) return target[unit] end
		UnitClass, UnitRace = function() return "Warrior", "WARRIOR", 1 end, function() return "Gnome", "Gnome", 7 end
		UnitLevel = function() return 1 end
		GetProfessions = GetProfessions or function() end
		GetProfessionInfo = GetProfessionInfo or function() end
		UnitName = function(unit) return target[unit .. "name"] end
		ChatTypeInfo = { SYSTEM = { r = 1, g = 1, b = 0 }, MONSTER_SAY = { r = 1, g = 1, b = 0.62 } }
		DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) messages[#messages + 1] = text end }
		-- The real toolkit library, through the real LibStub, prints the addon's chat lines.
		SlashCmdList = {}
		function CreateColor(r, g, b) return { r = r, g = g, b = b } end
		RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.49, b = 0.04 } }
		IsLoggedIn = function() return false end
		dofile(repo .. "/Libs/LibStub/LibStub.lua")
		GetLocale = GetLocale or function() return "enUS" end -- the client's language
		geterrorhandler = geterrorhandler or function() return error end
		dofile(repo .. "/Libs/AceLocale-3.0/AceLocale-3.0.lua")
		assert(loadfile(repo .. "/Locales/enUS.lua"))("RecipeVacuum", {})
		-- A wait is over at once, by its own clock: the toolkit's delayed work asks whether its time has come. One longer than a
		-- minute never ends here.
		C_Timer = { NewTimer = function() return { Cancel = function() end } end, After = function(seconds, fn)
			if seconds > 60 then return end
			local started = clock
			clock = clock + seconds
			fn()
			clock = started
		end }
		C_SocialRestrictions = { IsChatDisabled = function() return true end } -- the specs carry each message themselves
		RESTRICT_CHAT_MESSAGE_SUPPRESSED = "Chat is disabled."
		GetTime = function() return clock end
		UNKNOWN, UNKNOWNOBJECT = "Unknown", "Unknown"
		RETRIEVING_DATA, RETRIEVING_ITEM_INFO = "Retrieving data", "Retrieving item information"
		-- A creature's name asked for by ID: nothing comes back unless a spec answers.
		C_TooltipInfo = { GetHyperlink = function() end }
		InCombatLockdown, RunNextFrame = function() return false end, function(fn) fn() end
		GetLootRollItemLink = function(rollID) return rollLinks[rollID] end
		CreateFrame = function() local f = { events = {} }
		  function f:RegisterEvent(e) self.events[e] = true end
		  function f:UnregisterEvent(e) self.events[e] = nil end
		  function f:SetScript(name, fn) if name == "OnUpdate" then self.onUpdate = fn else self.script = fn end end
		  -- A shown frame's OnUpdate runs on the next frame, and each one after until it hides (the toolkit's delayed work).
		  local function Step() if f.shown then f.onUpdate(); if f.shown then RunNextFrame(Step) end end end
		  function f:Show() if not self.shown then self.shown = true; if self.onUpdate then RunNextFrame(Step) end end end
		  function f:Hide() self.shown = false end
		  function f:HookScript() end -- the toolkit's working-build event log hooks every frame
		  frames[#frames + 1] = f; return f end
		dofile(repo .. "/Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua")
		GetNumLootItems = function() return #loot end
		GetLootSlotType = function(i) return loot[i].type end
		GetLootSlotLink = function(i) return loot[i].link end
		GetLootSourceInfo = function(i) return unpack(loot[i].sources) end
		IsFishingLoot = function() return fishing end
		GetQuestID = function() return quest.id end
		GetNumQuestRewards = function() return #quest.rewards end
		GetNumQuestChoices = function() return #quest.choices end
		GetQuestItemInfo = function(kind, i) local id = (kind == "reward" and quest.rewards or quest.choices)[i]
		  return "", 1, 1, 1, true, id end

		debugprofilestop = function() return 0 end -- the checkout build times itself
		-- The toolkit writes no line until a log is open, so a malformed one would pass; these build every line with the toolkit's own
		-- LogLine, which refuses a bad key, so each line any spec reaches is checked, and hand it to ns.heard for a spec that
		-- reads it. BETA and WORKING stay the build's own, so work done only for a line runs as it does there.
		function load(file, ns)
			if file == "Core.lua" and not ns.seed then
				ns.seed = { taught = {}, learnSkill = {}, tradable = {}, reputation = {}, rankSpell = {}, rankTeach = {}, placed = { [254695] = 1 },
					events = { [141] = { enUS = "Feast of Winter Veil", deDE = "Winterhauchfest" }, [327] = { enUS = "Lunar Festival" }, [335] = { enUS = "Love is in the Air" } } }
			end
			local f = assert(loadfile(repo .. "/" .. file)); f("RecipeVacuum", ns)
			if file:find("Work.lua", 1, true) then ns.toolkit.StartLog = function() end end -- it needs the whole client
			if file == "Core.lua" then
				local function Line(event, ...)
					local line = ns.toolkit.LogLine(event, ...)
					if ns.heard then ns.heard(event, line, ...) end
				end
				ns.module.log.release, ns.module.log.beta, ns.module.log.working = Line, Line, Line
			end
		end
		function boot(saved)
		  RecipeVacuumDB, RecipeVacuumCharDB = nil, nil; loaded = {}; frames = {}
		  if type(saved) == "table" then RecipeVacuumDB = saved elseif saved then dofile(saved) end
		  local ns = { InitSettings = function() end, SourcesChanged = function() end, FindsChanged = function() end }
		  for _, file in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Core.lua", "Voice.lua", "Sources.lua", "Events.lua", "Finds.lua", "Record.lua" }) do load(file, ns) end
		  if WORKING then load("Gather.lua", ns) end
		  -- Quiet until a spec loads the list it refreshes, and then takes the addon's own back.
		  ns.SourcesChanged, ns.ownSourcesChanged = function() end, ns.SourcesChanged
		  ns.redraws = 0
		  ns.FindsChanged, ns.ownFindsChanged = function() ns.redraws = ns.redraws + 1 end, ns.FindsChanged
		  for _, entry in ipairs(loaded) do if entry[1] == "RecipeVacuum" then entry[2]() end end
		  ns.frames, Base36 = frames, ns.toolkit.Base36
		  return ns
		end
		-- Logs out and in again: the game writes the save once every handler ran. Returns the new session and the save it read.
		function relog(ns)
			for _, frame in ipairs(ns.frames) do if frame.events.PLAYER_LOGOUT then frame.script(frame, "PLAYER_LOGOUT") end end
			local saved = Copy(ns.db)
			return boot(Copy(saved)), saved
		end
		function count(layer) local r, i = 0, 0 for _, l in pairs(layer.recipes) do r = r + #l end for _, l in pairs(layer.items) do i = i + #l end return r, i end
	end)

	-- 1. A save brought up to the current schema
	local a, db, before, beforeRecipes, beforeItems
	it("schema is 34", function()
		dofile(savedFile); before = RecipeVacuumDB
		beforeRecipes, beforeItems = count(before.found)
		for _, observations in pairs(before.found.items) do
			for _, observation in ipairs(observations) do
				if observation.kind == "vendor" and observation.npc == 254695 then beforeItems = beforeItems - 1 end -- schema 34 drops it
			end
		end
		a = boot(savedFile)
		db = a.db
		assert(db.schema == 34, "schema is 34")
	end)
	-- Fails if the creature side does not read the name, then Several, then Many, by creature types alone.
	it("a drop's creature side widens from its name to Several to Many", function()
		for _, case in ipairs({ { types = 1, want = "Drop: NPC1" }, { types = 2, want = "Drop: Several" },
			{ types = 4, want = "Drop: Several" }, { types = 5, want = "Drop: Many" } }) do
			local entries = {}
			for npc = 1, case.types do entries[#entries + 1] = { kind = "drop", npc = npc, map = 1429, area = 41 } end
			db.npcs[1] = db.npcs[1] or { name = "NPC1", positions = {} }
			local label = a.PlainText(a.KindText("drop", a.DropScope(entries).label))
			assert(label == case.want, case.types .. " types: " .. label)
		end
	end)
	-- Fails if the place side is not the narrowest place holding every sighting, if it widens with the creature count,
	-- or if a widened place has no note saying how many places it stands for. Fails with a Lua error if a sighting saved with no
	-- map asks the client for a nil map.
	it("a drop's place side is the narrowest that holds every sighting, with a note once it widens", function()
		local maps = { [11] = { name = "Elwynn", parentMapID = 1 }, [12] = { name = "Westfall", parentMapID = 1 },
			[21] = { name = "Durotar", parentMapID = 2 }, [1] = { mapID = 1, name = "Eastern Kingdoms", mapType = 2 },
			[2] = { mapID = 2, name = "Kalimdor", mapType = 2 }, [31] = { name = "Deadmines map", parentMapID = 12 } }
		local getMapInfo = C_Map.GetMapInfo
		C_Map.GetMapInfo = function(id) assert(id ~= nil, "C_Map.GetMapInfo takes no nil map") return maps[id] end
		local ok, err = pcall(function()
			for _, case in ipairs({
				{ name = "one area", seen = { { 11, 41 }, { 11, 41 } }, place = "Area41" },
				{ name = "one dungeon", seen = { { nil, nil, 36 }, { nil, nil, 36 } }, place = "Instance36" },
				{ name = "areas of one zone", seen = { { 11, 41 }, { 11, 42 }, { 11, 43 } }, place = "Elwynn", note = "Seen in 3 areas" },
				{ name = "zones of one continent", seen = { { 11, 41 }, { 12, 50 } }, place = "Eastern Kingdoms", note = "Seen in 2 zones" },
				{ name = "two continents", seen = { { 11, 41 }, { 12, 50 }, { 21, 60 } }, place = "World", note = "Seen in 3 zones on 2 continents" },
				{ name = "a sighting with no area", seen = { { 11, 41 }, { 11 } }, place = "Elwynn" },
				{ name = "a dungeon roll whose dungeon a kill placed", seen = { { nil, nil, 36 }, { 31, nil, 36 }, { 12, 50 } },
					place = "Eastern Kingdoms", note = "Seen in 2 zones" },
				{ name = "a dungeon roll no kill placed", seen = { { nil, nil, 37 }, { 12, 50 } }, place = "World", note = "Seen in 2 zones" },
				{ name = "a sighting where the game gave no map", seen = { {}, {} }, place = "World" },
				{ name = "a sighting with no map beside a placed one", seen = { {}, { 12, 50 } }, place = "World", note = "Seen in 2 zones" },
			}) do
				for _, npc in ipairs({ 1, 2 }) do -- one creature type or two: the place is the same
					local entries = {}
					for _, spot in ipairs(case.seen) do
						entries[#entries + 1] = { kind = "drop", npc = npc == 1 and 1 or #entries + 1, map = spot[1], area = spot[2], instance = spot[3] }
					end
					local scope = a.DropScope(entries)
					assert(scope.place == case.place and scope.note == case.note,
						case.name .. ": " .. tostring(scope.place) .. " | " .. tostring(scope.note))
				end
			end
		end)
		C_Map.GetMapInfo = getMapInfo
		assert(ok, err)
	end)
	it("trainerNames dropped", function()
		assert(db.found.trainerNames == nil and db.shared.trainerNames == nil, "trainerNames dropped")
	end)
	-- Fails if a source's NPC is missing after boot. NPCs no source names are not checked here: a save from after schema 5 holds some
	-- legitimately (a real schema-12 save has 15), and the schema 5 drop is checked on the old save (tests/upgrade_spec.lua).
	it("every NPC a source names is kept", function()
		local named, missing = {}, 0
		for _, layer in ipairs({ db.found, db.shared }) do
			for _, bucket in ipairs({ layer.recipes, layer.items }) do
				for _, list in pairs(bucket) do for _, o in ipairs(list) do
					if o.npc then named[o.npc] = true end
					if o.finisher then named[o.finisher] = true end
				end end
			end
		end
		-- Rank trainers and quest givers are kept with the rank sources that name them.
		for _, byCap in pairs(db.ranks) do for _, sources in pairs(byCap) do
			for npcID in pairs(sources.npcs) do named[npcID] = true end
			for _, giver in pairs(sources.quests) do named[giver] = true end
		end end
		for id in pairs(named) do if not db.npcs[id] then missing = missing + 1 end end
		local keptNPCs = 0 for _ in pairs(db.npcs) do keptNPCs = keptNPCs + 1 end
		assert(missing == 0 and keptNPCs > 0, "every NPC a source names is kept")
	end)
	it("found kept", function()
		local r, i = count(db.found)
		assert(r == beforeRecipes and i == beforeItems, ("found kept (%d recipes, %d items)"):format(r, i))
	end)
	it("objects table created", function()
		assert(type(db.objects) == "table", "objects table created")
	end)

	-- 2. Drops: creature, object, container, fishing; a non-recipe item is ignored
	local lootFrame, fire, obs, f4
	-- Two slots of one recipe from one creature are one sighting.
	it("creature drop saved once, as one sighting per loot window", function()
		for _, f in ipairs(frames) do if f.events.LOOT_READY then lootFrame = f end end
		fire = function(event, ...) lootFrame.script(lootFrame, event, ...) end
		target.target, target.targetname = "Creature-0-1-0-1-732-AAAA", "Murloc Lurker"
		loot = { { type = 1, link = "item:1000", sources = { "Creature-0-1-0-1-732-AAAA", 1 } },
		         { type = 1, link = "item:1000", sources = { "Creature-0-1-0-1-732-AAAA", 1 } },
		         { type = 1, link = "item:5", sources = { "Creature-0-1-0-1-732-AAAA", 1 } } }
		fire("LOOT_READY"); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED")
		obs = db.found.items[1000]
		assert(obs and #obs == 1 and obs[1].kind == "drop"
			and obs[1].npc == 732 and (not WORKING or a.GetGathered(obs[1], 1000).count == 1), "creature drop saved once, as one sighting per loot window")
	end)
	it("non-recipe item ignored", function()
		assert(db.found.items[5] == nil, "non-recipe item ignored")
	end)
	it("npc name and position noted", function()
		assert(db.npcs[732] and db.npcs[732].name == "Murloc Lurker" and db.npcs[732].positions[1429], "npc name and position noted")
	end)
	it("object drop saved", function()
		fire("UNIT_SPELLCAST_SENT", "player", "Battered Chest")
		loot = { { type = 1, link = "item:1000", sources = { "GameObject-0-1-0-1-106318-BBBB", 1 } } }
		fire("LOOT_READY"); fire("LOOT_CLOSED")
		assert(#db.found.items[1000] == 2 and db.objects[106318] and db.objects[106318].name == "Battered Chest", "object drop saved")
	end)
	-- Fails if an object opened without a cast takes the name of an older cast at something else.
	it("an object is not named after an old cast's target", function()
		fire("UNIT_SPELLCAST_SENT", "player", "Murloc Lurker")
		clock = clock + 30
		loot = { { type = 1, link = "item:1000", sources = { "GameObject-0-1-0-1-106319-DDDD", 1 } } }
		fire("LOOT_READY"); fire("LOOT_CLOSED")
		assert(db.objects[106319] and db.objects[106319].name == nil, "an object is not named after an old cast's target")
	end)
	-- Fails if a drop whose source has no name (a dungeon hides its creatures') is announced as "from Unknown".
	it("a drop from a source with no name says the place", function()
		local last = messages[#messages]
		assert(last and last:find("1 source siphoned in Map1429!", 1, true) and not last:find("Unknown", 1, true), "said " .. tostring(last))
	end)
	-- Fails if a recipe only seen before gets its first source without the line saying so.
	it("a seen recipe's first source is said as located", function()
		db.met.items[4000] = a.LEVEL.SELF
		target.target, target.targetname = "Creature-0-1-0-1-733-AAAA", "Murloc Raider"
		loot = { { type = 1, link = "item:4000", sources = { "Creature-0-1-0-1-733-AAAA", 1 } } }
		fire("LOOT_READY"); fire("LOOT_CLOSED")
		local last = messages[#messages]
		assert(last and last:find("1 source siphoned from Murloc Raider! 1 recipe traced!", 1, true), "said " .. tostring(last))
	end)
	-- Fails if a source the list hides (the other faction's creature) traces a recipe the player came across, at its first
	-- record or a later one in another area, or if a listed source is not traced once whichever comes first.
	it("an own drop traces a seen recipe once, and only by a source the list shows", function()
		db.npcs[736] = { faction = "Horde", positions = {} }
		local function Loot(item, npc, area)
			place.area = area
			target.target, target.targetname = ("Creature-0-1-0-1-%d-AAAA"):format(npc), "Creature " .. npc
			loot = { { type = 1, link = "item:" .. item, sources = { target.target, 1 } } }
			local lines = #messages
			fire("LOOT_READY"); fire("LOOT_CLOSED")
			assert(#messages == lines + 1, "one line a loot window")
			return messages[#messages]:find("recipe traced!", 1, true) ~= nil
		end
		local orders = {
			{ name = "hidden, hidden elsewhere, then listed", item = 4100, loots = { { 736, 40, false }, { 736, 41, false }, { 737, 40, true } } },
			{ name = "listed, then hidden", item = 4101, loots = { { 737, 40, true }, { 736, 42, false } } },
		}
		for _, order in ipairs(orders) do
			db.met.items[order.item] = a.LEVEL.SELF
			for index, step in ipairs(order.loots) do
				local traced = Loot(order.item, step[1], step[2])
				assert(traced == step[3], ("%s, loot %d: traced %s"):format(order.name, index, tostring(traced)))
			end
		end
		place.area = 40
	end)
	-- Fails if the object-name measurement reads a hidden soft-interact name as text, which errors and costs the loot it rides on.
	it("an object looted with a hidden soft-interact name still saves its drop, unnamed", function()
		local function refuse() error("a hidden value was read as text") end
		local secret, readable = setmetatable({}, { __tostring = refuse, __concat = refuse }), issecretvalue
		issecretvalue = function(value) return value == secret end
		target.softinteract, target.softinteractname = "GameObject-0-1-0-1-106320-EEEE", secret
		loot = { { type = 1, link = "item:1001", sources = { "GameObject-0-1-0-1-106320-EEEE", 1 } } }
		local ok, problem = pcall(fire, "LOOT_READY")
		fire("LOOT_CLOSED")
		issecretvalue, target.softinteract, target.softinteractname = readable, nil, nil
		assert(ok and db.found.items[1001] and db.objects[106320] and db.objects[106320].name == nil, tostring(problem))
	end)
	it("container drop saved", function()
		table.remove(db.found.items[1000]) -- keep the sightings the checks below count
		loot = { { type = 1, link = "item:1000", sources = { "Item-1-0-ABC", 1 } } }
		fire("LOOT_READY"); fire("LOOT_CLOSED")
		assert(db.found.items[1000][3].container == 10456, "container drop saved")
	end)
	it("fishing kept by zone, not bobber", function()
		fishing = true
		loot = { { type = 1, link = "item:1000", sources = { "GameObject-0-1-0-1-35591-CCCC", 1 } } }
		fire("LOOT_READY"); fire("LOOT_CLOSED"); fishing = false
		f4 = db.found.items[1000][4]
		assert(f4 and f4.fishing == 1429 and f4.object == nil and f4.x == 0.5, "fishing kept by zone, not bobber")
	end)
	it("pending link noted", function()
		assert(db.pendingItems[1000] ~= nil, "pending link noted")
	end)
	-- Fails if the line loses the family's shape, the count, or who it came from.
	it("the announcement says what was taken in and from whom", function()
		assert(messages[1] ~= nil
			and messages[1]:find("Boltgrip's", 1, true) ~= nil and messages[1]:find("Recipe Vacuum", 1, true) ~= nil
			and messages[1]:find("whirs and rattles. Extraction complete! 1 source siphoned from Murloc Lurker!", 1, true) ~= nil,
			"the announcement says what was taken in and from whom")
	end)

	-- 3. Quests: giver at detail, finisher at complete, choice flag kept
	local q
	it("quest saved once with giver and finisher", function()
		local earlier = #messages
		target.questnpc, target.questnpcname = "Creature-0-1-1-1-4784-DDDD", "Argent Guard Manados"
		quest = { id = 1199, rewards = {}, choices = { 2000, 7 } }
		fire("QUEST_DETAIL")
		-- Fails if a quest's line names its title: a quest named for its own reward reads as the recipe.
		local said = messages[earlier + 1]
		assert(said and said:find("1 source siphoned from Argent Guard Manados!", 1, true), "said " .. tostring(said))
		target.questnpc, target.questnpcname = "Creature-0-1-1-1-1444-EEEE", "Brother Kristoff"
		fire("QUEST_COMPLETE")
		q = db.found.items[2000]
		assert(q and #q == 1 and q[1].quest == 1199 and q[1].npc == 4784 and q[1].finisher == 1444 and (not WORKING or a.GetGathered(q[1], 2000).choice == true),
			"quest saved once with giver and finisher")
		assert(#messages == earlier + 1, "a turn-in with no new source says nothing new")
	end)
	-- Fails if a quest that shows no NPC loses its title fallback.
	it("a quest with no NPC is said by its title", function()
		local earlier = #messages
		target.questnpc, target.questnpcname = nil, nil
		quest = { id = 1200, rewards = { 2002 }, choices = {} }
		fire("QUEST_DETAIL")
		local said = messages[earlier + 1]
		assert(#messages == earlier + 1 and said and said:find("1 source siphoned from Quest Title 1200!", 1, true),
			"said " .. tostring(said))
	end)
	-- Fails if an item-started quest is said by its title, a dungeon quest whose NPC name cannot be shown by anything but
	-- the dungeon (its hidden creatures' drops are said so), or such a quest outside a dungeon by where the player stands.
	it("a quest with no NPC name to show is said by its item, its dungeon or its title", function()
		for _, case in ipairs({
			{ name = "item-started", guid = "Item-1-0-ABC", quest = 1201, item = 2003, said = "1 source siphoned from A Bulging Coin Purse!" },
			{ name = "hidden NPC in a dungeon", guid = "Creature-0-1-1-1-61001-GGGG", quest = 1202, item = 2004, instance = 36,
				said = "1 source siphoned in Instance36!" },
			{ name = "hidden NPC outside", guid = "Creature-0-1-1-1-61002-HHHH", quest = 1203, item = 2005,
				said = "1 source siphoned from Quest Title 1203!" },
		}) do
			local earlier = #messages
			target.questnpc, target.questnpcname, place.instance = case.guid, nil, case.instance
			quest = { id = case.quest, rewards = { case.item }, choices = {} }
			fire("QUEST_DETAIL")
			place.instance = nil
			local said = messages[earlier + 1]
			assert(#messages == earlier + 1 and said and said:find(case.said, 1, true), case.name .. ": said " .. tostring(said))
		end
		target.questnpc = nil
	end)
	-- Fails if a quest giver is saved for a quest with no recipe reward.
	it("quest NPCs are saved only with a recipe reward", function()
		target.questnpc, target.questnpcname = "Creature-0-1-1-1-9999-FFFF", "Innkeeper Farley"
		quest = { id = 77, rewards = {}, choices = { 7 } }
		fire("QUEST_DETAIL")
		assert(db.npcs[4784] ~= nil and db.npcs[1444] ~= nil and db.npcs[9999] == nil, "quest NPCs are saved only with a recipe reward")
	end)

	-- 3c. Profession ranks (Ranks.lua). Fails if a book used just before a cap rise is not kept as the source of
	-- that profession's rank from its old cap; if a rise long after a use, or two rises at once, are credited
	-- (two at once raised a Lua error before); if a trainer's already-known step is placed by the caps; or if a
	-- child skill line is recorded.
	describe("profession ranks", function()
		local hooks, caps, rankFrame, taught = {}, { [185] = 150, [186] = 75 }, nil, nil
		local stepType, stepSpell = "used", 4036
		-- One seed for every spec here: Sources.lua reads the seed's rank spells once, at first use.
		local rankSeed = { rankSpell = { [186] = { [1] = 2575, [2] = 2576, [3] = 3564 }, [2946] = { [2] = 1240962 }, [202] = { [1] = 4036 } } }
		it("a book used before a cap rise is that rank's source", function()
			db.ranks = {} -- these specs read only the ranks they record; a real save's own ranks would pass or fail them by chance
			hooksecurefunc = function(_, name, fn) hooks[name] = fn end
			C_Container = { GetContainerItemID = function() return 2000 end }
			GetProfessions = function() return nil, nil, nil, 1, 2 end
			GetProfessionInfo = function(index)
				if index == 1 then return "Mining", 0, 1, caps[186], 0, 0, 186 end
				return "Cooking", 0, 150, caps[185], 0, 0, 185
			end
			taught = a.GetTaughtRecipe
			a.GetTaughtRecipe = function() return false end -- item 2000 stands in for a book: it teaches no recipe
			local framesBefore = #frames
			load("Ranks.lua", a)
			rankFrame = frames[framesBefore + 1]
			rankFrame.script(rankFrame, "PLAYER_LOGIN")
			hooks.UseContainerItem(0, 1)
			caps[185] = 225
			rankFrame.script(rankFrame, "SKILL_LINES_CHANGED")
			local from150 = db.ranks[185] and db.ranks[185][150]
			assert(from150 and from150.items[2000] ~= nil, "a book used before a cap rise is that rank's source")
		end)
		it("a book the character could not use is not credited with another profession's rise", function()
			local bookRank = a.BookRank
			a.BookRank = function() return { line = 186, band = 3 } end
			hooks.UseContainerItem(0, 1)
			caps[185] = 300
			rankFrame.script(rankFrame, "SKILL_LINES_CHANGED")
			local credited = db.ranks[185][225]
			a.BookRank, caps[185], db.ranks[185][225] = bookRank, 225, nil
			rankFrame.script(rankFrame, "SKILL_LINES_CHANGED")
			assert(credited == nil, "Cooking's rise is credited to Mining's book")
		end)
		it("a cap rise long after a use is not credited to it", function()
			hooks.UseContainerItem(0, 1)
			clock = clock + 60
			caps[185] = 300
			rankFrame.script(rankFrame, "SKILL_LINES_CHANGED")
			assert(db.ranks[185][225] == nil, "a cap rise long after a use is not credited to it")
		end)
		it("two caps rising at once are credited to nothing, without an error", function()
			hooks.UseContainerItem(0, 1)
			caps[185], caps[186] = 375, 150
			local ok = pcall(rankFrame.script, rankFrame, "SKILL_LINES_CHANGED")
			assert(ok and db.ranks[185][300] == nil
				and (db.ranks[186] == nil or db.ranks[186][75] == nil), "two caps rising at once are credited to nothing, without an error")
		end)
		-- Fails if an item whose data has not loaded is taken for a book: "no answer yet" is not "teaches nothing".
		it("an item not yet loaded is not taken for a book", function()
			a.GetTaughtRecipe = function() return nil end
			hooks.UseContainerItem(0, 1)
			caps[185] = 450
			rankFrame.script(rankFrame, "SKILL_LINES_CHANGED")
			assert(db.ranks[185][375] == nil, "an item not yet loaded is not taken for a book")
		end)
		-- Trainer steps: a "used" Apprentice Engineer step, and a Journeyman Mining step under skill line 2946.
		it("a trainer's already-known step is recorded only by the seed", function()
			a.GetTaughtRecipe = taught
			C_TooltipInfo = C_TooltipInfo or {}
			Enum.TooltipDataType = Enum.TooltipDataType or { Spell = 1 }
			GetTrainerServiceStepIndex = function() return 1 end
			GetTrainerServiceInfo = function() return "rank", stepType, nil, 10 end
			GetTrainerServiceSkillReq = function() return "Mining", 50, true end
			C_TooltipInfo.GetTrainerService = function() return { type = Enum.TooltipDataType.Spell, id = stepSpell } end
			C_TradeSkillUI.GetTradeSkillLineForRecipe = function(spell)
				if spell == 2576 or spell == 9998 then return 2946, "Mining", 186 end
				return 202, "Engineering", nil
			end
			-- Fails if a known step is placed by the caps, which are past it, or if a seeded one is dropped. A trainer
			-- whose only rank the character knows shows nothing else.
			local seed = a.seed
			a.seed = rankSeed
			stepSpell = 4037 -- not in this seed
			local unseeded = a.NoteTrainerRank(1702) == false and db.ranks[202] == nil
			stepSpell = 4036
			local seeded = a.NoteTrainerRank(1702) and db.ranks[202] and db.ranks[202][0] and db.ranks[202][0].npcs[1702] ~= nil
			db.ranks[202], a.seed = nil, seed
			assert(unseeded, "an unseeded known step is not recorded")
			assert(seeded, "a seeded known step is recorded at its own band")
		end)
		it("a rank under a child skill line is kept under its profession, at the character's cap", function()
			stepType, stepSpell = "unavailable", 9998 -- not in the seed, so the caps place it
			assert(a.NoteTrainerRank(5392) and db.ranks[186] and db.ranks[186][150] and db.ranks[186][150].npcs[5392] ~= nil
				and db.ranks[2946] == nil, "a rank under a child skill line is kept under its profession, at the character's cap")
			-- Fails if the trainer's level and skill for the rank are not kept with it (Blizzard_TrainerUI.lua:618-645).
			local kept = db.ranks[186][150]
			assert(kept.level == 10 and kept.skill == 50, ("the rank keeps level %s, skill %s"):format(tostring(kept.level), tostring(kept.skill)))
		end)
		-- Fails if a trainer's rank is filed by a line or cap the client reads instead of the seed's line and band for its
		-- spell: Journeyman Mining was saved at ranks[2946][0], the client giving child line 2946 with no parent, whose cap
		-- the caps lack; or if a rank of a child line, the seed's or the client's, is not kept under the parent line the list
		-- reads (Professions.GetEffectiveSkillLineID's form). Also if the scan a purchase restarts files the next rank under the cap not yet risen, or, for a spell
		-- the seed does not name, overwrites the rank already kept at that cap.
		it("a trainer's rank is filed by the seed's line and band, whatever line and cap the client reads", function()
			local saved = { a.seed, GetProfessions, GetProfessionInfo, C_TradeSkillUI.GetTradeSkillLineForRecipe, C_TradeSkillUI.GetProfessionInfoBySkillLineID }
			-- 2946 is Mining's child line, with rank spells of its own in the seed.
			a.seed = rankSeed
			C_TradeSkillUI.GetProfessionInfoBySkillLineID = function(line) return { professionID = line, parentProfessionID = line == 2946 and 186 or nil } end
			local held, order = {}, { 186, 202 }
			GetProfessions = function() return 1, 2 end
			GetProfessionInfo = function(index) return "", 0, 1, held[order[index]], 0, 0, order[index] end
			C_TradeSkillUI.GetTradeSkillLineForRecipe = function(spell)
				if spell == 2576 or spell == 3564 or spell == 1240962 or spell == 9999 then return 2946, "Mining", nil end
				return 202, "Engineering", nil
			end
			stepType = "unavailable"
			local cases = {
				{ name = "a child line with no parent", caps = { [186] = 75 }, spell = 2576, line = 186, cap = 75 },
				{ name = "the next rank before the cap rose", caps = { [186] = 75 }, spell = 3564, line = 186, cap = 150,
					before = { [186] = { [75] = { spell = 2576 } } } },
				{ name = "a child line's own seeded rank", caps = { [186] = 75 }, spell = 1240962, line = 186, cap = 75 },
				{ name = "an unseeded rank on a child line with no parent", caps = { [186] = 150 }, spell = 9999, line = 186, cap = 150 },
				{ name = "an unseeded rank at its cap", caps = { [202] = 75 }, spell = 4037, line = 202, cap = 75 },
				{ name = "an unseeded rank before the cap rose", caps = { [202] = 75 }, spell = 4038, line = 202, cap = 75,
					before = { [202] = { [75] = { spell = 4037 } } }, kept = 4037 },
			}
			local wrong = {}
			for _, case in ipairs(cases) do
				db.ranks = {}
				for line, byCap in pairs(case.before or {}) do
					db.ranks[line] = {}
					for cap, record in pairs(byCap) do db.ranks[line][cap] = { spell = record.spell, npcs = {}, items = {}, quests = {} } end
				end
				held, stepSpell = case.caps, case.spell
				a.NoteTrainerRank(5392)
				local record = db.ranks[case.line] and db.ranks[case.line][case.cap]
				local want = case.kept or case.spell
				local lines = 0
				for _ in pairs(db.ranks) do lines = lines + 1 end
				if not (record and record.spell == want and lines == 1) then
					wrong[#wrong + 1] = ("%s: %s at %d/%d, %d lines"):format(case.name, tostring(record and record.spell), case.line, case.cap, lines)
				end
				if case.before then
					local line, byCap = next(case.before)
					local cap, earlier = next(byCap)
					if db.ranks[line][cap].spell ~= earlier.spell then wrong[#wrong + 1] = case.name .. ": the earlier rank was overwritten" end
				end
			end
			a.seed, GetProfessions, GetProfessionInfo, C_TradeSkillUI.GetTradeSkillLineForRecipe, C_TradeSkillUI.GetProfessionInfoBySkillLineID = unpack(saved)
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if a cap rise of a line the last read lacked is credited: its cap before is not known (a save held Mining's
		-- first rank credited to an unrelated quest, at cap 0), or if its cause is kept for a later rise.
		it("a rise of a line the last caps lacked is credited to nothing", function()
			local saved = { GetProfessions, GetProfessionInfo }
			local held, order = { [185] = 75 }, { 185, 186 }
			GetProfessions = function() return 1, held[186] and 2 or nil end
			GetProfessionInfo = function(index) return "", 0, 1, held[order[index]], 0, 0, order[index] end
			a.GetTaughtRecipe = function() return false end
			db.ranks = {}
			rankFrame.script(rankFrame, "PLAYER_LOGIN")
			hooks.UseContainerItem(0, 1)
			held[186] = 75
			rankFrame.script(rankFrame, "SKILL_LINES_CHANGED")
			held[185] = 150
			rankFrame.script(rankFrame, "SKILL_LINES_CHANGED")
			a.GetTaughtRecipe = taught
			GetProfessions, GetProfessionInfo = unpack(saved)
			assert(db.ranks[186] == nil, "a rise from a cap not known was credited")
			assert(db.ranks[185] == nil, "the cause of a rise credited to nothing was kept for the next")
		end)
	end)

	-- 3d. Trainers (Record.lua): one available recipe service; a hidden "used" row appears only while the filter shows learned services.
	describe("trainers", function()
		local visitFrame, toggles, timers, services, usedOn = nil, 0, {}, nil, false
		local trainerLine, heldLine, caps
		local function show(event, ...) visitFrame.script(visitFrame, event, ...) end
		local function settle() while #timers > 0 do table.remove(timers, 1)() end end
		local function visit(npcID, rescan)
			target.npc = "Creature-0-1-0-1-" .. npcID .. "-ZZZZ"
			show("TRAINER_SHOW"); settle()
			if rescan then show("TRAINER_UPDATE"); settle() end -- a purchase or filter change rescans in the same visit
			show("TRAINER_CLOSED")
		end
		setup(function()
			for _, f in ipairs(frames) do if f.events.TRAINER_SHOW and f.events.MERCHANT_SHOW then visitFrame = f end end -- Record.lua's, not Ranks.lua's
			RunNextFrame = function(fn) fn() end
			C_Timer.NewTimer = function(_, fn) timers[#timers + 1] = fn return { Cancel = function() end } end
			services = { { name = "Recipe A", type = "available", category = "Recipes", spell = 9001 } }
			GetNumTrainerServices = function()
				local n = 0
				for _, sv in ipairs(services) do if not sv.hidden or usedOn then n = n + 1 end end
				return n
			end
			GetTrainerServiceInfo = function(i) local sv = services[i] if sv then return sv.name, sv.type, nil, nil, nil, sv.category end end
			GetTrainerServiceStepIndex = function() return nil end
			GetTrainerServiceSkillReq = function() return "Engineering", 30 end
			GetTrainerServiceCost = function() return 100 end
			GetTrainerServiceTypeFilter = function(kind) return kind ~= "used" or usedOn end
			SetTrainerServiceTypeFilter = function(kind, on) if kind == "used" then usedOn = on; if on then toggles = toggles + 1 end end end
			GetTrainerSelectionIndex = function() return 1 end
			IsTradeskillTrainer = function() return true end
			InCombatLockdown = function() return false end
			C_TooltipInfo = C_TooltipInfo or {}
			Enum.TooltipDataType.Spell = Enum.TooltipDataType.Spell or 1
			C_TooltipInfo.GetTrainerService = function(i) return { type = Enum.TooltipDataType.Spell, id = services[i] and services[i].spell } end
			target.player = "Player-1-00000001"
			trainerLine = a.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(9001))
			heldLine, caps = trainerLine, a.GetProfessionCaps
			a.GetProfessionCaps = function() return { [heldLine] = 75 } end
		end)
		teardown(function() a.GetProfessionCaps = caps end)
		-- Fails if a character without the trainer's profession flips the window's filter for rows that cannot exist, if one who
		-- has it flips it again for a list the first was shown whole (16.6 to 32.2 ms each: Deck, 2026-12-15 to 2026-12-26), or
		-- if what that visit did not get is lost: a rank the seed does not place, the next rank while its tooltip has no spell,
		-- another profession's recipes, or a list that changed under the scan, as a purchase does.
		it("a trainer seen whole without the profession is not read again", function()
			local kept, wrong = services, {}
			local stepIndex, lineOf, info = GetTrainerServiceStepIndex, C_TradeSkillUI.GetTradeSkillLineForRecipe, GetTrainerServiceInfo
			C_TradeSkillUI.GetTradeSkillLineForRecipe = function(id) if id == 9411 then return trainerLine + 2 end return lineOf(id) end
			for npcID, case in pairs({ [1247] = { reads = 0 },
				[1288] = { reads = 0, more = { name = "A further rank", type = "unavailable", spell = 3564 }, line = 186, cap = 150 },
				[1289] = { reads = 1, more = { name = "A further rank", type = "unavailable", spell = 4037 } },
				[1291] = { reads = 1, more = { name = "The next rank", type = "available" }, step = 2 },
				[1292] = { reads = 1, more = { name = "Recipe O", type = "available", category = "Recipes", spell = 9411 } },
				[1293] = { reads = 1, changes = true } }) do
				services = { unpack(kept) }
				services[#services + 1] = case.more
				toggles, heldLine = 0, trainerLine + 1
				GetTrainerServiceStepIndex = function() return case.step end
				GetTrainerServiceInfo = function(index)
					if case.changes then case.changes = nil; show("TRAINER_UPDATE") end
					return info(index)
				end
				visit(npcID)
				local lacking = toggles
				heldLine = trainerLine
				visit(npcID)
				if lacking ~= 0 or toggles ~= case.reads then wrong[#wrong + 1] = ("%d: %d without it, %d in all"):format(npcID, lacking, toggles) end
				local rank = case.line and db.ranks[case.line] and db.ranks[case.line][case.cap]
				if case.line and not (rank and rank.npcs[npcID]) then wrong[#wrong + 1] = npcID .. ": the further rank is not kept" end
				if case.line then db.ranks[case.line] = nil end
			end
			services = kept
			GetTrainerServiceStepIndex, C_TradeSkillUI.GetTradeSkillLineForRecipe, GetTrainerServiceInfo = stepIndex, lineOf, info
			db.found.recipes[9411] = nil
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if a service bought just after the learned-service read ends is missed: that update looked like our own.
		it("a service the trainer lists just after the read is kept in the same visit", function()
			target.npc = "Creature-0-1-0-1-1290-ZZZZ"
			show("TRAINER_SHOW")
			assert(#timers == 1, "the read is in its settling moment")
			local kept = services
			services = { { name = "Recipe Z", type = "available", category = "Recipes", spell = 9002 } }
			toggles = 0
			show("TRAINER_UPDATE"); settle()
			show("TRAINER_CLOSED")
			services = kept
			local found = RecipeVacuumDB.found.recipes[9002]
			RecipeVacuumDB.found.recipes[9002] = nil
			assert(found and found[1].kind == "trainer" and found[1].npc == 1290, "the new service was not kept")
			assert(toggles == 0, "the filter was turned again in the same visit")
		end)
		-- Fails if a trainer's new skill does not reach friends, or a new price, or nothing new, sends the find again.
		it("a trainer's find is sent again for its skill, never for its price", function()
			local skill, cost = GetTrainerServiceSkillReq, GetTrainerServiceCost
			visit(9090)
			local found, number = db.found.recipes[9001], db.exchange.last
			visit(9090)
			GetTrainerServiceCost = function() return 95 end
			visit(9090)
			local same = db.exchange.last
			GetTrainerServiceSkillReq = function() return "Engineering", 35 end
			visit(9090)
			GetTrainerServiceSkillReq, GetTrainerServiceCost = skill, cost
			assert(found[#found].npc == 9090 and (not WORKING or a.GetGathered(found[#found], 9001).cost == 95) and found[#found].skill == 35, "the find was not refreshed")
			assert(same == number, "a new price sent the find again")
			assert(db.exchange.last == number + 1, "a new skill was sent " .. db.exchange.last - number .. " times")
		end)
		-- Fails if a complete read that finds no learned rows is not kept as done, so every visit toggles the filter (the Deck: 3 passes, 2 visits).
		it("a read that finds no learned rows is done: a later visit reads nothing", function()
			toggles = 0
			visit(1241); visit(1241)
			assert(toggles == 1, ("a read that finds no learned rows is done: a later visit reads nothing (%d)"):format(toggles))
		end)
		-- Fails if a read left unfinished (a learned row with no name yet) runs again in the same visit, or never on a later one.
		it("an unfinished read runs once a visit, and again on a later visit", function()
			toggles = 0
			services[2] = { type = "used", hidden = true } -- no name yet
			visit(1242, true)
			local firstVisit = toggles
			visit(1242)
			services[2] = nil
			assert(firstVisit == 1 and toggles == 2, ("an unfinished read runs once a visit, and again on a later visit (%d, %d)"):format(firstVisit, toggles))
		end)
		-- Fails if a visit with unavailable services hidden, or one shown only the next rank, marks the trainer read for a
		-- character who has learned the rest: those recipes never got this trainer.
		it("a trainer not seen whole is not kept as read", function()
			local filter, kept, step = GetTrainerServiceTypeFilter, services, GetTrainerServiceStepIndex
			GetTrainerServiceTypeFilter = function(kind) return kind ~= "unavailable" and filter(kind) end
			visit(1263)
			GetTrainerServiceTypeFilter = filter
			services, GetTrainerServiceStepIndex = { { name = "Apprentice Engineer", type = "available", spell = 4036 } }, function() return 1 end
			visit(1264)
			services, GetTrainerServiceStepIndex = kept, step
			visit(1265)
			local reads = a.db.learnedReads
			db.ranks[202] = nil
			assert(not reads[1263], "kept as read with a type hidden")
			assert(not reads[1264], "kept as read on its rank alone")
			assert(reads[1265] == true, "a trainer seen whole was not kept as read")
		end)
		-- Fails if a second trainer of the trade reads the tooltips the first already gave, or if services of one name and
		-- two skills share a spell.
		it("a service's spell is read once for every trainer, apart by its skill", function()
			local kept, read, skillReq, asked = services, C_TooltipInfo.GetTrainerService, GetTrainerServiceSkillReq, 0
			services = { { name = "Recipe S", type = "available", category = "Recipes", spell = 9401, skill = 50 },
				{ name = "Recipe S", type = "available", category = "Recipes", spell = 9402, skill = 90 } }
			GetTrainerServiceSkillReq = function(index) return "Engineering", services[index] and services[index].skill end
			C_TooltipInfo.GetTrainerService = function(index) asked = asked + 1 return read(index) end
			local ok, err = pcall(function()
				visit(1261)
				local first = asked
				visit(1262)
				local rows = a.db.found.recipes
				assert(first == 2 and asked == 2, ("the first trainer read %d tooltips, both %d"):format(first, asked))
				assert(rows[9401] and #rows[9401] == 2 and rows[9402] and #rows[9402] == 2, "a trainer is missing from a recipe")
			end)
			services, C_TooltipInfo.GetTrainerService, GetTrainerServiceSkillReq = kept, read, skillReq
			assert(ok, err)
		end)
		-- Fails if a trainer showing no services at its window's open starts a learned read before any scan.
		it("a trainer showing no services reads no learned services", function()
			toggles = 0
			local kept = services
			services = {}
			visit(1243)
			services = kept
			assert(toggles == 0, "a trainer showing no services reads no learned services")
		end)
		-- Fails if a character that knows all a trainer teaches, and hides learned services, gets none of them recorded; or if an
		-- empty list with nothing behind it is taken for an answer.
		it("a list still empty after the window's update is read for learned services", function()
			toggles = 0
			local kept = services
			services = { { name = "Recipe K", type = "used", category = "Recipes", spell = 9001, hidden = true } }
			visit(1244, true)
			local read = toggles
			services = {}
			visit(1245, true)
			services = kept
			assert(read == 1 and RecipeVacuumDB.learnedReads[1244] ~= nil, "the learned read runs and is kept as done")
			assert(toggles == 2 and RecipeVacuumDB.learnedReads[1245] == nil, "an empty read with no row at all is asked again, not kept as done")
		end)
		-- Fails if a trainer whose only service is a rank the character knows is not kept as that rank's source and as a place.
		-- The window shows it nothing, and the Deck kept no record of one in Shadowglen (1.60.1.71427).
		it("a trainer showing only a known rank is kept as its source", function()
			local kept, keptStep = services, GetTrainerServiceStepIndex
			services = { { name = "Apprentice Engineer", type = "used", spell = 4036, hidden = true } }
			GetTrainerServiceStepIndex = function() return usedOn and 1 or nil end
			db.ranks[202] = nil
			visit(1248, true)
			services, GetTrainerServiceStepIndex = kept, keptStep
			local record = db.ranks[202] and db.ranks[202][0]
			local sourced = record and record.npcs[1248] ~= nil
			db.ranks[202] = nil
			assert(sourced, "the known rank is kept with this trainer as its source")
			assert(RecipeVacuumDB.npcs[1248] ~= nil, "the trainer is kept as a place")
		end)
		-- Fails if a step whose tooltip has no spell yet ends the read as done, so the trainer is never asked again.
		it("a known rank whose tooltip has not loaded is asked again", function()
			local kept, keptStep = services, GetTrainerServiceStepIndex
			services = { { name = "Apprentice Engineer", type = "used", hidden = true } }
			GetTrainerServiceStepIndex = function() return usedOn and 1 or nil end
			db.ranks[202] = nil
			visit(1249, true)
			local early = RecipeVacuumDB.learnedReads[1249] == nil and db.ranks[202] == nil
			services[1].spell = 4036
			visit(1249, true)
			services, GetTrainerServiceStepIndex = kept, keptStep
			local sourced = db.ranks[202] and db.ranks[202][0] and db.ranks[202][0].npcs[1249] ~= nil
			db.ranks[202] = nil
			assert(early, "a read with no spell for the step is not kept as done")
			assert(sourced, "the next visit keeps the rank")
		end)
		-- Fails if each learned service costs its own pass: a pass flips the window's filter twice, the read's real cost.
		it("learned services are read in as few passes as their tooltips' time allows", function()
			toggles = 0
			local kept, clockNow, read = services, debugprofilestop, C_TooltipInfo.GetTrainerService
			-- The longest read measured: 18 services, 10 ms of tooltips (Deck, 2026-12-12).
			local ms = 0
			services = {}
			for index = 1, 18 do
				services[index] = { name = "Recipe L" .. index, type = "used", category = "Recipes", spell = 9300 + index, hidden = true }
			end
			debugprofilestop = function() return ms end
			C_TooltipInfo.GetTrainerService = function(index) ms = ms + 10 / 18 return read(index) end
			local ok, err = pcall(visit, 1246, true)
			services, debugprofilestop, C_TooltipInfo.GetTrainerService = kept, clockNow, read
			assert(ok, err)
			assert(toggles == 1 and a.db.found.recipes[9318], ("18 learned services took %d passes"):format(toggles))
		end)
		-- Fails if a trainer closed before its scan ends leaves the recipes read with no name or place for who teaches them.
		it("a trainer closed part way through its scan is kept with the recipes read", function()
			local kept, run, queued = services, RunNextFrame, {}
			services = { { name = "Recipe Part", type = "available", category = "Recipes", spell = 9190 } }
			RunNextFrame = function(fn) queued[#queued + 1] = fn end
			target.npc, target.npcname = "Creature-0-1-0-1-1260-ZZZZ", "Part Way"
			show("TRAINER_SHOW"); settle()
			show("TRAINER_CLOSED")
			services, RunNextFrame, target.npcname = kept, run, nil
			assert(a.db.found.recipes[9190], "the recipe was not read")
			local trainer = a.db.npcs[1260]
			assert(trainer and trainer.name == "Part Way" and next(trainer.positions), "the trainer was not kept")
		end)
		-- Fails if a trainer closed while its scan finishes says its new sources at the next trainer or merchant, not at the close.
		it("a trainer closed on any frame of its scan's end says its new source at the close, once", function()
			local kept, run, wrong = services, RunNextFrame, {}
			for closeAfter = 0, 4 do
				local queued = {}
				RunNextFrame = function(fn) queued[#queued + 1] = fn end
				services = { { name = "Recipe Close " .. closeAfter, type = "available", category = "Recipes", spell = 9100 + closeAfter } }
				target.npc = "Creature-0-1-0-1-" .. (1250 + closeAfter) .. "-ZZZZ"
				local heard = #messages
				show("TRAINER_SHOW"); settle()
				for _ = 1, closeAfter do if #queued > 0 then table.remove(queued, 1)() end end
				show("TRAINER_CLOSED")
				local atClose = #messages - heard
				while #queued > 0 do table.remove(queued, 1)() end
				services = {}
				show("TRAINER_SHOW"); show("TRAINER_CLOSED") -- the next window says what the last one left
				if not (atClose == 1 and #messages - heard == 1) then
					wrong[#wrong + 1] = ("closed after %d frames: %d lines at the close, %d in all"):format(closeAfter, atClose, #messages - heard)
				end
			end
			services, RunNextFrame = kept, run
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
	end)

	-- 3b. Group rolls: a recipe someone else looted is kept by zone; one the player looted adds nothing.
	-- Fails if a roll records no find, names a mob it cannot know, or doubles the player's own loot.
	local rolled
	it("a roll is kept by zone", function()
		rollLinks[1], rollLinks[2] = "item:3000", "item:1000"
		fire("START_LOOT_ROLL", 1)
		fire("START_LOOT_ROLL", 2) -- item 1000 was in the player's own loot window above
		rolled = db.found.items[3000]
		assert(rolled and #rolled == 1 and rolled[1].kind == "drop" and rolled[1].zone == 1429
			and rolled[1].npc == nil and select(1, a.SourceInfo(rolled[1])) == UNKNOWN, "a roll is kept by zone")
	end)
	it("a roll on an item the player looted adds nothing", function()
		local zoneRows = 0
		for _, o in ipairs(db.found.items[1000]) do if o.zone then zoneRows = zoneRows + 1 end end
		assert(zoneRows == 0, "a roll on an item the player looted adds nothing")
	end)
	-- A dungeon has no map: a roll there recorded nothing.
	local function noMap(instance, fn)
		local best = C_Map.GetBestMapForUnit
		C_Map.GetBestMapForUnit, place.instance = function() return nil end, instance
		fn()
		C_Map.GetBestMapForUnit, place.instance = best, nil
	end
	it("a roll in a dungeon saves one drop placed by the dungeon, said by its name", function()
		rollLinks[3] = "item:3100"
		noMap(36, function() fire("START_LOOT_ROLL", 3); fire("START_LOOT_ROLL", 3) end)
		local dungeon = db.found.items[3100]
		assert(dungeon and #dungeon == 1 and dungeon[1].kind == "drop" and dungeon[1].instance == 36 and dungeon[1].npc == nil
			and dungeon[1].zone == nil and (not WORKING or a.GetGathered(dungeon[1], 3100).count == 2), "a roll in a dungeon saves one drop placed by the dungeon")
		local said = messages[#messages]
		assert(said and said:find("1 source siphoned in Instance36!", 1, true), "said " .. tostring(said))
	end)
	-- A dungeon drop with no creature name was said as the zone text while its details named the instance.
	it("a dungeon drop with no creature name is said by the place its details show", function()
		target.target = nil
		loot = { { type = 1, link = "item:3210", sources = { "Creature-0-1-0-1-3201-G", 1 } } }
		noMap(36, function() fire("LOOT_READY"); fire("LOOT_CLOSED") end)
		local shown, said = a.PlaceName(db.found.items[3210][1]), messages[#messages]
		assert(said and said:find("siphoned in " .. shown .. "!", 1, true), "said " .. tostring(said) .. ", shown " .. shown)
	end)
	-- Fails if the item is read after the wait: a roll everyone answers at once is gone by then and its link with it.
	it("a roll that ends before it is read is still recorded", function()
		rollLinks[5] = "item:3300"
		local after = C_Timer.After
		C_Timer.After = function(seconds, fn) rollLinks[5] = nil; after(seconds, fn) end
		noMap(36, function() fire("START_LOOT_ROLL", 5) end)
		C_Timer.After = after
		assert(db.found.items[3300] and db.found.items[3300][1].instance == 36, "the roll was lost once its link was gone")
	end)
	-- Fails if the place is read after the wait: a player who leaves the dungeon within it saved the roll in the zone outside.
	it("a roll is kept where it started when the player leaves before it is read", function()
		rollLinks[10] = "item:3310"
		local after, pending = C_Timer.After, nil
		C_Timer.After = function(_, fn) pending = fn end
		noMap(36, function() fire("START_LOOT_ROLL", 10) end)
		C_Timer.After = after
		pending()
		local saved = db.found.items[3310]
		assert(saved and #saved == 1 and saved[1].instance == 36 and saved[1].zone == nil,
			"saved in " .. tostring(saved and saved[1].instance) .. ", zone " .. tostring(saved and saved[1].zone))
	end)
	-- Fails if a roll with its area read changes an earlier one that had none, so a friend who holds the earlier one lists
	-- one roll more than the player; or if the second is announced as a new source.
	it("a roll with its area leaves an earlier roll without one as a friend holds it", function()
		local friend = boot(nil)
		place.area = nil
		rollLinks[11] = "item:3320"
		fire("START_LOOT_ROLL", 11)
		Give(a, friend)
		place.area = 41
		local heard = #messages
		fire("START_LOOT_ROLL", 11)
		place.area = 40
		Give(a, friend)
		local mine, theirs = #db.found.items[3320], #friend.db.shared.items[3320]
		assert(mine == 2 and theirs == 2, ("the player holds %d, the friend %d"):format(mine, theirs))
		assert(#messages == heard, "the second roll was announced: " .. tostring(messages[#messages]))
	end)
	it("a roll with no map outside a dungeon records nothing", function()
		rollLinks[4] = "item:3200"
		noMap(nil, function() fire("START_LOOT_ROLL", 4) end)
		assert(db.found.items[3200] == nil, "a roll with no map outside a dungeon records nothing")
	end)
	-- Fails if a roll on a drop the player looted there earlier says a new source the list hides behind the creature's.
	it("a roll on a drop the player looted there earlier is saved and says nothing", function()
		for _, case in ipairs({ { name = "outdoors", item = 3410, link = 6, field = "zone" },
			{ name = "dungeon", item = 3420, link = 7, field = "instance", instance = 36 } }) do
			local function inPlace(fn) if case.instance then noMap(case.instance, fn) else fn() end end
			loot = { { type = 1, link = "item:" .. case.item, sources = { "Creature-0-1-0-1-3401-G", 1 } } }
			inPlace(function() fire("LOOT_READY"); fire("LOOT_CLOSED") end)
			clock = clock + 121
			local heard = #messages
			rollLinks[case.link] = "item:" .. case.item
			inPlace(function() fire("START_LOOT_ROLL", case.link) end)
			local saved = db.found.items[case.item]
			assert(saved and #saved == 2 and saved[2][case.field] ~= nil and saved[2].npc == nil, case.name .. ": the roll is saved")
			assert(#messages == heard, case.name .. ": said " .. tostring(messages[#messages]))
		end
	end)
	-- Fails if a drop won by roll and then looted from its corpse is said twice: once by its place, then again by its creature.
	it("a roll then its corpse looted there says one source", function()
		for _, case in ipairs({ { name = "outdoors", item = 3510, link = 8 }, { name = "dungeon", item = 3520, link = 9, instance = 36 } }) do
			local function inPlace(fn) if case.instance then noMap(case.instance, fn) else fn() end end
			local heard = #messages
			rollLinks[case.link] = "item:" .. case.item
			inPlace(function() fire("START_LOOT_ROLL", case.link) end)
			clock = clock + 30
			loot = { { type = 1, link = "item:" .. case.item, sources = { "Creature-0-1-0-1-3501-G", 1 } } }
			inPlace(function() fire("LOOT_READY"); fire("LOOT_CLOSED") end)
			local saved = db.found.items[case.item]
			assert(saved and #saved == 2, case.name .. ": the corpse's drop is saved beside the roll")
			assert(#messages == heard + 1, case.name .. ": said " .. (#messages - heard) .. " lines, the last " .. tostring(messages[#messages]))
		end
	end)

	-- 4. SourceInfo names each kind
	local function info(o) local n, p, m = a.SourceInfo(o); return n, p and next(p), m end
	it("SourceInfo creature", function() assert(info(obs[1]) == "Murloc Lurker", "SourceInfo creature") end)
	it("SourceInfo object", function() assert(info(db.found.items[1000][2]) == "Battered Chest", "SourceInfo object") end)
	it("SourceInfo container", function() assert(info(db.found.items[1000][3]) == "A Bulging Coin Purse", "SourceInfo container") end)
	it("SourceInfo fishing", function()
		assert(select(1, info(f4)) == "Fishing" and select(2, info(f4)) == 1429, "SourceInfo fishing")
	end)
	it("SourceInfo quest", function() assert(info(q[1]) == "Quest Title 1199", "SourceInfo quest") end)
	-- Fails if Map Pin's line names a quest by its title while the NPC pinned can be named, a hidden NPC's quest by
	-- anything but its title, or keeps the title once the NPC's name arrives after the row was drawn; if the pin is not
	-- at the named NPC; if the details row stops naming the quest by its title; or if Map Pin's tooltip loses the giver's
	-- gray line the recipe's tooltip shows under the quest (docs/design.md, "Tooltips").
	it("Map Pin names a quest's NPC, its title when no name can be shown, and the row keeps the title and the giver's line", function()
		load("RecipePanel.lua", a)
		local point
		C_Map.CanSetUserWaypointOnMap = function() return true end
		C_Map.SetUserWaypoint = function(given) point = assert(given, "a nil point errors in the client") return true end
		UiMapPoint = { CreateFromCoordinates = function(mapID, x, y, z) return { uiMapID = mapID, position = CreateVector2D(x, y), z = z } end }
		C_SuperTrack, MAP_PIN = { SetSuperTrackedUserWaypoint = function() end }, "Map Pin"
		db.npcs[61003] = { positions = { [1429] = { x = 0.4, y = 0.6, seen = now } } } -- read with its name hidden
		db.found.recipes[9901] = { q[1], { kind = "quest", quest = 1204, npc = 61003, seen = now } }
		local rows = a.SourceRows({ recipeID = 9901 })
		assert(rows[1].note == "Argent Guard Manados" and rows[2].note == nil,
			"giver lines " .. tostring(rows[1].note) .. ", " .. tostring(rows[2].note))
		for _, case in ipairs({
			{ row = 1, x = 0.5, y = 0.25, said = "Coordinates locked! Argent Guard Manados triangulated in Map1429! Map Pin deployed!" },
			{ row = 2, x = 0.4, y = 0.6, said = "Coordinates locked! Quest Title 1204 triangulated in Map1429! Map Pin deployed!" },
			{ row = 2, x = 0.4, y = 0.6, named = "Late Name", said = "Coordinates locked! Late Name triangulated in Map1429! Map Pin deployed!" },
		}) do
			if case.named then db.npcs[61003].name, db.npcs[61003].locale = case.named, GetLocale() end
			local row, questID = rows[case.row], db.found.recipes[9901][case.row].quest
			assert(row and row.label == ("Quest: Quest Title %d"):format(questID) and row.target, "row " .. tostring(row and row.label))
			local earlier = #messages
			point = nil
			a.ShowOnMap(row.target)
			assert(point and point.uiMapID == 1429 and point.position.x == case.x and point.position.y == case.y, "pinned elsewhere")
			assert(#messages == earlier + 1 and messages[#messages]:find(case.said, 1, true), "said " .. tostring(messages[earlier + 1]))
		end
		db.found.recipes[9901] = nil
	end)
	-- Fails if the secure button over a place in Map Pin's scrolled list takes the mouse beyond the part of the place in view (it is
	-- UIParent's, so the list's clip does not reach it, and a press below the list would pin a hidden place); if the gamepad's A,
	-- which presses past the hit rect, opens the map or pins the place with it wholly out of view; or if the cursor stopping on
	-- it does not run the place's own select, which scrolls the place into view.
	it("Map Pin's secure button over a listed place takes the mouse and the gamepad only where the place shows, and passes the cursor's select on", function()
		local made, insets, selected, action, clicks
		local standIn, combat, openMap = CreateFrame, InCombatLockdown, a.options.openMap
		-- The secure button: its placing calls do nothing here, and only its hit rect is read.
		CreateFrame = function()
			made = setmetatable({}, { __index = function() return function() end end })
			made.GetEffectiveScale = function() return 1 end
			made.SetHitRectInsets = function(_, left, right, top, bottom) insets = { left, right, top, bottom } end
			made.SetAttribute = function(_, key, value) if key == "type" then action = value end end
			made.SetScript = function(self, name, run) self[name] = run end
			return made
		end
		InCombatLockdown, a.options.openMap = function() return false end, true
		local slash = SLASH_MAPPIN1
		SLASH_MAPPIN1 = "/mappin" -- the client's GlobalStrings.lua
		local view = { GetTop = function() return 1000 end, GetBottom = function() return 840 end }
		local control = { scrollFrame = view, top = 1000, IsVisible = function() return true end, HookScript = function() end,
			GetFrameStrata = function() return "DIALOG" end, GetFrameLevel = function() return 10 end, GetEffectiveScale = function() return 1 end,
			OnSmartNavSelect = function() selected = true end, IsEnabled = function() return true end, SetButtonState = function() end,
			Click = function() clicks = clicks + 1 end }
		control.GetTop = function(self) return self.top end
		control.GetBottom = function(self) return self.top - 20 end
		local ok, err = pcall(function()
			for _, case in ipairs({
				{ name = "in view", top = 960, cut = { 0, 0 }, pressable = true },
				{ name = "6 px above the view", top = 1006, cut = { 6, 0 }, pressable = true },
				{ name = "half below the view", top = 850, cut = { 0, 10 }, pressable = true },
				{ name = "scrolled out below", top = 700, cut = { 0, 20 }, pressable = false },
				{ name = "scrolled out above", top = 1100, cut = { 20, 0 }, pressable = false },
			}) do
				control.top, insets, clicks = case.top, nil, 0
				a.PinShield(control, { mapID = 1429, x = 0.5, y = 0.5 })
				assert(insets and insets[3] == case.cut[1] and insets[4] == case.cut[2],
					("%s: hit rect cut %s above, %s below"):format(case.name, tostring(insets and insets[3]), tostring(insets and insets[4])))
				for _, down in ipairs({ true, false }) do
					made:PreClick("LeftButton", down)
					made:PostClick("LeftButton", down)
				end
				assert((action == "macro") == case.pressable and clicks == (case.pressable and 1 or 0),
					("%s: A runs the action %s and pins %d times"):format(case.name, tostring(action), clicks))
			end
			made.OnSmartNavSelect(made)
			assert(selected, "the cursor's select on the secure button did not reach the place")
		end)
		CreateFrame, InCombatLockdown, a.options.openMap, SLASH_MAPPIN1 = standIn, combat, openMap, slash
		assert(ok, err)
	end)

	-- 4b. Specialization lock from the made item: an unmet skill requirement without a rank locks.
	-- Fails if a rank requirement or a met line locks, the answer comes before the item loads, or a later session rereads known items.
	describe("specialization lock", function()
		-- The tooltip's own red and white, as measured in game (ffff2020, ffffffff).
		local red, white = { r = 1, g = 0.125, b = 0.125 }, { r = 1, g = 1, b = 1 }
		local MADE = 5000 -- recipe N makes item MADE + N; recipe 5 makes nothing
		-- A Gnomish engineer: its own specialization's line is met, the other's is not.
		local requirements = {
			[1] = { { "Requires Goblin Engineer", red } },
			[2] = { { "Requires Engineering (300)", red } },
			[3] = { { "Requires Gnomish Engineer", white } },
			[4] = { { "Requires Engineering (260)", red }, { "Requires Goblin Engineer", red } },
		}
		local itemLoaded, itemReads, loadCallbacks = {}, 0, {}
		local skillFrame -- Unlearned.lua's, once loaded
		local function SkillChange() skillFrame.script(skillFrame, "SKILL_LINES_CHANGED") end
		-- The profession's read of the client, which reads learned recipes 1 and 3 for a pick.
		local function ProfessionRead()
			local client = G.C_TradeSkillUI
			G.C_TradeSkillUI = setmetatable({ IsTradeSkillReady = function() return true end, IsDataSourceChanging = function() return false end, GetAllRecipeIDs = function() return { 1, 3 } end,
				GetRecipeInfo = function(id) return { recipeID = id, name = "Recipe " .. id, categoryID = 1, learned = true } end,
				IsRecipeInSkillLine = function() return true end, GetCategoryInfo = function() return { categoryID = 1, name = "Category" } end },
				{ __index = client })
			a.NoteKnown = a.NoteKnown or function() return false end -- Heard.lua, not loaded here
			local professions = G.Professions
			G.Professions = { GetFirstRecipe = function(recipe) return recipe end }
			local ok, problem = pcall(a.GetUnlearnedRecipes, { professionID = 202 })
			G.C_TradeSkillUI, G.Professions = client, professions
			assert(ok, tostring(problem))
		end
		it("no answer while the made item loads", function()
			Enum.TooltipDataLineType.UsageRequirement = 1
			Enum.TooltipDataUsageRequirementType.Faction, Enum.TooltipDataUsageRequirementType.Skill = 1, 2
			C_TradeSkillUI = { GetRecipeSchematic = function(id) return { outputItemID = id ~= 5 and MADE + id or nil } end,
				GetTradeSkillLineForRecipe = function() return 202 end, GetRecipeInfo = function() return nil end }
			C_Item.IsItemDataCachedByID = function(id) return itemLoaded[id] == true end
			Item = { CreateFromItemID = function(_, id) return { ContinueOnItemLoad = function(_, fn) loadCallbacks[id] = fn end } end }
			C_TooltipInfo.GetItemByID = function(id)
				itemReads = itemReads + 1
				local lines = { { leftText = "Name" } }
				for _, l in ipairs(requirements[id - MADE] or {}) do
					table.insert(lines, { type = 1, requirementType = 2, leftText = l[1], leftColor = l[2] })
				end
				return { lines = lines }
			end
			assert(a.GetRecipeLock(1) == nil and itemReads == 0, "no answer while the made item loads")
		end)
		it("no lock while no met specialization has been seen", function()
			itemLoaded[MADE + 1] = true
			loadCallbacks[MADE + 1](MADE + 1, true)
			assert(a.GetRecipeLock(1) == false, "no lock while no met specialization has been seen")
		end)
		-- The list build reads every recipe of the profession; the met line on recipe 3 shows the pick.
		it("specialization lock uses the made item's requirement line", function()
			for id = 2, 4 do itemLoaded[MADE + id] = true end
			for id = 1, 5 do a.ReadSpecialization(id) end
			assert(a.GetRecipeLock(1) == "Requires Goblin Engineer"
				and a.GetRecipeLock(2) == false and a.GetRecipeLock(3) == false and a.GetRecipeLock(4) == "Requires Goblin Engineer"
				and a.GetRecipeLock(5) == false, "specialization lock uses the made item's requirement line")
		end)
		-- Fails if a lock read once its made item loads tells nothing, so a list filtered by reach keeps the recipe where it stood
		-- while loading (List.lua, ns.LocksRead); or if a failed load tells, with nothing read.
		it("a made item's load tells the list once its lock is read", function()
			local told, keep = 0, a.LocksRead
			a.LocksRead = function() told = told + 1 end
			requirements[8], requirements[9] = { { "Requires Goblin Engineer", red } }, { { "Requires Goblin Engineer", red } }
			local first = a.GetRecipeLock(8)
			a.GetRecipeLock(9)
			loadCallbacks[MADE + 9](MADE + 9, false)
			local afterFailure = told
			itemLoaded[MADE + 8] = true
			loadCallbacks[MADE + 8](MADE + 8, true)
			local lock = a.KnownRecipeLock(8)
			a.LocksRead, requirements[8], requirements[9] = keep, nil, nil
			assert(first == nil and afterFailure == 0 and told == 1 and lock == "Requires Goblin Engineer",
				("told %d times after a failure, %d after the load; the lock then reads %s"):format(afterFailure, told, tostring(lock)))
		end)
		-- Fails if a lock whose loaded item's tooltip came back empty is never asked again, so a filtered list keeps it in the
		-- wrong reach until the summaries clear; or if the filters' lookup reads an item for a recipe not in that state.
		it("a lock whose tooltip came back empty is asked again by the filters' lookup, and only it", function()
			local tooltip, empty = C_TooltipInfo.GetItemByID, true
			C_TooltipInfo.GetItemByID = function(id) if empty and id == MADE + 10 then return { lines = {} } end return tooltip(id) end
			requirements[10] = { { "Requires Goblin Engineer", red } }
			itemLoaded[MADE + 10] = true
			local first = a.GetRecipeLock(10)
			a.ClearRecipeLocks(true) -- a skill change: recipe 2's item is loaded and its lock no longer read
			local reads = itemReads
			local unread = a.KnownRecipeLock(2)
			local readsForUnread = itemReads - reads
			empty = false
			local lock = a.KnownRecipeLock(10)
			C_TooltipInfo.GetItemByID, requirements[10] = tooltip, nil
			assert(first == nil and unread == nil and readsForUnread == 0 and lock == "Requires Goblin Engineer",
				("first %s, the lookup read %d items for an unread recipe, then %s"):format(tostring(first), readsForUnread, tostring(lock)))
		end)
		-- Fails if a failed load of a made item asks again from its own answer, which asked forever; or if it is never asked again, so
		-- an item that loads later never shows its lock.
		it("a made item whose load fails is asked again only by the next read, and its lock shows once it loads", function()
			requirements[6] = { { "Requires Goblin Engineer", red } }
			local create, answers = Item.CreateFromItemID, {} -- one load callback per request
			Item.CreateFromItemID = function() return { ContinueOnItemLoad = function(_, fn) answers[#answers + 1] = fn end } end
			local first = a.GetRecipeLock(6)
			answers[1](MADE + 6, false)
			local afterFailure = #answers
			local again = a.GetRecipeLock(6)
			-- Only the next read's own request may load the item.
			if answers[2] then
				itemLoaded[MADE + 6] = true
				answers[2](MADE + 6, true)
			end
			local asked = #answers
			local lockShown = a.GetRecipeLock(6)
			Item.CreateFromItemID, requirements[6] = create, nil
			assert(first == nil and again == nil and afterFailure == 1 and asked == 2,
				("asked %d times after the failure, %d in all"):format(afterFailure, asked))
			assert(lockShown == "Requires Goblin Engineer", "lock once loaded: " .. tostring(lockShown))
		end)
		-- Fails if a skill change forgets the picked specialization: only the profession's first read of the session finds it again, so every
		-- lock on the other specialization was gone until a recipe was learned or a reload.
		it("a skill change keeps the lock on the other specialization", function()
			local framesBefore = #frames
			load("Unlearned.lua", a)
			skillFrame = frames[framesBefore + 1]
			assert(skillFrame and skillFrame.events.SKILL_LINES_CHANGED, "Unlearned.lua listens for skill changes")
			SkillChange()
			assert(a.GetRecipeLock(1) == "Requires Goblin Engineer", "lock after a skill change: " .. tostring(a.GetRecipeLock(1)))
		end)
		-- Fails if a changed specialization is not found again at the profession's next read: the new pick's other side must lock.
		it("a specialization changed at a skill change locks the other side after the next profession read", function()
			ProfessionRead() -- the session's read, kept
			requirements[3][1][2], requirements[1][1][2] = red, white -- now a Goblin engineer
			SkillChange()
			ProfessionRead()
			local gnomish, goblin = a.GetRecipeLock(3), a.GetRecipeLock(1)
			assert(gnomish == "Requires Gnomish Engineer" and goblin == false, ("Gnomish %s, Goblin %s"):format(tostring(gnomish), tostring(goblin)))
		end)
		-- Fails if a pick lost only when its recipe's item loads after the skill change is not looked for again: the other side never locked.
		it("a pick whose witness answers unmet after a skill change, once its item loads, is found again on the next profession read", function()
			ProfessionRead()
			itemLoaded[MADE + 1] = false -- the Goblin pick's recipe, unloaded at the skill change
			requirements[1][1][2], requirements[3][1][2] = red, white -- a Gnomish engineer again
			SkillChange()
			itemLoaded[MADE + 1] = true
			loadCallbacks[MADE + 1](MADE + 1, true)
			ProfessionRead()
			-- The Goblin side first: reading a Gnomish recipe would itself show the pick.
			local goblin = a.GetRecipeLock(1)
			local gnomish = a.GetRecipeLock(3)
			assert(goblin == "Requires Goblin Engineer" and gnomish == false,
				("Goblin %s, Gnomish %s"):format(tostring(goblin), tostring(gnomish)))
		end)
		-- Fails if a dropped specialization keeps its pick: every specialization's recipes locked, though none is picked.
		it("a specialization dropped at a skill change leaves no recipe locked", function()
			requirements[1][1][2], requirements[3][1][2] = red, red -- neither line is met
			SkillChange()
			local after = { a.GetRecipeLock(1), a.GetRecipeLock(3), a.GetRecipeLock(4) }
			ProfessionRead()
			local reread = { a.GetRecipeLock(1), a.GetRecipeLock(3), a.GetRecipeLock(4) }
			requirements[3][1][2] = white -- the specs below read a Gnomish engineer
			for index, lock in ipairs({ after[1], after[2], after[3], reread[1], reread[2], reread[3] }) do
				assert(lock == false, ("lock %d is %s"):format(index, tostring(lock)))
			end
		end)
		-- Before a specialization is picked every such line is unmet, and nothing locks.
		it("no lock before a specialization is picked", function()
			local a3 = boot(nil)
			requirements[3][1][2] = red
			for id = 1, 5 do a3.ReadSpecialization(id) end
			assert(a3.GetRecipeLock(1) == false and a3.GetRecipeLock(3) == false
				and a3.GetRecipeLock(4) == false, "no lock before a specialization is picked")
			requirements[3][1][2] = white
		end)
		-- A later session: recipes known to need no specialization are not looked up again.
		it("kept facts spare the lookups", function()
			local kept = db.recipeFacts
			local a2 = boot(nil); a2.db.recipeFacts = kept
			itemReads = 0
			assert(a2.GetRecipeLock(2) == false and a2.GetRecipeLock(5) == false and itemReads == 0
				and a2.ReadSpecialization(3) == true and a2.GetRecipeLock(1) == "Requires Goblin Engineer" and itemReads == 2,
				"kept facts spare the lookups")
		end)
		-- Fails if a game update leaves the facts to a profession's first open, reads more than a few a frame, reads in combat,
		-- loses what is left at a logout, or reads a specialization that was not on record.
		it("facts from an older game build are read again after login, a few a frame and out of combat", function()
			local spell, frame, timer, combat = C_TooltipInfo.GetSpellByID, RunNextFrame, C_Timer, InCombatLockdown
			local asked, queue, waits, fighting = 0, {}, {}, false
			C_TooltipInfo.GetSpellByID = function() asked = asked + 1 return { lines = { { type = 0, leftText = "Recipe" } } } end
			RunNextFrame = function(fn) queue[#queue + 1] = fn end
			C_Timer = setmetatable({ After = function(_, fn) waits[#waits + 1] = fn end }, { __index = timer })
			InCombatLockdown = function() return fighting end
			local function Boot(facts)
				local addon = boot(nil)
				local own = frames
				addon.db.recipeFacts = facts
				local function Fire(event)
					for _, heard in ipairs(own) do
						if heard.events and heard.events[event] and heard.script then heard.script(heard, event) end
					end
				end
				return addon, Fire
			end
			local ok, err = pcall(function()
				local old = { build = 1, faction = {}, spec = { [2] = false } }
				for id = 1, 10 do old.faction[id] = false end
				local first, Fire = Boot(old)
				Fire("PLAYER_ENTERING_WORLD")
				assert(asked == 0 and #waits == 1, "read during the loading screen, or not queued once: " .. asked .. " " .. #waits)
				waits[1]()
				local aFrame = asked
				assert(aFrame > 0 and aFrame < 10 and #queue == 1, "read " .. aFrame .. " in one frame")
				fighting = true
				table.remove(queue, 1)()
				assert(asked == aFrame and #queue == 0, "read in combat")
				-- Logged out here, and the game updates again: the next login reads what is left and what was read, all of it.
				fighting, first.db.recipeFacts.build = false, 2
				local second
				second, Fire = Boot(first.db.recipeFacts)
				Fire("PLAYER_ENTERING_WORLD")
				waits[#waits]()
				while #queue > 0 do table.remove(queue, 1)() end
				local facts, factions, specs = second.db.recipeFacts, 0, 0
				for _ in pairs(facts.faction) do factions = factions + 1 end
				for _ in pairs(facts.spec) do specs = specs + 1 end
				assert(factions == 10 and asked == 10 + aFrame and facts.again == nil and specs == 1 and facts.spec[2] == false,
					("%d factions of 10 in %d reads, %d specializations"):format(factions, asked, specs))
			end)
			C_TooltipInfo.GetSpellByID, RunNextFrame, C_Timer, InCombatLockdown = spell, frame, timer, combat
			assert(ok, err)
		end)
		-- Also fails if a recipe with no source gets a mark.
		it("a locked recipe gets the lock mark first, left of the source marks", function()
			local marks = {}
			local n = a.GetMarks({ lockReason = "x", sourceTypes = { vendor = true } }, marks)
			assert(n == 2 and marks[1] == "locked" and marks[2] == "vendor",
				"a locked recipe gets the lock mark first, left of the source marks")
			assert(a.GetMarks({}, marks) == 0, "a recipe with no source gets the mark " .. tostring(marks[1]))
		end)
	end)

	-- 5. Sharing (docs/data.md, "Sharing"): two copies of the addon and the texts between them.
	local b, s
	-- Fails if a find loses its finder's facts, or keeps which character found it.
	if WORKING then it("what is gathered of a find says its finder, never which character", function()
		local kept
		for _, o in ipairs(a.db.found.items[1000]) do
			if a.GetGathered(o, 1000).finderClass then kept = a.GetGathered(o, 1000) end
		end
		assert(kept and kept.by == nil, "the find keeps no character")
		assert(kept.finderClass == 1 and kept.finderRace == 7 and kept.finderLevel == 1, "the find says its finder's class, race and level")
	end) end
	-- Fails if the account's saved table, the file a player sends, holds a character's GUID anywhere.
	it("the saved table holds no character ID", function()
		local function clean(value)
			if type(value) == "table" then
				for key, inner in pairs(value) do
					if not (clean(key) and clean(inner)) then return false end
				end
				return true
			end
			return not tostring(value):find("Player%-%d")
		end
		assert(clean(a.db), "the saved table holds no character ID")
	end)
	-- Fails if a kind of source does not arrive as it was found: its place, the NPC's side and the skill; if a quest known only
	-- by its finisher arrives as given by that NPC or on that NPC's map; if a find says more than its text here (who found it,
	-- when, on what build, for what price); or if a player with the same find lists it twice.
	it("every kind of source arrives as it was found, and says nothing else", function()
		local NPC, SPOT = { name = "Someone", faction = "Horde", positions = { [1429] = { x = 0.605, y = 0.038, seen = 500 } } }, "13p.czbf"
		local cases = {
			{ kind = "trainer", id = 7003, npc = NPC, own = { npc = 9003, skill = 75 }, text = "t6y3." .. SPOT .. ".h:5ej.23", pinned = true },
			{ kind = "trainer, no skill named", id = 7004, npc = NPC, own = { kind = "trainer", npc = 9004, skill = 0 }, text = "t6y4." .. SPOT .. ".h:5ek",
				theirs = { kind = "trainer", npc = 9004 }, pinned = true },
			{ kind = "vendor", id = 1001, npc = NPC, own = { npc = 9005 }, text = "v6y5." .. SPOT .. ".h:rt", pinned = true },
			{ kind = "vendor nothing was read of", id = 1002, npc = { positions = {} }, own = { kind = "vendor", npc = 9006 }, text = "v6y6...A:ru", faction = "Alliance" },
			{ kind = "quest, its giver known", id = 1003, npc = NPC, own = { kind = "quest", quest = 77, npc = 9007, map = 1429 },
				text = "q25." .. SPOT .. ".h.6y7:rv", pinned = true },
			{ kind = "quest, its giver and finisher known", id = 1004, npc = NPC, own = { kind = "quest", quest = 78, npc = 9008, finisher = 9010, map = 1429 },
				theirs = { kind = "quest", quest = 78, npc = 9008, map = 1429 }, text = "q26." .. SPOT .. ".h.6y8:rw", pinned = true },
			{ kind = "quest, only its finisher known", id = 1005, npc = NPC, own = { kind = "quest", quest = 79, finisher = 9009 },
				text = "e27." .. SPOT .. ".h.6y9:rx", pinned = true },
			{ kind = "quest, no NPC known", id = 1006, own = { kind = "quest", quest = 80, map = 1429 }, text = "q28.13p..A:ry", faction = "Alliance" },
			{ kind = "creature drop", id = 1007, npc = { positions = { [1430] = { x = 0.5, y = 0.5, seen = 900 } } },
				own = { kind = "drop", npc = 9011, map = 1429, x = 0.605, y = 0.038, area = 40 }, text = "d6yb." .. SPOT .. ".A.14:rz",
				faction = "Alliance", pinned = true },
			{ kind = "creature drop in a dungeon", id = 1008, npc = { positions = {} }, own = { kind = "drop", npc = 9012, instance = 36 },
				text = "d6yc...A..10:s0", faction = "Alliance" },
			{ kind = "object drop", id = 1009, own = { kind = "drop", object = 106318, map = 1429, x = 0.605, y = 0.038, area = 40 },
				text = "o2a1a." .. SPOT .. ".A.14:s1", faction = "Alliance", pinned = true },
			{ kind = "container drop", id = 1010, own = { kind = "drop", container = 10456 }, text = "c82g...A:s2", faction = "Alliance" },
			{ kind = "fishing drop", id = 1011, own = { kind = "drop", fishing = 1429, map = 1429, x = 0.605, y = 0.038 }, text = "f13p..czbf.A:s3",
				faction = "Alliance", pinned = true },
			{ kind = "roll", id = 1012, own = { kind = "drop", zone = 1429, map = 1429, area = 40 }, text = "z13p...A.14:s4", faction = "Alliance" },
			{ kind = "roll in a dungeon", id = 1013, own = { kind = "drop", instance = 36 }, text = "i10...A:s5", faction = "Alliance" },
		}
		local wrong = {}
		for _, case in ipairs(cases) do
			local mine, theirs, which = boot(nil), boot(nil), case.id > 7000 and "recipes" or "items"
			local own = Copy(case.own)
			own.kind = own.kind or case.kind
			local want = Copy(case.theirs or own)
			want.faction = case.faction
			if case.npc then mine.db.npcs[own.npc or own.finisher] = Copy(case.npc) end
			for field, value in pairs({ faction = "Alliance", seen = 500, build = 71346, interface = 16001, version = "v1", cost = 9, price = 8,
				limited = true, count = 3, finderClass = 11 }) do -- as a save kept them before schema 32
				own[field] = value
			end
			mine.db.found[which][case.id] = { own }
			mine.MarkFind(own, which == "recipes" and "recipe" or "item", case.id)
			local text, changed = Give(mine, theirs)
			local got = theirs.db.shared[which][case.id]
			local problem = text ~= case.text and "sent as " .. text or not changed and "the list did not change"
				or Differs(got, { want }) or theirs.SourceNPC(got[1]) ~= mine.SourceNPC(own) and "another NPC speaks for it"
			if not problem then
				local mapID, x, y = theirs.SourcePosition(got[1])
				if case.pinned and not (mapID == 1429 and x == 0.605 and y == 0.038) then problem = ("pinned at %s, %s, %s"):format(tostring(mapID), tostring(x), tostring(y)) end
				if own.kind == "drop" and own.npc and next(theirs.db.npcs[own.npc].positions) then problem = "the creature was placed" end
				theirs.db.found[which][case.id] = { own }
				theirs.PlayerFaction = function() return "Horde" end -- on whose list the Horde's NPCs stand
				theirs.db.recipeItems[1] = { case.id }
				if #(theirs.GetSources({ recipeID = which == "recipes" and case.id or 1 }) or {}) ~= 1 then problem = "listed twice beside the player's own" end
			end
			if problem then wrong[#wrong + 1] = case.kind .. ": " .. problem end
		end
		assert(#wrong == 0, table.concat(wrong, "; "))
	end)
	-- Fails if the finds recorded in play so far do not reach a friend, or if a name crosses between players: each client reads
	-- its own, in its own language.
	it("finds made in play reach a friend, without the finder's names", function()
		b = boot(nil)
		local _, changed = Give(a, b)
		s = b.db.shared.items[1000]
		local kinds = {}
		for _, o in ipairs(s or {}) do kinds[o.npc and "npc" or o.object and "object" or o.container and "container" or o.fishing and "fishing"] = o end
		assert(changed and kinds.npc and kinds.object and kinds.container and kinds.fishing, "a drop kind did not arrive")
		assert(db.objects[106318].name == "Battered Chest" and b.SourceInfo(kinds.object) == nil and b.db.npcs[732].name == nil, "a name was sent")
		assert(db.npcs[4784].faction == "Alliance" and b.db.npcs[4784].faction == "Alliance", "the quest giver's side was not read or did not arrive")
	end)

	-- Fails if a text heard again redraws the list or is taken for another find, or if one that only fills or corrects a detail
	-- loses what was known, does not count as a change, or mixes two spots into one nobody stood at.
	it("a repeated text changes nothing, and a later one fills and corrects without losing detail", function()
		local c, redraws = boot(nil), 0
		c.FindsChanged = function() redraws = redraws + 1 end
		local trainer = "t6y1.13p.czbf.a:5eh"
		assert(Hear(c, trainer .. ".23") and redraws == 1, "a new find did not redraw once")
		local held = Copy(c.db.shared)
		c.touched.recipes[7001] = nil
		assert(not Hear(c, trainer .. ".23") and redraws == 1 and not c.touched.recipes[7001] and not Differs(c.db.shared, held), "a repeated text changed the list")
		assert(not Hear(c, "t6y1:5eh", "other") and not Differs(c.db.shared, held), "a text with less in it lost what was known")
		assert(Hear(c, trainer .. ".28") and redraws == 2 and c.touched.recipes[7001] and c.db.shared.recipes[7001][1].skill == 80, "a new skill was not taken")
		assert(Hear(c, "t6y1.13p.5k.a:5eh.28") and redraws == 3 and c.db.npcs[9001].positions[1429].y == 0.2, "a moved trainer did not redraw")
		Hear(c, "e27.13p.czbf.h.6y9:rx")
		assert(Hear(c, "q27.13q.czbf.h.6y7:rx") and Hear(c, "e27.13p.czbf.h.6y9:rx") == false, "a quest's giver was not taken, or taken back")
		local errand = c.db.shared.items[1005]
		local where = Differs(errand, { { kind = "quest", quest = 79, npc = 9007, finisher = 9009, map = 1430 } })
		assert(not where, "the joined quest differs at " .. tostring(where))
		Hear(c, "d25.13p.5k:rs"); Hear(c, "d25.13p.4ah4:rs")
		local drop = c.db.shared.items[1000]
		assert(#drop == 1 and drop[1].x == 0.2 and drop[1].y == 0, ("the drop is at %s, %s"):format(tostring(drop[1].x), tostring(drop[1].y)))
	end)


	-- Fails if what a peer said of an NPC's place or faction goes out again as this account's own find, or the account's own
	-- reading, even an older one, does not take over.
	it("a find of our own never sends a peer's position or faction", function()
		local c = boot(nil)
		assert(Hear(c, "v4mp.13p.5dhu.h:rs"), "the peer's text was not taken")
		local kept = c.db.npcs[6001].positions[1429]
		assert(kept.x == 0.25 and kept.y == 0.52 and c.db.npcs[6001].faction == "Horde", ("the peer's word shows as %s, %s"):format(kept.x, kept.y))
		local own = { kind = "vendor", npc = 6001, seen = 400 }
		c.db.found.items[1000] = { own }
		assert(c.FindText(own, 1000) == "v4mp:rs", "a peer's word was sent as ours: " .. c.FindText(own, 1000))
		c.NoteNPC(c.db.npcs, 6001, nil, 1429, 0.605, 0.038, own.seen)
		c.NoteNPCFaction(6001, "Horde")
		assert(c.FindText(own, 1000) == "v4mp.13p.czbf.h:rs", "our own reading was not sent: " .. c.FindText(own, 1000))
		Hear(c, "v4mp.13p.5dhu.a:rs")
		assert(c.db.npcs[6001].positions[1429].x == 0.605 and c.db.npcs[6001].faction == "Horde", "a peer's word replaced our own reading")
	end)

	-- Fails if friends' finds or what only they told is saved beside their texts; if the next login makes another list of the
	-- texts, draws it once a slice of them, or says or counts them as news; or if logging out costs the player an NPC of an own
	-- find, met before or after a friend told of it.
	it("logging out saves friends' finds only as their texts, and the next login makes the same list once", function()
		local run, time = boot(nil), now
		run.db.npcs[10], run.db.found.items[1100] = { positions = {} }, { { kind = "drop", npc = 10, instance = 36, seen = now } }
		Hear(run, "da.....10:uk;vb.13p.czbf.h:ul", "one")
		Hear(run, "vb.13p.czbf.h:ul;vc.13p.czbf.h:um;t6y1.13p.czbf.a:5eh.23", "one")
		run.NoteVisit({ npcID = 12, name = "Met Since", mapID = 1430, x = 0.3, y = 0.4, seen = now })
		run.db.found.items[1102] = { { kind = "vendor", npc = 12, faction = "Alliance", seen = now } }
		for index = 1, 50 do Hear(run, TextOf("v", 5000 + index, 1200, "13p.czbf.a"), "one") end
		now = now + 5
		Hear(run, "t6y1.13q.5dhu.a:5eh.28;e27.13p.czbf.h.6y9:rx", "other")
		local shared, waiting = Copy(run.db.shared), Copy(run.db.pendingItems)
		local after, saved = relog(run)
		now = time
		assert(saved.shared == nil and saved.npcs[11] == nil and saved.npcs[5001] == nil, "what only friends told was saved")
		assert(not Differs(saved.npcs[10], { positions = {} }), "an own find's NPC with nothing read was lost")
		local met = saved.npcs[12]
		assert(met and met.name == "Met Since" and met.positions[1430].x == 0.3 and not met.positions[1429] and not met.faction, "the NPC met since was changed")
		local where = Differs(after.db.shared, shared) or Differs(after.db.pendingItems, waiting)
		assert(not where, "the next login differs at " .. tostring(where))
		for _, id in ipairs({ 1101, 1200, 1005 }) do
			local mapID, x = after.SourcePosition(after.db.shared.items[id][1])
			assert(mapID == 1429 and x == 0.605, ("item %d is pinned at %s, %s"):format(id, tostring(mapID), tostring(x)))
		end
		assert(after.redraws == 1 and after.share:News() == 0, ("drawn %d times"):format(after.redraws))
	end)
	-- Fails if the file a player sends loses a field of an own find, what a working build gathered of it or the place of a quest
	-- known only by its finisher, or holds a friend's find; or if a player's build has more to say than the find.
	it("an export holds every own find whole, and no friend's", function()
		local run, sent = boot(nil), nil
		run.db.npcs[9009] = { faction = "Horde", positions = { [1429] = { x = 0.605, y = 0.038, seen = 500 } } }
		run.db.found.items[1005] = { { kind = "quest", quest = 79, finisher = 9009, faction = "Horde", seen = 500, rev = 3 } }
		run.db.found.recipes[7003] = { { kind = "trainer", npc = 9003, skill = 75, seen = 400, rev = 1 } }
		run.db.found.items[1010] = { { kind = "drop", container = 10456, seen = 600, rev = 2 } }
		local gathered = { [1005] = { build = 71346, version = "v1", choice = true, finderClass = 11, finderRace = 4, finderLevel = 60 },
			[7003] = { cost = 9 }, [1010] = { count = 2 } }
		if WORKING then run.GetGathered = function(_, id) return gathered[id] end end
		Hear(run, "v5:rs")
		C_EncodingUtil = { SerializeJSON = function(value) sent = value return "" end }
		run.toolkit.ShowText = function() end
		run.ExportFinds()
		C_EncodingUtil = nil
		local where = Differs(sent, { format = "RecipeVacuum", version = 3, exportBuild = 71037, locale = "enUS", observations = {
			{ k = "trainer", r = 7003, n = 9003, sk = 75, c = WORKING and 9 or nil, s = 400 },
			{ k = "drop", i = 1010, ci = 10456, s = 600, cn = WORKING and 2 or nil },
			{ k = "quest", i = 1005, q = 79, fn = 9009, nf = "Horde", m = 1429, x = 0.605, y = 0.038, f = "Horde", s = 500, b = WORKING and 71346 or nil,
				v = WORKING and "v1" or nil, ch = WORKING or nil, wc = WORKING and 11 or nil, wr = WORKING and 4 or nil, wl = WORKING and 60 or nil } } })
		assert(not where, tostring(where))
	end)
	-- A name is the client's own reading: the source shows as an unnamed one does until the client's own, asked for by ID,
	-- arrives. Objects have no such lookup.
	it("a name is shown only when this client read it in its language", function()
		local cases = {
			{ case = "never read here", id = 5003 },
			{ case = "looked up", id = 5004, answer = "Defias Watcher", shown = "Defias Watcher" },
			{ case = "read here", id = 5006, own = "Murloc Lurker", answer = "Looked up", shown = "Murloc Lurker" },
			{ case = "read here in another language, looked up", id = 5007, own = "Murloc-Lauerer", locale = "deDE",
				answer = "Murloc Lurker", shown = "Murloc Lurker" },
			{ case = "an object", id = 5009, object = true },
		}
		local c, answers = boot(nil), {}
		C_TooltipInfo.GetHyperlink = function(link)
			local text = answers[tonumber(link:match("%-(%d+)%-0000000000$"))]
			return text and { lines = { { leftText = text } } }
		end
		local asked, answer = 0, C_TooltipInfo.GetHyperlink
		C_TooltipInfo.GetHyperlink = function(link) asked = asked + 1; return answer(link) end
		for _, case in ipairs(cases) do
			answers[case.id] = case.answer
			if case.own then
				c.NoteNPC(c.db.npcs, case.id, case.own)
				c.db.npcs[case.id].locale = case.locale or c.db.npcs[case.id].locale
			end
			Hear(c, TextOf(case.object and "o" or "d", case.id, 1000, "13p"))
		end
		-- Nothing is asked for as the texts are read: a friend's whole list would be hundreds of asks. A source is asked
		-- for when a player is shown it, so each is shown once, then read.
		local function Shown(case)
			for _, observation in ipairs(c.db.shared.items[1000]) do
				if (observation.object or observation.npc) == case.id then return c.SourceInfo(observation), true end
			end
		end
		assert(asked == 0, "reading the texts asked for " .. asked .. " names")
		for _, case in ipairs(cases) do Shown(case) end
		C_TooltipInfo.GetHyperlink = function() end
		for _, case in ipairs(cases) do
			local shown, found = Shown(case)
			assert(found and shown == case.shown, case.case .. ": shown " .. tostring(shown))
		end
	end)

	-- 2b. Drop places and scope. Fails if a drop loses its subzone, dungeon, own spot or count; if the same
	-- creature in another subzone merges into one sighting; or if the scope labels or Show Map rules
	-- stop following the thresholds (one creature; 2 creatures in one zone; 3 zones).
	describe("drop places and scope", function()
		local d, lf, firstNumber, seen, kill
		it("a repeat drop counts without being sent again", function()
			d = boot(nil)
			d.options.selfFound = true -- the option's default, which the stubbed settings page does not set
			for _, f in ipairs(frames) do if f.events.LOOT_READY then lf = f end end
			kill = function(guid, area, instance)
				place.area, place.instance = area, instance
				target.target = guid
				loot = { { type = 1, link = "item:2000", sources = { guid, 1 } } }
				lf.script(lf, "LOOT_READY"); lf.script(lf, "LOOT_CLOSED")
			end
			kill("Creature-0-1-0-1-900-A", 41)
			firstNumber = d.db.exchange.last
			kill("Creature-0-1-0-1-900-A", 41)
			-- Fails if each repeat kill is sent again: friends would save one more text a kill.
			assert(d.db.exchange.last == firstNumber, "a repeat drop counts without being sent again")
		end)
		it("a drop keeps its subzone, its own spot and a count", function()
			seen = d.db.found.items[2000]
			assert(seen and #seen == 1 and seen[1].area == 41 and seen[1].map == 1429
				and seen[1].x == 0.5 and (not WORKING or d.GetGathered(seen[1], 2000).count == 2), "a drop keeps its subzone, its own spot and a count")
		end)
		-- Fails if a body without the recipe is not counted, one opened twice is counted twice, or the window that first showed the
		-- creature drops it is counted: a rate from that one would read too high.
		if WORKING then it("bodies of a creature known to drop a recipe are counted, with and without it", function()
			local run, looter = boot(nil), nil
			run.options.selfFound = true
			for _, f in ipairs(frames) do if f.events.LOOT_READY then looter = f end end
			local function open(guid, link)
				loot = { { type = 1, link = link, sources = { guid, 1 } } }
				looter.script(looter, "LOOT_READY"); looter.script(looter, "LOOT_CLOSED")
			end
			open("Creature-0-1-0-1-905-B", "item:2000") -- the session's first window
			open("Creature-0-1-0-1-906-A", "item:2000")
			assert(run.db.devFinds.looted == nil, "counted before the creature was known")
			open("Creature-0-1-0-1-905-B", "item:5")
			open("Creature-0-1-0-1-905-C", "item:5")
			open("Creature-0-1-0-1-905-C", "item:5")
			open("Creature-0-1-0-1-905-D", "item:2000")
			local looted = run.db.devFinds.looted[905]
			assert(looted.bodies == 2 and looted.held[2000] == 1, ("%s bodies, %s held it"):format(tostring(looted.bodies), tostring(looted.held and looted.held[2000])))
		end) end
		it("the same creature in another subzone is a separate sighting", function()
			kill("Creature-0-1-0-1-900-A", 42)
			assert(#d.db.found.items[2000] == 2, "the same creature in another subzone is a separate sighting")
		end)
		it("one creature in two subzones is its name in their zone", function()
			local scope = d.DropScope(d.db.found.items[2000])
			assert(scope.label ~= "Several" and scope.place == "Map1429",
				"one creature in two subzones is its name in their zone")
		end)
		it("two creatures in one zone are Several", function()
			kill("Creature-0-1-0-1-901-B", 41)
			local scope = d.DropScope(d.db.found.items[2000])
			assert(scope.label == "Several" and scope.place == "Map1429", "two creatures in one zone are Several")
		end)
		it("a dungeon drop keeps the dungeon, not the subzone", function()
			kill("Creature-0-1-0-1-902-C", nil, 36)
			assert(d.db.found.items[2000][4].instance == 36 and d.db.found.items[2000][4].area == nil,
				"a dungeon drop keeps the dungeon, not the subzone")
		end)
		-- Deadmines, build 71139: the corpse's name and the encounter's bosses were hidden, the fight's own name readable. A fight
		-- can name a group of creatures, so its name is held for the creature, saved and never shown inside.
		-- Fails if the fight's name shows inside, is not kept for later, or is taken from a groupmate's loot.
		it("a recipe looted from a boss whose name is hidden holds the fight's name unshown, in either event order", function()
			local secret, readable = {}, issecretvalue
			issecretvalue = function(value) return value == secret end
			-- The loot event comes for every looter in the group: a groupmate's must not hold a name for the player's creature.
			local bosses = { { order = "drop first", creature = 910, item = 2110, encounter = 20, looter = "Me" },
				{ order = "loot event first", creature = 911, item = 2111, encounter = 21, looter = "Me-Realm" },
				{ order = "a groupmate's loot event", creature = 912, item = 2112, encounter = 22, looter = "Other", unnamed = true },
				{ order = "a hidden looter", creature = 913, item = 2113, encounter = 23, looter = secret, unnamed = true } }
			target.playername = "Me"
			for _, row in ipairs(bosses) do
				lf.script(lf, "ENCOUNTER_END", row.encounter, "Boss " .. row.creature, 1, 5, 1, secret)
				target.target, place.instance = secret, 36
				loot = { { type = 1, link = "item:" .. row.item, sources = { "Creature-0-1-0-1-" .. row.creature .. "-E", 1 } } }
				local first = row.order ~= "drop first"
				if first then lf.script(lf, "ENCOUNTER_LOOT_RECEIVED", row.encounter, row.item, "item:" .. row.item, 1, row.looter) end
				lf.script(lf, "LOOT_READY"); lf.script(lf, "LOOT_CLOSED")
				if not first then lf.script(lf, "ENCOUNTER_LOOT_RECEIVED", row.encounter, row.item, "item:" .. row.item, 1, row.looter) end
			end
			for _, row in ipairs(bosses) do
				local npc = d.db.npcs[row.creature]
				assert(d.NPCName(row.creature) == nil and npc.name == (not row.unnamed and "Boss " .. row.creature or nil)
					and d.NameStanding(npc) == (row.unnamed and "none" or "held"), row.order)
			end
			issecretvalue, target.target, place.instance = readable, nil, nil
			target.playername = nil
		end)
		-- A trash creature has no encounter: its name is asked for by ID once the player is out of the dungeon, at once and
		-- then after gaps that double from a second, eight asks in about two minutes. The clock and the one timer are faked.
		-- Fails if the asks keep another schedule, stop before an answer that comes late, or go on after the window.
		local timers, answersBy, asked, realTimer = {}, {}, {}, nil
		local function advance(seconds)
			local stop = clock + seconds
			while true do
				local due
				for _, timer in ipairs(timers) do
					if not (timer.cancelled or timer.fired) and timer.at <= stop and (not due or timer.at < due.at) then due = timer end
				end
				if not due then break end
				clock, due.fired = math.max(clock, due.at), true
				due.fn(due)
			end
			clock = stop
		end
		local function lootInside(creature)
			target.target, place.instance = nil, 36
			loot = { { type = 1, link = "item:2120", sources = { "Creature-0-1-0-1-" .. creature .. "-F", 1 } } }
			lf.script(lf, "LOOT_READY"); lf.script(lf, "LOOT_CLOSED")
		end
		local function leave()
			target.target, place.instance = nil, nil
			lf.script(lf, "PLAYER_ENTERING_WORLD")
		end
		-- The one timer, and the client's answers by creature: answersBy[id][n] is the nth ask's, or answersBy[id].rest.
		local function fakeLookups()
			realTimer = realTimer or C_Timer.NewTimer
			C_Timer.NewTimer = function(seconds, fn)
				local timer = { at = clock + seconds, fn = fn }
				function timer:Cancel() self.cancelled = true end
				timers[#timers + 1] = timer
				return timer
			end
			C_TooltipInfo.GetHyperlink = function(link)
				local id = tonumber(link:match("^unit:Creature%-0%-0%-0%-0%-(%d+)%-"))
				asked[id] = asked[id] or {}
				table.insert(asked[id], clock)
				local answers = answersBy[id]
				local answer = answers and (answers[#asked[id]] or answers.rest)
				if not answer then return nil end
				return { lines = { { leftText = answer } } }
			end
		end
		it("an unnamed dungeon creature is asked by ID outside at 1, 2, 4 ... seconds, named on a late ask, then left", function()
			local secret, readable = {}, issecretvalue
			issecretvalue = function(value) return value == secret end
			fakeLookups()
			local start
			local creatures = {
				{ case = "readable", creature = 920, answers = { "Defias Lookout" }, name = "Defias Lookout", asks = 1 },
				{ case = "empty, then readable", creature = 921, answers = { "", "Defias Miner" }, name = "Defias Miner", asks = 2 },
				{ case = "no data, then readable", creature = 922, answers = { false, "Goblin Engineer" }, name = "Goblin Engineer", asks = 2 },
				{ case = "the client's wait text, then readable", creature = 929, answers = { "Retrieving data", "Defias Taskmaster" }, name = "Defias Taskmaster", asks = 2 },
				{ case = "readable on the last ask", creature = 930, answers = { "", "", "", "", "", "", "", "Defias Overseer" }, name = "Defias Overseer", asks = 8 },
				{ case = "hidden throughout", creature = 923, answers = { rest = secret }, asks = 8 },
				{ case = "empty throughout", creature = 924, answers = { rest = "" }, asks = 8 },
				{ case = "unknown throughout", creature = 925, answers = { rest = "Unknown" }, asks = 8 },
				{ case = "the client's wait text throughout", creature = 928, answers = { rest = "Retrieving item information" }, asks = 8 },
			}
			for _, row in ipairs(creatures) do
				answersBy[row.creature] = row.answers
				lootInside(row.creature)
			end
			lf.script(lf, "PLAYER_ENTERING_WORLD")
			assert(next(asked) == nil, "nothing is asked inside the dungeon")
			start = clock
			leave()
			advance(1000)
			issecretvalue = readable
			local gaps = { 0, 1, 3, 7, 15, 31, 63, 127 } -- seconds from the first ask
			for _, row in ipairs(creatures) do
				local times = asked[row.creature] or {}
				local onTime = #times == row.asks
				for index, at in ipairs(times) do onTime = onTime and at - start == gaps[index] end
				assert(d.db.npcs[row.creature].name == row.name and onTime,
					("%s: named %s, asked at %s"):format(row.case, tostring(d.db.npcs[row.creature].name), table.concat(times, ",")))
			end
		end)
		-- Fails if a row the player looks at after its window never fills in, or if each draw asks the client again.
		it("a creature shown after its window is asked once more, not again within 30 seconds", function()
			local earlier = #asked[924]
			d.NPCName(924)
			local once = #asked[924]
			advance(10); d.NPCName(924)
			local within = #asked[924]
			answersBy[924] = { rest = "Defias Henchman" }
			advance(25); d.NPCName(924)
			assert(once == earlier + 1 and within == once and #asked[924] == once + 1 and d.NPCName(924) == "Defias Henchman",
				("asked %d, %d, %d, %d times; named %s"):format(earlier, once, within, #asked[924], tostring(d.NPCName(924))))
		end)
		-- Fails if time spent in a dungeon, or in combat, uses up a creature's window, which would leave it unnamed on the way out.
		it("entering an instance pauses a creature's asks without spending its window", function()
			answersBy[931] = { "", "", "", "Defias Strip Miner" }
			lootInside(931); leave()
			advance(1)
			local outside = #asked[931]
			place.instance = 36
			lf.script(lf, "PLAYER_ENTERING_WORLD")
			advance(600)
			local inside = #asked[931]
			leave()
			advance(4)
			assert(outside == 2 and inside == 2 and #asked[931] == 4 and asked[931][3] == clock - 4
				and d.db.npcs[931].name == "Defias Strip Miner", ("asked %d, %d, %d"):format(outside, inside, #asked[931]))
		end)
		-- The link is made up, so the client may refuse it: that is one quiet failure, then no more asks. Last of the
		-- lookup specs: the refusal ends lookups for the session.
		it("a refused link fails quietly, once, and ends the session's asks", function()
			local refused = 0
			C_TooltipInfo.GetHyperlink = function() refused = refused + 1; error("bad link") end
			for creature = 926, 927 do lootInside(creature) end
			local quiet, problem = pcall(function() leave(); advance(200) end)
			C_TooltipInfo.GetHyperlink = function() end
			assert(quiet and refused == 1 and d.db.npcs[926].name == nil and d.db.npcs[927].name == nil,
				("a refused link fails quietly, once (%s, %d asks)"):format(tostring(problem), refused))
		end)
		-- A boss's fight name, held inside (above), against what the lookups outside find. Each instance here is its own boot.
		local function bootRun(saved)
			local ns = boot(saved)
			ns.options.selfFound = true
			local frame
			for _, f in ipairs(frames) do if f.events.LOOT_READY then frame = f end end
			return ns, function(...) frame.script(frame, ...) end
		end
		local function killBoss(event, creature, secret)
			event("ENCOUNTER_END", creature, "Fight " .. creature, 1, 5, 1, secret)
			target.target, place.instance, target.playername = secret, 36, "Me"
			loot = { { type = 1, link = "item:2130", sources = { "Creature-0-1-0-1-" .. creature .. "-G", 1 } } }
			event("LOOT_READY"); event("LOOT_CLOSED")
			event("ENCOUNTER_LOOT_RECEIVED", creature, 2130, "item:2130", 1, "Me")
		end
		-- Fails if the fight's name outlives the creature's own, never shows when no name comes, shows in another
		-- language, or keeps showing once a later lookup names the creature.
		it("a boss's held fight name gives way to its own name outside, and shows only when the lookups find none", function()
			local secret, readable, realLocale = {}, issecretvalue, GetLocale
			issecretvalue = function(value) return value == secret end
			fakeLookups()
			local run, event = bootRun()
			local bosses = {
				{ case = "named by lookup outside", creature = 940, answers = { "", "Sneed's Shredder" }, shown = "Sneed's Shredder" },
				{ case = "no name through the window", creature = 941, answers = { rest = "" }, shown = "Fight 941" },
				{ case = "held in another language", creature = 942, answers = { rest = "" }, locale = "deDE" },
			}
			for _, row in ipairs(bosses) do
				answersBy[row.creature] = row.answers
				GetLocale = row.locale and function() return row.locale end or realLocale
				killBoss(event, row.creature, secret)
			end
			GetLocale, target.playername = realLocale, nil
			local inside = run.NPCName(940) or run.NPCName(941)
			target.target, place.instance = nil, nil
			event("PLAYER_ENTERING_WORLD")
			advance(200)
			for _, row in ipairs(bosses) do
				local npc = run.db.npcs[row.creature]
				assert(run.NPCName(row.creature) == row.shown and (row.case ~= "named by lookup outside" or npc.fight == nil),
					("%s: shown %s"):format(row.case, tostring(run.NPCName(row.creature))))
			end
			-- A shown fight's name is still replaced by a later answer, here the ask made when a player is shown it.
			answersBy[941] = { rest = "Defias Pirate" }
			advance(31)
			run.NPCName(941)
			issecretvalue = readable
			assert(inside == nil and run.NPCName(941) == "Defias Pirate" and run.db.npcs[941].fight == nil,
				"a later lookup replaces a shown fight's name: shown " .. tostring(run.NPCName(941)))
		end)
		-- Fails if a reload or logout inside the dungeon loses the fight's name, or it shows before the lookups outside end.
		-- A name held from an earlier session is asked for when a player is shown it, as any other.
		it("a reload inside the dungeon keeps a boss's fight name held until the lookups outside find no name", function()
			local secret, readable = {}, issecretvalue
			issecretvalue = function(value) return value == secret end
			local first, event = bootRun()
			answersBy[943] = { rest = "" }
			killBoss(event, 943, secret)
			local run
			run, event = bootRun(first.db)
			local held = run.NameStanding(run.db.npcs[943]) == "held" and run.NPCName(943) == nil
			target.target, place.instance, target.playername = nil, nil, nil
			event("PLAYER_ENTERING_WORLD")
			advance(100)
			local during = run.NPCName(943)
			advance(100)
			issecretvalue = readable
			C_TooltipInfo.GetHyperlink, C_Timer.NewTimer = function() end, realTimer
			assert(held and during == nil and run.NPCName(943) == "Fight 943", ("held %s, during %s, after %s"):format(tostring(held),
				tostring(during), tostring(run.NPCName(943))))
		end)
		-- Fails if an auctioneer is not kept with the faction the game reads, is kept with Track Personal Finds off, if an
		-- auctioneer of the player's own faction becomes an auction row, if a zone's row does not pin its lowest NPC ID
		-- whatever the order of visits, if zones are not one row each in place order, or if no visit loses the placeless row.
		-- Also fails if the tooltip's one line is not "Auction House", no colon, with Neutral on the right, if a town is a
		-- source line, if the other faction's own house is a town, or if Map Pin's places are not the towns in order.
		it("an auctioneer of no faction of the player's is kept, and its zone's lowest ID is the auction row's pin", function()
			local run = bootRun()
			local visit
			for _, f in ipairs(frames) do if f.events.AUCTION_HOUSE_SHOW then visit = f end end
			local saved = { faction = UnitFactionGroup, best = C_Map.GetBestMapForUnit, spot = C_Map.GetPlayerMapPosition,
				markup = CreateAtlasMarkup, pin = C_Map.CanSetUserWaypointOnMap, info = C_PlayerInfo, other = run.OtherFactionOnly }
			local npcFaction, zone, spot
			UnitFactionGroup = function(unit) if unit == "npc" then return npcFaction end return "Alliance", "Alliance" end
			C_Map.GetBestMapForUnit = function() return zone end
			C_Map.GetPlayerMapPosition = function() return { GetXY = function() return spot, 0.25 end } end
			CreateAtlasMarkup = function(atlas) return "<" .. tostring(atlas) .. ">" end
			C_Map.CanSetUserWaypointOnMap = function() return true end
			C_PlayerInfo = { IsSelfFoundActive = function() return false end }
			run.OtherFactionOnly = function() return true end
			run.db.npcs[4577] = { positions = {}, faction = "Horde" }
			place.area = 35
			local function open(npcID, faction, mapID, x)
				npcFaction, zone, spot = faction, mapID, x
				target.npc = "Creature-0-1-0-1-" .. npcID .. "-A"
				visit.script(visit, "AUCTION_HOUSE_SHOW")
				target.npc = nil
			end
			local ok, err = pcall(function()
				open(8720, nil, 1434, 0.3)
				open(8719, "Neutral", 1434, 0.2)
				open(8670, "Alliance", 1434, 0.1)
				open(3410, "Horde", 1454, 0.9)
				place.area = nil
				open(9856, nil, 1446, 0.6)
				local kept = run.db.auctioneers
				assert(kept[8720].faction == false and kept[8719].faction == "Neutral" and kept[8670].faction == "Alliance"
					and kept[8720].area == 35, "the game's faction reading or the area is not kept")
				run.options.selfFound = false
				open(9999, nil, 1434, 0.4)
				assert(kept[9999] == nil, "an auctioneer is kept with Track Personal Finds off")
				run.options.selfFound = true
				local auctionRows = run.AuctionRows({ { npc = 4577 } })
				local neutral = "Auction House"
				assert(auctionRows[1].label == neutral and auctionRows[1].place == FACTION_NEUTRAL and auctionRows[1].target == nil
					and not auctionRows[1].pinOnly, "the first row is not the Neutral line: " .. tostring(auctionRows[1].label))
				local shown = {}
				for index = 2, #auctionRows do
					local row = auctionRows[index]
					shown[#shown + 1] = ("%s@%s"):format(tostring(row.place), tostring(row.target and row.target.x))
					assert(row.pinOnly and row.label == "Auction House" and row.target.place == row.place,
						"a town is not a pin-only place: " .. row.label)
				end
				assert(table.concat(shown, ",") == "Area35@0.2,Map1446@0.6", "towns: " .. table.concat(shown, ","))
				local lines = {}
				local saveLine = GameTooltip_AddColoredDoubleLine
				GameTooltip_AddColoredDoubleLine = function(_, left, right) lines[#lines + 1] = left .. "|" .. right end
				local tipOk, tipErr = pcall(run.AddSourceLines, GameTooltip, { recipeID = 1, name = "x" }, true)
				GameTooltip_AddColoredDoubleLine = saveLine
				assert(tipOk, tipErr)
				assert(#lines == 1 and lines[1] == neutral .. "|" .. FACTION_NEUTRAL,
					"the tooltip is not one Neutral line: " .. table.concat(lines, " / "))
				for npcID in pairs(kept) do kept[npcID] = nil end
				auctionRows = run.AuctionRows({ { npc = 4577 } })
				assert(#auctionRows == 1 and auctionRows[1].label == neutral and auctionRows[1].target == nil,
					"no visit loses the Neutral line")
			end)
			UnitFactionGroup, C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition = saved.faction, saved.best, saved.spot
			CreateAtlasMarkup, C_Map.CanSetUserWaypointOnMap, C_PlayerInfo, run.OtherFactionOnly = saved.markup, saved.pin, saved.info, saved.other
			place.area = nil
			assert(ok, err)
		end)
		-- Fails if a second visit to the same auctioneer logs it again, or a different auctioneer is not logged.
		it("an auctioneer is logged once per session", function()
			local run = bootRun()
			local visit
			for _, f in ipairs(frames) do if f.events.AUCTION_HOUSE_SHOW then visit = f end end
			local logged = {}
			run.heard = function(event, _, _, npcID)
				if event == "auctioneer" then logged[#logged + 1] = npcID end
			end
			local saved = { best = C_Map.GetBestMapForUnit, spot = C_Map.GetPlayerMapPosition }
			C_Map.GetBestMapForUnit = function() return 1455 end
			C_Map.GetPlayerMapPosition = function() return { GetXY = function() return 0.3, 0.25 end } end
			local ok, err = pcall(function()
				for _, npcID in ipairs({ 8671, 8671, 8720 }) do
					target.npc = "Creature-0-1-0-1-" .. npcID .. "-A"
					visit.script(visit, "AUCTION_HOUSE_SHOW")
				end
				target.npc = nil
				assert(table.concat(logged, ",") == "8671,8720", "logged: " .. table.concat(logged, ","))
			end)
			C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition = saved.best, saved.spot
			target.npc = nil
			assert(ok, err)
		end)
		-- The report a player reads after the noise.
		local function Report(message) return message and message:match("whirs and rattles%. (.-)$") end
		-- "from" a giver, "in" a place, as Blizzard's own strings say (docs/voice.md, "In and from").
		-- Fails if a line says "from" a place, or "in" a creature or NPC.
		it("a source line says from whom it came, or in which place when no giver may be shown", function()
			local run, event = bootRun()
			run.options.alertLevel = run.ALERT.SOURCES
			local visit
			for _, f in ipairs(frames) do if f.events.MERCHANT_SHOW then visit = f end end
			GetMerchantNumItems, GetMerchantItemID = function() return 1 end, function() return 2141 end
			C_MerchantFrame = { GetItemInfo = function() return { price = 100, numAvailable = -1 } end }
			local function looted(item, creature, name, instance)
				target.target, target.targetname, place.instance = name and "Creature-0-1-0-1-" .. creature .. "-H", name, instance
				loot = { { type = 1, link = "item:" .. item, sources = { "Creature-0-1-0-1-" .. creature .. "-H", 1 } } }
				event("LOOT_READY"); event("LOOT_CLOSED")
			end
			local cases = {
				{ case = "a named creature", run = function() looted(2140, 950, "Murloc Lurker") end,
					said = "Extraction complete! 1 source siphoned from Murloc Lurker!" },
				{ case = "a vendor", run = function()
					target.npc, target.npcname = "Creature-0-1-0-1-951-V", "Stephen Ryback"
					visit.script(visit, "MERCHANT_SHOW"); visit.script(visit, "MERCHANT_CLOSED")
					target.npc, target.npcname = nil, nil
				end, said = "Extraction complete! 1 source siphoned from Stephen Ryback!" },
				{ case = "an unnamed dungeon creature", run = function() looted(2142, 952, nil, 36) end,
					said = "Extraction complete! 1 source siphoned in Instance36!" },
				{ case = "an unnamed open-world creature", run = function() looted(2143, 953) end,
					said = "Extraction complete! 1 source siphoned in Map1429!" },
				{ case = "a roll", run = function() rollLinks[9] = "item:2144"; event("START_LOOT_ROLL", 9) end,
					said = "Extraction complete! 1 source siphoned in Map1429!" },
			}
			for _, row in ipairs(cases) do
				local earlier = #messages
				row.run()
				place.instance, target.target, target.targetname = nil, nil, nil
				local said = Report(messages[#messages])
				assert(#messages == earlier + 1 and said == row.said, ("%s: said %s"):format(row.case, tostring(said)))
			end
		end)
		-- Fails if the player's own first visit says a source a friend's find already put on the list (Deck, 2026-12-12), or
		-- if a source the list does not show goes unsaid.
		it("a source already listed from a friend is saved without a line", function()
			local cases = {
				{ case = "both from friends", shared = { 2150, 2151 }, level = "FRIENDS" },
				{ case = "one from friends", shared = { 2150 }, level = "FRIENDS", said = "Extraction complete! 1 source siphoned from Stephen Ryback!" },
				{ case = "another item of the recipe from friends", shared = { 2152 }, level = "FRIENDS", teaches = { [2150] = 7050, [2151] = 7051, [2152] = 7050 },
					said = "Extraction complete! 1 source siphoned from Stephen Ryback!" },
				{ case = "friends' finds hidden", shared = { 2150, 2151 }, level = "SELF", said = "Extraction complete! 2 sources siphoned from Stephen Ryback!" },
			}
			for _, row in ipairs(cases) do
				local run = bootRun()
				run.options.alertLevel, run.options.sourceLevel = run.ALERT.SOURCES, run.LEVEL[row.level]
				run.scanned = row.teaches
				run.ResetRecipeItems()
				for _, item in ipairs(row.shared) do run.db.shared.items[item] = { { kind = "vendor", npc = 951 } } end
				local visit
				for _, f in ipairs(frames) do if f.events.MERCHANT_SHOW then visit = f end end
				GetMerchantNumItems, GetMerchantItemID = function() return 2 end, function(index) return 2149 + index end
				C_MerchantFrame = { GetItemInfo = function() return { price = 100, numAvailable = -1 } end }
				target.npc, target.npcname = "Creature-0-1-0-1-951-V", "Stephen Ryback"
				local earlier = #messages
				visit.script(visit, "MERCHANT_SHOW"); visit.script(visit, "MERCHANT_CLOSED")
				target.npc, target.npcname = nil, nil
				assert(run.db.found.items[2150] and run.db.found.items[2151], row.case .. ": a find was not saved")
				local said = #messages > earlier and Report(messages[#messages]) or nil
				assert(said == row.said, ("%s: said %s"):format(row.case, tostring(said)))
			end
		end)
		-- Fails if a player-placed vendor's recipes are saved or its spot noted (Deck, 2026-12-27, "Repair Bot", npc
		-- 254695 held recipe item 21219), or if the skip hides a world vendor's find.
		it("a player-placed vendor is saved as no source", function()
			local run = bootRun()
			run.options.alertLevel = run.ALERT.SOURCES
			local visit
			for _, f in ipairs(frames) do if f.events.MERCHANT_SHOW then visit = f end end
			GetMerchantNumItems, GetMerchantItemID = function() return 1 end, function() return 21219 end
			C_MerchantFrame = { GetItemInfo = function() return { price = 100, numAvailable = -1 } end }
			target.npc, target.npcname = "Creature-0-1-0-1-254695-V", "Repair Bot"
			local earlier = #messages
			visit.script(visit, "MERCHANT_SHOW"); visit.script(visit, "MERCHANT_CLOSED")
			target.npc, target.npcname = nil, nil
			assert(run.db.found.items[21219] == nil and run.db.npcs[254695] == nil, "a player-placed vendor was saved")
			assert(#messages == earlier, "a player-placed vendor was announced")
			GetMerchantItemID = function() return 2161 end
			target.npc, target.npcname = "Creature-0-1-0-1-951-V", "Stephen Ryback"
			visit.script(visit, "MERCHANT_SHOW"); visit.script(visit, "MERCHANT_CLOSED")
			target.npc, target.npcname = nil, nil
			assert(run.db.found.items[2161] and run.db.npcs[951], "a world vendor was not saved")
		end)
		-- Fails if a class spell's book at a vendor, such as a warlock's grimoire, is taken for a recipe item, or a book that
		-- teaches a craft is not.
		it("a class spell's book is no recipe source, a craft's book is", function()
			local run = bootRun()
			run.options.alertLevel = run.ALERT.SOURCES
			local realSeed = run.seed
			run.seed = { taught = { [97101] = 701, [97102] = 702 }, learnSkill = { [702] = 50 }, tradable = {}, placed = {} } -- 97103 is not in it
			run.ResetRecipeItems()
			local visit
			for _, f in ipairs(frames) do if f.events.MERCHANT_SHOW then visit = f end end
			GetMerchantNumItems, GetMerchantItemID = function() return 4 end, function(index) return 97099 + index end
			C_MerchantFrame = { GetItemInfo = function() return { price = 100, numAvailable = -1 } end }
			target.npc, target.npcname = "Creature-0-1-0-1-951-V", "Stephen Ryback"
			local earlier = #messages
			visit.script(visit, "MERCHANT_SHOW"); visit.script(visit, "MERCHANT_CLOSED")
			target.npc, target.npcname = nil, nil
			local items, said = run.db.found.items, #messages > earlier and Report(messages[#messages]) or "nothing"
			run.seed = realSeed
			assert(items[97100] and items[97102], "a recipe item was not saved")
			assert(not items[97101] and not items[97103], "a class spell's book was saved")
			assert(said:find("2 sources siphoned", 1, true), "said " .. said)
		end)
		-- Fails if a known recipe has no green check, or one held in the bags or bank and not learned no yellow one; if an unknown recipe, a known item that is no recipe, a class book, another
		-- page's item, a Buyback item or any item with the option off has one; if an item that loads late, or a recipe learned
		-- with the window open, stays without; or if each redraw reads the tooltips again. Also if a rank book has none once the
		-- profession's cap is at or past its rank, though its tooltip says nothing, or has one below it or without the profession.
		it("a vendor's list has a check on the recipes this character knows", function()
			local run = bootRun()
			local KNOWN, NEW, LATE, OTHER, BOOK = 2160, 2161, 2162, 777, 97101
			local RANK, cap = 16083, nil -- Expert Fishing's book, on page 2, and Fishing's cap
			local goods, learned = { KNOWN, NEW, OTHER, BOOK, LATE, NEW, RANK }, { [KNOWN] = true, [LATE] = true, [OTHER] = true, [BOOK] = true }
			local loadedItems, reads, hooks, hide = { [KNOWN] = true, [NEW] = true, [OTHER] = true, [BOOK] = true, [RANK] = true }, 0, {}, nil
			local kept = { spell = C_Item.GetItemSpell, slots = GetProfessions, info = GetProfessionInfo, hook = hooksecurefunc, tip = C_TooltipInfo.GetMerchantItem, cached = C_Item.IsItemDataCachedByID, count = C_Item.GetItemCount,
				line = Enum.TooltipDataLineType.UsageRequirement, need = Enum.TooltipDataUsageRequirementType.NotAlreadyKnown, item = GetMerchantItemID }
			Enum.TooltipDataLineType.UsageRequirement, Enum.TooltipDataUsageRequirementType.NotAlreadyKnown = 43, 14
			C_Item.IsItemDataCachedByID = function(id) return loadedItems[id] == true end
			C_Item.GetItemSpell = function(id) if id == RANK then return "Expert Fishing", 19889 end return "Learning", 402265 end
			GetProfessions = function() if cap then return nil, nil, nil, 1 end end
			GetProfessionInfo = function() return "Fishing", 0, 130, cap, 0, 0, 356 end
			run.seed.rankSpell, run.seed.rankTeach = { [356] = { [2] = 7731, [3] = 7732, [4] = 18248 } }, { [19889] = 7732 }
			local held, unfilled = { [KNOWN] = 1, [OTHER] = 3, [LATE] = 1 }, false
			C_Item.GetItemCount = function(id, bank) return bank and held[id] or 0 end
			GetMerchantItemID = function(index) return goods[index] end
			C_TooltipInfo.GetMerchantItem = function(index)
				reads = reads + 1
				if unfilled then return { lines = {} } end
				return { lines = { { type = 0 }, learned[goods[index]] and { type = 43, requirementType = 14 } or { type = 43, requirementType = 5 } } }
			end
			hooksecurefunc = function(name, fn) hooks[name] = fn end
			MERCHANT_ITEMS_PER_PAGE = 5
			MerchantFrame = { page = 1, selectedTab = 1, IsVisible = function() return true end, HookScript = function(_, _, fn) hide = fn end }
			for slot = 1, 5 do _G["MerchantItem" .. slot .. "ItemButton"] = { slot = slot } end
			local checks = {}
			run.toolkit.NewMark = function(button)
				local color
				return { Icon = { SetSize = function() end, SetPoint = function() end },
					SetAtlas = function(_, atlas) color = ({ ["transmog-icon-tick-small"] = "", ["activities-icon-checkmark-small-yellow"] = "y" })[atlas] or atlas end,
					SetShown = function(_, shown) checks[button.slot] = shown and color or nil end }
			end
			run.options.markKnown = true
			load("Known.lua", run)
			local function Expect(want, event)
				hooks[event or "MerchantFrame_UpdateMerchantInfo"]()
				local slots = {}
				for slot = 1, 5 do if checks[slot] then slots[#slots + 1] = slot .. checks[slot] end end
				local got = table.concat(slots, ",")
				assert(got == want, ("%s: checks on %s, not %s"):format(event or "a draw", got, want))
			end
			local ok, err = pcall(function()
				Expect("1")
				assert(reads == 2, "read " .. reads .. " tooltips for two recipes")
				Expect("1")
				assert(reads == 2, "a redraw read the tooltips again")
				held[NEW] = 1 -- bought
				Expect("1,2y")
				held[NEW] = nil
				loadedItems[LATE] = true
				Expect("1,5", "MerchantFrame_UpdateItemQualityBorders")
				MerchantFrame.page = 2
				Expect("")
				MerchantFrame.page, learned[NEW], held[NEW] = 1, true, 1
				for _, frame in ipairs(frames) do
					if frame.events.NEW_RECIPE_LEARNED then frame.script(frame, "NEW_RECIPE_LEARNED") end
				end
				assert(checks[2] == "", "a recipe learned with the window open has no green check")
				MerchantFrame.selectedTab = 2
				Expect("", "MerchantFrame_UpdateBuybackInfo")
				MerchantFrame.selectedTab, run.options.markKnown = 1, false
				Expect("")
				run.options.markKnown, learned[NEW], held[NEW] = true, nil, nil
				hide()
				unfilled = true
				Expect("") -- a known recipe in the bags is not yellow while its tooltip is empty
				unfilled = false
				Expect("1,5") -- another visit asks again
				MerchantFrame.page = 2
				for _, row in ipairs({ { nil, "" }, { 150, "" }, { 225, "2" }, { 300, "2" } }) do
					cap = row[1]
					hide()
					Expect(row[2])
				end
				unfilled = true
				hide()
				Expect("2") -- the cap answers for a tooltip not filled yet
				unfilled = false
				cap, held[RANK] = 150, 1
				hide()
				Expect("2y")
				cap = 225
				for _, frame in ipairs(frames) do
					if frame.events.SKILL_LINES_CHANGED then frame.script(frame, "SKILL_LINES_CHANGED") end
				end
				assert(checks[2] == "", "a rank learned with the window open has no green check")
			end)
			C_Item.GetItemSpell, GetProfessions, GetProfessionInfo = kept.spell, kept.slots, kept.info
			hooksecurefunc, C_TooltipInfo.GetMerchantItem, C_Item.IsItemDataCachedByID, C_Item.GetItemCount, GetMerchantItemID = kept.hook, kept.tip, kept.cached, kept.count, kept.item
			Enum.TooltipDataLineType.UsageRequirement, Enum.TooltipDataUsageRequirementType.NotAlreadyKnown = kept.line, kept.need
			MerchantFrame, MERCHANT_ITEMS_PER_PAGE = nil, nil
			for slot = 1, 5 do _G["MerchantItem" .. slot .. "ItemButton"] = nil end
			assert(ok, err)
		end)
		-- Fails if a visit that finds nothing new goes out again or redraws the list, or if a price, stock or build is written on the
		-- find; or if a working build does not gather them, counts a vendor as read from an empty or half-loaded window, not at all
		-- once its recipe is gone, or under another filter's read, or keeps no word of a recipe back after a whole read without it.
		it("a vendor's revisit is not sent again, and only a whole read is noted", function()
			local run = bootRun()
			local visit
			for _, f in ipairs(frames) do if f.events.MERCHANT_SHOW then visit = f end end
			local items, shown = { 2160 }, { price = 100, numAvailable = -1 }
			GetMerchantNumItems, GetMerchantItemID = function() return #items end, function(index) return items[index] end
			C_MerchantFrame = { GetItemInfo = function() return shown end }
			local realTime, realFilter, at = GetServerTime, GetMerchantFilter, now
			GetServerTime = function() return at end
			local function Visit()
				at = at + 10
				target.npc, target.npcname = "Creature-0-1-0-1-951-V", "Stephen Ryback"
				visit.script(visit, "MERCHANT_SHOW"); visit.script(visit, "MERCHANT_CLOSED")
				target.npc, target.npcname = nil, nil
				return run.db.exchange.last
			end
			local first = Visit()
			local source = run.db.found.items[2160][1]
			local record = WORKING and run.GetGathered(source, 2160) or {}
			local function Read(filter) return WORKING and run.db.devFinds.reads[951][filter].seen or 0 end
			record.version, record.interface, record.build = "older", 16000, 1
			shown = { price = 90, numAvailable = 3 }
			run.touched.items[2160] = nil
			local again = Visit()
			local limitedShown = run.touched.items[2160] and source.limited
			local kept = record.price == 90 and record.stock == 3 and record.version == run.VERSION and record.interface == run.INTERFACE
			run.touched.items[2160] = nil
			shown = { price = 95, numAvailable = 0 }; Visit()
			local shownAgain, soldOut = run.touched.items[2160], source.limited
			local base = WORKING and run.db.devFinds.base.items[2160][run.BUILD]
			local read = Read(1)
			shown = nil; Visit()
			shown, items = { price = 100, numAvailable = -1 }, {}; Visit()
			local keptLimited = source.limited -- a visit without the recipe
			local partial = Read(1)
			items, GetMerchantFilter = { 5 }, function() return 2 end; Visit()
			local other, absent = Read(2), source.seen < at
			items = { 2160 }; GetMerchantFilter = realFilter; Visit()
			local steady = record.missed
			items = { 5 }; Visit()
			local missed = at
			items = { 2160 }; Visit()
			GetServerTime, GetMerchantFilter = realTime, realFilter
			assert(limitedShown == true and soldOut == true and keptLimited == true and source.limited == false, "limited stock is not what the vendor last showed")
			assert(not shownAgain, "a new price or count redrew the player's list")
			for _, field in ipairs(run.GATHERED_FIELDS) do assert(source[field] == nil, field .. " is on the find") end
			assert(again == first, "a new price, stock, version or build sent the find again")
			if not WORKING then
				assert(run.db.devFinds == nil and run.db.npcs[951].reads == nil, "a player's build gathers")
				return
			end
			assert(kept, "a later visit did not refresh what is gathered")
			assert(base == 100, "the base price is " .. tostring(base))
			assert(partial == read, "a window not read whole was noted")
			assert(other > read and absent and Read(1) == at, "a whole read without the recipe was not noted by its filter")
			assert(steady == nil and record.missed == missed, "missed is " .. tostring(record.missed))
		end)
		-- Fails if a find is not sent again, once, for each thing a friend is told that changed, or is for anything else.
		it("a find is sent again once for each change a friend is told of", function()
			local run, event = bootRun()
			local player, spotX, area = "Alliance", 0.5, place.area
			place.area = 40
			local faction, position = UnitFactionGroup, C_Map.GetPlayerMapPosition
			UnitFactionGroup = function(unit) return unit == "player" and player or nil end
			C_Map.GetPlayerMapPosition = function() return { GetXY = function() return spotX, 0.25 end } end
			local function Quest(step, npc)
				target.questnpc, quest = "Creature-0-1-1-1-" .. npc .. "-D", { id = 1300, rewards = { 2170 }, choices = {} }
				event("QUEST_" .. step)
			end
			local function Loot()
				target.target, loot = "Creature-0-1-0-1-960-L", { { type = 1, link = "item:2171", sources = { "Creature-0-1-0-1-960-L", 1 } } }
				event("LOOT_READY"); event("LOOT_CLOSED")
			end
			local steps = {
				{ "a quest first seen at its turn-in", 1, function() Quest("COMPLETE", 961) end, "e104.13p.aqdq.A.qp:1oa" },
				{ "the same turn-in", 0, function() Quest("COMPLETE", 961) end },
				{ "its finisher", 1, function() Quest("COMPLETE", 962) end, "e104.13p.aqdq.A.qq:1oa" },
				{ "its giver", 1, function() Quest("DETAIL", 963) end, "q104.13p.aqdq.A.qr:1oa" },
				{ "its finisher, once the giver is known", 0, function() Quest("COMPLETE", 961) end },
				{ "another giver", 1, function() Quest("DETAIL", 964) end, "q104.13p.aqdq.A.qs:1oa" },
				{ "a visitor of the other faction", 0, function() player = "Horde"; Quest("DETAIL", 964) end, "q104.13p.aqdq.A.qs:1oa" },
				{ "a drop", 1, function() Loot() end, "dqo.13p.aqdq.H.14:1ob" },
				{ "the same drop there", 0, function() Loot() end },
				{ "the same drop a step away", 1, function() spotX = 0.6; Loot() end, "dqo.13p.cvma.H.14:1ob" },
			}
			local wrong = {}
			run.db.exchange.last = now -- so each find sent is the next number
			for _, step in ipairs(steps) do
				local number = run.db.exchange.last
				step[3]()
				local sent = run.db.exchange.last - number
				local bucket = step[4] and step[4]:sub(1, 1) == "d" and 2171 or 2170
				local text = run.FindText(run.db.found.items[bucket][1], bucket)
				if sent ~= step[2] or step[4] and text ~= step[4] then wrong[#wrong + 1] = ("%s: sent %d times, %s"):format(step[1], sent, text) end
			end
			place.area = area
			UnitFactionGroup, C_Map.GetPlayerMapPosition, target.questnpc, target.target = faction, position, nil, nil
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if a friend who holds a vendor's find never gets the place or faction the player reads on a later visit; if the
		-- friend's list is not drawn again for it; or if a visit that moves the player a step sends the find again.
		it("a vendor's place read on a later visit reaches a friend who holds the find", function()
			local friend = boot(nil)
			local run = bootRun()
			local visit
			for _, f in ipairs(frames) do if f.events.MERCHANT_SHOW then visit = f end end
			GetMerchantNumItems, GetMerchantItemID = function() return 1 end, function() return 2161 end
			C_MerchantFrame = { GetItemInfo = function() return { price = 100, numAvailable = -1 } end }
			local realTime, realPlace, at, spot = GetServerTime, C_Map.GetPlayerMapPosition, now, nil
			GetServerTime = function() return at end
			C_Map.GetPlayerMapPosition = function() return spot and { GetXY = function() return spot, 0.25 end } end
			local redraws = 0
			run.FindsChanged = function() redraws = redraws + 1 end
			local function Visit(x, faction)
				at, spot = at + 10, x
				local realFaction = UnitFactionGroup
				UnitFactionGroup = function(unit) if unit == "npc" then return faction end return "Alliance" end
				target.npc, target.npcname = "Creature-0-1-0-1-952-V", "Stephen Ryback"
				visit.script(visit, "MERCHANT_SHOW"); visit.script(visit, "MERCHANT_CLOSED")
				target.npc, target.npcname = nil, nil
				UnitFactionGroup = realFaction
				return Give(run, friend)
			end
			local ok, err = pcall(function()
				Visit(nil, nil)
				assert(next(friend.db.npcs[952].positions) == nil, "the first visit gave a place")
				local drawnBefore = redraws
				local sent, drawn = Visit(0.5, nil)
				assert(redraws == drawnBefore + 1, "the player's own list was drawn " .. redraws - drawnBefore .. " times for the place")
				assert(sent ~= "" and drawn and friend.db.npcs[952].positions[1429].x == 0.5, "the place did not reach the friend")
				sent, drawn = Visit(0.5, "Alliance")
				assert(sent ~= "" and drawn and friend.db.npcs[952].faction == "Alliance", "the faction did not reach the friend")
				assert(Visit(0.501, "Alliance") == "", "a step to the side sent the find again")
			end)
			GetServerTime, C_Map.GetPlayerMapPosition = realTime, realPlace
			assert(ok, err)
		end)
		-- Fails if the friend read last does not settle an NPC's faction, or friends' word of it hides a vendor the player's own
		-- side has bought from.
		it("friends' word of an NPC's faction settles by the last read, and never hides the player's own source", function()
			local run = boot(nil)
			Hear(run, TextOf("v", 953, 2162, "..a"), "one")
			assert(#run.GetItemSources(2162) == 1, "this faction's vendor is no source")
			assert(Hear(run, TextOf("v", 953, 2162, "..h"), "other") and run.touched.npcs[953], "the other word was not taken")
			assert(run.db.npcs[953].faction == "Horde" and #run.GetItemSources(2162) == 0, "the other faction's vendor is a source")
			run.db.found.items[2162] = { { kind = "vendor", npc = 953, faction = "Alliance", seen = now } }
			assert(#run.GetItemSources(2162) == 1, "the player's own source is hidden")
		end)
		-- Fails if what only a friend read of an NPC changes the player's own source at Self Found: a place pins it, a faction
		-- takes it out, or a giver's takes the pin from the finisher; or if Friends does not show the place at once, pins a quest
		-- at the turn-in the player knows when a friend knows its giver, or writes that giver into the player's own find.
		it("a friend's place and faction change nothing at Self Found", function()
			local run = boot(nil)
			local redraws = 0
			run.FindsChanged = function() redraws = redraws + 1 end
			run.options.sourceLevel = run.LEVEL.SELF
			local own = { kind = "vendor", npc = 954, seen = now }
			local errand = { kind = "quest", quest = 77, npc = 955, finisher = 956, seen = now }
			run.db.npcs[954] = { name = "Own Vendor", positions = {} }
			run.db.npcs[956] = { name = "Own Finisher", positions = { [1429] = { x = 0.1, y = 0.1, seen = now } } }
			local handedIn = { kind = "quest", quest = 78, finisher = 956, seen = now }
			run.db.found.items[2163], run.db.found.items[2164] = { own }, { handedIn }
			Hear(run, TextOf("v", 954, 2164, "13p.czbf.h") .. ";" .. TextOf("q", 78, 2164, "13p.czbf..qj"))
			local function QuestPin()
				for _, source in ipairs(run.GetItemSources(2164)) do if source.quest == 78 then return run.QuestNPC(source), source.finisher end end
			end
			assert(run.db.npcs[954].faction == "Horde" and run.db.npcs[955], "the friend's finds were not kept")
			assert(run.SourcePosition(own) == nil, "the friend's place pins the player's own vendor")
			assert(#run.GetItemSources(2163) == 1, "the friend's faction hides the player's own vendor")
			assert(run.QuestNPC(errand) == 956, "the giver only a friend read is the quest's pin")
			assert(QuestPin() == 956, "the giver only a friend read is the pin of a quest handed in")
			assert(redraws == 0, "the list was drawn again " .. redraws .. " times for what it does not show")
			run.options.sourceLevel = run.LEVEL.FRIENDS
			assert(run.SourcePosition(own) == 1429 and run.QuestNPC(errand) == 955, "Friends does not show the friend's place")
			local giver, finisher = QuestPin()
			assert(giver == 955 and finisher == 956, ("a quest handed in is pinned at %s, finished by %s"):format(tostring(giver), tostring(finisher)))
			assert(handedIn.npc == nil and handedIn.map == nil, "the friend's giver went into the player's own find")
		end)
		-- Fails if a quest read only at its turn-in is a source for the other faction, or reaches a friend with no place or faction;
		-- or if the finisher's zone is kept as the quest's, which is where it is given.
		it("a quest known only by its finisher keeps the finisher's faction and place", function()
			local run = boot(nil)
			run.db.npcs[956] = { name = "Own Finisher", faction = "Horde", positions = { [1429] = { x = 0.1, y = 0.2, seen = now } } }
			run.db.npcs[957] = { name = "Own Giver", faction = "Alliance", positions = {} }
			local errand = { kind = "quest", quest = 77, finisher = 956, seen = now }
			assert(run.IsOtherFactionNPC(errand), "a Horde finisher's quest is a source for the Alliance")
			errand.npc = 957
			assert(not run.IsOtherFactionNPC(errand), "the finisher speaks over the giver")
			local friend = boot(nil)
			friend.options.sourceLevel = friend.LEVEL.FRIENDS
			errand.npc = nil
			run.db.found.items[2163] = { errand }
			run.MarkFind(errand, "item", 2163)
			Give(run, friend)
			local held, got = friend.db.npcs[956], friend.db.shared.items[2163][1]
			assert(held and held.faction == "Horde" and held.positions[1429] and held.positions[1429].x == 0.1, "the finisher arrived with no place or faction")
			assert(friend.IsOtherFactionNPC(got) and got.map == nil and got.npc == nil and got.finisher == 956,
				("arrived given by %s on map %s, finished by %s"):format(tostring(got.npc), tostring(got.map), tostring(got.finisher)))
			-- Read again by another of the player's characters, its finisher has a place on another map: news to the friend.
			local number = run.db.exchange.last
			assert(run.NoteVisit({ npcID = 956, mapID = 1430, x = 0.3, y = 0.3, seen = now + 5 }) and run.db.exchange.last > number,
				"a finisher's new place was not sent")
		end)
		-- Fails if a friend's record the list hides, the same quest from the other faction's giver, silences the player's own.
		it("a quest a friend recorded from the other faction's giver is still said", function()
			local run, event = bootRun()
			run.options.alertLevel, run.options.sourceLevel = run.ALERT.SOURCES, run.LEVEL.FRIENDS
			run.db.npcs[736] = { faction = "Horde", positions = {} }
			run.db.shared.items[2153] = { { kind = "quest", quest = 1210, npc = 736 } }
			target.questnpc, target.questnpcname = "Creature-0-1-1-1-4784-DDDD", "Argent Guard Manados"
			quest = { id = 1210, rewards = { 2153 }, choices = {} }
			event("QUEST_DETAIL")
			target.questnpc, target.questnpcname = nil, nil
			local said = Report(messages[#messages])
			assert(said == "Extraction complete! 1 source siphoned from Argent Guard Manados!", "said " .. tostring(said))
		end)
		-- The "Analysis complete!" line. Each run is its own boot with Heard.lua, whose transitions say it; a zone change
		-- stands in for every transition, since the loading screen's own handler also reads the bags, which these do not fake.
		local function DungeonRun(saved)
			fakeLookups()
			local run, event = bootRun(saved)
			run.options.alertLevel = run.ALERT.SOURCES
			NUM_BAG_SLOTS = 1
			load("Heard.lua", run)
			local heard, mark, t = frames[#frames], #messages, { event = event }
			t.heard = function(...) heard.script(heard, ...) end
			-- Every item from every creature, in one loot window.
			function t.drop(instance, items, creatures)
				target.target, place.instance, loot = nil, instance, {}
				for _, item in ipairs(items) do
					local sources = {}
					for _, creature in ipairs(creatures) do
						sources[#sources + 1], sources[#sources + 2] = "Creature-0-1-0-1-" .. creature .. "-J", 1
					end
					loot[#loot + 1] = { type = 1, link = "item:" .. item, sources = sources }
				end
				event("LOOT_READY"); event("LOOT_CLOSED")
			end
			-- A won fight whose loot event names the item: the boss holds the fight's name, unshown inside.
			function t.boss(instance, creature, item)
				event("ENCOUNTER_END", creature, "Fight " .. creature, 1, 5, 1, nil)
				target.playername = "Me"
				t.drop(instance, { item }, { creature })
				event("ENCOUNTER_LOOT_RECEIVED", creature, item, "item:" .. item, 1, "Me")
				target.playername = nil
			end
			function t.transition() t.heard("ZONE_CHANGED_NEW_AREA") end
			function t.enter(instance) place.instance = instance; event("PLAYER_ENTERING_WORLD"); t.transition() end
			function t.leave() place.instance = nil; event("PLAYER_ENTERING_WORLD"); t.transition() end
			-- The reports said since the last call.
			function t.said()
				local out = {}
				for index = mark + 1, #messages do out[#out + 1] = Report(messages[index]) end
				mark = #messages
				return out
			end
			return run, t
		end
		local function Answer(id, name) answersBy[id] = name == "" and { rest = "" } or { name } end
		local function Lines(said) return table.concat(said, " | ") end
		local function EndRuns() C_TooltipInfo.GetHyperlink, C_Timer.NewTimer, place.instance = function() end, realTimer, nil end
		-- Fails if the count is not the drop lines' sources whose creature a lookup named (a fallen-back boss, a creature that stayed
		-- unnamed or one named before the visit counted), if it can pass what the drop line said, if a dungeon where nothing was
		-- named says anything, if two dungeons share a line, or if a creature's name is in it.
		it("each dungeon says the sources its drop lines counted whose creatures the lookups outside then named", function()
			local cases = {
				{ case = "one creature with two recipes", answers = { [960] = "Defias Thug" },
					run = function(t) t.drop(36, { 2150, 2151 }, { 960 }) end,
					said = { "Analysis complete! 2 sources identified in Instance36!" } },
				{ case = "two creatures with one each", answers = { [961] = "Defias Miner", [962] = "Defias Pirate" },
					run = function(t) t.drop(36, { 2152 }, { 961 }); t.drop(36, { 2153 }, { 962 }) end,
					said = { "Analysis complete! 2 sources identified in Instance36!" } },
				{ case = "one recipe from two creatures in one window, said once at the drop", answers = { [963] = "Kobold Miner", [964] = "Kobold Tunneler" },
					run = function(t) t.drop(36, { 2154 }, { 963, 964 }) end,
					said = { "Analysis complete! 1 source identified in Instance36!" } },
				{ case = "a boss that fell back to its fight's name", answers = { [965] = "", [966] = "Defias Henchman" },
					run = function(t) t.boss(36, 965, 2155); t.drop(36, { 2156 }, { 966 }) end,
					said = { "Analysis complete! 1 source identified in Instance36!" } },
				{ case = "a creature this client named before the visit", answers = { [968] = "Goblin Woodcarver" },
					run = function(t, run) run.NoteNPC(run.db.npcs, 967, "Goblin Engineer"); t.drop(36, { 2157 }, { 967 }); t.drop(36, { 2158 }, { 968 }) end,
					said = { "Analysis complete! 1 source identified in Instance36!" } },
				{ case = "nothing named", answers = { [969] = "" }, run = function(t) t.drop(36, { 2159 }, { 969 }) end, said = {} },
				{ case = "two dungeons back to back", answers = { [970] = "Sneed's Shredder", [971] = "Gnoll Brute", [972] = "Gnoll Mystic" },
					run = function(t) t.boss(36, 970, 2160); t.enter(47); t.drop(47, { 2161 }, { 971 }); t.drop(47, { 2162 }, { 972 }) end,
					said = { "Analysis complete! 1 source identified in Instance36!", "Analysis complete! 2 sources identified in Instance47!" } },
			}
			for _, row in ipairs(cases) do
				for id, name in pairs(row.answers) do Answer(id, name) end
				local run, t = DungeonRun()
				row.run(t, run)
				t.said()
				t.leave(); advance(200); t.transition()
				local said = t.said()
				assert(Lines(said) == Lines(row.said), ("%s: said %s"):format(row.case, Lines(said)))
			end
			EndRuns()
		end)
		-- Fails if the line is said at the loading screen out, before its lookups end, as one line per transition while names
		-- arrive, without the drops of a return to the same dungeon, or twice.
		it("a dungeon's line waits for every lookup to end, and a return before it is said adds to its count", function()
			local _, t = DungeonRun()
			answersBy[980] = { "", "", "Defias Evoker" } -- named on the third ask, 3 s out
			Answer(981, "") -- out of asks 127 s out
			Answer(982, "Defias Conjurer")
			t.drop(36, { 2170 }, { 980 }); t.drop(36, { 2171 }, { 981 }); t.said()
			t.leave()
			local loadingScreen = t.said()
			advance(10); t.transition()
			local oneNamed = t.said()
			t.enter(36); t.drop(36, { 2172 }, { 982 }); t.said()
			t.leave(); advance(200); t.transition()
			local ended = t.said()
			t.transition()
			local again = t.said()
			EndRuns()
			assert(#loadingScreen == 0 and #oneNamed == 0 and #again == 0, ("said early or twice: %s / %s / %s"):format(Lines(loadingScreen),
				Lines(oneNamed), Lines(again)))
			assert(Lines(ended) == "Analysis complete! 2 sources identified in Instance36!", "said " .. Lines(ended))
		end)
		-- Fails if the line is said with Chat Alerts off, kept to be said once they are on, said below the Sources level's
		-- reach, or kept through a reload.
		it("a dungeon's line follows Chat Alerts, and lives in memory only", function()
			local cases = {
				{ case = "at Sources", level = "SOURCES", said = "Analysis complete! 1 source identified in Instance36!" },
				{ case = "at Everything", level = "ALL", said = "Analysis complete! 1 source identified in Instance36!" },
				{ case = "Off at the transition", level = "OFF", said = "" },
				{ case = "a reload before the transition", level = "SOURCES", reload = true, said = "" },
			}
			for index, row in ipairs(cases) do
				local creature = 983 + index
				Answer(creature, "Defias Digger")
				local run, t = DungeonRun()
				t.drop(36, { 2173 }, { creature }); t.said()
				place.instance = nil
				t.event("PLAYER_ENTERING_WORLD")
				advance(200)
				if row.reload then run, t = DungeonRun(run.db) end
				run.options.alertLevel = run.ALERT[row.level]
				t.transition()
				local said = t.said()
				run.options.alertLevel = run.ALERT.SOURCES
				t.transition()
				local later = t.said()
				assert(Lines(said) == row.said and #later == 0, ("%s: said %s, then %s"):format(row.case, Lines(said), Lines(later)))
			end
			EndRuns()
		end)
		-- Fails if the shared line comes before the dungeon's, or the heard lines lose their place before both.
		it("at one transition the heard lines come first, then the dungeon's line, then the shared line", function()
			local run, t = DungeonRun()
			run.options.alertLevel = run.ALERT.ALL
			local professions, professionInfo, lineOf = GetProfessions, GetProfessionInfo, C_TradeSkillUI.GetTradeSkillLineForRecipe
			GetProfessions = function() return 1 end
			GetProfessionInfo = function() return "Tailoring", 0, 1, 75, 0, 0, 197 end
			C_TradeSkillUI.GetTradeSkillLineForRecipe = function() return 197 end
			Answer(990, "Defias Digger")
			t.drop(36, { 2180 }, { 990 })
			place.instance = nil
			t.event("PLAYER_ENTERING_WORLD")
			advance(200)
			t.said()
			t.heard("CHAT_MSG_PARTY", "|Henchant:7390|h[Gizmo]|h", "Someone-Realm")
			run.scanned = { [2390] = 7391 }
			run.ResetRecipeItems()
			Hear(run, TextOf("v", 9390, 2390))
			t.transition()
			local said = t.said()
			GetProfessions, GetProfessionInfo, C_TradeSkillUI.GetTradeSkillLineForRecipe = professions, professionInfo, lineOf
			EndRuns()
			assert(Lines(said) == "1 recipe heard from your group! | Analysis complete! 1 source identified in Instance36! | "
				.. "Signal received! 1 source siphoned from friends!", "said " .. Lines(said))
		end)
		-- Fails if one's own copy of a drop with no spot hides a friend's copy that has one: Show on Map gets nothing.
		it("the same drop seen twice shows the copy with a spot", function()
			d.db.found.items[3000] = { { kind = "drop", npc = 950, map = 1429 } }
			d.db.shared.items[3000] = { { kind = "drop", npc = 950, map = 1429, x = 0.25, y = 0.75 } }
			local listed = d.GetItemSources(3000)
			assert(listed and #listed == 1 and listed[1].x == 0.25, "the same drop seen twice shows the copy with a spot")
			place.area, place.instance = 40, nil
		end)
	end)
	-- Fails if a text a friend's changed or newer addon could send raises an error, stores or marks anything, or costs the good
	-- finds beside it.
	it("a bad text changes nothing, and the finds beside it are taken", function()
		local huge = ("z"):rep(200)
		local bad = {
			["a vendor a player placed"] = "v" .. Base36(254695) .. ":rs", ["no kind"] = "1:rs", ["an unknown kind"] = "r5:rs", ["a capital kind"] = "V5:rs", ["no ID"] = "v:rs", ["ID 0"] = "v0:rs",
			["an ID past every ID"] = "vzzzzzzz:rs", ["a huge ID"] = "v" .. huge .. ":rs", ["an ID that is no number"] = "v5-5:rs",
			["an unknown map"] = "v5.lflr:rs", ["an unknown fishing zone"] = "flflr:rs", ["an unknown roll zone"] = "zlflr:rs",
			["a place with no map"] = "v5..czbf:rs", ["a place off the map"] = "v5.13p.lh61:rs", ["place 0"] = "v5.13p.0:rs",
			["an unknown side"] = "v5...x:rs", ["a finder of no side"] = "v5...N:rs", ["a long side"] = "v5...aa:rs",
			["an event the calendar has not, at a vendor"] = "v5....14:rs", ["a dungeon at a vendor"] = "v5.....10:rs", ["a dungeon at a quest"] = "q5.....10:rs",
			["a second dungeon"] = "i10.....10:rs", ["a second map"] = "f13p.13p:rs", ["a finisher's quest without one"] = "e5:rs",
			["a field too many"] = "v5......1:rs", ["a hundred fields"] = "v5" .. ("."):rep(100) .. ":rs",
			["no recipe item"] = "v5:ll", ["item 0"] = "v5:0", ["a huge item"] = "v5:" .. huge, ["an item with a skill"] = "v5:rs.23",
			["skill 0"] = "t5:rs.0", ["a huge skill"] = "t5:rs." .. huge, ["a find with a field too many"] = "t5:rs.1.1",
			["no find"] = "v5:", ["no source"] = ":rs", ["nothing"] = "", ["no text of ours"] = "|cffff0000v5|r:%s",
		}
		local wrong = {}
		for name, text in pairs(bad) do
			local m = boot(nil)
			local function State() return { m.db.shared, m.db.npcs, m.db.objects, m.db.pendingItems, m.touched, (m.share:News()) } end
			local held = Copy(State())
			local ok, changed = pcall(Hear, m, text)
			local where = not ok and changed or changed and "called a change" or Differs(State(), held)
			if where then wrong[#wrong + 1] = name .. ": " .. where end
		end
		assert(#wrong == 0, table.concat(wrong, "; "))
		local m = boot(nil)
		assert(Hear(m, "r5:rs;v6:ll,rs;v5....14:rt") and m.db.shared.items[1000][1].npc == 6 and #m.db.shared.items[1000] == 1
			and m.db.shared.items[1001] == nil and m.db.npcs[5] == nil, "the good find beside bad ones was not taken alone")
	end)
	-- Fails if a drop without its own spot takes the creature's position on another map.
	it("a drop without its own spot gets no pin from another map", function()
		local m = boot(nil)
		m.db.npcs[78] = { name = "Elsewhere", positions = { [1430] = { x = 0.5, y = 0.5, seen = 1 } } }
		local _, positions, map = m.SourceInfo({ kind = "drop", npc = 78, map = 1429 })
		assert(positions == nil and map == 1429, "a drop without its own spot gets no pin from another map")
	end)

	-- A source both received and seen firsthand is listed once: the same creature in the same place.
	it("own and shared find of one source listed once", function()
		b.options.sourceLevel, b.db.recipeItems[99] = 2, { 1000 }
		local sharedCreature
		for _, o in ipairs(s) do if o.npc == 732 then sharedCreature = o end end
		b.db.found.items[1000] = { { kind = "drop", npc = 732, seen = now, map = sharedCreature.map, area = sharedCreature.area,
			instance = sharedCreature.instance } }
		assert(#b.GetSources({ recipeID = 99 }) == #s, "own and shared find of one source listed once")
	end)
	-- Fails if the other faction's vendor or trainer is offered as a source (Deck, 2026-11-26: an Alliance character was shown Undercity's).
	it("the other faction's NPCs are no source", function()
		b.db.recipeItems[98] = nil
		b.db.npcs[4577] = { name = "Millie Gregorian", faction = "Horde", positions = {} }
		b.db.npcs[5174] = { name = "Springspindle Fizzlegear", faction = "Alliance", positions = {} }
		b.db.found.recipes[98] = { { kind = "vendor", npc = 4577, seen = now }, { kind = "vendor", npc = 5174, seen = now } }
		local sources = b.GetSources({ recipeID = 98 })
		assert(#sources == 1 and sources[1].npc == 5174, "only this faction's vendor")
	end)
	-- Fails if a recipe only the other faction sells or gives for a quest has no source while a copy can be traded, or has one
	-- when none can; if that NPC stays beside a source of the player's own; if the NPC is listed or offered on Map Pin; or if the player's
	-- own source, found later, no longer counts as the recipe's first. Also fails if the "Auction House" line, with
	-- Neutral on its right, is missing in its place, or shows for any other recipe or a self-found character, or if any line
	-- holds a mark.
	it("the other faction's vendor or quest is one Auction House line, Neutral on the right, for a tradable recipe with no other source", function()
		local TRADED, BOUND, RECIPE, RIVAL, OWN = 3601, 3602, 9701, 4577, 5174
		local saved = { seed = b.seed, markup = CreateAtlasMarkup, pin = C_Map.CanSetUserWaypointOnMap }
		CreateAtlasMarkup = function(atlas) return "<" .. atlas .. ">" end
		C_Map.CanSetUserWaypointOnMap = function() return true end
		load("RecipePanel.lua", b)
		local NOTE = "Auction House"
		local selfFound, noted, named, marked, lines = false, 0, 0, 0, {}
		local client = { tip = { "GameTooltip_SetTitle", "GameTooltip_AddNormalLine", "GameTooltip_AddColoredDoubleLine", "GameTooltip_AddColoredLine",
			"GameTooltip_AddHighlightLine" }, info = C_PlayerInfo, texture = C_Texture, gray = GRAY_FONT_COLOR }
		GRAY_FONT_COLOR = GRAY_FONT_COLOR or { name = "gray" }
		for _, name in ipairs(client.tip) do
			client[name] = G[name] or false
			G[name] = function(_, text, right, color)
				if text == NOTE and right == FACTION_NEUTRAL then noted = noted + 1 end
				if name ~= "GameTooltip_SetTitle" then lines[#lines + 1] = { text = text, right = right, color = color } end
				if type(text) == "string" and text:find("Millie", 1, true) then named = named + 1 end
				if type(text) == "string" and (text:find("<", 1, true) or text:find("|T", 1, true) or text:find("|A", 1, true)) then marked = marked + 1 end
			end
		end
		C_PlayerInfo = { IsSelfFoundActive = function() return selfFound end }
		C_Texture = { GetAtlasInfo = function() return { width = 14, height = 14 } end }
		b.seed = { taught = {}, tradable = { [TRADED] = 1 } }
		b.db.npcs[RIVAL].positions = { [1429] = { x = 0.5, y = 0.5, seen = now } }
		local function Vendor(npcID) return { kind = "vendor", npc = npcID, seen = now } end
		for _, case in ipairs({
			{ name = "a tradable item", item = TRADED, sold = { Vendor(RIVAL) }, shown = RIVAL },
			{ name = "a bound item", item = BOUND, sold = { Vendor(RIVAL) } },
			{ name = "a quest", item = TRADED, sold = { { kind = "quest", quest = 4161, npc = RIVAL, seen = now } }, shown = RIVAL },
			{ name = "a bound quest reward", item = BOUND, sold = { { kind = "quest", quest = 4161, npc = RIVAL, seen = now } } },
			{ name = "a trainer", item = TRADED, sold = { { kind = "trainer", npc = RIVAL, seen = now } } },
			{ name = "an own vendor beside it", item = TRADED, sold = { Vendor(RIVAL), Vendor(OWN) }, shown = OWN },
		}) do
			b.db.recipeItems[RECIPE], b.db.found.items[case.item] = { case.item }, case.sold
			local sources = b.GetSources({ recipeID = RECIPE }) or {}
			assert(#sources == (case.shown and 1 or 0) and (not case.shown or sources[1].npc == case.shown), case.name)
			if case.shown == RIVAL then
				local pinRows = b.SourceRows({ recipeID = RECIPE })
				assert(#pinRows == 1 and pinRows[1].label == NOTE and pinRows[1].place == FACTION_NEUTRAL and not pinRows[1].target,
					"Map Pin offers the other faction's vendor, or no auction house line")
				-- Fails if the row carries the vendor's mark and box, not the other faction's.
				local summary = { recipeID = RECIPE }
				b.SummarizeSources(summary)
				assert(summary.sourceTypes and summary.sourceTypes.faction and not (summary.sourceTypes.vendor or summary.sourceTypes.quest),
					case.name .. ": the row is not marked as the other faction's alone")
				selfFound, noted, named = true, 0, 0
				b.SummarizeSources(summary)
				assert(summary.sourceTypes == nil, "a self-found character's row is marked with a source its tooltip does not name")
				b.AddSourceLines({}, { recipeID = RECIPE })
				assert(noted == 0 and named == 0 and #b.SourceRows({ recipeID = RECIPE }) == 0,
					"a self-found character is sent to the auction house, or shown the vendor")
				selfFound = false
				b.db.met.items[TRADED] = 1
				assert(b.Traces("items", TRADED, Vendor(OWN), b.VisibleLayers()), "the first own source no longer counts")
				b.db.met.items[TRADED] = nil
			end
			noted, named = 0, 0
			if case.shown then b.AddSourceLines({}, { recipeID = RECIPE }) end
			local auctionRows = b.SourceRows({ recipeID = RECIPE })
			local want = case.shown == RIVAL
			assert(noted == (want and 1 or 0) and (auctionRows[1] ~= nil and auctionRows[1].label == NOTE and auctionRows[1].place == FACTION_NEUTRAL) == want, case.name .. ": the auction house's line")
			assert(named == 0, case.name .. ": the other faction's vendor is listed")
			assert(marked == 0, case.name .. ": a source line holds a mark")
			b.db.recipeItems[RECIPE], b.db.found.items[case.item] = nil, nil
		end
		-- Fails if a recipe with no source shows an Unknown line; if one that can be traded has no "Auction House" source line,
		-- a gold key with no colon and Any on the right, in the tooltip and on Map Pin; or if one that binds on pickup, or a
		-- self-found character's, has any source line.
		local gold = NORMAL_FONT_COLOR.WrapTextInColorCode
		NORMAL_FONT_COLOR.WrapTextInColorCode = function(_, text) return "{gold " .. text .. "}" end
		local ANY = "{gold Auction House}"
		for _, case in ipairs({ { name = "tradable", item = TRADED, any = true }, { name = "bound", item = BOUND },
			{ name = "self-found", item = TRADED, selfFound = true } }) do
			b.db.recipeItems[RECIPE] = { case.item }
			selfFound, lines, marked = case.selfFound or false, {}, 0
			b.AddSourceLines({}, { recipeID = RECIPE })
			local pinRows = b.SourceRows({ recipeID = RECIPE })
			local line, row = lines[1], pinRows[1]
			assert(b.HasSourceLines({ recipeID = RECIPE }) == (case.any or false), case.name .. ": HasSourceLines disagrees with the lines")
			assert(#lines == (case.any and 1 or 0) and (not case.any or line.text == ANY and line.right == "Any" and line.color == HIGHLIGHT_FONT_COLOR)
				and marked == 0, ("%s: %d lines, the first %s"):format(case.name, #lines, tostring(line and line.text)))
			assert(#pinRows == (case.any and 1 or 0) and (not case.any or row.label == ANY and row.place == "Any" and row.target == nil),
				("%s: %d Map Pin rows, the first %s"):format(case.name, #pinRows, tostring(row and row.label)))
			b.db.recipeItems[RECIPE] = nil
		end
		NORMAL_FONT_COLOR.WrapTextInColorCode = gold
		selfFound = false
		for _, name in ipairs(client.tip) do G[name] = client[name] or nil end
		C_PlayerInfo, C_Texture, GRAY_FONT_COLOR = client.info, client.texture, client.gray
		b.db.npcs[RIVAL].positions = {}
		b.seed, CreateAtlasMarkup, C_Map.CanSetUserWaypointOnMap = saved.seed, saved.markup, saved.pin
	end)
	-- Fails if a place is named by two names, by anything but its area before its zone, or a dungeon by anything but its own.
	it("a place is one name: the dungeon, else the area, else the zone", function()
		for _, case in ipairs({
			{ name = "dungeon", observation = { instance = 36, area = 35 }, map = 1429, want = "Instance36" },
			{ name = "area", observation = { area = 35 }, map = 1429, want = "Area35" },
			{ name = "zone", observation = {}, map = 1429, want = "Map1429" },
			{ name = "no map", observation = {}, want = UNKNOWN },
		}) do
			local shown = b.PlaceName(case.observation, case.map and C_Map.GetMapInfo(case.map))
			assert(shown == case.want, case.name .. ": " .. tostring(shown))
		end
	end)
	-- Fails if a tooltip's source line is not the kind keyed before the name with the place on the right, shows map
	-- coordinates, or adds the trainer's skill requirement, which the details show.
	it("a source line is key, value and place, with no coordinates and no requirement line", function()
		local TRAINER, RECIPE = 7001, 9702
		local saved = { tip = GameTooltip_AddColoredDoubleLine, line = GameTooltip_AddColoredLine, professions = Professions,
			skill = ITEM_MIN_SKILL, red = RED_FONT_COLOR, gray = GRAY_FONT_COLOR }
		local doubles, lines, skill = {}, {}, 0
		GameTooltip_AddColoredDoubleLine = function(_, left, right) doubles[#doubles + 1] = { left, right } end
		GameTooltip_AddColoredLine = function(_, text, color) lines[#lines + 1] = { text, color } end
		Professions = { GetProfessionInfo = function() return { professionName = "Tailoring", skillLevel = skill } end }
		ITEM_MIN_SKILL, RED_FONT_COLOR, GRAY_FONT_COLOR = "Requires %s (%d)", { name = "red" }, { name = "gray" }
		b.db.npcs[TRAINER] = { name = "Trainer Name", positions = { [1429] = { x = 0.123, y = 0.456, seen = now } } }
		b.db.found.recipes[RECIPE] = { { kind = "trainer", npc = TRAINER, seen = now, area = 35, skill = 125 } }
		local ok, err = pcall(function()
			for _, case in ipairs({ { skill = 100, color = RED_FONT_COLOR }, { skill = 125, color = GRAY_FONT_COLOR } }) do
				doubles, lines, skill = {}, {}, case.skill
				b.AddSourceLines({}, { recipeID = RECIPE }, true)
				assert(#doubles == 1 and doubles[1][1] == "Trainer: Trainer Name" and doubles[1][2] == "Area35",
					"source line " .. tostring(doubles[1] and doubles[1][1]) .. " | " .. tostring(doubles[1] and doubles[1][2]))
				assert(#lines == 0, case.skill .. ": requirement line " .. tostring(lines[1] and lines[1][1]))
			end
		end)
		b.db.npcs[TRAINER], b.db.found.recipes[RECIPE] = nil, nil
		GameTooltip_AddColoredDoubleLine, GameTooltip_AddColoredLine, Professions = saved.tip, saved.line, saved.professions
		ITEM_MIN_SKILL, RED_FONT_COLOR, GRAY_FONT_COLOR = saved.skill, saved.red, saved.gray
		assert(ok, err)
	end)
	-- Fails if a vendor's limited stock is not a gray line under it in the tooltips and Map Pin's rows, or is said of a vendor
	-- whose stock does not run out, or of one only a friend told of.
	it("a vendor's limited stock is a gray line under it", function()
		local ITEM = 9704
		local saved = { tip = GameTooltip_AddColoredDoubleLine, line = GameTooltip_AddColoredLine, items = b.GetRecipeItems }
		local lines = {}
		GameTooltip_AddColoredDoubleLine = function() end
		GameTooltip_AddColoredLine = function(_, text) lines[#lines + 1] = text end
		b.GetRecipeItems = function() return { ITEM } end
		b.db.npcs[7201] = { name = "Vendor Name", positions = { [1429] = { x = 0.1, y = 0.4, seen = now } } }
		local ok, err = pcall(function()
			for _, case in ipairs({ { limited = true, want = "Limited stock" }, { limited = false }, {} }) do
				b.db.found.items[ITEM], lines = { { kind = "vendor", npc = 7201, seen = now, limited = case.limited } }, {}
				b.AddSourceLines({}, { recipeID = 9705 }, true)
				local row = b.SourceRows({ recipeID = 9705 })[1]
				assert(lines[1] == case.want and #lines <= 1 and row.note == case.want and row.kind == "vendor",
					("limited %s: %s | %s"):format(tostring(case.limited), tostring(lines[1]), tostring(row.note)))
			end
		end)
		b.db.npcs[7201], b.db.found.items[ITEM] = nil, nil
		GameTooltip_AddColoredDoubleLine, GameTooltip_AddColoredLine, b.GetRecipeItems = saved.tip, saved.line, saved.items
		assert(ok, err)
	end)
	local calendar
	-- A calendar as the client gives it: nothing until it answers, unless kept from before a reload, when it answers no ask; months counted from the one Blizzard's window shows, which
	-- here is not today's. events: { id, title, first day, days }, a day as { year, month, day }; held: the client
	-- gives no entry for it.
	local Calendar = real(function(today, events, kept)
		local SHOWN = { 2026, 10 }
		local function Noon(year, month, day) return os.time({ year = year, month = month, day = day, hour = 12 }) end
		local function Time(at) local d = os.date("*t", at); return { year = d.year, month = d.month, monthDay = d.day, hour = 12, minute = 0 } end
		local function At(time) return Noon(time.year, time.month, time.monthDay) end
		calendar = { given = kept, kept = kept }
		local function Day(offset, day)
			local at, found = Noon(SHOWN[1], SHOWN[2] + offset, day), {}
			for _, event in ipairs(calendar.given and events or {}) do
				local first = Noon(unpack(event[3]))
				if at >= first and at <= first + event[4] * 86400 then found[#found + 1] = event end
			end
			return found
		end
		C_DateAndTime = { GetCurrentCalendarTime = function() return Time(Noon(unpack(today))) end,
			AdjustTimeByDays = function(time, days) return Time(At(time) + days * 86400) end,
			CompareCalendarTime = function(left, right) left, right = At(left), At(right); return left < right and 1 or left > right and -1 or 0 end }
		C_Calendar = { OpenCalendar = function() calendar.asked = true end,
			GetMonthInfo = function(offset) local last = Time(Noon(SHOWN[1], SHOWN[2] + (offset or 0) + 1, 0))
				return { year = last.year, month = last.month, numDays = last.monthDay } end,
			GetNumDayEvents = function(offset, day) return #Day(offset, day) end,
			GetDayEvent = function(offset, day, index) local event = Day(offset, day)[index]
				return not event.held and { eventID = event[1], title = event[2], calendarType = "HOLIDAY" } or nil end,
			GetHolidayInfo = function(offset, day, index) local first = Noon(unpack(Day(offset, day)[index][3]))
				return { startTime = Time(first), endTime = Time(first + Day(offset, day)[index][4] * 86400) } end }
	end)
	local WINTER, LUNAR, LOVE = { 141, "Feast of Winter Veil", { 2026, 12, 15 }, 18 }, { 327, "Lunar Festival", { 2027, 2, 2 }, 14 },
		{ 335, "Love is in the Air", { 2027, 2, 11 }, 5 }
	local FAIR = { 1842, "Call to Arms: Warsong Gulch", { 2026, 1, 1 }, 900 } -- a holiday no vendor comes with
	local JINGLEPOCKET, WINTER_BOOTS, SNOWBALL = 13433, 34319, 17202
	-- The calendar's answer, to a session that asked.
	local AnswerCalendar = real(function(ns)
		if calendar.kept then return end
		calendar.given = calendar.asked
		for _, frame in ipairs(ns.frames) do
			if frame.events.CALENDAR_UPDATE_EVENT_LIST then frame.script(frame, "CALENDAR_UPDATE_EVENT_LIST") end
		end
	end)
	local EventRun = real(function(saved)
		local run = boot(saved)
		run.options.selfFound = true -- the option's default, which the stubbed settings page does not set
		load("RecipePanel.lua", run)
		run.GetRecipeItems = function() return { WINTER_BOOTS } end
		return run
	end)
	local VisitVendor = real(function(run, goods)
		local instant = C_Item.GetItemInfoInstant
		C_Item.GetItemInfoInstant = function(item) if item == SNOWBALL then return item, nil, nil, nil, nil, 15, 3 end return instant(item) end
		GetMerchantNumItems, GetMerchantItemID = function() return #goods end, function(index) return goods[index] end
		C_MerchantFrame = { GetItemInfo = function() return { price = 100, numAvailable = -1 } end }
		target.npc, target.npcname = "Creature-0-1-0-1-" .. JINGLEPOCKET .. "-V", "Wulmort Jinglepocket"
		for _, frame in ipairs(run.frames) do
			if frame.events.MERCHANT_SHOW then frame.script(frame, "MERCHANT_SHOW"); frame.script(frame, "MERCHANT_CLOSED") end
		end
		target.npc, target.npcname = nil, nil
		C_Item.GetItemInfoInstant = instant
	end)
	-- Fails if a vendor gets an event the calendar cannot tell from another, or one it only shares a day with; or if an event is
	-- taken off by a calendar not asked for, not whole or with holidays hidden, or within a week of the event, when its
	-- vendors can still stand there (Mirvyna Jinglepocket, npc 14961, stood there two days early); or if a calendar the client
	-- kept over a reload, for which it sends no answer, is not read.
	it("a vendor of holiday goods is saved with the one event on, and loses it only with none near", function()
		local wrong = {}
		for _, case in ipairs({
			{ "one event on", { 2026, 12, 28 }, { WINTER, FAIR }, want = 141 },
			{ "no holiday goods", { 2027, 2, 4 }, { LUNAR, FAIR }, goods = { WINTER_BOOTS }, saved = 141, want = 141 },
			{ "two events on", { 2027, 2, 12 }, { LUNAR, LOVE, FAIR } },
			{ "before the event", { 2026, 12, 13 }, { WINTER, FAIR } },
			{ "another event on", { 2027, 2, 4 }, { LUNAR, FAIR }, saved = 141, want = 327 },
			{ "none near", { 2027, 5, 4 }, { FAIR }, saved = 141, want = false },
			{ "the event just over", { 2027, 1, 5 }, { WINTER, FAIR }, saved = 141, want = 141 },
			{ "no answer", { 2027, 5, 4 }, { FAIR }, saved = 141, want = 141, silent = true },
			{ "an answer with no holiday", { 2027, 5, 4 }, {}, saved = 141, want = 141 },
			{ "an answer with an entry the client holds back", { 2026, 12, 28 }, { { 141, WINTER[2], WINTER[3], 18, held = true }, FAIR }, saved = 141, want = 141 },
			{ "kept from before a reload", { 2026, 12, 28 }, { WINTER, FAIR }, want = 141, kept = true },
			{ "holidays hidden", { 2027, 5, 4 }, { FAIR }, saved = 141, want = 141, hidden = true },
		}) do
			Calendar(case[2], case[3], case.kept)
			GetCVarBool = function(name) return not (case.hidden and name == "calendarShowHolidays") end
			local run = EventRun(nil)
			run.db.npcs[JINGLEPOCKET] = { positions = {}, event = case.saved }
			VisitVendor(run, case.goods or { WINTER_BOOTS, SNOWBALL })
			if not case.silent then AnswerCalendar(run) end
			local held = run.db.npcs[JINGLEPOCKET].event
			if held ~= case.want then wrong[#wrong + 1] = case[1] .. ": " .. tostring(held) end
			local _, over = run.SourceEvent({ kind = "vendor", npc = JINGLEPOCKET })
			if over then wrong[#wrong + 1] = case[1] .. ": over with the window open" end
		end
		assert(#wrong == 0, table.concat(wrong, "; "))
	end)
	-- Fails if Map Pin still marks the spot of a vendor whose event is over, or the lines under it do not name the event, for the
	-- player who met it and for a friend told months later in a session that never saw the event; if a friend who
	-- holds the find never gets the event; if the event is not named in the client's language, or not at all where the seed lacks that language; or if the vendor is called over before the calendar answered.
	it("an event's vendor is named with it, and is gray with no pin once it is over", function()
		local saved = { GameTooltip_AddColoredDoubleLine, GameTooltip_AddColoredLine, GameTooltip_AddErrorLine, HIGHLIGHT_FONT_COLOR, DISABLED_FONT_COLOR, GRAY_FONT_COLOR, NORMAL_FONT_COLOR }
		NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "|cffffd100" .. text .. "|r" end }
		local WHITE, DIM, GRAY = HIGHLIGHT_FONT_COLOR, { name = "disabled" }, { name = "gray" }
		DISABLED_FONT_COLOR, GRAY_FONT_COLOR, ITEM_REQ_SKILL = DIM, GRAY, "Requires %s"
		GetCVarBool = function() return true end
		C_Map.CanSetUserWaypointOnMap = C_Map.CanSetUserWaypointOnMap or function() return true end
		local lines
		local function Line(kind, text, color) lines[#lines + 1] = kind .. (color == DIM and " gray: " or ": ") .. text end
		GameTooltip_AddColoredDoubleLine = function(_, left, _, color) Line("source", left, color) end
		GameTooltip_AddColoredLine = function(_, text, color) Line(color == GRAY and "gray" or "other", text) end
		GameTooltip_AddErrorLine = function(_, text) Line("red", text) end
		local function Shown(run)
			lines = {}
			run.AddSourceLines({}, { recipeID = 9705 }, true)
			return table.concat(lines, " | ") .. (run.SourceRows({ recipeID = 9705 })[1].target and " | pin" or "")
		end
		local ok, err = pcall(function()
			local ON = "source: |cffffd100Vendor:|r Wulmort Jinglepocket | gray: Feast of Winter Veil | pin"
			local OVER = "source gray: Vendor: Wulmort Jinglepocket | red: Requires Feast of Winter Veil"
			Calendar({ 2026, 12, 28 }, { WINTER, FAIR })
			local friend, run = EventRun(nil), EventRun(nil)
			VisitVendor(run, { WINTER_BOOTS, SNOWBALL })
			Give(run, friend) -- the find goes out before the calendar answers
			AnswerCalendar(run)
			assert(Shown(run) == ON, "met: " .. Shown(run))
			for _, case in ipairs({ { "not visited this session", { 2026, 12, 28 }, { WINTER, FAIR }, ON }, { "an answer with no holiday", { 2026, 12, 28 }, {}, ON },
				{ "battlegrounds hidden", { 2027, 6, 1 }, {}, OVER, hidden = "calendarShowBattlegrounds" },
				{ "battlegrounds hidden, no answer yet", { 2027, 6, 1 }, {}, ON, hidden = "calendarShowBattlegrounds", silent = true },
				{ "kept from before a reload", { 2027, 6, 1 }, { FAIR }, OVER, kept = true },
				{ "its window opened, with personal finds off", { 2027, 6, 1 }, { FAIR }, ON, visit = true } }) do
				Calendar(case[2], case[3], case.kept)
				GetCVarBool = function(name) return name ~= case.hidden end
				local again = EventRun(select(2, relog(run)))
				again.options.selfFound = not case.visit
				Shown(again)
				if not case.silent then AnswerCalendar(again) end
				if case.visit then VisitVendor(again, { WINTER_BOOTS, SNOWBALL }) end
				assert(Shown(again) == case[4], case[1] .. ": " .. Shown(again))
			end
			Calendar({ 2027, 6, 1 }, { WINTER, FAIR })
			local later = EventRun(select(2, relog(run)))
			assert(Shown(later) == ON, "before the answer: " .. Shown(later))
			local redrawn, changed = false, later.FindsChanged
			later.FindsChanged = function() redrawn = true; return changed() end
			AnswerCalendar(later)
			assert(redrawn, "an open panel is not drawn again on the answer")
			assert(Shown(later) == OVER, "months later: " .. Shown(later))
			local locale = GetLocale
			for language, name in pairs({ deDE = "Winterhauchfest", itIT = "Feast of Winter Veil" }) do
				GetLocale = function() return language end
				local shown = Shown(later)
				GetLocale = locale
				assert(shown:find("Requires " .. name, 1, true), language .. ": " .. shown)
			end
			Give(run, friend)
			friend.db.npcs[JINGLEPOCKET].name = "Wulmort Jinglepocket"
			assert(friend.db.npcs[JINGLEPOCKET].event == 141, "the event did not reach the friend")
			Shown(friend)
			AnswerCalendar(friend)
			assert(Shown(friend) == OVER, "a friend: " .. Shown(friend))
			friend.options.sourceLevel = friend.LEVEL.SELF
			friend.db.found.items[WINTER_BOOTS] = { { kind = "vendor", npc = JINGLEPOCKET, seen = now } }
			assert(not Shown(friend):find("Winter", 1, true), "a friend's word shows at Self Found")
			assert(select(2, relog(friend)).npcs[JINGLEPOCKET].event == nil, "a friend's word was saved")
		end)
		GameTooltip_AddColoredDoubleLine, GameTooltip_AddColoredLine, GameTooltip_AddErrorLine, HIGHLIGHT_FONT_COLOR, DISABLED_FONT_COLOR, GRAY_FONT_COLOR, NORMAL_FONT_COLOR = unpack(saved, 1, 7)
		assert(HIGHLIGHT_FONT_COLOR == WHITE and ok, err)
	end)
	-- Fails if a drop seen in two zones is not one line with their continent and a note, or its spots are not each a
	-- place on Map Pin's list; or if one spot is not the drop line's own pin, with no note.
	it("a drop is one line, widened to the place holding every spot, and each spot is a place on Map Pin", function()
		local NPC, RECIPE = 7101, 9703
		local maps = { [11] = { name = "Elwynn", parentMapID = 1 }, [12] = { name = "Westfall", parentMapID = 1 },
			[1] = { mapID = 1, name = "Eastern Kingdoms", mapType = 2 } }
		local saved = { tip = GameTooltip_AddColoredDoubleLine, line = GameTooltip_AddColoredLine, map = C_Map.GetMapInfo,
			pin = C_Map.CanSetUserWaypointOnMap }
		local doubles, lines = {}, {}
		GameTooltip_AddColoredDoubleLine = function(_, left, right) doubles[#doubles + 1] = { b.PlainText(left), right } end
		GameTooltip_AddColoredLine = function(_, text) lines[#lines + 1] = text end
		C_Map.GetMapInfo, C_Map.CanSetUserWaypointOnMap = function(id) return maps[id] end, function() return true end
		b.db.npcs[NPC] = { name = "Kam Deepfury", positions = {} }
		b.db.found.recipes[RECIPE] = { { kind = "drop", npc = NPC, map = 11, area = 41, x = 0.1, y = 0.2, seen = now },
			{ kind = "drop", npc = NPC, map = 12, area = 50, x = 0.3, y = 0.4, seen = now } }
		local ok, err = pcall(function()
			b.AddSourceLines({}, { recipeID = RECIPE }, true)
			assert(#doubles == 1 and doubles[1][1] == "Drop: Kam Deepfury" and doubles[1][2] == "Eastern Kingdoms"
				and #lines == 1 and lines[1] == "Seen in 2 zones", "two zones: " .. tostring(doubles[1] and doubles[1][2]) .. " | " .. tostring(lines[1]))
			local dropRows = b.SourceRows({ recipeID = RECIPE })
			assert(#dropRows == 3 and dropRows[1].note == "Seen in 2 zones" and not dropRows[1].target
				and dropRows[2].pinOnly and dropRows[2].target and dropRows[3].pinOnly and dropRows[3].target, "two spots are two places on the list")
			table.remove(b.db.found.recipes[RECIPE])
			dropRows = b.SourceRows({ recipeID = RECIPE })
			assert(#dropRows == 1 and dropRows[1].target and dropRows[1].place == "Area41" and not dropRows[1].note, "one spot is the line's own pin")
		end)
		b.db.npcs[NPC], b.db.found.recipes[RECIPE] = nil, nil
		GameTooltip_AddColoredDoubleLine, GameTooltip_AddColoredLine = saved.tip, saved.line
		C_Map.GetMapInfo, C_Map.CanSetUserWaypointOnMap = saved.map, saved.pin
		assert(ok, err)
	end)
	-- Fails if a quest whose title the client has not loaded shows its number, or is asked for more than once.
	it("a quest's title not yet loaded reads Unknown and is asked for once", function()
		local saved, asked = C_QuestLog, 0
		C_QuestLog = { GetTitleForQuestID = function() return nil end, RequestLoadQuestByID = function() asked = asked + 1 end }
		local ok, err = pcall(function()
			local first, second = b.SourceInfo({ kind = "quest", quest = 4161 }), b.SourceInfo({ kind = "quest", quest = 4161 })
			assert(first == UNKNOWN and second == UNKNOWN and asked == 1, tostring(first) .. " asked " .. asked)
		end)
		C_QuestLog = saved
		assert(ok, err)
	end)
	-- A received recipe item links to the recipe its tooltip data names once loaded. Fails if a link is made early, from anything but that ID, or for an item that teaches nothing.
	local RED_LINEN_BAG = 501
	local cached = {}
	it("link waits while an item's data loads", function()
		load("Ranks.lua", b) -- an item that teaches no recipe may be a rank book
		C_Item.IsItemDataCachedByID = function(id) return cached[id] == true end
		Enum.TooltipDataLineType.ItemSpellTriggerLearn = 38
		local teaches = { [2000] = RED_LINEN_BAG }
		C_TooltipInfo.GetItemByID = function(id)
			return { lines = { { type = 22, leftText = "Pattern" }, teaches[id] and { type = 38, spellID = teaches[id] } or nil } }
		end
		assert(b.LinkPending() == false and b.db.itemRecipe[2000] == nil, "link waits while an item's data loads")
	end)
	-- Fails if a second call reports completion while an item is still loading, or a failed load is never asked again.
	local requests = 0
	local function ItemDataResult(id, success)
		for _, f in ipairs(b.frames) do
			if f.events.ITEM_DATA_LOAD_RESULT then f.script(f, "ITEM_DATA_LOAD_RESULT", id, success) end
		end
	end
	it("an item still loading is not asked twice and keeps the link incomplete", function()
		C_Item.RequestLoadItemDataByID = function() requests = requests + 1 end
		assert(b.LinkPending() == false and requests == 0, "an item still loading is not asked twice and keeps the link incomplete")
	end)
	it("a failed load is asked again on a later call", function()
		for id in pairs(b.db.pendingItems) do ItemDataResult(id, false) end
		assert(b.LinkPending() == false and requests > 0, "a failed load is asked again on a later call")
	end)
	it("link made from the recipe ID in the item's tooltip", function()
		-- The client reports each item's data as it arrives.
		for id in pairs(b.db.pendingItems) do
			cached[id] = true
			ItemDataResult(id, true)
		end
		assert(b.LinkPending() == true and b.db.itemRecipe[2000] == RED_LINEN_BAG
			and b.db.recipeItems[RED_LINEN_BAG][1] == 2000 and b.db.pendingItems[2000] == nil,
			"link made from the recipe ID in the item's tooltip")
	end)
	it("an item that teaches nothing stays unlinked and is not asked again", function()
		local read, reads = C_TooltipInfo.GetItemByID, 0
		C_TooltipInfo.GetItemByID = function(id) reads = reads + 1 return read(id) end
		b.LinkPending()
		C_TooltipInfo.GetItemByID = read
		assert(b.db.itemRecipe[1000] == nil and b.db.pendingItems[1000].none == true and reads == 0,
			"an item that teaches nothing stays unlinked and is not asked again")
	end)
	-- An item that never answers is asked three times at most, then stops blocking.
	it("a silent load is asked again after a while, three times at most", function()
		b.db.pendingItems[2999] = {}
		requests = 0
		local started = clock
		for _ = 1, 5 do
			b.LinkPending()
			clock = clock + 11
		end
		local complete = b.LinkPending()
		clock = started
		assert(requests == 3 and complete == true, "a silent load is asked again after a while, three times at most")
	end)

	-- Seed data answers before item data loads and stays out of the saved data. Fails if a seeded pair is ignored, or a seeded item gets a saved link or waits in pending.
	local d
	it("seed links an item with no item data loaded", function()
		local seedSave = { schema = 34, found = { recipes = {}, items = {} },
			itemRecipe = { [7777] = 888, [9999] = 111 }, recipeItems = { [888] = { 7777 }, [111] = { 9999 } },
			pendingItems = { [7778] = {} }, npcs = {}, objects = {} }
		RecipeVacuumDB, RecipeVacuumCharDB = nil, nil
		loaded = {}; frames = {}
		local nsd = { InitSettings = function() end,
			SourcesChanged = function() end, FindsChanged = function() end, seed = { build = 71037, taught = { [7777] = 888, [7778] = 888 } } }
		RecipeVacuumDB = seedSave
		for _, file in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Core.lua", "Voice.lua", "Sources.lua", "Events.lua", "Finds.lua", "Record.lua" }) do load(file, nsd) end
		for _, entry in ipairs(loaded) do if entry[1] == "RecipeVacuum" then entry[2]() end end
		d = nsd
		assert(d.GetSeededRecipe(7777) == 888, "seed links an item with no item data loaded")
	end)
	it("seed gives a recipe its items", function()
		local seededItems = d.GetRecipeItems(888)
		assert(seededItems and #seededItems == 2 and seededItems[1] == 7777, "seed gives a recipe its items")
	end)
	it("saved data keeps no link or waiting item the seed covers", function()
		assert(d.db.itemRecipe[7777] == nil and d.db.recipeItems[888] == nil
			and d.db.pendingItems[7778] == nil and d.db.itemRecipe[9999] == 111, "saved data keeps no link or waiting item the seed covers")
	end)

	-- Fails if a peer can grow one recipe's shared sources without end: 200 replies of 64 made-up vendors left
	-- 12,801 sources on one recipe.
	it("a recipe keeps at most 64 shared sources", function()
		local m = boot(nil)
		for index = 1, 200 do Hear(m, TextOf("v", index, 1000)) end
		assert(#m.db.shared.items[1000] == 64 and m.db.npcs[65] == nil, "the recipe has " .. #m.db.shared.items[1000] .. " shared sources")
		assert(m.share:News() == 64, "a source past the cap was counted")
		assert(Hear(m, TextOf("v", 64, 1000, "13p.czbf")), "a source held is no longer corrected at the cap")
	end)
	-- Fails if a find of a recipe only the other faction's races can learn is refused (Deck, 2026-12-12: the share test stopped on
	-- 1229504), if a spell that is no recipe is taken, or if a saved one waits on what the client knows at login.
	it("a trainer's find needs a recipe, with no line for the other faction's", function()
		local client = C_TradeSkillUI
		C_TradeSkillUI = { GetTradeSkillLineForRecipe = function() return nil end, GetProfessionInfoBySkillLineID = client.GetProfessionInfoBySkillLineID,
			GetRecipeSchematic = function(id) return { reagentSlotSchematics = id == 1229504 and { {}, {} } or {} } end }
		local ok, err = pcall(function()
			assert(Hear(b, TextOf("t", 11048, 1229504)), "the other faction's recipe was refused")
			assert(not Hear(b, TextOf("t", 11048, 133)) and not b.db.shared.recipes[133], "a spell with no reagents was taken")
			local source, find = strsplit(":", TextOf("t", 11048, 1229505))
			b.share.spec.read(source, { find }, true)
			assert(b.db.shared.recipes[1229505], "a saved trainer's find was refused before the client knew its recipe")
			b.db.shared.recipes[1229505] = nil
		end)
		C_TradeSkillUI = client
		assert(ok, err)
	end)
	-- One drop was listed twice: the corpse opener saved it with the creature, a roller with the dungeon alone.
	it("a dungeon drop naming its creature hides the dungeon-only one in either layer, which shows alone", function()
		local m = boot(nil)
		local creature = { kind = "drop", npc = 1700, instance = 36, count = 1 }
		local dungeon = { kind = "drop", instance = 36, count = 1 }
		local function listed(found, shared)
			m.db.found.items[3300], m.db.shared.items[3300] = found, shared
			return m.GetItemSources(3300)
		end
		for _, layers in ipairs({ { { dungeon }, { creature } }, { { creature }, { dungeon } }, { { creature, dungeon }, nil } }) do
			local sources = listed(layers[1], layers[2])
			assert(#sources == 1 and sources[1] == creature, "both present show the creature's drop")
		end
		local alone = listed({ dungeon }, nil)
		assert(#alone == 1 and alone[1] == dungeon, "the dungeon-only drop shows alone")
	end)
	-- One drop on map 1426 was listed twice: the looter saved it with creature 6231, two rollers with the zone alone.
	-- Fails if the roll is listed beside the creature on its map and area, if a roll elsewhere is hidden, if the roll is
	-- missing at Self Found when only a friend saved the creature, if listing changes the saved tables, or if the
	-- recipe's list (tooltip and details) and the item's differ.
	it("an outdoor drop naming its creature hides the roll in its map and area in either layer", function()
		local m = boot(nil)
		m.db.recipeItems[7400] = { 3400 }
		local creature = { kind = "drop", npc = 6231, map = 1426, area = 41, x = 0.5, y = 0.5, count = 1 }
		local function roll(area, map) return { kind = "drop", zone = map or 1426, map = map or 1426, area = area, count = 1 } end
		local function listed(found, shared)
			m.db.found.items[3400], m.db.shared.items[3400] = found, shared
			local recipe = m.GetSources({ recipeID = 7400 })
			local item = m.GetItemSources(3400)
			assert(#recipe == #item, "the recipe's list and the item's differ")
			for index, source in ipairs(item) do assert(recipe[index] == source, "the recipe's list and the item's differ") end
			return item
		end
		for _, case in ipairs({ { name = "same area", zone = roll(41) }, { name = "no area", zone = roll(nil) } }) do
			local zone = case.zone
			for _, layers in ipairs({ { { zone }, { creature } }, { { creature }, { zone } }, { { zone, creature } }, { { creature, zone } } }) do
				local found, shared = layers[1], layers[2]
				local sources = listed(found, shared)
				assert(#sources == 1 and sources[1] == creature, case.name .. ": both present show the creature's drop")
				assert(#found + (shared and #shared or 0) == 2 and m.db.found.items[3400] == found, case.name .. ": the saved tables are unchanged")
			end
		end
		for _, case in ipairs({ { name = "another area", zone = roll(42) }, { name = "another map", zone = roll(41, 1427) } }) do
			local sources = listed({ case.zone }, { creature })
			assert(#sources == 2, case.name .. ": the roll stays listed beside the creature")
		end
		m.options.sourceLevel = m.LEVEL.SELF
		local zone = roll(41)
		local alone = listed({ zone }, { creature })
		assert(#alone == 1 and alone[1] == zone, "at Self Found the roll shows alone")
	end)

	-- 6b. Come across: a chat-linked or nearby-looted recipe is kept with how near it arrived and nothing else.
	-- Fails if a link is missed, a non-recipe is kept, who or where is saved, a farther sighting weakens a nearer one, or a recipe shows below its level.
	describe("come across", function()
		local h, known, chat, met
		it("links are noticed with how near they arrived", function()
			h = boot(nil)
			NUM_BAG_SLOTS = 1
			known = C_TradeSkillUI
			C_TradeSkillUI = { GetTradeSkillLineForRecipe = function(id) return id == 5555 and 202 or nil end }
			load("Heard.lua", h)
			local heard = frames[#frames]
			chat = function(event, text) heard.script(heard, event, text, "Someone-Realm") end
			chat("CHAT_MSG_PARTY", "look |cffffffff|Hitem:1000::::|h[Pattern: Test]|h|r and |Hitem:777::::|h[A Sword]|h")
			chat("CHAT_MSG_CHANNEL", "WTS |Henchant:5555|h[Engineering: Gizmo]|h and |Henchant:4444|h[Not a recipe]|h")
			chat("CHAT_MSG_CHANNEL", "again |Hitem:1000::::|h[Pattern: Test]|h")
			met = h.db.met
			assert(met.items[1000] == 1 and met.recipes[5555] == 1
				and met.items[777] == nil and met.recipes[4444] == nil, "a link in any chat counts at Self Found")
		end)
		it("nothing about who or where is kept", function()
			local onlyLevels = true
			for _, bucket in pairs(met) do for _, value in pairs(bucket) do onlyLevels = onlyLevels and type(value) == "number" end end
			assert(onlyLevels, "nothing about who or where is kept")
		end)
		-- Fails if a link in a public channel or from a stranger counts below Self Found.
		it("every channel counts at Self Found", function()
			chat("CHAT_MSG_WHISPER", "psst |Hitem:1001::::|h[Pattern: Other]|h")
			chat("CHAT_MSG_SAY", "hi |Hitem:1002::::|h[Pattern: Third]|h")
			assert(met.items[1001] == 1 and met.items[1002] == 1, "every channel counts at Self Found")
			C_TradeSkillUI = known
		end)
		-- The line reads the same for a corpse, a chest or a lockbox, so it says nothing of where the recipe came from.
		it("another player's loot line records only a sighting, inside a dungeon too", function()
			LOOT_ITEM = "%s receives loot: %s."
			place.instance = 36
			for _, f in ipairs(frames) do
				if f.events.CHAT_MSG_LOOT then
					f.script(f, "CHAT_MSG_LOOT", "Someone receives loot: |Hitem:1003::::|h[Pattern: Fourth]|h.", "Someone-Realm",
						"", "", "", "", 0, 0, "", 0, 0, "Player-1-00000002")
				end
			end
			place.instance, LOOT_ITEM = nil, nil
			local sighted = met.items[1003]
			met.items[1003] = nil -- the bag spec below counts the items met
			assert(sighted == 1 and h.db.found.items[1003] == nil, "another player's loot line records only a sighting")
		end)
		-- Fails if a recipe item in the bags is not listed at Self Found, or if a non-recipe item or an unanswered tooltip changes anything.
		it("a recipe item in the bags is listed at Self Found", function()
			h.scanned = { [2000] = 6000, [2001] = 6001 }
			h.options.sourceLevel = h.LEVEL.SELF
			local bags = { [0] = { 2000, 777, 5 }, [1] = { 2001 } }
			C_Container = { GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
			  GetContainerItemID = function(bag, slot) return bags[bag][slot] end }
			local heard = frames[#frames]
			local seen = CopyTable(h.db.met.recipes)
			heard.script(heard, "BAG_UPDATE_DELAYED")
			local listed = { recipeID = 6000 }
			h.SummarizeSources(listed)
			local unseen = { recipeID = 6002 }
			h.SummarizeSources(unseen)
			assert(h.db.met.recipes[6000] == 1 and h.db.met.recipes[6001] == 1 and h.IsListed(listed) and not h.IsListed(unseen),
				"a recipe item in the bags is listed at Self Found")
			local items, recipes = 0, 0
			for _ in pairs(h.db.met.items) do items = items + 1 end
			for id in pairs(h.db.met.recipes) do if seen[id] == nil then recipes = recipes + 1 end end
			assert(recipes == 2 and items == 3, "a non-recipe item in the bags records nothing")
		end)
		-- Fails if hovering a recipe item does not list its recipe at Self Found, or hovering a non-recipe item or a tooltip without an item ID records anything.
		it("hovering a recipe item lists it at Self Found", function()
			h.scanned[2002] = 6002
			local hover = tooltipPostCalls[Enum.TooltipDataType.Item]
			local prior = CopyTable(h.db.met.recipes)
			hover({}, { id = 777 })
			hover({}, { id = 5 })
			hover({}, {})
			hover({}, nil)
			local changed = 0
			for id, level in pairs(h.db.met.recipes) do if prior[id] ~= level then changed = changed + 1 end end
			assert(changed == 0, "hovering a non-recipe item or a tooltip without an item ID records nothing")
			hover({}, { id = 2002 })
			local hovered = { recipeID = 6002 }
			h.SummarizeSources(hovered)
			assert(h.db.met.recipes[6002] == 1 and h.IsListed(hovered), "hovering a recipe item lists it at Self Found")
		end)
		-- Fails if a recipe item whose data has not loaded is kept only in memory, so a logout loses the sighting.
		it("a recipe item seen before its data loads is saved and waits for its recipe", function()
			local hover = tooltipPostCalls[Enum.TooltipDataType.Item]
			local taught = h.GetTaughtRecipe
			h.GetTaughtRecipe = function() return nil end
			hover({}, { id = 2003 })
			h.GetTaughtRecipe = taught
			local sighted, waiting = h.db.met.items[2003], h.db.pendingItems[2003]
			h.db.met.items[2003], h.db.pendingItems[2003] = nil, nil
			assert(sighted == 1 and waiting ~= nil, "the sighting is not in the save")
		end)
		-- Fails if closing the auction house after two new recipes of the character's professions does not say one line with 2,
		-- if a recipe already seen or one of another profession is counted, if nothing new says anything, or if a hover with no window open says anything.
		describe("seen line", function()
			local said, bagsOpen
			local function Event(event, ...) frames[#frames].script(frames[#frames], event, ...) end
			it("closing the auction house says one line with the new recipes of the character's professions", function()
				said = {}
				h.toolkit = setmetatable({ Say = function(_, _, line, total) said[#said + 1] = (total == 1 and line.reportOne or line.report):format(total) end },
					{ __index = h.toolkit })
				h.options.alertLevel = h.ALERT.ALL
				h.db.met.recipes[7000], h.db.met.recipes[7001], h.db.met.recipes[7002], h.db.met.recipes[7003] = nil, nil, nil, nil
				bagsOpen = false
				-- Asked first from addon code, IsAnyBagOpen taints the Gamepad UI's bindings (toolkit docs/game.md, D20).
				IsAnyBagOpen = function() error("IsAnyBagOpen asked") end
				ContainerFrameCombinedBags = { IsShown = function() return bagsOpen end, HookScript = function() end }
				GetProfessions = function() return 1 end
				GetProfessionInfo = function() return "Engineering", 0, 1, 75, 0, 0, 202 end
				C_TradeSkillUI.GetTradeSkillLineForRecipe = function(id) return id == 7002 and 333 or 202 end
				local hover = tooltipPostCalls[Enum.TooltipDataType.Item]
				h.scanned[2100], h.scanned[2101], h.scanned[2102] = 7000, 7001, 7002
				hover({}, { id = 2100 })
				Event("AUCTION_HOUSE_CLOSED")
				assert(#said == 0, "a hover with no window open says nothing")
				Event("AUCTION_HOUSE_SHOW")
				hover({}, { id = 2101 })
				chat("CHAT_MSG_PARTY", "|Henchant:7003|h[Gizmo]|h")
				hover({}, { id = 2102 })
				chat("CHAT_MSG_PARTY", "|Henchant:7000|h[Gizmo]|h") -- seen before the window opened
				Event("AUCTION_HOUSE_CLOSED")
				assert(#said == 2 and said[1] == "1 recipe heard from your group!" and said[2] == "1 recipe seen at the auction house!",
					"the linked recipe is the group's, said as the window closes, and the hovered one the auction house's, said " .. tostring(said[1]) .. " x" .. #said)
			end)
			it("a recipe already seen is not counted again, and nothing new says nothing", function()
				said = {}
				local hover = tooltipPostCalls[Enum.TooltipDataType.Item]
				Event("AUCTION_HOUSE_SHOW")
				hover({}, { id = 2101 })
				chat("CHAT_MSG_PARTY", "|Henchant:7000|h[Gizmo]|h")
				Event("AUCTION_HOUSE_CLOSED")
				assert(#said == 0, "nothing new says nothing")
			end)
			-- Fails if a linked profession's or a whisper's line is not as written (docs/voice.md, "Lines"), singular and plural.
			it("a linked profession and a whisper say their own lines", function()
				local cases = {
					{ key = "seenLinked", total = 1, want = "1 recipe read from another crafter!" },
					{ key = "seenLinked", total = 14, want = "14 recipes read from another crafter!" },
					{ key = "heardWhisper", total = 1, want = "1 recipe whispered to you!" },
					{ key = "heardWhisper", total = 3, want = "3 recipes whispered to you!" },
				}
				for _, case in ipairs(cases) do
					local line = h.voice[case.key]
					local text = (case.total == 1 and line.reportOne or line.report):format(case.total)
					assert(text == case.want, ("%s %d says %s"):format(case.key, case.total, text))
				end
			end)
			it("one recipe says the singular, and a window says its own count whichever others are open", function()
				said = {}
				h.scanned[2105] = 7005 -- a recipe item is read once a session, so each case brings its own
				local hover = tooltipPostCalls[Enum.TooltipDataType.Item]
				Event("MAIL_SHOW")
				Event("TRADE_SHOW")
				hover({}, { id = 2105 })
				Event("TRADE_CLOSED")
				assert(#said == 1 and said[1] == "1 recipe seen in a trade!", "the trade, the latest window, was credited and says the singular")
				Event("MAIL_CLOSED")
				assert(#said == 1, "the mailbox saw none")
			end)
			-- Fails if a sent list makes the client build it again while Blizzard's page holds it, is read whole in one frame, or
			-- if what is left when the auction house closes is lost.
			it("a browse is read from Blizzard's page a slice a frame, and the close reads the rest", function()
				said = {}
				local run, clockNow, queued, tick, built = RunNextFrame, debugprofilestop, {}, 0, 0
				RunNextFrame = function(fn) queued[#queued + 1] = fn end
				debugprofilestop = function() tick = tick + 10 return tick end -- every slice ends at its first item
				local results = {}
				for index = 1, 5 do
					h.scanned[2129 + index] = 7029 + index
					results[index] = { itemKey = { itemID = 2129 + index } }
				end
				local house = C_AuctionHouse
				C_AuctionHouse = { GetBrowseResults = function() built = built + 1 return results end }
				AuctionHouseFrame = { BrowseResultsFrame = { browseResults = results } }
				Event("AUCTION_HOUSE_SHOW")
				Event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
				local atEvent = h.db.met.recipes[7030]
				table.remove(queued, 1)()
				local first, second = h.db.met.recipes[7030], h.db.met.recipes[7031]
				-- A new search before the first one's list is read through.
				AuctionHouseFrame.BrowseResultsFrame.browseResults = { table.remove(results) }
				Event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
				-- The next page of a search comes with its own results.
				h.scanned[2135] = 7035
				Event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = { itemID = 2135 } } })
				local atAdded = h.db.met.recipes[7035]
				Event("AUCTION_HOUSE_CLOSED")
				RunNextFrame, debugprofilestop, C_AuctionHouse, AuctionHouseFrame = run, clockNow, house, nil
				for _, fn in ipairs(queued) do fn() end
				assert(built == 0, "the client built the list again")
				assert(atEvent == nil and atAdded == nil and first == 1 and second == nil, "the list was not read a slice a frame")
				assert(#said == 1 and said[1] == "6 recipes seen at the auction house!", "said " .. tostring(said[1]))
			end)
			-- Fails if a window that counted nothing logs its close, or one that counted a recipe or was never open does not.
			it("a window's close is logged only when it counted a recipe or was not open", function()
				local closed = {}
				h.heard = function(event, line)
					if event == "window closed" then closed[#closed + 1] = line end
				end
				h.scanned[2121] = 7021
				local hover = tooltipPostCalls[Enum.TooltipDataType.Item]
				for _, case in ipairs({
					{ name = "nothing counted", events = { "MAIL_SHOW", "MAIL_CLOSED" }, logged = nil },
					{ name = "a recipe counted", events = { "AUCTION_HOUSE_SHOW", 2121, "AUCTION_HOUSE_CLOSED" }, logged = "counted=1" },
					{ name = "never opened", events = { "TRADE_CLOSED" }, logged = "was_open=false" },
				}) do
					closed = {}
					for _, step in ipairs(case.events) do
						if type(step) == "number" then hover({}, { id = step }) else Event(step) end
					end
					local line = closed[1]
					assert(#closed == (case.logged and 1 or 0) and (not case.logged or line:find(case.logged, 1, true)),
						("%s: logged %d, %s"):format(case.name, #closed, tostring(line)))
				end
				h.heard = nil
			end)
			-- Fails if an item whose data loads after the window closes (an auction search lists items the client has not met) is lost.
			it("an item that loads after the window closes still counts, and the line waits for it", function()
				said = {}
				local timers, after = {}, C_Timer.After
				C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
				h.scanned[2107] = nil
				Event("AUCTION_HOUSE_SHOW")
				tooltipPostCalls[Enum.TooltipDataType.Item]({}, { id = 2107 })
				Event("AUCTION_HOUSE_CLOSED")
				assert(#said == 0, "the line waits for the unloaded item")
				h.scanned[2107] = 7007
				frames[#frames].script(frames[#frames], "ITEM_DATA_LOAD_RESULT", 2107, true)
				assert(#said == 1 and said[1] == "1 recipe seen at the auction house!", "the item's recipe counts when its data loads, said " .. tostring(said[1]))
				for _, fn in ipairs(timers) do fn() end
				assert(#said == 1, "the wait running out afterwards says nothing more")
				C_Timer.After = after
			end)
			-- Fails if a window that speaks with an item still unanswered loses the late item, or says a second line for it.
			it("a window that speaks before an item answers keeps the late item without a line", function()
				said = {}
				local timers, after = {}, C_Timer.After
				C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
				h.scanned[2118], h.scanned[2119] = 7018, nil
				Event("AUCTION_HOUSE_SHOW")
				tooltipPostCalls[Enum.TooltipDataType.Item]({}, { id = 2118 })
				tooltipPostCalls[Enum.TooltipDataType.Item]({}, { id = 2119 })
				Event("AUCTION_HOUSE_CLOSED")
				for _, fn in ipairs(timers) do fn() end
				assert(#said == 1 and said[1] == "1 recipe seen at the auction house!", "said " .. tostring(said[1]))
				h.scanned[2119] = 7019
				frames[#frames].script(frames[#frames], "ITEM_DATA_LOAD_RESULT", 2119, true)
				assert(#said == 1 and h.db.met.recipes[7019] ~= nil, "the late item is kept and not said")
				C_Timer.After = after
			end)
			-- Fails if a recipe item that never answers a data request is asked for again on every bag change.
			it("an item that never answers is asked for a few times, not on every bag change", function()
				local asked, request, container = 0, C_Item.RequestLoadItemDataByID, C_Container
				C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
				C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end, GetContainerItemID = function() return 2199 end }
				for _ = 1, 10 do frames[#frames].script(frames[#frames], "BAG_UPDATE_DELAYED") end
				C_Item.RequestLoadItemDataByID, C_Container = request, container
				assert(asked == h.MAX_ITEM_ATTEMPTS, "asked " .. asked .. " times for an item that never answers")
			end)
			-- Fails if a bag item whose data was asked for at login, before the client had it, is never read again once it answers (no window open, so nothing was deferred).
			it("an item that answers after the scan gave up is still read", function()
				local container = C_Container
				C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end, GetContainerItemID = function() return 2200 end }
				for _ = 1, h.MAX_ITEM_ATTEMPTS + 1 do frames[#frames].script(frames[#frames], "BAG_UPDATE_DELAYED") end
				C_Container = container
				assert(h.db.met.recipes[7200] == nil, "nothing is known while the item has not answered")
				h.scanned[2200] = 7200
				frames[#frames].script(frames[#frames], "ITEM_DATA_LOAD_RESULT", 2200, true)
				assert(h.db.met.recipes[7200] ~= nil, "the late answer counts")
			end)
			-- Fails if a bag item met at login, with no window open, is lost when its first request answers.
			it("a bag item that answers its first request at login is read", function()
				said = {}
				local container = C_Container
				C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end, GetContainerItemID = function() return 2201 end }
				frames[#frames].script(frames[#frames], "BAG_UPDATE_DELAYED")
				C_Container = container
				h.scanned[2201] = 7201
				frames[#frames].script(frames[#frames], "ITEM_DATA_LOAD_RESULT", 2201, true)
				assert(h.db.met.recipes[7201] ~= nil and #said == 0, "the first answer was lost, or said: " .. tostring(said[1]))
			end)
			-- Fails if each change of a burst reads the whole bank again, or a bank closed before the read loses what came last.
			it("a burst of bank changes is one read, and a bank closed first is read at the close", function()
				local container, bank, run, queued = C_Container, C_Bank, RunNextFrame, {}
				local reads, held = 0, 2202
				C_Bank = { FetchPurchasedBankTabData = function(kind) if kind == 0 then reads = reads + 1 return { { ID = 6 } } end end }
				Enum.BankType = { Character = 0, Account = 1 }
				C_Container = { GetContainerNumSlots = function() return 1 end, GetContainerItemID = function() return held end }
				h.scanned[2202], h.scanned[2203] = 7202, 7203
				local ok, err = pcall(function()
					Event("BANKFRAME_OPENED")
					RunNextFrame = function(fn) queued[#queued + 1] = fn end
					reads = 0
					for _ = 1, 5 do Event("PLAYERBANKSLOTS_CHANGED") end
					for _, fn in ipairs(queued) do fn() end
					assert(reads == 1, "five changes cost " .. reads .. " reads")
					held = 2203
					Event("PLAYERBANKSLOTS_CHANGED")
					Event("BANKFRAME_CLOSED")
					assert(h.db.met.recipes[7203] ~= nil, "the last change before the close was lost")
				end)
				C_Container, C_Bank, RunNextFrame, Enum.BankType = container, bank, run, nil
				for _, fn in ipairs(queued) do fn() end -- what the close left for the next frame
				assert(ok, err)
			end)
			it("closing the bags says the line when only the bags saw the recipe", function()
				said = {}
				h.scanned[2106] = 7006
				bagsOpen = true
				tooltipPostCalls[Enum.TooltipDataType.Item]({}, { id = 2106 })
				Event("BAG_CLOSED")
				assert(#said == 0, "an open bag keeps the count")
				bagsOpen = false
				Event("BAG_CLOSED")
				assert(#said == 1 and said[1] == "1 recipe seen in your bags!", "closing the last bag says the line")
			end)
			-- Fails if a recipe bought from a vendor is said twice: "Extraction complete!" at the vendor, then "1 recipe seen!" from the bags (2026-11-28).
			it("a recipe whose source is recorded is not counted as seen", function()
				said = {}
				h.scanned[2109] = 7009
				h.ResetRecipeItems()
				h.db.found.items[2109] = { { kind = "vendor", npc = 1 } }
				bagsOpen = true
				tooltipPostCalls[Enum.TooltipDataType.Item]({}, { id = 2109 })
				bagsOpen = false
				Event("BAG_CLOSED")
				h.db.found.items[2109] = nil
				assert(#said == 0, "a recipe with a recorded source says nothing, said " .. tostring(said[1]))
			end)
			-- Fails if the auction house's close is silent while the bags it opened are still open (Deck, 2026-11-26: 150 recipes, no line).
			it("the auction house says its count when it closes with the bags still open", function()
				said = {}
				h.scanned[2108] = 7008
				bagsOpen = true
				Event("AUCTION_HOUSE_SHOW")
				tooltipPostCalls[Enum.TooltipDataType.Item]({}, { id = 2108 })
				Event("AUCTION_HOUSE_CLOSED")
				assert(#said == 1 and said[1] == "1 recipe seen at the auction house!", "the auction count is said with the bags open")
				bagsOpen = false
				Event("BAG_CLOSED")
				assert(#said == 1, "the bags saw none of their own")
			end)
		end)
		-- Other players' finds added to the shared layer: one line at the next transition for the sources new to it.
		describe("shared line", function()
			local said, lineFor
			local function Event(event) frames[#frames].script(frames[#frames], event) end
			local function Transition() Event("ZONE_CHANGED_NEW_AREA") end
			local function Teach(itemID, recipeID) h.scanned[itemID] = recipeID end
			-- Sets the client's globals, so it runs on the real global table.
			local Begin = real(function()
				h.options.alertLevel = h.ALERT.SOURCES
				GetProfessions = function() return 1 end
				GetProfessionInfo = function() return "Tailoring", 0, 1, 75, 0, 0, 197 end
				lineFor = {}
				C_TradeSkillUI.GetTradeSkillLineForRecipe = function(id) return lineFor[id] or 197 end
				Transition() -- says whatever earlier specs left in the bucket
				said = {}
				h.toolkit = setmetatable({ Say = function(_, _, line, first, ...)
					said[#said + 1] = (first == 1 and line.reportOne or line.report):format(first, ...)
				end }, { __index = h.toolkit })
			end)
			-- Fails if Chat Alerts at None hides the upgrade line, or if it comes twice in a session. The toolkit compares the releases
			-- (its tests/share_spec.lua) and News says it once.
			it("a player on a newer release says the upgrade line once, whatever Chat Alerts says", function()
				Begin()
				h.options.alertLevel = h.ALERT.OFF
				h.share.newer = true
				Transition()
				assert(#said == 1 and said[1] == "Newer model detected! Upgrade available!", "said " .. tostring(said[1]))
				Transition()
				assert(#said == 1, "it was said twice")
			end)
			-- Fails if a message says its line at once, if two friends' messages say two lines, or if the count or the tail is wrong.
			it("messages from two friends say nothing as they come and one line at the next transition", function()
				Begin()
				local level = h.options.sourceLevel
				h.options.sourceLevel = h.LEVEL.FRIENDS
				Teach(2300, 7300); Teach(2301, 7301); Teach(2302, 7302)
				h.ResetRecipeItems()
				h.db.met.recipes[7301] = h.LEVEL.SELF -- come across, with no source: the message traces it
				Hear(h, TextOf("v", 9300, 2300) .. ";" .. TextOf("d", 9301, 2301, "....10"), "one")
				Hear(h, TextOf("q", 9302, 2302) .. ";" .. TextOf("v", 9300, 2300, "13p"), "other")
				assert(#said == 0, "said as it came: " .. tostring(said[1]))
				Transition()
				assert(#said == 1 and said[1] == "Signal received! 3 sources siphoned from friends! 1 recipe traced!",
					"one line for both, said " .. tostring(said[1]) .. " x" .. #said)
				Transition()
				h.options.sourceLevel = level
				assert(#said == 1, "the bucket is empty once said")
			end)
			-- Fails if friends' finds a player chose not to see are announced, or are dropped instead of kept for later.
			it("friends' finds at Self Found are kept without a line", function()
				Begin()
				local level = h.options.sourceLevel
				h.options.sourceLevel = h.LEVEL.SELF
				Teach(2303, 7303)
				h.ResetRecipeItems()
				Hear(h, TextOf("v", 9303, 2303))
				Transition()
				local quiet, hidden = #said == 0, #h.GetItemSources(2303) == 0
				h.options.sourceLevel = h.LEVEL.FRIENDS
				Transition()
				local shown = #h.GetItemSources(2303) == 1
				h.options.sourceLevel = level
				assert(quiet and #said == 0, "said " .. tostring(said[1]))
				assert(hidden and shown, "hidden at Self Found " .. tostring(hidden) .. ", shown at Friends " .. tostring(shown))
			end)
			-- Fails if the count leaves out a source new to the shared layer (one for a recipe of a profession the character
			-- lacks, or one the player found too: 311 finds said "1 source", 2026-12), or counts a find that adds none to it:
			-- a refresh of a shared source, one past the recipe's cap or a refused one. The tail counts a recipe come across
			-- with no source the player can see, whatever its profession, once it gets one the player can see: never for the
			-- other faction's NPC, which the list leaves out.
			it("the shared line counts every source new to the shared layer, whatever the profession", function()
				local cases = {
					{ name = "new, outside the professions", want = "Signal received! 3 sources siphoned from friends! 1 recipe traced!",
						text = TextOf("v", 9310, 2310) .. ";" .. TextOf("q", 9311, 2311) .. ";" .. TextOf("d", 9312, 2312, "....10") },
					{ name = "the other faction's vendor", want = "Signal received! 1 source siphoned from friends!",
						text = TextOf("v", 9317, 2311, "..h") },
					{ name = "the other faction's, then this faction's", want = "Signal received! 2 sources siphoned from friends! 1 recipe traced!",
						text = TextOf("v", 9318, 2311, "..h") .. ";" .. TextOf("v", 9319, 2311, "..a") },
					{ name = "found by the player too", want = "Signal received! 1 source siphoned from friends!",
						text = TextOf("v", 9313, 2313) },
					{ name = "a refresh", text = TextOf("v", 9314, 2314, "13p.czbf") },
					{ name = "past the cap", text = TextOf("v", 9399, 2315) },
					{ name = "refused", text = TextOf("v", 9316, 2313, "....14") },
				}
				local level = h.options.sourceLevel
				for _, case in ipairs(cases) do
					Begin()
					h.options.sourceLevel = h.LEVEL.FRIENDS
					Teach(2310, 7310); Teach(2311, 7311); Teach(2312, 7312); Teach(2313, 7313); Teach(2314, 7314); Teach(2315, 7315)
					h.ResetRecipeItems()
					for id = 7310, 7315 do lineFor[id] = 333 end -- a profession the character lacks
					h.db.met.recipes[7311] = h.LEVEL.SELF
					h.db.found.items[2313] = { { kind = "vendor", npc = 9313 } }
					h.db.shared.items[2314] = { { kind = "vendor", npc = 9314 } }
					h.db.shared.items[2315] = {}
					for index = 1, 64 do h.db.shared.items[2315][index] = { kind = "vendor", npc = 9400 + index } end
					Hear(h, case.text)
					Transition()
					assert(#said == (case.want and 1 or 0) and said[1] == case.want, case.name .. ": said " .. tostring(said[1]))
					h.db.met.recipes[7311], h.db.found.items[2313] = nil, nil
					for id = 2310, 2315 do h.db.shared.items[id] = nil end
				end
				h.options.sourceLevel = level
			end)
			-- Fails if a player who was not there hears two sources for one listed drop: a friend's creature and another's
			-- roll arriving by sharing, in either order, in one message or two; or if a roll in another area is not counted.
			it("a shared drop and its shared twin count as one source", function()
				local twins = {
					{ name = "dungeon", named = { "d", 9330, "....10" }, place = { "i", 36 }, count = 1 },
					{ name = "zone", named = { "d", 9331, "13p...14" }, place = { "z", 1429, "...14" }, count = 1 },
					{ name = "zone, no area", named = { "d", 9332, "13p...14" }, place = { "z", 1429 }, count = 1 },
					{ name = "two rolls, one with no area", named = { "z", 1429 }, place = { "z", 1429, "...14" }, count = 1 },
					{ name = "another area", named = { "d", 9333, "13p...14" }, place = { "z", 1429, "...15" }, count = 2 },
				}
				local item, level = 900000, h.options.sourceLevel -- past every item of the seed
				for _, case in ipairs(twins) do
					for _, order in ipairs({ { case.named, case.place }, { case.place, case.named } }) do
						for _, parts in ipairs({ 1, 2 }) do
							Begin()
							item = item + 1
							Teach(item, item + 5000)
							h.ResetRecipeItems()
							h.db.met.recipes[item + 5000] = h.LEVEL.SELF
							h.options.sourceLevel = h.LEVEL.FRIENDS
							local first, second = TextOf(order[1][1], order[1][2], item, order[1][3]), TextOf(order[2][1], order[2][2], item, order[2][3])
							if parts == 1 then Hear(h, first .. ";" .. second) else Hear(h, first); Hear(h, second) end
							Transition()
							local want = ("Signal received! %d %s siphoned from friends! 1 recipe traced!"):format(case.count,
								case.count == 1 and "source" or "sources")
							assert(#said == 1 and said[1] == want, ("%s, %d messages: said %s"):format(case.name, parts, tostring(said[1])))
						end
					end
				end
				h.options.sourceLevel = level
			end)
			-- Fails if a line is said with Chat Alerts off, or its count is kept to be said once they are turned on.
			it("with chat alerts off nothing is said, and nothing is kept for later", function()
				Begin()
				h.options.alertLevel = h.ALERT.OFF
				Teach(2320, 7320)
				Hear(h, TextOf("v", 9320, 2320))
				Transition()
				assert(#said == 0, "nothing is said with alerts off")
				h.options.alertLevel = h.ALERT.SOURCES
				Transition()
				assert(#said == 0, "the count was dropped at the transition, said " .. tostring(said[1]))
			end)
		end)
		-- Fails if a linked profession is walked once from its first snapshot: a recipe whose info had not loaded, or one the list
		-- gained on a later update, was never met at Self Found.
		it("a linked profession is walked again on the list update until every recipe answered", function()
			local priorClient, nextFrame = C_TradeSkillUI, RunNextFrame
			local ids, loadedInfo = { 8001, 8002 }, { [8001] = true }
			RunNextFrame = function(fn) fn() end
			C_TradeSkillUI = { IsTradeSkillReady = function() return true end, IsTradeSkillLinked = function() return true end,
			  IsTradeSkillGuild = function() return false end, IsTradeSkillGuildMember = function() return false end,
			  GetAllRecipeIDs = function() return ids end, GetTradeSkillLineForRecipe = function() return 202 end,
			  GetRecipeInfo = function(id) return loadedInfo[id] and { recipeID = id, name = "R" .. id, learned = true } or nil end }
			local heard = frames[#frames]
			local ok, err = pcall(function()
				heard.script(heard, "TRADE_SKILL_SHOW")
				assert(h.db.met.recipes[8001] and not h.db.met.recipes[8002], "the recipe with no info yet is not met, and not passed over")
				loadedInfo[8002], loadedInfo[8003] = true, true
				ids = { 8001, 8002, 8003 }
				heard.script(heard, "TRADE_SKILL_LIST_UPDATE")
				assert(h.db.met.recipes[8002] and h.db.met.recipes[8003], "the list update walks it again")
			end)
			C_TradeSkillUI, RunNextFrame = priorClient, nextFrame
			assert(ok, err)
		end)
		-- Fails if a recipe table with no name counts as answered: the walk ended and the recipe was never met at Self Found.
		it("a linked profession's recipe info without a name is not an answer", function()
			local priorClient, nextFrame = C_TradeSkillUI, RunNextFrame
			local named = false
			RunNextFrame = function(fn) fn() end
			C_TradeSkillUI = { IsTradeSkillReady = function() return true end, IsTradeSkillLinked = function() return true end,
			  IsTradeSkillGuild = function() return false end, IsTradeSkillGuildMember = function() return false end,
			  GetAllRecipeIDs = function() return { 8101 } end, GetTradeSkillLineForRecipe = function() return 202 end,
			  GetRecipeInfo = function(id) return { recipeID = id, name = named and "R" or nil, learned = true } end }
			local heard = frames[#frames]
			local ok, err = pcall(function()
				heard.script(heard, "TRADE_SKILL_SHOW")
				assert(not h.db.met.recipes[8101], "not met while its name has not loaded")
				named = true
				heard.script(heard, "TRADE_SKILL_LIST_UPDATE")
				assert(h.db.met.recipes[8101], "walked again, since the nameless table was not an answer")
			end)
			C_TradeSkillUI, RunNextFrame = priorClient, nextFrame
			assert(ok, err)
		end)
		-- Fails if an id the list gained after the walk's snapshot is dropped once every snapshot id answered.
		it("a linked profession's id gained during the walk is read on the next list update", function()
			local priorClient, nextFrame = C_TradeSkillUI, RunNextFrame
			local ids = { 8201 }
			RunNextFrame = function(fn) fn() end
			C_TradeSkillUI = { IsTradeSkillReady = function() return true end, IsTradeSkillLinked = function() return true end,
			  IsTradeSkillGuild = function() return false end, IsTradeSkillGuildMember = function() return false end,
			  GetAllRecipeIDs = function() return ids end, GetTradeSkillLineForRecipe = function() return 202 end,
			  GetRecipeInfo = function(id)
				  if id == 8201 then ids = { 8201, 8202 } end -- the list grows while the walk runs
				  return { recipeID = id, name = "R" .. id, learned = true }
			  end }
			local heard = frames[#frames]
			local ok, err = pcall(function()
				heard.script(heard, "TRADE_SKILL_SHOW")
				assert(not h.db.met.recipes[8202], "not in the snapshot")
				heard.script(heard, "TRADE_SKILL_LIST_UPDATE")
				assert(h.db.met.recipes[8202], "read on the next list update")
			end)
			C_TradeSkillUI, RunNextFrame = priorClient, nextFrame
			assert(ok, err)
		end)
		-- Fails if the show, the source change or a list update during a walk starts it over: each recipe was read again from the first.
		it("a linked profession's events join the walk that is running", function()
			local priorClient, nextFrame, clockNow = C_TradeSkillUI, RunNextFrame, debugprofilestop
			local queued, reads, tick = {}, 0, 0
			RunNextFrame = function(fn) queued[#queued + 1] = fn end
			debugprofilestop = function() tick = tick + 10 return tick end -- one recipe a frame
			C_TradeSkillUI = { IsTradeSkillReady = function() return true end, IsTradeSkillLinked = function() return true end,
			  IsTradeSkillGuild = function() return false end, IsTradeSkillGuildMember = function() return false end,
			  GetAllRecipeIDs = function() return { 8401, 8402, 8403, 8404 } end, GetTradeSkillLineForRecipe = function() return 202 end,
			  GetRecipeInfo = function(id) reads = reads + 1 return { recipeID = id, name = "R", learned = true } end }
			local heard = frames[#frames]
			local ok, err = pcall(function()
				for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_LIST_UPDATE" }) do heard.script(heard, event) end
				local frame = 0
				while #queued > 0 and frame < 50 do
					frame = frame + 1
					local due = queued
					queued = {}
					for _, fn in ipairs(due) do fn() end
					if frame == 2 then heard.script(heard, "TRADE_SKILL_LIST_UPDATE") end
				end
				assert(h.db.met.recipes[8404], "the walk did not reach the last recipe")
				assert(reads == 4, "four recipes were read " .. reads .. " times")
			end)
			C_TradeSkillUI, RunNextFrame, debugprofilestop = priorClient, nextFrame, clockNow
			for _, fn in ipairs(queued) do fn() end
			assert(ok, err)
		end)
		-- Fails if a recipe that never answers keeps every list update walking the whole profession again, forever.
		it("a linked profession's walk ends after passes that find no more answers", function()
			local priorClient, nextFrame = C_TradeSkillUI, RunNextFrame
			local reads = 0
			RunNextFrame = function(fn) fn() end
			C_TradeSkillUI = { IsTradeSkillReady = function() return true end, IsTradeSkillLinked = function() return true end,
			  IsTradeSkillGuild = function() return false end, IsTradeSkillGuildMember = function() return false end,
			  GetAllRecipeIDs = function() return { 8301, 8302 } end, GetTradeSkillLineForRecipe = function() return 202 end,
			  GetRecipeInfo = function(id)
				  reads = reads + 1
				  if id == 8301 then return { recipeID = id, name = "R", learned = true } end
			  end }
			local heard = frames[#frames]
			local ok, err = pcall(function()
				heard.script(heard, "TRADE_SKILL_SHOW")
				for _ = 1, 20 do heard.script(heard, "TRADE_SKILL_LIST_UPDATE") end
				assert(h.db.met.recipes[8301], "what answered is kept")
				local settled = reads
				for _ = 1, 5 do heard.script(heard, "TRADE_SKILL_LIST_UPDATE") end
				assert(reads == settled, "no walk after the cap: " .. (reads - settled) .. " more reads")
				assert(settled <= 10, "a few passes only: " .. settled .. " reads")
			end)
			C_TradeSkillUI, RunNextFrame = priorClient, nextFrame
			assert(ok, err)
		end)
	end)

	-- 6c. The unlearned recipes panel, built on the Steam Deck as a prototype.
	describe("panel", function()
		local outgoingRegistered, pns, queue, buttons, traces, init, Fake, inLine, learnedIDs, clientDifficulty, clientCapped, skillRank
		local made = {} -- every stand-in frame, in creation order
		local strings = {} -- every stand-in font string
		local blocked = {} -- frames made under the window in combat: each showed the blocked-action message in the game
		local function Flush() while #queue > 0 do table.remove(queue, 1)() end end
		-- The caller lifts the lockdown first, as the game does before the event: a global set here would not reach the spec's.
		local function CombatEnds()
			for index = 1, #made do
				local scripts = rawget(made[index], "scripts")
				if scripts and scripts.OnEvent then scripts.OnEvent(made[index], "PLAYER_REGEN_ENABLED") end
			end
			Flush()
		end
		local function Names()
			local names = {}
			for _, button in ipairs(buttons) do if button:IsShown() and rawget(button, "recipe") then names[#names + 1] = button.Label.text end end
			table.sort(names)
			return names
		end
		local function Bands()
			local bands = {}
			for _, button in ipairs(buttons) do if button:IsShown() and rawget(button, "band") then bands[#bands + 1] = button.band end end
			table.sort(bands)
			return bands
		end
		local function Builds()
			local builds = 0
			for _, line in ipairs(traces) do if line:find("list shown ", 1, true) then builds = builds + 1 end end
			return builds
		end
		local realCreateFrame
		-- The panel's files, in the order the TOC loads them: the loader fails if the TOC puts them in another.
		local PANEL_FILES = { "Ranks.lua", "Navigation.lua", "List.lua", "Details.lua", "Panel.lua" }
		local function LoadPanelFiles(ns)
			local order = {}
			for line in io.lines(repo .. "/RecipeVacuum.toc") do
				local file = line:gsub("\\", "/"):match("^(.-%.lua)%s*$")
				for _, name in ipairs(PANEL_FILES) do if file == name then order[#order + 1] = name end end
			end
			assert(table.concat(order, ",") == table.concat(PANEL_FILES, ","), "the TOC loads the panel's files in the loader's order")
			for _, file in ipairs(PANEL_FILES) do load(file, ns) end
		end
		it("loads on a stand-in window", function()
			-- Blizzard_SharedXMLBase/Mixin.lua, but a key the target already has fails: a mixin must not replace a frame's or its template's own.
			function Mixin(object, ...)
				for index = 1, select("#", ...) do
					for key, value in pairs((select(index, ...))) do
						assert(rawget(object, key) == nil, "a mixin overwrites a key the target already has: " .. tostring(key))
						object[key] = value
					end
				end
				return object
			end
			function CreateFromMixins(...) return Mixin({}, ...) end
			function CreateAndInitFromMixin(mixin, ...)
				local object = CreateFromMixins(mixin)
				object:Init(...)
				return object
			end
			pns = boot(nil)
			realCreateFrame = CreateFrame
			queue, buttons, traces = {}, {}, {}
			local meta = {}
			meta.__index = function(_, key)
				if key == "IsShown" then return function(o) local parent = rawget(o, "parent"); return rawget(o, "shown") ~= false and (not parent or parent:IsShown()) end end
				if key == "Show" or key == "Hide" then return function(o) o.shown = key == "Show" end end
				if key == "SetParent" then return function(o, parent) o.parent = parent end end
				if key == "SetAlpha" then return function(o, alpha) o.alpha = alpha end end
				if key == "GetAlpha" then return function(o) return rawget(o, "alpha") or 1 end end
				if key == "GetNumPoints" then return function() return 0 end end
				if key == "GetParent" then return function(o) return rawget(o, "parent") end end
				if key == "SetShown" then return function(o, v) o.shown = v end end
				if key == "SetWidth" then return function(o, v) o.width = v end end
				if key == "SetSize" then return function(o, width, height) o.width, o.height = width, height end end
				if key == "SetHitRectInsets" then return function(o, left, right, top, bottom) o.hitInsets = { left, right, top, bottom } end end
				-- Points are kept so a spec can lay frames out across the window, as the engine would.
				if key == "SetPoint" then return function(o, ...) local points = rawget(o, "points") or {}; o.points = points; points[#points + 1] = { ... } end end
				if key == "ClearAllPoints" then return function(o) o.points = nil end end
				if key == "SetAllPoints" then return function(o) o.fills = true end end
				if key == "SetNormalTexture" then return function(o, file) o.normal = file end end
				if key == "SetButtonState" then return function(o, state, locked) o.buttonState, o.buttonLocked = state, locked end end
				if key == "SetChecked" then return function(o, checked) o.checked = checked end end
				-- A texture holds one art: an atlas or a file, the last set.
				if key == "SetAtlas" then return function(o, atlas, useAtlasSize) o.atlas, o.file, o.atlasSize = atlas, nil, useAtlasSize end end
				if key == "SetTexture" then return function(o, file) o.file, o.atlas = file, nil end end
				if key == "SetBlendMode" then return function(o, mode) o.blend = mode end end
				if key == "SetCheckedTexture" then return function(o, texture) o.checkedTexture = texture end end
				if key == "SetText" then return function(o, v) o.text = v end end
				if key == "SetTextColor" then return function(o, red, green, blue) o.textColor = { red, green, blue } end end
				if key == "GetText" then return function(o) return rawget(o, "text") or "" end end
				if key == "SetScript" or key == "HookScript" then return function(o, name, fn)
					local scripts = rawget(o, "scripts") or {}
					o.scripts = scripts
					local earlier = key == "HookScript" and scripts[name]
					scripts[name] = earlier and function(...) earlier(...); fn(...) end or fn -- a hook runs after what was there
				end end
				if key == "CreateFontString" or key == "CreateTexture" or key == "CreateMaskTexture" or key == "GetFontString" then return function(o) local f = Fake(o); strings[#strings + 1] = f; return f end end
				if key == "GetStringHeight" or key == "GetUnboundedStringWidth" then return function() return 0 end end
				if key == "GetFrameLevel" then return function() return 1 end end
				return function() end
			end
			function Fake(parent) return setmetatable({ parent = parent }, meta) end
			-- The parts Blizzard's recipe list templates create (Blizzard_ProfessionsRecipeList.xml).
			local parts = {
				ProfessionsRecipeListRecipeTemplate = { "Label", "Count", "SkillUps", "LockedIcon" },
				ProfessionsRecipeListCategoryTemplate = { "RankBar", "ButtonText" },
				ScrollFrameTemplate = { "ScrollBar" },
				-- Blizzard_SharedXML SharedUIPanelTemplates.xml: the portrait frame's close button, background and top streaks.
				PortraitFrameTemplate = { "CloseButton", "Bg", "TopTileStreaks" },
				ProfessionsButtonTemplate = { "Icon", "IconBorder" }, -- Blizzard_ProfessionsTemplates.xml:42
			}
			CreateFrame = function(kind, _, parent, template)
				-- Blizzard's navigation refreshes the window's buttons for a frame made under it, through a call combat refuses
				-- (Blizzard_GamepadSmartNavigation/SmartNavigation.lua:260, SecureHelper.lua:182).
				local under = parent
				while under and under ~= ProfessionsFrame do under = type(under) == "table" and rawget(under, "parent") or nil end
				if under and InCombatLockdown() then blocked[#blocked + 1] = template or kind end
				local f = Fake(parent)
				made[#made + 1] = f
				if kind == "Button" then f.shown = true; buttons[#buttons + 1] = f end
				for _, key in ipairs(parts[template] or {}) do f[key] = Fake(f) end
				-- Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml:136: the mark the window's Y menu answers to.
				if template == "ProfessionsRecipeListRecipeTemplate" then f.buttonContext = "ButtonContext_ProfessionsRecipeButton" end
				-- Blizzard_GamepadSharedUtility/InputPrompts/ScrollBarHint.lua: the hint moves under the frame it is given.
				if template == "GamepadScrollBarHintTemplate" then f.SetOwner = function(self, owner) self:SetParent(owner) end end
				if template == "ScrollFrameTemplate" then
					-- A scroll frame with a view of 400 and the child's height as its range, as the engine's methods answer.
					f.viewHeight, f.offset = 400, 0
					f.GetHeight = function(self) return rawget(self, "viewHeight") end
					f.GetVerticalScroll = function(self) return rawget(self, "offset") end
					f.GetVerticalScrollRange = function(self)
						local child = rawget(self, "child")
						return math.max(0, (child and child.height or 0) - rawget(self, "viewHeight"))
					end
					f.SetScrollChild = function(self, child)
						self.child = child
						child.SetHeight = function(frame, height) frame.height = height end
						child.GetHeight = function(frame) return rawget(frame, "height") or 0 end
					end
					f.SetVerticalScroll = function(self, value)
						self.offset = value
						local script = rawget(self, "scripts") and self.scripts.OnVerticalScroll
						if script then script(self, value) end
					end
				end
				if rawget(f, "ButtonText") then f.ButtonText.GetStringWidth = function() return 0 end end
				if rawget(f, "Label") then f.Label.GetStringWidth, f.Count.GetStringWidth = function() return 0 end, function() return 0 end end
				if rawget(f, "Rank") then f.Rank.Text = Fake(f.Rank) end
				if rawget(f, "SkillUps") then
					f.SkillUps.Icon, f.SkillUps.Text = Fake(f.SkillUps), Fake(f.SkillUps)
					f.SkillUps.Icon.SetAtlas = function(self, atlas) self.atlas = atlas end
				end
				return f
			end
			C_AddOns = { GetAddOnMetadata = Metadata, IsAddOnLoaded = function() return true end }
			RunNextFrame = function(fn) queue[#queue + 1] = fn end
			-- Blizzard_SharedXMLBase/Pools.lua, CreateUnsecuredFramePool: acquire reuses a released frame or makes one (reset with new = true).
			function CreateUnsecuredFramePool(frameType, parent, template, reset)
				local pool, active, idle = {}, {}, {}
				function pool:Acquire()
					local frame, new = table.remove(idle), false
					if not frame then frame, new = CreateFrame(frameType, nil, parent, template), true; reset(pool, frame, true) end
					active[frame] = true
					return frame, new
				end
				function pool:Release(frame)
					assert(active[frame], "released a frame that is not active")
					active[frame] = nil
					reset(pool, frame)
					idle[#idle + 1] = frame
				end
				function pool:GetNumActive() local n = 0 for _ in pairs(active) do n = n + 1 end return n end
				return pool
			end
			-- A timer waits its turn behind the frames, as in the game; run at once, the pool's wait for a build recursed with no frame between.
			C_Timer.After = function(_, fn) queue[#queue + 1] = fn end
			Enum.TradeskillRelativeDifficulty = { Optimal = 0, Medium = 1, Easy = 2, Trivial = 3 }
			Enum.UITextureSliceMode = { Stretched = 0, Tiled = 1 } -- UITextureConstantsDocumentation.lua
			local color = { GetRGB = function() return 1, 1, 1 end }
			color.WrapTextInColorCode = function(_, text) return text end
			-- Distinct colors, so a spec can tell what a row's number was given.
			local function Color(red, green, blue) return { GetRGB = function() return red, green, blue end, WrapTextInColorCode = color.WrapTextInColorCode } end
			HIGHLIGHT_FONT_COLOR, DISABLED_FONT_COLOR, NORMAL_FONT_COLOR = color, Color(0.5, 0.5, 0.5), Color(1, 0.82, 0)
			DIFFICULT_DIFFICULTY_COLOR, FAIR_DIFFICULTY_COLOR = Color(1, 0.5, 0.25), Color(1, 1, 0)
			EASY_DIFFICULTY_COLOR, TRIVIAL_DIFFICULTY_COLOR = Color(0.25, 0.75, 0.25), Color(0.5, 0.5, 0.5)
			CaseAccentInsensitiveParse = function(text) return text:lower() end
			GetUIPanel = function() return nil end
			InCombatLockdown = function() return false end
			hooksecurefunc = function(owner, name, fn)
				if type(owner) == "string" then return end
				local original = owner[name]
				owner[name] = function(...) original(...); fn(...) end
			end
			C_Texture = { GetAtlasInfo = function() return nil end }
			debugprofilestop = os.clock
			ProfessionsFrame = Fake()
			ProfessionsFrame.CraftingPage = Fake(ProfessionsFrame)
			ProfessionsFrame.CraftingPage.Init = function() end
			ProfessionsFrame.CraftingPage.RecipeList = Fake(ProfessionsFrame.CraftingPage)
			ProfessionsFrame.CraftingPage.RecipeList.SearchBox = Fake()
			-- The window's overview tab the panel is placed beside (Camelot/Blizzard_ProfessionsFrame.xml).
			ProfessionsFrame.ProfessionsOverviewTab = Fake(ProfessionsFrame)
			-- The header the toggle is placed in, left edges and widths from the XML: the rank bar at 110 (Camelot/Blizzard_ProfessionsCrafting.lua),
			-- 453 wide (Blizzard_ProfessionsRankBar.xml), the link button 23 wide, 2 px over its right end (Blizzard_ProfessionsCrafting.xml).
			local page = ProfessionsFrame.CraftingPage
			page.RankBar = Fake(page)
			page.RankBar.left, page.RankBar.width = 110, 453
			page.LinkButton = Fake(page)
			page.LinkButton.left, page.LinkButton.width = 110 + 453 - 2, 23
			Professions = { InLocalCraftingMode = function() return true end, GetFirstRecipe = function(r) return r end,
				SetupOutputIconCommon = function() end, GetProfessionBackgroundAtlas = function() end }
			TextureKitConstants = { IgnoreAtlasSize = 1 }
			-- The details: every list opens with a recipe chosen, so every panel spec draws them.
			PlaySound, SOUNDKIT = function() end, { UI_90_BLACKSMITHING_TREEITEMCLICK = 1 }
			ChatFrameUtil = { TryInsertChatLink = function() end } -- no Shift held
			ItemUtil = { GetItemHyperlink = function(id) return "item:" .. id end }
			ITEM_MIN_SKILL, TRADESKILL_REAGENT_COUNT, PROFESSIONS_REAGENT_CONTAINER_LABEL, PROFESSIONS_CATEGORY_UNLEARNED = "%s %d", "%d/%d", "Reagents:", "Unlearned"
			RED_FONT_COLOR, GameTooltip_Hide = HIGHLIGHT_FONT_COLOR, function() end
			-- The trainer filter's words and colors (Blizzard_TrainerUI.lua:263-265), and a learned recipe's color, each its own.
			AVAILABLE, UNAVAILABLE, USED = "Available", "Unavailable", "Already Known"
			SOURCES = "Sources" -- the Professions filter's Sources title (Blizzard_Professions.lua:1264)
			CONTEXT_ACTION_LABEL_RESET_FILTERS = "Reset Filters"
			GREEN_FONT_COLOR, GRAY_FONT_COLOR, PROFESSION_RECIPE_COLOR = Color(0, 1, 0), Color(0.6, 0.6, 0.6), Color(1, 0.82, 0)
			Enum.CraftingReagentType = { Basic = 1 }
			WowStyle1FilterDropdownStateEnabled = "classic"
			C_Item = C_Item or {}
			C_Item.GetItemCount = C_Item.GetItemCount or function() return 0 end
			C_Item.GetItemNameByID = C_Item.GetItemNameByID or function(id) return "Reagent " .. id end
			C_Item.GetItemIconByID = C_Item.GetItemIconByID or function() return 1 end
			C_Item.GetItemQualityByID = C_Item.GetItemQualityByID or function() return 1 end
			C_Item.RequestLoadItemDataByID = C_Item.RequestLoadItemDataByID or function() end
			-- Four unlearned recipes: a known source, come across near, come across far, never seen.
			local recipes = { [101] = "Plans: Sourced", [102] = "Plans: Near", [103] = "Plans: Far", [104] = "Plans: Unseen",
			  [105] = "Plans: No Skill", [106] = "Plans: Later Expansion", [107] = "Plans: High" }
			clientDifficulty, clientCapped = {}, {} -- what the client answers per recipe, set by the skill-up test
			inLine = { [106] = 999 } -- every other recipe is in the open skill line
			learnedIDs = {} -- recipes the character knows, set by the discovery bar's test
			C_TradeSkillUI = { IsTradeSkillReady = function() return true end, IsDataSourceChanging = function() return false end,
			  GetRecipeLink = function(id) return "recipe:" .. id end,
			  GetProfessionInfoBySkillLineID = function(line) return { professionID = line } end,
			  GetAllRecipeIDs = function()
				  local ids = { 101, 102, 103, 104, 105, 106, 107 }
				  for id in pairs(learnedIDs) do ids[#ids + 1] = id end
				  return ids
			  end,
			  GetRecipeInfo = function(id) if learnedIDs[id] then return { recipeID = id, name = "Known " .. id, categoryID = 1, learned = true } end
				  return { recipeID = id, name = recipes[id], categoryID = 1, learned = false, maxTrivialLevel = id, icon = 1,
				  relativeDifficulty = clientDifficulty[id] or Enum.TradeskillRelativeDifficulty.Trivial, canSkillUp = clientDifficulty[id] ~= nil and not clientCapped[id] } end,
			  IsRecipeInSkillLine = function(id, line) return (inLine[id] or line) == line end,
			  GetCategoryInfo = function() return { categoryID = 1, name = "Category", uiOrder = 1 } end,
			  GetOnlyShowMakeableRecipes = function() return false end, GetShowUnlearned = function() return true end,
			  GetOnlyShowSkillUpRecipes = function() return false end, GetOnlyShowFirstCraftRecipes = function() return false end,
			  GetRecipeSchematic = function() return nil end, GetTradeSkillLineForRecipe = function() return 164 end,
			  IsTradeSkillLinked = function() return false end, IsTradeSkillGuild = function() return false end }
			GetProfessions = function() return 1 end
			skillRank = 1
			GetProfessionInfo = function() return "Blacksmithing", 0, skillRank, 75, 0, 0, 164 end
			load("Unlearned.lua", pns)
			pns.GetRecipeFaction = function() return false end -- read from tooltip data
			pns.GetRecipeLock = function() return false end
			pns.NoteKnown = function() return false end -- Heard.lua
			pns.SourceRows, pns.SortPlaces = function() return {} end, function() end -- nor RecipePanel.lua
			pns.PinShield, pns.HidePinShields, pns.RestorePinShields = function() end, function() end, function() end
			pns.PinNavFrame = function(control) return control end
			pns.db.found.recipes[101] = { { kind = "trainer", count = 1, skill = 30 } }
			pns.db.met.recipes[102] = pns.LEVEL.FRIENDS
			PROFESSIONS_NO_JOURNAL_ENTRIES = "There are no results with your current filters."
			EventRegistry = { TriggerEvent = function(_, event, ...) if pns.rowShown then pns.rowShown(event, ...) end end }
			pns.heard = function(_, line) traces[#traces + 1] = line end
			-- The game's navigation lets a spec count what the panel registers with it.
			SMART_NAV_INPUT_DIRECTION, outgoingRegistered = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }, 0
			SmartNavigation_RegisterOutgoingDirNavCallback = function() outgoingRegistered = outgoingRegistered + 1 end
			LoadPanelFiles(pns)
			pns.SourcesChanged, pns.FindsChanged = pns.ownSourcesChanged, pns.ownFindsChanged
			for _, entry in ipairs(loaded) do if entry[1] == "Blizzard_Professions" then entry[2]() end end
			init = function(skill) ProfessionsFrame.CraftingPage.Init(ProfessionsFrame.CraftingPage, { professionID = 164, professionName = "Blacksmithing", skillLevel = skill or 40, maxSkillLevel = 75 }) end
		end)
		-- Fails if the read asks the tooltip of a recipe the list does not show, lists the other faction's version, or keeps a
		-- list whose factions were still loading.
		it("a faction is read only for a recipe the list would show", function()
			local kept, asked, answer = pns.GetRecipeFaction, {}, { [101] = "none" }
			pns.GetRecipeFaction = function(id)
				asked[#asked + 1] = id
				if answer[id] == "none" then return nil end
				return answer[id] or false
			end
			local function List()
				local ids = {}
				wipe(asked)
				local list, complete = pns.GetListedRecipes({ professionID = 164 })
				for _ = 1, 9 do
					if list then break end
					Flush()
					list, complete = pns.GetListedRecipes({ professionID = 164 })
				end
				for _, recipeInfo in ipairs(list) do ids[#ids + 1] = recipeInfo.recipeID end
				table.sort(ids)
				return table.concat(ids, ","), complete
			end
			local ok, err = pcall(function()
				pns.ClearUnlearnedCache()
				local loading, loadingDone = List()
				answer[101] = pns.PlayerFaction() == "Horde" and "Alliance" or "Horde"
				local other, otherDone = List()
				table.sort(asked)
				local read = table.concat(asked, ",")
				answer[101] = pns.PlayerFaction()
				pns.ClearUnlearnedCache()
				local own = List()
				-- A find makes 104 one to list while its faction is loading; it turns out the other faction's.
				answer[104] = "none"
				pns.db.found.recipes[104] = { { kind = "trainer", count = 1, skill = 30 } }
				pns.Touch("recipes", 104)
				pns.RedoTouched()
				answer[104] = pns.PlayerFaction() == "Horde" and "Alliance" or "Horde"
				local found = List()
				assert(not found:find("104"), "a find whose faction came late: " .. found)
				assert(loading:find("101") and not loadingDone, "a loading faction: " .. loading .. " " .. tostring(loadingDone))
				assert(not other:find("101") and otherDone, "the other faction's: " .. other .. " " .. tostring(otherDone))
				assert(own:find("101"), "its own faction's: " .. own)
				assert(read:find("101") and not read:find("104"), "asked for " .. read)
			end)
			pns.GetRecipeFaction, pns.db.found.recipes[104] = kept, nil
			pns.ClearUnlearnedCache()
			assert(ok, err)
		end)
		-- Fails if the page's first Init in combat makes a frame under the window, if the panel is not made once combat ends, or
		-- if Blizzard does not read the window's buttons again for the toggle made with a closed panel (nothing else asks then).
		it("a first page in combat makes nothing under the window, and the panel and its toggle once combat ends", function()
			wipe(blocked)
			local nav = { SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection }
			local refreshed = 0
			SmartNavigation = { RefreshButtonGroups = function() refreshed = refreshed + 1 end }
			SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = function() end, function() end
			pns.character.panelClosed = true
			InCombatLockdown = function() return true end
			local ok, err = pcall(function()
				init()
				Flush()
				assert(#blocked == 0 and not pns.panel, "frames made under the window in combat: " .. table.concat(blocked, ", "))
				InCombatLockdown = function() return false end
				CombatEnds()
				assert(pns.panel and pns.panel.Toggle:IsShown() and not pns.panel:IsShown(), "the panel, closed, and its toggle are made once combat ends")
				pns.panel.Nav:Sync()
				assert(refreshed == 1, "Blizzard reads the window's buttons again for the toggle alone, not for the closed panel's frames: " .. refreshed)
			end)
			InCombatLockdown = function() return false end
			SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = unpack(nav)
			pns.character.panelClosed = nil -- the next page shows it
			assert(ok, err)
		end)
		-- Fails if Blizzard reads the window's buttons again for each batch of frames the first open makes: five reads of 4 to 11 ms each.
		it("the first open has Blizzard read the window's buttons once for the panel's frames", function()
			local nav = { SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection }
			local refreshed, whole = 0, false
			local getTime, at = GetTime, 0
			GetTime = function() at = at + 1 return at end -- a read waits for a later frame than the last one
			SmartNavigation = { RefreshButtonGroups = function()
				refreshed = refreshed + 1
				local panel = pns.panel
				whole = panel.List and panel.List.warmed and panel.Details and not panel.Details.making
			end }
			SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = function() end, function() end
			local ok, err = pcall(function()
				init()
				local forToggle = refreshed
				Flush()
				assert(refreshed - forToggle == 1, "reads for the panel's frames: " .. refreshed - forToggle)
				assert(whole, "the last read came before every frame was made")
			end)
			GetTime = getTime
			SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = unpack(nav)
			assert(ok, err)
		end)
		-- Fails if each Init of the crafting page, several in one frame as the window opens, rebuilds the list: the window froze for 6 s.
		it("several Init calls in one frame build the list once", function()
			for _ = 1, 5 do init() end
			Flush()
			assert(Builds() == 1, "several Init calls in one frame build the list once")
		end)
		-- Fails if a shipped file watches the made item: it would register direction callbacks with the game's navigation and replace
		-- the item's deselect, which only the working build's Troubleshooting.lua may do.
		it("the shipped files leave the made item's navigation alone", function()
			init()
			Flush()
			local output = pns.panel.Details.Output
			assert(outgoingRegistered == 0, "direction callbacks were registered for the made item: " .. outgoingRegistered)
			assert(output.OnSmartNavDeselect == pns.NavStopMixin.OnSmartNavDeselect, "the made item's deselect is not the release's")
		end)
		-- Fails if a heading says "Skill 76 to 150" where the game names the rank, or breaks where no rank spell is known.
		it("a band heading is the rank spell's subtext, or the skill range without one", function()
			local seed, spells = pns.seed, C_Spell
			pns.seed = { rankSpell = { [164] = { [2] = 3100 } } }
			local spellLoaded, waiting = false, nil
			C_Spell = {
				GetSpellSubtext = function(id) return id == 3100 and spellLoaded and "Journeyman" or "" end,
				IsSpellDataCached = function() return spellLoaded end,
			}
			local spellMixin = Spell
			Spell = { CreateFromSpellID = function() return { ContinueOnSpellLoad = function(_, fn) waiting = fn end } end }
			local ok, err = pcall(function()
				-- Fails if a rank the client has not spellLoaded yet stays on the fallback (Deck, 2026-11-26: only Apprentice showed).
				local filled
				assert(pns.BandTitle({ professionID = 164 }, 2, function() filled = pns.BandTitle({ professionID = 164 }, 2) end) == "Skill 76 to 150", "not spellLoaded yet")
				spellLoaded = true
				waiting()
				assert(filled == "Journeyman", "the rank spell's subtext once spellLoaded")
				assert(pns.BandTitle({ professionID = 164 }, 3) == "Skill 151 to 225", "a step with no spell")
				assert(pns.BandTitle({ professionID = 999 }, 2) == "Skill 76 to 150", "a profession with no spells")
			end)
			pns.seed, C_Spell, Spell = seed, spells, spellMixin
			assert(ok, err)
		end)
		-- Fails if the discovery count (found over total) counts the wrong recipes: found is what the show rule lists, total every unlearned
		-- candidate of the skill line, whichever category holds it.
		it("the discovery count is the listed recipes over every candidate of the skill line", function()
			local categories, isListed = pns.GetUnlearnedRecipes, pns.IsListed
			pns.IsListed = function(recipeInfo) return recipeInfo.listed end
			local cases = {
				{ name = "none found", categories = { { false, false } }, found = 0, total = 2 },
				{ name = "some found across categories", categories = { { true, false }, { true } }, found = 2, total = 3 },
				{ name = "all found", categories = { { true, true } }, found = 2, total = 2 },
				{ name = "nothing to learn", categories = {}, found = 0, total = 0 },
			}
			local ok, err = pcall(function()
				for _, case in ipairs(cases) do
					local built, id = {}, 0
					for _, flags in ipairs(case.categories) do
						for _, listed in ipairs(flags) do
							id = id + 1
							built[#built + 1] = { recipeID = id, name = "R" .. id, requiredSkill = id, listed = listed }
						end
					end
					pns.GetUnlearnedRecipes = function() return built end
					local list = pns.GetListedRecipes({ professionID = 164 })
					assert(#list == case.found, case.name .. ": " .. #list)
				end
			end)
			pns.GetUnlearnedRecipes, pns.IsListed = categories, isListed
			assert(ok, err)
		end)
		-- Fails if recipes with no source and never come across are listed: 518 rows for Blacksmithing.
		it("lists only recipes with a known source or come across", function()
			init(300)
			Flush()
			local names = Names()
			assert(#names == 2 and names[1] == "Plans: Near" and names[2] == "Plans: Sourced", "lists only recipes with a known source or come across")
		end)
		-- Fails if a recipe lands in the wrong rank band, the lowest of two sources is not taken, or any band starts closed: every band
		-- starts open, as Blizzard's categories do.
		it("recipes land in their rank band and every band starts open", function()
			pns.db.met.recipes[105] = pns.LEVEL.FRIENDS
			pns.db.met.recipes[103] = pns.LEVEL.FRIENDS
			pns.db.met.recipes[102] = pns.LEVEL.FRIENDS
			pns.db.met.recipes[107] = pns.LEVEL.FRIENDS
			-- 101: trainer 30 and the seed 90, so 30; 102 at the band's top (75); 103 just past it; 105 has none, so its trivial level 105; 107 at 200.
			pns.seed = { taught = {}, learnSkill = { [101] = 90, [102] = 75, [103] = 76, [107] = 200 } }
			local cases = {
				{ skill = 1, bands = { 1, 2, 3 }, shown = { "Plans: Far", "Plans: High", "Plans: Near", "Plans: No Skill", "Plans: Sourced" } },
				{ skill = 75, bands = { 1, 2, 3 }, shown = { "Plans: Far", "Plans: High", "Plans: Near", "Plans: No Skill", "Plans: Sourced" } },
				{ skill = 76, bands = { 1, 2, 3 }, shown = { "Plans: Far", "Plans: High", "Plans: Near", "Plans: No Skill", "Plans: Sourced" } },
				{ skill = 300, bands = { 1, 2, 3 }, shown = { "Plans: Far", "Plans: High", "Plans: Near", "Plans: No Skill", "Plans: Sourced" } },
			}
			for _, case in ipairs(cases) do
				pns.ClearUnlearnedCache()
				init(case.skill)
				Flush()
				assert(table.concat(Names(), ",") == table.concat(case.shown, ","), "skill " .. case.skill .. " shows " .. table.concat(Names(), ","))
				assert(table.concat(Bands(), ",") == table.concat(case.bands, ","), "skill " .. case.skill .. " has bands " .. table.concat(Bands(), ","))
			end
		end)
		-- Fails if a row shows a skill number, if the arrow is not the client's own answer for the recipe (Optimal high, Medium medium, Easy low,
		-- Trivial none, none where the client says canSkillUp is false, as at a rank cap), or if a recipe above the character's skill gets one.
		it("a row shows the client's skill-up arrow and no number", function()
			local high, medium, low = "Professions-Icon-Skill-High", "Professions-Icon-Skill-Medium", "Professions-Icon-Skill-Low"
			local difficulty = Enum.TradeskillRelativeDifficulty
			-- Recipe 101 is learned at 30 (the trainer's); 102 has no requirement.
			pns.db.met.recipes[102] = pns.LEVEL.FRIENDS
			local cases = {
				{ skill = 44, recipe = 101, client = difficulty.Optimal, arrow = high },
				{ skill = 50, recipe = 101, client = difficulty.Medium, arrow = medium },
				{ skill = 55, recipe = 101, client = difficulty.Easy, arrow = low },
				{ skill = 60, recipe = 101, client = difficulty.Trivial },
				{ skill = 75, recipe = 101, client = difficulty.Optimal, capped = true },
				{ skill = 20, recipe = 101, client = difficulty.Optimal },
				{ skill = 80, recipe = 102, client = difficulty.Optimal, arrow = high },
			}
			for _, case in ipairs(cases) do
				clientDifficulty[case.recipe], clientCapped[case.recipe] = case.client, case.capped
				-- The skill event the client sends; the read keeps its answers until a rank or cap moved.
				skillRank = case.skill
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "SKILL_LINES_CHANGED") end
				end
				init(case.skill)
				Flush()
				local row
				for _, button in ipairs(buttons) do
					local recipe = rawget(button, "recipe")
					if button:IsShown() and recipe and recipe.recipeID == case.recipe then row = button end
				end
				assert(row, "recipe " .. case.recipe .. " has no row at skill " .. case.skill)
				local arrow = row.SkillUps:IsShown() and row.SkillUps.Icon.atlas or nil
				assert(arrow == case.arrow, ("recipe %d at skill %d: arrow %s, wanted %s"):format(case.recipe, case.skill, tostring(arrow), tostring(case.arrow)))
				assert(rawget(row, "Skill") == nil, "a row has no skill number")
			end
			clientDifficulty[101], clientDifficulty[102], clientCapped[101] = nil, nil, nil
		end)
		-- Fails if a row's name loses its width limit when a second long name is measured on the same frame: the name ran over the marks.
		it("a long name stays cut to the row's room on a frame that showed another long name", function()
			local row
			for _, button in ipairs(buttons) do if button:IsShown() and rawget(button, "recipe") then row = button end end
			local recipe, measure = row.recipe, row.Label.GetStringWidth
			row.Label.GetStringWidth = function(label) return #label.text * 6 end
			local widths = {}
			for index, letter in ipairs({ "A", "B" }) do
				row:ShowRecipe({ recipeID = 900 + index, name = letter:rep(100) }, nil, pns.panel.profession)
				widths[index] = row.Label.width
			end
			row.Label.GetStringWidth = measure
			row:ShowRecipe(recipe, pns.panel.selected, pns.panel.profession)
			assert(widths[1] > 0 and widths[1] < 600 and widths[2] == widths[1], ("label widths %s, %s"):format(tostring(widths[1]), tostring(widths[2])))
		end)
		-- Fails if a source seen again at a new spot keeps Map Pin on the old spot until the details are drawn for something else.
		it("Map Pin follows a source that moved", function()
			local sourceRows, details = pns.SourceRows, pns.panel.Details
			local spot = { mapID = 1429, x = 0.25, y = 0.5 }
			pns.SourceRows = function()
				return { { label = "Vendor", target = { name = "Vendor", place = "Zone", mapID = spot.mapID, x = spot.x, y = spot.y } } }
			end
			details:Fill(pns.panel.selected, pns.panel.profession)
			spot.x, spot.y = 0.75, 0.125
			details:Fill(pns.panel.selected, pns.panel.profession)
			local pinned = details.Pins.mapButton.single
			-- Fails if a place named more closely since, at the same spot, keeps its old text.
			for _, spotShown in ipairs({ { name = "Vendor", place = "Zone", mapID = 1429, x = 0.1, y = 0.1 }, false }) do
				local said = "Elwynn Forest"
				pns.SourceRows = function() return { { label = "Vendor", place = said, target = spotShown or nil } } end
				details:Fill(pns.panel.selected, pns.panel.profession)
				said = "Goldshire, Elwynn Forest"
				details:Fill(pns.panel.selected, pns.panel.profession)
				assert(details.Pins.mapButton.sources[1].place == said, "the place says " .. tostring(details.Pins.mapButton.sources[1].place))
			end
			-- Fails if the details keep the skill a friend's report has since corrected.
			local recipe, text = pns.panel.selected, nil
			local skill = recipe.requiredSkill
			local setText = details.Sub.SetText
			details.Sub.SetText = function(_, shown) text = shown end
			recipe.requiredSkill = 61
			details:Fill(recipe, pns.panel.profession)
			recipe.requiredSkill, details.Sub.SetText = skill, setText
			assert(text and text:find("61", 1, true), "the details say " .. tostring(text))
			pns.SourceRows = sourceRows
			details:Fill(pns.panel.selected, pns.panel.profession)
			assert(pinned and pinned.target.x == 0.75 and pinned.target.y == 0.125,
				"Map Pin is on " .. tostring(pinned and pinned.target.x) .. ", " .. tostring(pinned and pinned.target.y))
		end)
		-- Fails if a pin-only row, an auction house's town, is a source line on Map Pin's tooltip, or is missing from its places.
		it("Map Pin lists the towns and keeps the Neutral line its one source", function()
			local sourceRows, details = pns.SourceRows, pns.panel.Details
			local function Town(name, x)
				return { label = "Auction House", place = name, pinOnly = true, target = { name = "Auction House", place = name, mapID = 1434, x = x, y = 0.5 } }
			end
			pns.SourceRows = function() return { { label = "Auction House", place = "Neutral" }, Town("Booty Bay", 0.2), Town("Everlook", 0.6) } end
			local ok, err = pcall(function()
				details:Fill(pns.panel.selected, pns.panel.profession)
				local more = details.Pins.mapMore
				assert(#more.sources == 1 and more.sources[1].label == "Auction House" and more.sources[1].place == "Neutral",
					("%d sources, the first %s"):format(#more.sources, tostring(more.sources[1] and more.sources[1].label)))
				assert(#more.places == 2 and more.places[1].pinOnly and more.places[2].pinOnly, #more.places .. " places")
				-- Fails if one town's button tooltip does not name the town.
				pns.SourceRows = function() return { { label = "Auction House", place = "Neutral" }, Town("Booty Bay", 0.2) } end
				details:Fill(pns.panel.selected, pns.panel.profession)
				local said, addLine, own, tip = {}, GameTooltip_AddColoredDoubleLine, pns.OwnTooltip, GameTooltip
				GameTooltip_AddColoredDoubleLine = function(_, left, right) said[#said + 1] = left .. "|" .. right end
				local blank, normal, title = GameTooltip_AddBlankLineToTooltip, GameTooltip_AddNormalLine, GameTooltip_SetTitle
				pns.OwnTooltip, GameTooltip, GameTooltip_SetTitle = function() end, { Show = function() end }, function() end
				GameTooltip_AddBlankLineToTooltip, GameTooltip_AddNormalLine = function() end, function() end
				local tipOk, tipErr = pcall(details.Pins.ShowTooltip, details.Pins, details.Pins.mapButton)
				GameTooltip_AddColoredDoubleLine, pns.OwnTooltip, GameTooltip = addLine, own, tip
				GameTooltip_AddBlankLineToTooltip, GameTooltip_AddNormalLine, GameTooltip_SetTitle = blank, normal, title
				assert(tipOk, tipErr)
				assert(table.concat(said, "/") == "Auction House|Neutral/Auction House|Booty Bay", "said: " .. table.concat(said, "/"))
			end)
			pns.SourceRows = sourceRows
			details:Fill(pns.panel.selected, pns.panel.profession)
			assert(ok, err)
		end)
		-- Map Pin's list of places scrolls past Blizzard's menu cap (Details.lua, DROP_SCROLL_EXTENT) and never past the screen.
		describe("Map Pin's list of places", function()
			local ENTRY, CAP, EDGES = 20, 160, 28 -- a menu entry, 8 of them, and the classic art's insets (14 above, 14 below)
			local VIEW_TOP = 1000 -- the list's view top on screen, in the stand-ins' units
			local pins, menu, saved
			-- The button's place on screen, in its own units, and the screen's top in UIParent's.
			local screen = { bottom = 500, top = 528, screenTop = 1200, scale = 1 }
			local function Open(placeCount)
				local placeRows = {}
				for index = 1, placeCount do
					placeRows[index] = { kind = "vendor", label = "Place " .. index, target = { name = "Place " .. index, place = "Zone", mapID = 1400 + index, x = index / 100, y = 0.5 } }
				end
				pns.SourceRows = function() return placeRows end
				pins:Close() -- a press opens it afresh, at its first place
				pns.panel.Details:Fill(pns.panel.selected, pns.panel.profession)
				pins.mapMore.scripts.OnClick(pins.mapMore)
				menu = pins.placeMenu
				if not rawget(menu, "measured") then
					-- The engine sizes the view from the list's anchors: the list's height less its insets.
					menu.measured = true
					menu.SetSize = function(frame, _, height) frame.height = height; frame.scroll.viewHeight = height - EDGES end
					menu.SetPoint = function(frame, point) frame.point = point end
					menu.scroll.GetTop = function() return VIEW_TOP end
					menu.scroll.GetBottom = function(frame) return VIEW_TOP - rawget(frame, "viewHeight") end
					pins:Update()
				end
				for index, entry in ipairs(pins.sourceButtons) do
					entry.list = false -- the stand-in answers every key; a real frame has no list
					entry.GetTop = function() return VIEW_TOP - (index - 1) * ENTRY + menu.scroll.offset end
					entry.GetBottom = function() return VIEW_TOP - index * ENTRY + menu.scroll.offset end
				end
				return placeRows
			end
			setup(function()
				saved = { rows = pns.SourceRows, map = pns.ShowOnMap, parent = UIParent }
				pins = pns.panel.Details.Pins
				UIParent = { GetTop = function() return screen.screenTop end, GetWidth = function() return 1600 end, GetEffectiveScale = function() return 1 end, IsShown = function() return true end }
				pns.panel.Details:Fill(pns.panel.selected, pns.panel.profession) -- makes Map Pin's controls
				local more = pins.mapMore
				more.GetBottom, more.GetTop = function() return screen.bottom end, function() return screen.top end
				more.GetWidth = function() return 150 end
				more.GetEffectiveScale = function() return screen.scale end
				Open(2)
			end)
			teardown(real(function()
				pins.mapOpen = false
				pins:Update()
				pns.SourceRows, pns.ShowOnMap, UIParent = saved.rows, saved.map, saved.parent
				pns.panel.Details:Fill(pns.panel.selected, pns.panel.profession)
			end))
			-- Fails if a list that fits changes size or gets scroll room, which would show the scroll bar
			-- (ScrollFrameTemplate's bar hides only while there is nothing to scroll).
			it("a short list keeps its size and has nothing to scroll", function()
				for _, placeCount in ipairs({ 2, 8 }) do
					Open(placeCount)
					assert(menu.height == placeCount * ENTRY + EDGES, placeCount .. " places: height " .. tostring(menu.height))
					assert(menu.scroll:GetVerticalScrollRange() == 0, placeCount .. " places: scroll range " .. menu.scroll:GetVerticalScrollRange())
					assert(menu.point == "TOPLEFT", placeCount .. " places open below the button")
				end
			end)
			-- Fails if the player's own zone is not first, or if crossing into another with the window open keeps the old order.
			it("the player's zone is first, and the new one once it changes", function()
				local sorting, best, sort = setmetatable({}, { __index = pns }), C_Map.GetBestMapForUnit, pns.SortPlaces
				load("RecipePanel.lua", sorting)
				Open(2)
				local ok, err = pcall(function()
					pns.SortPlaces = sorting.SortPlaces
					for _, zone in ipairs({ 1401, 1402, 1401 }) do
						C_Map.GetBestMapForUnit = function() return zone end
						for _, frame in ipairs(made) do
							local scripts = rawget(frame, "scripts")
							if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "ZONE_CHANGED_NEW_AREA") end
						end
						Flush()
						local first = pins.sourceButtons[1].source.target.mapID
						assert(first == zone, ("in %d the first place is in %d"):format(zone, first))
					end
				end)
				C_Map.GetBestMapForUnit, pns.SortPlaces = best, sort
				assert(ok, err)
			end)
			-- Fails if a place on the list does not say where it is, a spot or town says it twice, or the list is narrower than its
			-- longest place.
			it("each place names its kind, its name and where it is, and the list is wide enough for it", function()
				local rows = { { kind = "vendor", label = "Vendor: Ann", target = { name = "Ann", place = "Ironforge", mapID = 1401, x = 0.1, y = 0.5 } },
					{ pinOnly = true, label = "Bob", place = "Dun Morogh", target = { name = "Bob", place = "Dun Morogh", mapID = 1402, x = 0.1, y = 0.5 } } }
				Open(2)
				pns.SourceRows = function() return rows end
				pns.panel.Details:Fill(pns.panel.selected, pns.panel.profession)
				local texts, size, places = {}, menu.SetSize, {}
				for index = 1, 2 do
					local entry = pins.sourceButtons[index]
					entry.SetText = function(_, text) texts[index] = pns.PlainText(text) end
					places[index] = entry.Place
					entry.Place = { SetText = function(_, text) texts[index] = texts[index] .. "|" .. text end, GetUnboundedStringWidth = function() return 100 end }
					entry.GetFontString = function() return { GetUnboundedStringWidth = function() return index * 400 end } end
				end
				local width
				menu.SetSize = function(frame, wide, high) width = wide; return size(frame, wide, high) end
				pins:Update()
				menu.SetSize = size
				for index = 1, 2 do
					local entry = pins.sourceButtons[index]
					entry.SetText, entry.GetFontString, entry.Place = nil, nil, places[index]
				end
				assert(texts[1] == "Vendor: Ann|Ironforge" and texts[2] == "Bob|Dun Morogh", tostring(texts[1]) .. " | " .. tostring(texts[2]))
				assert(width and width > 900, "the list is " .. tostring(width) .. " wide")
			end)
			-- Fails if a long list grows past Blizzard's cap, or past the screen where it opens; if it flips above with less room there
			-- than below; or if the button's scale is not taken into account against the screen's top.
			it("a long list is capped at Blizzard's extent and at the room on screen", function()
				local cases = {
					{ name = "room everywhere", bottom = 500, top = 528, screenTop = 1200, height = CAP, point = "TOPLEFT" },
					{ name = "little room below, more above", bottom = 100, top = 128, screenTop = 300, height = 7 * ENTRY, point = "BOTTOMLEFT" },
					{ name = "little room either side, more below", bottom = 150, top = 178, screenTop = 250, height = 6 * ENTRY, point = "TOPLEFT" },
					{ name = "a button scaled 2 against the screen", bottom = 100, top = 128, screenTop = 600, scale = 2, height = 7 * ENTRY, point = "BOTTOMLEFT" },
				}
				for _, case in ipairs(cases) do
					screen.bottom, screen.top, screen.screenTop, screen.scale = case.bottom, case.top, case.screenTop, case.scale or 1
					Open(12)
					assert(menu.height == case.height + EDGES, case.name .. ": height " .. tostring(menu.height))
					assert(menu.point == case.point, case.name .. ": opens at " .. tostring(menu.point))
					assert(menu.scroll:GetVerticalScrollRange() == 12 * ENTRY - case.height, case.name .. ": scroll range " .. menu.scroll:GetVerticalScrollRange())
				end
			end)
			-- Fails if a place past the cap cannot be reached: the cursor's jumps must walk every entry from the first, its arrival
			-- must scroll the entry into view, and pressing it must pin its own place, not the one that sat there before the scroll.
			-- Or if a jump leads out of the open list: up from the first place, or down from Map Pin into it (the list keeps the
			-- cursor, Details.lua, ns.MakeDropList).
			it("every place is reached by the cursor, scrolled into view and pins its own place", function()
				local jumps = { SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION }
				local down, up, side = {}, {}, {}
				SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
				local byDirection = { up, down, side, side }
				SmartNavigation_AddJumpNavigationOverride = function(frame, direction, to) rawset(byDirection[direction], frame, to) end
				SmartNavigation_ClearJumpNavigationOverridesInDirection = function(frame, direction) rawset(byDirection[direction], frame, nil) end
				screen.bottom, screen.top, screen.screenTop, screen.scale = 500, 528, 1200, 1 -- room for the cap below
				local pinned
				pns.ShowOnMap = function(spot) pinned = spot end
				local ok, err = pcall(function()
					local placeRows = Open(12)
					local at = pins.sourceButtons[1]
					local walked = { at }
					while down[at] and down[at] ~= at and #walked < 20 do
						at = down[at]
						walked[#walked + 1] = at
					end
					assert(#walked == 12 and walked[12] == pins.sourceButtons[12], "down from the first place walks " .. #walked .. " places, not all 12")
					assert(down[pins.mapMore] == nil, "down from Map Pin leads into the open list")
					assert(up[pins.sourceButtons[1]] == nil, "up from the first place leads out of the open list")
					for index = 1, 12 do
						assert(side[pins.sourceButtons[index]] == nil, ("place %d leads left or right out of the open list"):format(index))
					end
					for index = 1, 12 do
						local entry = walked[index]
						entry:OnSmartNavSelect()
						assert(entry:GetTop() <= VIEW_TOP and entry:GetBottom() >= VIEW_TOP - CAP,
							("place %d is out of view: %s to %s"):format(index, entry:GetTop(), entry:GetBottom()))
					end
					assert(menu.scroll:GetVerticalScroll() == 4 * ENTRY, "the last place scrolls the list to its end: " .. menu.scroll:GetVerticalScroll())
					for index = 1, 12 do
						Open(12)
						local entry = pins.sourceButtons[index]
						entry:OnSmartNavSelect()
						pinned = nil
						entry.scripts.OnClick(entry)
						assert(pinned and pinned.mapID == placeRows[index].target.mapID, ("place %d pinned %s"):format(index, tostring(pinned and pinned.label)))
					end
				end)
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION = jumps[1], jumps[2], jumps[3]
				assert(ok, err)
			end)
			-- Fails if the right stick keeps scrolling the details under the list while the cursor is in it, or stays on the list's
			-- hidden scroll frame once a press closes it.
			it("the right stick scrolls the list of places while the cursor is in it", function()
				local blizzardScroll = {}
				local navInfo = { frame = ProfessionsFrame, currentScrollFrame = blizzardScroll }
				local jumps = { SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION }
				SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = function() end, function() end
				SmartNavigation = { activeInfo = navInfo, SetScrollFrameForFrame = function(_, _, frame) navInfo.currentScrollFrame = frame end }
				pns.ShowOnMap = function() end
				local ok, err = pcall(function()
					Open(12)
					local entry = pins.sourceButtons[10]
					entry:OnSmartNavSelect()
					assert(navInfo.currentScrollFrame == menu.scroll, "the stick is not on the list of places")
					entry.scripts.OnClick(entry)
					assert(navInfo.currentScrollFrame == pns.panel.Details.scroll, "the stick stays on the closed list")
					pns.panel.Nav:CursorGone()
					assert(navInfo.currentScrollFrame == blizzardScroll, "the stick does not go back to the window")
				end)
				pns.panel.Nav:CursorGone() -- the stick goes back however the spec ended
				SmartNavigation = nil
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION = jumps[1], jumps[2], jumps[3]
				assert(ok, err)
			end)
			-- Fails if the cursor the frame manager puts on an opened list's first plain entry stays there, where A pins the place
			-- but never opens the map, rather than moving to that place's secure button.
			it("an opened list moves the cursor from its first place to that place's secure button", function()
				local kept = { pns.PinNavFrame, SmartNavigation, pns.PinShieldOf }
				local shield, moved = nil, {}
				pns.PinShieldOf = function(control) return control == pins.sourceButtons[1] and shield or nil end
				pns.PinNavFrame = function(control)
					if control ~= pins.sourceButtons[1] then return control end
					shield = shield or { control = control }
					return shield
				end
				local ok, err = pcall(function()
					Open(2)
					pins:Close()
					SmartNavigation = { activeInfo = { frame = pins.placeMenu }, currentButton = pins.sourceButtons[1],
						SetTargetButtonForFrame = function(_, _, button) moved[#moved + 1] = button end }
					Open(2)
					assert(shield and moved[1] == shield, "the cursor stays on the first place's plain entry")
				end)
				pns.PinNavFrame, SmartNavigation, pns.PinShieldOf = kept[1], kept[2], kept[3]
				pins:Close()
				assert(ok, err)
			end)
			-- Fails if, with the open list the frame manager's focus (Details.lua, ns.MakeDropList), the stick is set on the window
			-- rather than the list, or the window's own is taken to be put back later.
			it("with the open list focused, its stick is set on the list and the window's is left alone", function()
				local windowScroll = {}
				local set = {}
				local jumps = { SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION }
				SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = function() end, function() end
				local navInfo = { frame = ProfessionsFrame, currentScrollFrame = windowScroll }
				SmartNavigation = { activeInfo = navInfo, SetScrollFrameForFrame = function(_, frame, scroll) set[#set + 1] = { frame, scroll } end }
				pns.ShowOnMap = function() end
				local nav = pns.panel.Nav
				local ok, err = pcall(function()
					Open(12)
					navInfo.frame, navInfo.currentScrollFrame = menu, nil
					local holding = nav.holding
					pins.sourceButtons[3]:OnSmartNavSelect()
					assert(#set == 1 and set[1][1] == menu and set[1][2] == menu.scroll, "the stick is not set on the open list")
					assert(nav.holding == holding, "the window's stick is taken while the list has focus")
					-- Closed, focus back on the window, whose stick was on the details already: the hint follows the details again.
					pins:Close()
					assert(#set == 1, "the closing list is given the window's scroll frame")
					navInfo.frame, navInfo.currentScrollFrame = ProfessionsFrame, pns.panel.Details.scroll
					nav:Entered(pns.panel.Details.Output)
					assert(nav.stickAt == "details", "back on the window the stick is taken to be on " .. tostring(nav.stickAt))
				end)
				SmartNavigation = nil
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION = jumps[1], jumps[2], jumps[3]
				pins:Close()
				nav.zone = "outside"
				assert(ok, err)
			end)
			-- Fails if Blizzard's reselection after a stick scroll moves the cursor off a place's secure button onto a plain entry,
			-- whose press pins the place but never opens the map; or, with no secure buttons, if the cursor stays behind instead of
			-- following the scroll. The scroll stays short of moving the place out of view, where the list moves the cursor itself
			-- (the next spec). The reselection stands in for Blizzard's (SmartNavigation.lua, UpdateScrollSelection and
			-- SelectClosestScrollFrameButton): unless the scroll frame keeps the previous button, the button nearest the view's
			-- middle among those FindButtons found under the scroll frame, which are the plain entries.
			it("Blizzard's reselection after a right-stick scroll keeps the cursor on a place's secure button, or follows the scroll without one", function()
				local kept = { SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION,
					pns.PinNavFrame, SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll, SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll,
					SmartNavigation_ResetData }
				SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = function() end, function() end
				-- As Blizzard's own (Utility.lua): a value on the frame, read raw because the stand-in frames answer every key.
				SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll = function(frame) frame.smartNavMaintainPreviousButtonOnScroll = true end
				SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll = function(frame) return frame and rawget(frame, "smartNavMaintainPreviousButtonOnScroll") end
				SmartNavigation_ResetData = function(frame) frame.smartNavMaintainPreviousButtonOnScroll = nil end
				screen.bottom, screen.top, screen.screenTop, screen.scale = 500, 528, 1200, 1 -- room for the cap below
				local function Reselect(cursor)
					local scroll = menu.scroll
					if SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll(scroll) then return cursor end
					local middle = (scroll:GetTop() + scroll:GetBottom()) / 2
					local best, bestDistance
					for _, entry in ipairs(pins.sourceButtons) do
						local distance = math.max(0, entry:GetBottom() - middle, middle - entry:GetTop())
						if not bestDistance or distance < bestDistance then best, bestDistance = entry, distance end
					end
					return best
				end
				local ok, err = pcall(function()
					for _, case in ipairs({
						{ name = "Open Map With Pin on", secure = true },
						{ name = "Open Map With Pin off", secure = false },
					}) do
						local shields = {}
						pns.PinNavFrame = function(control)
							if not (case.secure and tContains(pins.sourceButtons, control)) then return control end
							shields[control] = shields[control] or { control = control, IsShown = function() return true end }
							return shields[control]
						end
						Open(12)
						local first = pins.sourceButtons[1]
						local cursor = pns.PinNavFrame(first) -- where an opened list puts it (Details.lua, PinsMixin:Update)
						menu.scroll:SetVerticalScroll(ENTRY / 4) -- the first place's middle stays in view
						cursor = Reselect(cursor)
						if case.secure then
							assert(cursor == shields[first], case.name .. ": the cursor left the secure button for a plain entry")
						else
							assert(cursor ~= first and cursor:GetBottom() >= VIEW_TOP - CAP and cursor:GetTop() <= VIEW_TOP,
								case.name .. ": the cursor did not follow the scroll")
						end
					end
				end)
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION,
					pns.PinNavFrame, SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll, SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll,
					SmartNavigation_ResetData = unpack(kept, 1, 7)
				menu.scroll.smartNavMaintainPreviousButtonOnScroll = nil
				assert(ok, err)
			end)
			-- Fails if the cursor stays on a place's secure button once the stick has scrolled that place out of view, where it is
			-- drawn outside the list and A presses a place the player cannot see; if it lands anywhere but the secure button of the
			-- nearest place wholly in view, a cut one's select scrolling the list back against the stick; or if it moves more than
			-- once a place, the hop of answering every scrolled frame. Also if it stays at the one-place floor when both places
			-- in view have their middle on its edges, or on a place the list stops showing while it is open. Once the list closes
			-- (Escape, or a find that leaves one place or none), fails if the cursor stays on a place's hidden button instead of
			-- going back to Map Pin, onto its secure button when it has one; and in every row, if a hidden secure button keeps
			-- its action, which A still runs (Blizzard_GamepadSmartNavigation/SmartNavigation.lua, Click).
			-- The selection stands in for Blizzard's SetTargetButtonForFrame (SmartNavigation.lua): it deselects, selects and
			-- runs the new button's OnSmartNavSelect, which scrolls its place into view. The secure buttons are RecipePanel.lua's
			-- own; the list, its places and Map Pin's controls run OnShow and OnHide as the engine does, which places and hides them.
			it("a place scrolled out of view, or no longer listed, moves the cursor to the nearest place in view, and a closed list to Map Pin", function()
				local kept = { SmartNavigation, pns.PinShield, pns.PinNavFrame, SLASH_MAPPIN1, pns.options.openMap }
				local patched, moves = {}, 0
				-- RecipePanel.lua's own secure buttons, through a table that reads the rest from the panel's namespace.
				local secureNS = setmetatable({}, { __index = pns })
				load("RecipePanel.lua", secureNS)
				pns.PinShield, pns.PinNavFrame, pns.PinShieldOf = secureNS.PinShield, secureNS.PinNavFrame, secureNS.PinShieldOf
				SLASH_MAPPIN1, pns.options.openMap = "/mappin", true -- the client's GlobalStrings.lua; Open Map With Pin on
				local function Patch(frame, key, value)
					patched[#patched + 1] = { frame, key, rawget(frame, key) }
					frame[key] = value
				end
				local function Run(frame, name)
					local script = rawget(frame, "scripts") and frame.scripts[name]
					if script then script(frame) end
				end
				-- Hiding a shown frame runs OnHide on it and on its shown children; showing a hidden one, OnShow.
				local function Engine(frame, children)
					local function Set(self, shown)
						if (rawget(self, "shown") ~= false) == shown then return end
						self.shown = shown
						local name = shown and "OnShow" or "OnHide"
						Run(self, name)
						for _, child in ipairs(children or {}) do
							if rawget(child, "shown") ~= false then Run(child, name) end
						end
					end
					Patch(frame, "Show", function(self) Set(self, true) end)
					Patch(frame, "Hide", function(self) Set(self, false) end)
					Patch(frame, "SetShown", function(self, shown) Set(self, shown and true or false) end)
					Patch(frame, "IsVisible", function(self) return self:IsShown() end) -- the stand-in's IsShown reads the parents
					Patch(frame, "GetEffectiveScale", function() return 1 end)
				end
				-- A secure button made here keeps its action.
				local standIn = CreateFrame
				CreateFrame = function(kind, name, parent, template)
					local frame = standIn(kind, name, parent, template)
					if template == "SecureActionButtonTemplate" then
						frame.action = false
						frame.SetAttribute = function(self, key, value) if key == "type" then self.action = value or false end end
						frame.GetEffectiveScale = function() return 1 end
					end
					return frame
				end
				SmartNavigation = { activeInfo = { frame = ProfessionsFrame } }
				function SmartNavigation:SetTargetButtonForFrame(_, button)
					if not button or button == self.currentButton then return end
					moves = moves + 1
					self.currentButton = button
					button:OnSmartNavSelect()
				end
				local ok, err = pcall(function()
					screen.bottom, screen.top, screen.screenTop, screen.scale = 500, 528, 1200, 1
					Open(1) -- a changed draw places Map Pin's own secure button
					Open(12)
					local more, button, close = pins.mapMore, pins.mapButton, pns.panel.CloseButton
					Patch(close, "list", false) -- as below
					Patch(close, "scrollFrame", false)
					Engine(menu, pins.sourceButtons)
					for _, entry in ipairs(pins.sourceButtons) do Engine(entry) end
					for _, control in ipairs({ more, button }) do
						Engine(control)
						Patch(control, "list", false) -- the stand-in answers every key; Map Pin has no list and no scroll frame
						Patch(control, "scrollFrame", false)
						local on = true
						Patch(control, "IsEnabled", function() return on end)
						Patch(control, "SetEnabled", function(_, want) on = want and true or false end)
					end
					local secure = { pns.PinShieldOf(button) }
					for _, entry in ipairs(pins.sourceButtons) do secure[#secure + 1] = pns.PinShieldOf(entry) end
					for _, case in ipairs({
						-- The view shows 8 of 12 places; the stick moves it a pixel a frame, a long frame further.
						{ name = "scrolled out above", from = 1, start = 0, stop = 4 * ENTRY, step = 1, lands = 5, moves = 4 },
						{ name = "scrolled out below", from = 12, start = 4 * ENTRY, stop = 0, step = -1, lands = 8, moves = 4 },
						{ name = "past part of the next place", from = 1, start = 0, stop = 25, step = 25, lands = 3, moves = 1 },
						-- One place's room on screen: half way, each place's middle is on an edge of the view. The one coming in is
						-- taken, and its select scrolls it whole, with the stick.
						{ name = "a middle on each edge at the one-place floor", from = 1, start = 0, stop = ENTRY / 2, step = ENTRY / 2, settles = ENTRY,
							lands = 2, moves = 1, screen = { 40, 68, 60 } },
						{ name = "scrolled up at the one-place floor", from = 2, start = ENTRY, stop = ENTRY / 2, step = -ENTRY / 2, settles = 0,
							lands = 1, moves = 1, screen = { 40, 68, 60 } },
						-- A find that takes places away (a drop that became a zone drop has no one place), the list open at its end.
						{ name = "the list stops showing the cursor's place", from = 12, start = 4 * ENTRY, shrink = 10, lands = 10, moves = 1 },
						{ name = "a find leaves one place", from = 12, start = 4 * ENTRY, shrink = 1, closes = "Map Pin's secure button", moves = 1 },
						{ name = "a find leaves no place", from = 3, start = 0, shrink = 0, closes = "Map Pin", moves = 1 },
						{ name = "Escape", from = 3, start = 0, escape = true, closes = "Map Pin's list button", moves = 1 },
					}) do
						local room = case.screen or { 500, 528, 1200 } -- room for the cap below
						screen.bottom, screen.top, screen.screenTop, screen.scale = room[1], room[2], room[3], 1
						local placeRows = Open(12)
						menu.scroll:SetVerticalScroll(case.start)
						SmartNavigation.currentButton, moves = pns.PinNavFrame(pins.sourceButtons[case.from]), 0
						assert(SmartNavigation.currentButton == pns.PinShieldOf(pins.sourceButtons[case.from]), case.name .. ": the cursor starts off the place's secure button")
						local function CursorInView(at)
							local cursor = SmartNavigation.currentButton
							local entry = cursor.control
							assert(cursor == pns.PinShieldOf(entry) and entry:IsShown(), ("%s, %s: the cursor is off a shown place's secure button"):format(case.name, at))
							local middle = (entry:GetTop() + entry:GetBottom()) / 2
							assert(middle < VIEW_TOP and middle > menu.scroll:GetBottom(), ("%s, %s: the cursor rests on a place out of view"):format(case.name, at))
						end
						if case.shrink then
							pns.SourceRows = function() return { unpack(placeRows, 1, case.shrink) } end
							pns.panel.Details:Fill(pns.panel.selected, pns.panel.profession)
						elseif case.escape then
							menu.scripts.OnKeyDown(menu, "ESCAPE")
						else
							for offset = case.start + case.step, case.stop, case.step do
								menu.scroll:SetVerticalScroll(offset)
								CursorInView("offset " .. offset)
							end
						end
						local cursor = SmartNavigation.currentButton
						if case.closes then
							local want = case.shrink == 1 and pns.PinShieldOf(button) or case.shrink == 0 and button or more
							assert(not pins.mapOpen and not menu:IsShown(), case.name .. ": the list stays open")
							assert(cursor == want and cursor:IsShown(), case.name .. ": the cursor is not on " .. case.closes)
						else
							assert(pins.mapOpen, case.name .. ": the list closed")
							CursorInView("at the end")
							local settles = case.settles or case.stop or case.start
							assert(menu.scroll:GetVerticalScroll() == settles, case.name .. ": the cursor's move scrolled the list against the stick")
							assert(cursor.control == pins.sourceButtons[case.lands], ("%s: the cursor is on %s, not place %d"):format(case.name, cursor.control:GetText(), case.lands))
						end
						assert(moves == case.moves, ("%s: %d moves, not %d"):format(case.name, moves, case.moves))
						for _, shield in ipairs(secure) do
							assert(shield:IsShown() or not shield.action, ("%s: A can press the hidden secure button over %s"):format(case.name,
								shield.control == button and "Map Pin" or shield.control:GetText()))
						end
					end
				end)
				pins:Close()
				for index = #patched, 1, -1 do
					local frame, key, value = unpack(patched[index], 1, 3)
					rawset(frame, key, value)
				end
				CreateFrame = standIn
				pns.PinShield, pns.PinNavFrame, pns.PinShieldOf = kept[2], kept[3], nil
				SmartNavigation, SLASH_MAPPIN1, pns.options.openMap = kept[1], kept[4], kept[5]
				Flush()
				assert(ok, err)
			end)
		end)
		-- Fails if a skill change clears the summaries, if its difficulty is marked read while the recipe had no answer, so the
		-- arrow kept its old one until a reload, or if an answer with no name or difficulty blanks a good one.
		it("a skill change keeps the list and is asked again until the recipe answers", function()
			local answer, rawDifficulty = C_TradeSkillUI.GetRecipeInfo, clientDifficulty[101]
			local levels = Enum.TradeskillRelativeDifficulty
			clientDifficulty[101] = levels.Optimal
			skillRank = 44
			pns.ClearUnlearnedCache()
			init(44)
			Flush()
			local list = pns.GetListedRecipes({ professionID = 164 })
			local recipe
			for _, recipeInfo in ipairs(list) do if recipeInfo.recipeID == 101 then recipe = recipeInfo end end
			local function Rise(rank)
				skillRank = rank
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "SKILL_LINES_CHANGED") end
				end
				Flush()
			end
			local function Redraw() pns.RequestPanel(); Flush() end
			local ok, err = pcall(function()
				assert(recipe.relativeDifficulty == levels.Optimal, "read at skill 44 got " .. tostring(recipe.relativeDifficulty))
				clientDifficulty[101] = levels.Trivial
				C_TradeSkillUI.GetRecipeInfo = function(id) if id == 101 then return nil end return answer(id) end
				Rise(60)
				assert(recipe.relativeDifficulty == levels.Optimal, "no answer blanked the difficulty")
				C_TradeSkillUI.GetRecipeInfo = answer
				Redraw()
				assert(recipe.relativeDifficulty == levels.Trivial, "not asked again once the recipe answers")
				clientDifficulty[101] = levels.Optimal
				C_TradeSkillUI.GetRecipeInfo = function(id) if id == 101 then return { recipeID = id } end return answer(id) end
				Rise(70)
				assert(recipe.relativeDifficulty == levels.Trivial, "a nameless answer replaced the difficulty")
				C_TradeSkillUI.GetRecipeInfo = answer
				Redraw()
				assert(recipe.relativeDifficulty == levels.Optimal, "not asked again after a nameless answer")
				assert(pns.GetListedRecipes({ professionID = 164 }) == list, "the skill change read the list again")
			end)
			C_TradeSkillUI.GetRecipeInfo = answer
			clientDifficulty[101] = rawDifficulty
			assert(ok, err)
		end)
		-- Fails if working out only the recipes a find names leaves the list, its order, a source mark or a count other than a
		-- whole read gives; or if a find reads the client's recipes again.
		it("a find redoes only its own recipes, and the list equals a whole read's", function()
			local found, npcs, met = pns.db.found, pns.db.npcs, pns.db.met.recipes
			local answer, asked, wrong, traced = C_TradeSkillUI.GetRecipeInfo, 0, {}, #traces
			local kept = { source = found.recipes[103], met = met[104], level = pns.options.sourceLevel }
			local function Said()
				local list, complete, learned, unlearned = pns.GetListedRecipes({ professionID = 164 }, true)
				local out = { tostring(complete), learned, unlearned }
				for _, recipeInfo in ipairs(list) do
					local kinds = {}
					for kind in pairs(recipeInfo.sourceTypes or {}) do kinds[#kinds + 1] = kind end
					table.sort(kinds)
					out[#out + 1] = ("%d/%s/%s/%s"):format(recipeInfo.recipeID, table.concat(kinds, "+"), tostring(recipeInfo.requiredSkill), tostring(recipeInfo.lockReason))
				end
				return table.concat(out, " ")
			end
			local function Finds(name, change)
				local list = pns.GetListedRecipes({ professionID = 164 }, true)
				asked = 0
				change()
				pns.FindsChanged()
				local part = Said()
				if asked > 0 then wrong[#wrong + 1] = name .. ": asked the client " .. asked .. " times" end
				if pns.GetListedRecipes({ professionID = 164 }, true) == list and name ~= "nothing" then wrong[#wrong + 1] = name .. ": the same list" end
				pns.ClearUnlearnedCache()
				local whole = Said()
				if part ~= whole then wrong[#wrong + 1] = ("%s: %s, not %s"):format(name, part, whole) end
			end
			local ok, err = pcall(function()
				pns.options.sourceLevel = pns.LEVEL.SELF
				pns.ClearUnlearnedCache()
				Said()
				C_TradeSkillUI.GetRecipeInfo = function(id) asked = asked + 1 return answer(id) end
				Finds("nothing", function() end)
				Finds("a new source", function()
					found.recipes[103] = { { kind = "trainer", npc = 7001, skill = 60 } }
					npcs[7001] = { positions = {} }
					pns.Touch("recipes", 103)
				end)
				Finds("its skill", function() found.recipes[103][1].skill = 5 pns.Touch("recipes", 103) end)
				Finds("its NPC is the other faction's", function() assert(pns.NoteNPCFaction(7001, "Horde")) end)
				npcs[7001].faction, npcs[7001].factionUnverified = "Horde", true
				found.recipes[103][1].faction = "Alliance" -- this side dealt with them, so a friend's word does not count
				pns.Touch("recipes", 103)
				pns.FindsChanged()
				Finds("a friend's word of the faction is confirmed", function() assert(pns.NoteNPCFaction(7001, "Horde")) end)
				Finds("the source is dropped", function() found.recipes[103] = nil pns.Touch("recipes", 103) end)
				Finds("a recipe come across", function() met[104] = pns.LEVEL.SELF pns.Touch("recipes", 104) end)
			end)
			C_TradeSkillUI.GetRecipeInfo = answer
			found.recipes[103], met[104], pns.options.sourceLevel, npcs[7001] = kept.source, kept.met, kept.level, nil
			pns.ClearUnlearnedCache()
			for index = #traces, traced + 1, -1 do traces[index] = nil end -- a later spec counts the reads
			assert(ok, err)
			assert(#wrong == 0, table.concat(wrong, "\n"))
		end)
		-- Fails if a redraw with nothing changed lays the list out again, or if one of the inputs a draw reads can change unseen.
		it("a redraw with the same inputs stops, and each changed input draws once", function()
			pns.ClearUnlearnedCache()
			skillRank = 40
			init(40)
			Flush()
			local panel, trade, page = pns.panel, C_TradeSkillUI, ProfessionsFrame.CraftingPage.RecipeList
			local laid, layOut, level, map, ready = 0, panel.List.LayOut, UnitLevel, C_Map.GetBestMapForUnit, trade.IsTradeSkillReady
			-- The stand-in client loads no reagents, which alone keeps a draw from standing.
			local schematic, skillUps, firstCrafts, search = trade.GetRecipeSchematic, trade.GetOnlyShowSkillUpRecipes, trade.GetOnlyShowFirstCraftRecipes, page.SearchBox.GetText
			trade.GetRecipeSchematic = function() return { reagentSlotSchematics = {}, quantityMin = 1, quantityMax = 1 } end
			panel.List.LayOut = function(...) laid = laid + 1 return layOut(...) end
			local function Fire(name)
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, name) end
				end
			end
			local wrong = {}
			local function Draws(name, want, change)
				laid = 0
				change()
				pns.RequestPanel()
				Flush()
				if laid ~= want then wrong[#wrong + 1] = ("%s: %d draws"):format(name, laid) end
			end
			local ok, err = pcall(function()
				pns.RequestPanel()
				Flush()
				Draws("nothing", 0, function() end)
				Draws("a page event", 0, function() Fire("TRADE_SKILL_LIST_UPDATE") end)
				Draws("a page Init with the same skill", 0, function() init(40) end)
				Draws("the bags", 0, function() Fire("BAG_UPDATE_DELAYED") end)
				Draws("the skill", 1, function() init(41) end)
				Draws("a rank event", 1, function() skillRank = 41 Fire("SKILL_LINES_CHANGED") end)
				Draws("a source", 1, function() pns.ownSourcesChanged() end)
				Draws("a rank's record", 1, function() pns.RanksChanged() end)
				Draws("a band's heading", 1, function() local heading
					for _, frame in pairs(panel.List.frames) do if frame.band then heading = frame end end
					heading:OnHeadingClick() end)
				panel.List.toggled = {}
				panel:AskAgain()
				pns.RequestPanel()
				Flush()
				Draws("a filter box", 1, function() pns.character.listFilters = { vendor = false } end)
				Draws("the filter box back", 1, function() pns.character.listFilters = nil end)
				Draws("the level", 1, function() UnitLevel = function() return 59 end end)
				Draws("the player's map", 1, function() C_Map.GetBestMapForUnit = function() return 1436 end end)
				Draws("a skill event with no rank change", 1, function() Fire("SKILL_LINES_CHANGED") end)
				Draws("a client not ready", 0, function() trade.IsTradeSkillReady = function() return false end panel.List.scroll.revealed = false end)
				Draws("the client ready again", 1, function() trade.IsTradeSkillReady = ready end)
				Draws("Skill Up", 1, function() trade.GetOnlyShowSkillUpRecipes = function() return true end end)
				Draws("Skill Up off", 1, function() trade.GetOnlyShowSkillUpRecipes = skillUps end)
				Draws("First Craft", 1, function() trade.GetOnlyShowFirstCraftRecipes = function() return true end end)
				Draws("First Craft off", 1, function() trade.GetOnlyShowFirstCraftRecipes = firstCrafts end)
				Draws("the search", 1, function() page.SearchBox.GetText = function() return "Sourced" end end)
				Draws("the search cleared", 1, function() page.SearchBox.GetText = search end)
				Draws("nothing, at the end", 0, function() end)
			end)
			panel.List.LayOut, UnitLevel, page.SearchBox.GetText, C_Map.GetBestMapForUnit, trade.IsTradeSkillReady = layOut, level, search, map, ready
			trade.GetRecipeSchematic, trade.GetOnlyShowSkillUpRecipes, trade.GetOnlyShowFirstCraftRecipes = schematic, skillUps, firstCrafts
			panel.List.toggled, pns.character.listFilters = {}, nil
			wipe(panel.List.craftable.needs)
			skillRank = 1
			panel:AskAgain()
			assert(ok, err)
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if one pick or one redraw collects the gamepad's jumps more than once.
		it("a pick and a redraw each collect the jumps at most once", function()
			local nav, collects = pns.panel.Nav, 0
			local sync = nav.Sync
			nav.Sync = function(self) if not self.held then collects = collects + 1 end return sync(self) end
			local ok, err = pcall(function()
				pns.ClearUnlearnedCache()
				pns.RequestPanel()
				Flush()
				local redraw = collects
				collects = 0
				pns.panel:SelectRecipe(pns.GetListedRecipes({ professionID = 164 })[2])
				assert(redraw <= 1 and collects == 1, ("a redraw collected %d times, a pick %d"):format(redraw, collects))
			end)
			nav.Sync = sync
			assert(ok, err)
		end)
		-- Fails if a drawn row is not announced with the item it makes, or a rank row or a recipe that makes none is announced
		-- with one.
		it("a drawn row is announced with the item it makes", function()
			local list, trade = pns.panel.List, C_TradeSkillUI
			local schematic, frame, told = trade.GetRecipeSchematic, nil, {}
			for _, row in pairs(list.frames) do if row.isRow and row.recipe and not row.recipe.isRank then frame = row end end
			local recipe, profession = frame.recipe, pns.panel.profession
			pns.rowShown = function(event, row, itemID) told[#told + 1] = { event, row, itemID or false } end
			local ok, err = pcall(function()
				wipe(list.craftable.needs)
				trade.GetRecipeSchematic = function() return { outputItemID = 2851, reagentSlotSchematics = {} } end
				frame:ShowRecipe(recipe, nil, profession)
				frame:ShowRecipe({ isRank = true, name = recipe.name, recipeID = recipe.recipeID, band = 1 }, nil, profession)
				wipe(list.craftable.needs)
				trade.GetRecipeSchematic = function() return { reagentSlotSchematics = {} } end
				frame:ShowRecipe(recipe, nil, profession)
				assert(#told == 3, #told .. " rows announced")
				for index, want in ipairs({ 2851, false, false }) do
					assert(told[index][1] == "RecipeVacuum.RowShown" and told[index][2] == frame and told[index][3] == want,
						index .. ": told " .. tostring(told[index][3]))
				end
			end)
			pns.rowShown, trade.GetRecipeSchematic = nil, schematic
			wipe(list.craftable.needs)
			frame:ShowRecipe(recipe, pns.panel.selected, profession)
			assert(ok, err)
		end)
		-- Fails if a bag change draws the list again, or leaves a row's craftable count or the details' held count as they were.
		it("a bag change moves only the counts", function()
			pns.ClearUnlearnedCache()
			init(40)
			Flush()
			local panel, trade = pns.panel, C_TradeSkillUI
			local schematic, itemCount, itemName, held, laid, layOut = trade.GetRecipeSchematic, C_Item.GetItemCount, C_Item.GetItemNameByID, 0, 0, panel.List.LayOut
			trade.GetRecipeSchematic = function() return { quantityMin = 1, quantityMax = 1,
				reagentSlotSchematics = { { reagentType = Enum.CraftingReagentType.Basic, quantityRequired = 2, reagents = { { itemID = 2840 } } } } } end
			C_Item.GetItemCount, C_Item.GetItemNameByID = function() return held end, function() return "Copper Bar" end
			wipe(panel.List.craftable.needs)
			panel:AskAgain()
			pns.RequestPanel()
			Flush()
			panel.List.LayOut = function(...) laid = laid + 1 return layOut(...) end
			held = 6
			for _, frame in ipairs(made) do
				local scripts = rawget(frame, "scripts")
				if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "BAG_UPDATE_DELAYED") end
			end
			Flush()
			local recipesShown, right = 0, 0
			for _, frame in pairs(panel.List.frames) do
				if frame.isRow and frame.recipe and not frame.recipe.isRank then
					recipesShown, right = recipesShown + 1, right + (frame.shownCount == 3 and 1 or 0)
				end
			end
			local have = panel.Details.reagents[1] and panel.Details.reagents[1].have
			trade.GetRecipeSchematic, C_Item.GetItemCount, C_Item.GetItemNameByID, panel.List.LayOut = schematic, itemCount, itemName, layOut
			wipe(panel.List.craftable.needs)
			panel.List:ForgetCounts()
			panel:AskAgain()
			pns.RequestPanel()
			Flush()
			assert(laid == 0, "the list was laid out again")
			assert(recipesShown > 0 and right == recipesShown, ("%d of %d rows count 3"):format(right, recipesShown))
			assert(have == 6, "the details show " .. tostring(have) .. " held")
		end)
		-- Fails if events or Init calls with the same content rebuild the list: a working log showed "UI panel shown" every 2 to 30 seconds with
		-- no input, which re-anchored the rows under the gamepad cursor. A skill rise inside a band and a refreshed cache change no content.
		it("an event with unchanged content does not rebuild", function()
			pns.ClearUnlearnedCache()
			init(300)
			Flush()
			local builds = Builds()
			for skill = 301, 303 do
				pns.ClearUnlearnedCache()
				init(skill)
				init(skill)
				Flush()
			end
			assert(Builds() == builds, "an event with unchanged content does not rebuild")
		end)
		-- Fails if a craft blanks the shown list: a skill rise clears the summaries, the list reads as not ready for a frame,
		-- and the panel hid it, then rebuilt it from nothing (Deck video, 2026-11-27).
		it("a list read again after a craft stays shown and refreshes in place", function()
			pns.ClearUnlearnedCache()
			init(300)
			Flush()
			local scroll
			for _, frame in ipairs(made) do if rawget(frame, "revealed") ~= nil then scroll = frame end end
			assert(scroll and scroll.revealed, "the list is shown before the craft")
			local hidden = false
			scroll.SetAlpha = function(_, alpha) if alpha == 0 then hidden = true end end
			local builds, listed, notReady = Builds(), pns.GetListedRecipes, true
			pns.GetListedRecipes = function(...) if notReady then notReady = false; return nil end return listed(...) end
			local ok, err = pcall(function()
				pns.ClearUnlearnedCache()
				init(301)
				Flush()
				init(301)
				Flush()
			end)
			pns.GetListedRecipes = listed
			assert(ok, err)
			assert(not hidden and Builds() == builds, "a list read again after a craft stays shown and refreshes in place")
		end)
		-- Fails if a page turned to another profession and back, before the other's list is read or its names load, leaves the
		-- list invisible, or if the list turned away from still draws rows (4 to 8 ms a frame: Deck, 2026-12-26) or answers a press
		-- or a hover on them, unseen as they are.
		it("a list turned away from draws nothing, and comes back when the page does", function()
			init(300)
			Flush()
			local scroll
			for _, frame in ipairs(made) do if rawget(frame, "revealed") ~= nil then scroll = frame end end
			local listed, alpha = pns.GetListedRecipes, 1
			local setAlpha, getAlpha = rawget(scroll, "SetAlpha"), rawget(scroll, "GetAlpha")
			scroll.SetAlpha, scroll.GetAlpha = function(_, value) alpha = value end, function() return alpha end
			local list, tooltip, wrong = pns.panel.List, pns.OwnTooltip, {}
			local ok, err = pcall(function()
				for name, unready in pairs({ unread = function() end, ["names loading"] = function(...) return listed(...), false end }) do
					pns.GetListedRecipes = unready
					ProfessionsFrame.CraftingPage.Init(ProfessionsFrame.CraftingPage, { professionID = 197, professionName = "Tailoring", skillLevel = 40, maxSkillLevel = 75 })
					local waited = pns.panel.RunWaited
					pns.panel.RunWaited = function() end
					Flush()
					pns.panel.RunWaited = waited
					if alpha ~= 0 then wrong[#wrong + 1] = name .. ": still shown" end
					local index, frame = next(list.frames)
					list:Release(frame)
					list:Fill()
					if list.frames[index] then wrong[#wrong + 1] = name .. ": a row drawn while hidden" end
					local tips = 0
					pns.OwnTooltip = function() tips = tips + 1 end
					for _, shown in pairs(list.frames) do
						if shown.isRow then shown.scripts.OnEnter(shown) end
						shown.scripts.OnClick(shown, "LeftButton")
					end
					pns.OwnTooltip = tooltip
					if tips > 0 then wrong[#wrong + 1] = name .. ": a hidden row's tooltip" end
					if pns.panel.selected or next(list.toggled) then wrong[#wrong + 1] = name .. ": a hidden row or heading took a press" end
					pns.GetListedRecipes = listed
					init(300)
					Flush()
					if alpha ~= 1 then wrong[#wrong + 1] = name .. ": still invisible" end
					if not list.frames[index] then wrong[#wrong + 1] = name .. ": a row missing" end
				end
			end)
			pns.GetListedRecipes, scroll.SetAlpha, scroll.GetAlpha, pns.OwnTooltip, list.toggled = listed, setAlpha, getAlpha, tooltip, {}
			assert(ok, err)
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if a content change blanks a list already shown: the rows are relabelled in place while it stays up.
		it("a content change keeps the shown list up while it rebuilds", function()
			local scroll
			for _, frame in ipairs(made) do if rawget(frame, "revealed") ~= nil then scroll = frame end end
			local hidden = false
			scroll.SetAlpha = function(_, alpha) if alpha == 0 then hidden = true end end
			local box, builds = ProfessionsFrame.CraftingPage.RecipeList.SearchBox, Builds()
			box.text = "zzz"
			init(301)
			Flush()
			box.text = ""
			init(301)
			Flush()
			assert(not hidden and Builds() == builds + 2, "a content change keeps the shown list up while it rebuilds")
		end)
		-- Fails if the player's close does not hold or the toggle does not undo it: the panel comes back on the next page,
		-- its close button would hide it through HideUIPanel (taint, toolkit game.md D4), a closed panel still reads and lays out its
		-- list, or the toggle leaves it closed.
		it("a closed panel stays closed and builds nothing until the toggle opens it", function()
			local panel, page = pns.panel, ProfessionsFrame.CraftingPage
			local box = page.RecipeList.SearchBox
			init(301)
			Flush()
			assert(panel:IsShown() and pns.character.panelClosed == nil, "the panel starts open")
			assert(panel.onCloseCallback(panel.CloseButton) == false, "the close button would hide the panel through HideUIPanel")
			assert(not panel:IsShown() and pns.character.panelClosed == true, "the close button closes the panel and saves it closed")
			local builds, listed, reads = Builds(), pns.GetListedRecipes, 0
			pns.GetListedRecipes = function(...) reads = reads + 1 return listed(...) end
			box.text = "zzz"
			init(301)
			Flush()
			pns.GetListedRecipes = listed
			assert(not panel:IsShown() and Builds() == builds and reads == 0, "a closed panel stays closed and reads no list: " .. reads)
			GameTooltip = { GetOwner = function() end } -- the press asks whose tooltip is up
			panel.Toggle.scripts.OnClick(panel.Toggle)
			GameTooltip = nil
			Flush()
			assert(panel:IsShown() and pns.character.panelClosed == nil and Builds() == builds + 1, "the toggle opens it and its list is built")
			box.text = ""
		end)
		-- Fails if the toggle on the window does not close and open the panel through the one saved choice the X
		-- shares (the X's close or a character's saved close included), or if a hovered tooltip keeps the old word after a press
		-- (CharacterFrameRightPaneToggleButtonMixin refreshes it).
		it("the toggle closes and opens the panel, its tooltip following the saved choice", function()
			local panel, toggle = pns.panel, pns.panel.Toggle
			local saved = { GameTooltip, GameTooltip_SetTitle, GameTooltip_AddNormalLine, SHOW, HIDE }
			local owner, line
			GameTooltip = { SetOwner = function(_, frame) owner = frame end, GetOwner = function() return owner end, Show = function() end }
			GameTooltip_SetTitle, GameTooltip_AddNormalLine = function() end, function(_, text) line = text end
			SHOW, HIDE = "Show", "Hide"
			local function Press() toggle.scripts.OnClick(toggle); Flush() end
			local ok, err = pcall(function()
				init(301)
				Flush()
				assert(panel:IsShown() and toggle:IsShown(), "open, the toggle shows")
				toggle.scripts.OnEnter(toggle)
				assert(line == "Hide", "open, the tooltip says Hide")
				Press()
				assert(not panel:IsShown() and pns.character.panelClosed == true, "the toggle closes the panel and keeps it closed")
				assert(line == "Show", "the hovered tooltip says Show after the press")
				Press()
				assert(panel:IsShown() and pns.character.panelClosed == nil, "the toggle opens the panel again")
				panel.onCloseCallback(panel.CloseButton)
				assert(not panel:IsShown() and pns.character.panelClosed == true, "the X keeps the panel closed")
				Press()
				assert(panel:IsShown() and pns.character.panelClosed == nil, "the toggle opens a panel the X closed")
				pns.character.panelClosed = true -- a character's saved close, read by the next page
				init(301)
				Flush()
				assert(not panel:IsShown() and toggle:IsShown(), "a saved close keeps the panel closed, the toggle shown")
				Press()
				assert(panel:IsShown(), "the toggle opens it")
			end)
			GameTooltip, GameTooltip_SetTitle, GameTooltip_AddNormalLine, SHOW, HIDE = unpack(saved, 1, 5)
			assert(ok, err)
		end)
		-- Fails if the toggle's square does not follow the link button's states (Blizzard_ProfessionsCrafting.lua:31-51), the
		-- mouse or the gamepad cursor on it (both run OnEnter), in a dropdown's order: pressed over hover, hover, held down off
		-- it (Blizzard_Menu/Mainline/MenuTemplates.lua:2-17); if open does not hold the pressed square, hovered or not, as a
		-- micro button stays pushed while its window is open (Blizzard_MicroMenu/Mainline/MainMenuBarMicroButtons.lua:482), or a
		-- press does not turn it at once; or if it takes a checked texture (Deck, 60c09e8, 2026-12-08: a glow thickened its border).
		it("the toggle draws the link button's square by pointer state, the pressed square held while open", function()
			local toggle = pns.panel.Toggle
			local saved = { GameTooltip, GameTooltip_SetTitle, GameTooltip_AddNormalLine }
			GameTooltip = { SetOwner = function() end, GetOwner = function() end, Show = function() end }
			GameTooltip_SetTitle, GameTooltip_AddNormalLine = function() end, function() end
			local press = { "OnEnter", "OnMouseDown", "OnMouseUp", "OnClick", "OnLeave" }
			local cases = {
				{ name = "closed", closed = true, steps = {}, atlas = "common-button-tertiary-square-normal" },
				{ name = "closed, hovered", closed = true, steps = { "OnEnter" }, atlas = "common-button-tertiary-square-hover" },
				{ name = "closed, pressed", closed = true, steps = { "OnEnter", "OnMouseDown" }, atlas = "common-button-tertiary-square-pressed" },
				{ name = "closed, held off it", closed = true, steps = { "OnEnter", "OnMouseDown", "OnLeave" }, atlas = "common-button-tertiary-square-pressed" },
				{ name = "closed, released", closed = true, steps = { "OnEnter", "OnMouseDown", "OnMouseUp" }, atlas = "common-button-tertiary-square-hover" },
				{ name = "closed, opened by a press", closed = true, steps = press, atlas = "common-button-tertiary-square-pressed" },
				{ name = "open", steps = {}, atlas = "common-button-tertiary-square-pressed" },
				{ name = "open, hovered", steps = { "OnEnter" }, atlas = "common-button-tertiary-square-hover" },
				{ name = "open, pressed", steps = { "OnEnter", "OnMouseDown" }, atlas = "common-button-tertiary-square-pressed" },
				{ name = "open, held off it", steps = { "OnEnter", "OnMouseDown", "OnLeave" }, atlas = "common-button-tertiary-square-pressed" },
				{ name = "open, closed by a press", steps = press, atlas = "common-button-tertiary-square-normal" },
			}
			local wrong = {}
			if rawget(toggle, "checkedTexture") or rawget(toggle, "checked") ~= nil then wrong[#wrong + 1] = "the toggle has a checked look" end
			-- An odd icon in the odd 23 px button centres on whole pixels; an even one sits half a pixel off and blurs.
			local icon = toggle.Icon
			if icon.width ~= icon.height or icon.width % 2 ~= toggle.width % 2 or icon.width > toggle.width then
				wrong[#wrong + 1] = ("the icon is %s by %s in a %s button"):format(tostring(icon.width), tostring(icon.height), tostring(toggle.width))
			end
			for _, case in ipairs(cases) do
				toggle.scripts.OnShow(toggle)
				pns.character.panelClosed = case.closed -- the look follows a saved close the next page reads
				init(301)
				Flush()
				for _, step in ipairs(case.steps) do toggle.scripts[step](toggle) end
				if toggle.Background.atlas ~= case.atlas then wrong[#wrong + 1] = case.name .. ": " .. tostring(toggle.Background.atlas) end
				-- The square's atlases are 34 px or more, so a square sized to its atlas draws past the 23 px button.
				local square = toggle.Background
				if not rawget(square, "fills") or rawget(square, "atlasSize") or rawget(square, "width") then
					wrong[#wrong + 1] = case.name .. ": the square does not fill the button"
				end
				end
			pns.character.panelClosed = nil
			GameTooltip, GameTooltip_SetTitle, GameTooltip_AddNormalLine = unpack(saved)
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if the toggle shows where there is no list of this character's to open (the overview, another player's
		-- profession), stays hidden on the crafting page, or is not among the window's own buttons: Blizzard's navigation
		-- looks only among the open window's descendants (Blizzard_GamepadSmartNavigation/Utility.lua, FindButtons), and a
		-- child of the panel would hide with it. Also if the cursor on it counts as inside the panel.
		it("the toggle shows with this character's crafting page and the d-pad can reach it with the panel closed", function()
			local panel, toggle, page = pns.panel, pns.panel.Toggle, ProfessionsFrame.CraftingPage
			local function Under(frame, ancestor)
				local parent = frame:GetParent()
				while parent do
					if parent == ancestor then return true end
					parent = parent:GetParent()
				end
				return false
			end
			panel.onCloseCallback(panel.CloseButton)
			assert(toggle:IsShown() and not panel:IsShown(), "the toggle stays with the panel closed")
			assert(tContains(buttons, toggle) and Under(toggle, ProfessionsFrame) and not Under(toggle, panel), "the toggle is a button of the window, not of the panel")
			toggle.list, toggle.scrollFrame = false, false -- a stand-in answers every key, where the game's Button has neither
			toggle:OnSmartNavSelect()
			assert(panel.Nav.zone == "outside", "the cursor on the toggle is outside the panel: " .. panel.Nav.zone)
			toggle:OnSmartNavDeselect()
			Flush()
			local local_ = Professions.InLocalCraftingMode
			for _, case in ipairs({
				{ name = "the overview page", leave = function() page:Hide(); page.scripts.OnHide(page) end,
					back = function() page:Show(); page.scripts.OnShow(page) end },
				{ name = "another player's profession", leave = function() Professions.InLocalCraftingMode = function() return false end; init(301) end,
					back = function() Professions.InLocalCraftingMode = local_; init(301) end },
			}) do
				case.leave()
				Flush()
				assert(not toggle:IsShown(), case.name .. ": no toggle")
				case.back()
				Flush()
				assert(toggle:IsShown(), case.name .. ": the toggle is back with the crafting page")
			end
			panel:SetOpen(true)
			Flush()
			assert(panel:IsShown(), "the panel is open for the specs after")
		end)
		-- Fails if the cursor landing on a forbidden button (a trade window's, say) has any method but IsForbidden called on
		-- it, which errors in the client (game.md, clean paths), or leaves the panel's zone where the cursor was.
		it("the cursor on a forbidden button counts as outside the panel and is asked nothing else", function()
			local nav, saved = pns.panel.Nav, SmartNavigation
			local forbidden = setmetatable({ IsForbidden = function() return true end },
				{ __index = function(_, key) error("asked a forbidden button for " .. key) end })
			SmartNavigation = { activeInfo = { frame = ProfessionsFrame }, currentButton = forbidden }
			nav.zone = "list"
			local ok, err = pcall(nav.Evaluate, nav)
			SmartNavigation = saved
			assert(ok and nav.zone == "outside", "zone " .. tostring(nav.zone) .. ": " .. tostring(err))
		end)
		-- Fails if rows are made ahead or Blizzard reads the window's buttons in a frame that drew the list or did the other: they
		-- added up to 12 ms as professions changed (Deck, 2026-12-25). A row in view is drawn whatever else the frame did.
		it("no rows are made ahead and no buttons read in a frame already at work", function()
			local list, queued, run = pns.panel.List, {}, RunNextFrame
			local nav, reads = pns.panel.Nav, 0
			local navigation = { SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection }
			local taken, kept = 0, { list.Take, list.budgetAt, list.warmed, list.rowsWanted, list.headingsWanted, list.finished }
			list.Take = function(...) taken = taken + 1 return kept[1](...) end
			RunNextFrame = function(fn) queued[#queued + 1] = fn end
			list.rowsWanted, list.headingsWanted = list.rows:GetNumActive() + list:IdleCount(list.rows) + 1, 0
			local ok, err = pcall(function()
				list.budgetAt = GetTime()
				list:WarmStep()
				assert(taken == 0 and queued[1] == list.RunWarmStep, "rows made in the frame that drew: " .. taken)
				list.budgetAt = GetTime() - 1
				list.finished = false
				list:WarmStep()
				assert(taken == 0 and not list.warming, "rows made ahead of a list still being drawn")
				list.finished = true
				list:WarmStep()
				assert(taken > 0, "no row is made in the next frame")
				SmartNavigation = { RefreshButtonGroups = function() reads = reads + 1 end }
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = function() end, function() end
				nav.created, list.warmed = true, true
				nav:Sync()
				assert(reads == 0 and queued[#queued] == nav.RunSync, "the buttons are read in the frame that made rows")
				list.budgetAt = GetTime() - 1
				nav:Sync()
				assert(reads == 1 and not list:OpenBudget(0), "the read is not made in a free frame, or leaves it free")
			end)
			RunNextFrame = run
			SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = unpack(navigation, 1, 3)
			list.Take, list.budgetAt, list.warmed, list.rowsWanted, list.headingsWanted, list.finished = unpack(kept, 1, 6)
			assert(ok, err)
		end)
		-- Fails if the cursor stays on a control the panel hid with itself, in or after a fight, or is taken from a window that
		-- is gone or not in focus, or from a button that is not the panel's.
		it("a panel hidden under the cursor gives it to the toggle", function()
			local panel, toggle, nav = pns.panel, pns.panel.Toggle, SmartNavigation
			local lockdown, own = InCombatLockdown, { toggle.IsVisible, toggle.OnSmartNavSelect }
			init(301)
			Flush()
			local row = panel.List.frames[2]
			local cases = {
				{ name = "a row, the X pressed", at = row, moves = true },
				{ name = "the X itself", at = panel.CloseButton, moves = true },
				{ name = "a button of the window's", at = CreateFrame("Button", nil, ProfessionsFrame) },
				{ name = "another window in focus", at = row, focus = {} },
				{ name = "the page gone", at = row, wanted = false },
				{ name = "a fight on, then over", at = row, combat = true, moves = true },
			}
			toggle.OnSmartNavSelect = function() end
			local wrong = {}
			local ok, err = pcall(function()
				for _, case in ipairs(cases) do
					local fighting = case.combat or false
					case.at.control = false -- a stand-in answers every key, where the game's Button has none
					InCombatLockdown = function() return fighting end
					panel:SetShown(false)
					panel.IsVisible = function() return false end
					toggle.IsVisible = function() return true end
					panel.wanted = case.wanted ~= false
					SmartNavigation = { activeInfo = { frame = case.focus or ProfessionsFrame }, currentButton = case.at,
						SetTargetButtonForFrame = function(game, _, button) game.currentButton = button or game.currentButton end }
					panel:Hidden()
					if fighting then
						if SmartNavigation.currentButton ~= case.at then wrong[#wrong + 1] = case.name .. ": moved in the fight" end
						fighting = false
						panel.Nav:CursorAfterCombat()
					end
					if (SmartNavigation.currentButton == toggle) ~= (case.moves or false) then wrong[#wrong + 1] = case.name end
				end
			end)
			SmartNavigation, InCombatLockdown = nav, lockdown
			panel.IsVisible, toggle.IsVisible, toggle.OnSmartNavSelect, panel.wanted = nil, own[1], own[2], true
			panel:SetOpen(true)
			Flush()
			assert(ok, err)
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if a fight leaves the cursor on Map Pin's secure button, hidden with no place, where the next press lands at the
		-- window's top left, or if the fight's end leaves it on Map Pin, where A pins the place and opens no map; if a button
		-- turns off or on under the cursor, where Blizzard makes the window's bindings again in our run (SmartNavigation.lua,
		-- TrackButtonEnabledState); if the cursor, the secure button or a jump is moved while one of the fight's two limits
		-- holds, or a jump is left set through it; if the secure button comes back with no action; or if the cursor's step back
		-- shows Map Pin's tooltip with its "not in combat" line. The game says nothing of which limit starts or ends first, so
		-- every order runs.
		it("a fight moves the cursor from Map Pin's secure button to Map Pin and back, and turns no button off or on under it", function()
			local panel, pins = pns.panel, pns.panel.Details.Pins
			local button, more = pins.mapButton, pins.mapMore
			local names = { "PinShield", "PinNavFrame", "PinShieldOf", "HidePinShields", "RestorePinShields" }
			local kept = { SmartNavigation, C_RestrictedActions, Enum.AddOnRestrictionType, Enum.AddOnRestrictionState, InCombatLockdown, SLASH_MAPPIN1,
				pns.options.openMap, button.canPin, SMART_NAV_INPUT_DIRECTION, SmartNavigation_AddJumpNavigationOverride,
				SmartNavigation_ClearJumpNavigationOverridesInDirection }
			local keptPins, secureNS = {}, setmetatable({}, { __index = pns })
			load("RecipePanel.lua", secureNS) -- its own secure buttons, through a table that reads the rest from the panel's namespace
			for _, name in ipairs(names) do keptPins[name], pns[name] = pns[name], secureNS[name] end
			local lockdown, restricted, wrong = false, false, {}
			local where
			local function Wrong(what) wrong[#wrong + 1] = where .. ": " .. what end
			InCombatLockdown = function() return lockdown end
			C_RestrictedActions = { IsAddOnRestrictionActive = function() return restricted end }
			Enum.AddOnRestrictionType, Enum.AddOnRestrictionState = { Combat = 0 }, { Inactive = 0, Activating = 1, Active = 2 }
			SLASH_MAPPIN1, pns.options.openMap, button.canPin = "/mappin", true, true
			local function Send(...)
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then scripts.OnEvent(frame, ...) end
				end
			end
			local jumps = {} -- [frame] = { [direction] = target }, as Blizzard keeps them
			local function Jumps()
				local held = 0
				for _, directions in pairs(jumps) do for _ in pairs(directions) do held = held + 1 end end
				return held
			end
			SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
			SmartNavigation_AddJumpNavigationOverride = function(frame, direction, to)
				if lockdown or restricted then return Wrong("a jump set in the fight") end
				jumps[frame] = jumps[frame] or {}
				jumps[frame][direction] = to
			end
			SmartNavigation_ClearJumpNavigationOverridesInDirection = function(frame, direction)
				if lockdown or restricted then return Wrong("a jump cleared in the fight") end
				if jumps[frame] then jumps[frame][direction] = nil end
			end
			-- Each limit holds from the end of the event that starts it, and is over before the one that ends it.
			local starts = { function() Send("ADDON_RESTRICTION_STATE_CHANGED", 0, 1); restricted = true end,
				function() Send("PLAYER_REGEN_DISABLED"); lockdown = true end }
			local ends = { function() restricted = false; Send("ADDON_RESTRICTION_STATE_CHANGED", 0, 0) end,
				function() lockdown = false; Send("PLAYER_REGEN_ENABLED") end }
			pns.PinShield(button, { mapID = 1429, x = 0.5, y = 0.5 })
			local shield = pns.PinShieldOf(button)
			local patched = { button, more, shield }
			local scrollFrame, list = rawget(button, "scrollFrame"), rawget(button, "list")
			button.scrollFrame, button.list = false, false -- the stand-in answers every key; Map Pin has neither
			for _, frame in ipairs(patched) do
				local on = true
				frame.IsEnabled = function() return on end
				frame.SetEnabled = function(self, want)
					want = want and true or false
					if want ~= on and SmartNavigation.currentButton == self then Wrong(want and "turned on under the cursor" or "turned off under the cursor") end
					on = want
				end
				frame.Enable, frame.Disable = function(self) self:SetEnabled(true) end, function(self) self:SetEnabled(false) end
			end
			button.IsVisible = function() return true end
			local action
			for _, call in ipairs({ "Hide", "Show", "ClearAllPoints", "SetAllPoints", "SetAttribute" }) do
				local own = shield[call]
				shield[call] = function(self, key, value)
					if lockdown then Wrong(call .. " on the secure button in the lockdown") end
					if call == "SetAttribute" and key == "type" then action = value end
					return own(self, key, value)
				end
			end
			local ok, err = pcall(function()
				for _, case in ipairs({
					{ name = "Map Pin's secure button", target = { mapID = 1429, x = 0.5, y = 0.5 }, from = shield, fights = button },
					{ name = "Map Pin with no secure button", from = button, fights = button },
					{ name = "Map Pin's list button", from = more, fights = more },
				}) do
					for order = 0, 3 do
						local starting, ending = order % 2 + 1, math.floor(order / 2) + 1
						where = ("%s, starts %d, ends %d"):format(case.name, starting, ending)
						pns.PinShield(button, case.target)
						SmartNavigation = { activeInfo = { frame = ProfessionsFrame }, currentButton = case.from,
							SetTargetButtonForFrame = function(game, _, to)
								if lockdown or restricted then Wrong("the cursor moved in the fight") end
								if to == shield and pins.combat then Wrong("Map Pin's tooltip still says not in combat") end
								game.currentButton = to or game.currentButton
							end }
						panel.Nav:Clear()
						panel.Nav:Sync()
						local set = Jumps()
						starts[starting]()
						starts[3 - starting]()
						if SmartNavigation.currentButton ~= case.fights then Wrong("the fight has the cursor elsewhere") end
						if button:IsEnabled() or more:IsEnabled() or shield:IsShown() or action then Wrong("a fight leaves Map Pin on") end
						if set == 0 or Jumps() ~= 0 then Wrong(("%d of %d jumps left in the fight"):format(Jumps(), set)) end
						ends[ending]()
						ends[3 - ending]()
						if SmartNavigation.currentButton ~= case.from then Wrong("the fight's end has the cursor elsewhere") end
						if not (button:IsEnabled() and more:IsEnabled()) then Wrong("the fight's end leaves Map Pin off") end
						if (action == "macro") ~= (case.target ~= nil) then Wrong("the secure button's action is " .. tostring(action)) end
						if Jumps() ~= set then Wrong(("%d of %d jumps back after the fight"):format(Jumps(), set)) end
					end
				end
			end)
			panel.Nav:Clear() -- while the stand-ins answer
			for _, call in ipairs({ "Hide", "Show", "ClearAllPoints", "SetAllPoints", "SetAttribute" }) do shield[call] = nil end
			for _, frame in ipairs(patched) do frame.IsEnabled, frame.SetEnabled, frame.Enable, frame.Disable = nil, nil, nil, nil end
			button.IsVisible, button.canPin, button.scrollFrame, button.list = nil, kept[8], scrollFrame, list
			for _, name in ipairs(names) do pns[name] = keptPins[name] end
			SmartNavigation, C_RestrictedActions, Enum.AddOnRestrictionType, Enum.AddOnRestrictionState, InCombatLockdown, SLASH_MAPPIN1,
				pns.options.openMap = unpack(kept, 1, 7)
			SMART_NAV_INPUT_DIRECTION, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = unpack(kept, 9, 11)
			Flush()
			assert(ok, err)
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
		-- Fails if the toggle overlaps the link button, with the link button shown (mouse); if, with it hidden by the Gamepad UI
		-- (Blizzard_ProfessionsFrame.lua, InitializeGamepad), where the toggle takes its place, the toggle reaches into
		-- the rank bar past the link button's 2 px, which are clear in both arts: the bar is HIGH strata and draws over it
		-- (Blizzard_ProfessionsCrafting.xml); or if a rank mark is placed
		-- after the toggle: ranks are recorded and not shown (docs/design.md, "Ranks").
		it("the toggle sits after the link button without overlapping, and no rank mark follows it", function()
			local page, toggle = ProfessionsFrame.CraftingPage, pns.panel.Toggle
			local function Left(frame)
				if rawget(frame, "left") then return frame.left end
				for _, point in ipairs(rawget(frame, "points") or {}) do
					if point[1] == "LEFT" then
						local to, edge, x = point[2], point[3], point[4] or 0
						return Left(to) + (edge == "RIGHT" and to.width or 0) + x
					end
				end
				error("no left edge")
			end
			local function After(frame)
				for _, other in ipairs(made) do
					for _, point in ipairs(rawget(other, "points") or {}) do
						if point[2] == frame then return other end
					end
				end
			end
			local link = page.LinkButton
			for _, case in ipairs({ { name = "mouse", linkShown = true }, { name = "Gamepad UI", linkShown = false } }) do
				link:SetShown(case.linkShown)
				init(301)
				Flush()
				assert(After(toggle) == nil, case.name .. ": no rank mark is placed after the toggle")
				local toggleLeft, linkRight = Left(toggle), link.left + link.width
				if case.linkShown then
					assert(toggleLeft >= linkRight, case.name .. ": the toggle overlaps the link button")
				else
					local bar = page.RankBar
					assert(toggleLeft >= bar.left + bar.width - 2, case.name .. ": the toggle is clear of the rank bar, in the hidden link button's place")
				end
			end
			link:Show()
		end)
		-- Fails if choosing a recipe resizes or moves the details or the list: the list scrolled and moved under the gamepad cursor when
		-- the details sized to their reagents.
		it("choosing a recipe leaves the list and the details where they are", function()
			local schematic = {} -- these stand-ins stay for the specs after: the selection and its details stay too
			local ok, err = pcall(function()
				PlaySound, SOUNDKIT = function() end, { UI_90_BLACKSMITHING_TREEITEMCLICK = 1 }
				ITEM_MIN_SKILL, TRADESKILL_REAGENT_COUNT, PROFESSIONS_REAGENT_CONTAINER_LABEL, PROFESSIONS_CATEGORY_UNLEARNED = "%s %d", "%d/%d", "Reagents:", "Unlearned"
				RED_FONT_COLOR, TextureKitConstants, GameTooltip_Hide = HIGHLIGHT_FONT_COLOR, { IgnoreAtlasSize = 1 }, function() end
				Enum.CraftingReagentType = { Basic = 1 }
				WowStyle1FilterDropdownStateEnabled = "classic"
				C_Item = { GetItemCount = function() return 0 end, GetItemNameByID = function(id) return "Reagent " .. id end,
					GetItemIconByID = function() return 1 end, GetItemQualityByID = function() return 1 end }
				Professions = { InLocalCraftingMode = function() return true end, GetFirstRecipe = function(r) return r end,
					SetupOutputIconCommon = function() end, GetProfessionBackgroundAtlas = function() end }
				pns.SourceRows, pns.SortPlaces = function() return {} end, function() end
				C_TradeSkillUI.GetRecipeSchematic = function() return schematic end
				local standIn = CreateFrame
				local function Measured(frame)
					frame.GetFontString = function() return Fake(frame) end
					frame.GetHeight, frame.GetVerticalScroll = function() return 0 end, function() return 0 end -- the list keeps the selected row in view
					return frame
				end
				CreateFrame = function(...) return Measured(standIn(...)) end
				for _, frame in ipairs(made) do Measured(frame) end
				local function Find(key) for _, frame in ipairs(made) do if rawget(frame, key) then return frame end end end
				local panel, detail = Find("CloseButton"), Find("ReagentsLabel")
				panel.GetTop, panel.GetBottom = function() return 800 end, function() return 100 end
				local list = ProfessionsFrame.CraftingPage.RecipeList
				list.GetTop, list.GetBottom = function() return 728 end, function() return 150 end -- 72 below the panel's top, 50 above its bottom
				local listArea
				for _, frame in ipairs(made) do if rawget(frame, "Clip") then listArea = frame end end
				local placed = 0 -- every change of size or place of the two boxes
				for _, frame in ipairs({ detail, listArea }) do
					for _, name in ipairs({ "SetHeight", "SetPoint", "ClearAllPoints" }) do
						frame[name] = function(self, ...) placed = placed + 1; if name == "SetHeight" then self.height = ... end end
					end
				end
				pns.ClearUnlearnedCache()
				init(300)
				Flush()
				local row
				for _, button in ipairs(buttons) do if button:IsShown() and rawget(button, "recipe") then row = row or button end end
				local function Pick(reagents)
					schematic.reagentSlotSchematics = {}
					for id = 1, reagents do schematic.reagentSlotSchematics[id] = { reagentType = 1, quantityRequired = 1, reagents = { { itemID = id } } } end
					detail.recipeID = nil
					row.scripts.OnClick(row, "LeftButton")
				end
				Pick(2)
				local height = detail.height
				placed = 0
				Pick(8)
				assert(placed == 0 and detail.height == height, "8 reagents after 2 changed the boxes: " .. placed .. " changes")
				assert(height >= 91.5 + 25.5 + 2 * 45 + 39 + 20, "3 reagents fit without scrolling: " .. height) -- label 33 below the header
			end)
			schematic.reagentSlotSchematics = {}
			assert(ok, err)
		end)
		-- Fails if a frame the details or the stick's hint make on first need, which can come in combat, is made under the window
		-- there, or never reaches where it shows: reagent rows past those made ahead, Map Pin's controls when combat came before
		-- they were made ahead, the hint on the list's scroll bar's thumb when the window's glow comes back in combat.
		it("frames made on first need in combat are made off the window and still show", function()
			wipe(blocked)
			local panel = pns.panel
			local details, pins, nav = panel.Details, panel.Details.Pins, panel.Nav
			local schematic, picked = C_TradeSkillUI.GetRecipeSchematic, { reagentSlotSchematics = {} }
			local saved = { pins.mapButton, pins.mapMore, nav.stickAt, nav.hints, GamepadScrollBarHint, rawget(panel, "FrameGlow"), ProfessionsFrame.FrameGlow }
			C_TradeSkillUI.GetRecipeSchematic = function() return picked end
			local function Pick(reagents)
				wipe(picked.reagentSlotSchematics)
				for id = 1, reagents do picked.reagentSlotSchematics[id] = { reagentType = 1, quantityRequired = 1, reagents = { { itemID = id } } } end
				local row
				for _, button in ipairs(buttons) do if button:IsShown() and rawget(button, "recipe") then row = row or button end end
				row.scripts.OnClick(row, "LeftButton")
				Flush()
			end
			local cases = {
				{ name = "reagent rows", run = function() Pick(#details.reagentRows + 4) end, shown = function()
					for _, button in ipairs(details.reagentRows) do if not (button:IsShown() and button:GetParent() == details.child) then return false end end
					return true
				end },
				{ name = "Map Pin's controls", run = function()
					pins.mapButton, pins.mapMore = false, false
					Pick(1)
				end, shown = function() return pins.mapButton and pins.mapButton:IsShown() and pins.mapButton:GetParent() == details end },
				{ name = "the stick's hint", run = function()
					GamepadScrollBarHint = Fake()
					local bar = panel.List.scroll.ScrollBar
					bar.Track = Fake(bar)
					bar.Track.Thumb = Fake(bar.Track)
					nav.stickAt, nav.hints = "list", {}
					panel.FrameGlow, ProfessionsFrame.FrameGlow = Fake(panel), Fake(ProfessionsFrame)
					panel.FrameGlow:Hide()
					nav:Glow("OnShow")
				end, shown = function()
					local hint = nav.hints.list
					return hint ~= nil and hint:IsShown() and hint:GetParent() == panel.List.scroll.ScrollBar.Track.Thumb
				end },
			}
			local ok, err = pcall(function()
				for _, case in ipairs(cases) do
					InCombatLockdown = function() return true end
					case.run()
					assert(#blocked == 0, case.name .. ": made under the window in combat: " .. table.concat(blocked, ", "))
					assert(case.shown(), case.name .. ": shown in combat")
					InCombatLockdown = function() return false end
					CombatEnds()
				end
			end)
			InCombatLockdown = function() return false end
			C_TradeSkillUI.GetRecipeSchematic = schematic
			pins.mapButton, pins.mapMore, nav.stickAt, nav.hints, GamepadScrollBarHint = saved[1], saved[2], saved[3], saved[4], saved[5]
			panel.FrameGlow, ProfessionsFrame.FrameGlow = saved[6], saved[7]
			assert(ok, err)
		end)
		-- Fails if a failed load of a reagent asks again from its own answer, which redrew and asked every frame; or if it is never asked
		-- again, so a reagent that loads later keeps a blank name.
		it("a reagent whose load fails is asked again only by the next draw, and its name shows once it loads", function()
			local details, schematic, name, item = pns.panel.Details, C_TradeSkillUI.GetRecipeSchematic, C_Item.GetItemNameByID, Item
			local answers, asked, loadedName = {}, 0, nil
			C_TradeSkillUI.GetRecipeSchematic = function()
				return { reagentSlotSchematics = { { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 8888 } } } } }
			end
			C_Item.GetItemNameByID = function(id) if id == 8888 then return loadedName end return name(id) end
			Item = { CreateFromItemID = function()
				asked = asked + 1
				return { ContinueOnItemLoad = function(_, fn) answers[#answers + 1] = fn end }
			end }
			local function Draw() details:Invalidate(); pns.panel:ShowDetails(); Flush() end
			local function Answer(success) local pending = answers; answers = {}; for _, fn in ipairs(pending) do fn(8888, success) end; Flush() end
			Draw()
			Answer(false)
			Flush()
			local afterFailure, blank = asked, details.reagentRows[1].Text.text
			Draw() -- the next draw, from anything else that asks
			loadedName = "Linen Cloth"
			Answer(true)
			local shown = details.reagentRows[1].Text.text
			C_TradeSkillUI.GetRecipeSchematic, C_Item.GetItemNameByID, Item = schematic, name, item
			Draw()
			assert(afterFailure == 1 and asked == 2, ("asked %d times after the failure, %d in all"):format(afterFailure, asked))
			assert(blank == "0/1 " and shown == "0/1 Linen Cloth", ("shown %q after the failure, %q once loaded"):format(tostring(blank), tostring(shown)))
		end)
		-- Fails if the details' header stays fixed above the reagents: the whole box is one scroll, as the quest
		-- log's details scroll their title (QuestMapFrame.xml:801), and a new recipe must open at its name.
		it("the details' header scrolls with the reagents, and a new recipe opens at the top", function()
			local detail, detailScroll
			for _, frame in ipairs(made) do if rawget(frame, "ReagentsLabel") then detail = frame end end
			for _, frame in ipairs(made) do if rawget(frame, "ScrollBar") and rawget(frame, "parent") == detail then detailScroll = frame end end
			local content = rawget(detail.Name, "parent")
			assert(detailScroll and rawget(content, "parent") == detailScroll and rawget(detail.ReagentsLabel, "parent") == content,
				"the name and the reagents label are inside the details' scroll")
			local tops = {}
			detailScroll.SetVerticalScroll = function(_, offset) tops[#tops + 1] = offset end
			local picks = {}
			for _, button in ipairs(buttons) do if button:IsShown() and rawget(button, "recipe") then picks[#picks + 1] = button end end
			picks[1].scripts.OnClick(picks[1], "LeftButton")
			Flush()
			tops = {}
			picks[2].scripts.OnClick(picks[2], "LeftButton")
			Flush()
			assert(tops[1] == 0, "a new recipe scrolls the details back to the top")
		end)
		-- Fails if Shift on a row, the made item or a material puts no link in an open chat box, if the row is selected as well, or if
		-- Shift with no chat box open does nothing: the window's own list and icons link the same way
		-- (Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua, Initializer).
		it("Shift links a recipe, what it makes and a material in an open chat box", function()
			local panel, insert, schematic = pns.panel, ChatFrameUtil.TryInsertChatLink, C_TradeSkillUI.GetRecipeSchematic
			local details, linked, chatOpen, rows = panel.Details, {}, true, {}
			local box = ProfessionsFrame.CraftingPage.RecipeList.SearchBox
			local ok, err = pcall(function()
				C_TradeSkillUI.GetRecipeSchematic = function() return { outputItemID = 2851, reagentSlotSchematics = {
					{ reagentType = Enum.CraftingReagentType.Basic, quantityRequired = 1, reagents = { { itemID = 2589 } } } } } end
				details:Invalidate(); panel:ShowDetails(); Flush()
				for _, button in ipairs(buttons) do if button:IsShown() and rawget(button, "recipe") then rows[#rows + 1] = button end end
				local first, second = rows[1], rows[2]
				first.scripts.OnClick(first, "LeftButton"); Flush()
				-- With Shift held, as Blizzard_ChatFrameBase/Mainline/ChatFrameUtilOverrides.lua, InsertLink: false with no box open.
				ChatFrameUtil.TryInsertChatLink = function(link)
					if chatOpen and link then linked[#linked + 1] = link end
					return chatOpen and link ~= nil
				end
				second.scripts.OnClick(second, "LeftButton"); Flush()
				assert(linked[1] == "recipe:" .. second.recipe.recipeID, "the row linked " .. tostring(linked[1]))
				assert(panel.selected == first.recipe, "linking a row selected it too")
				details.Output.scripts.OnClick(details.Output)
				local reagent = details.reagentRows[1]
				reagent.scripts.OnClick(reagent)
				assert(table.concat(linked, " ", 2) == "item:2851 item:2589", "the icons linked " .. table.concat(linked, " ", 2))
				-- The game's call would write an item's name in the window's search box from here, and taint its list.
				box.HasFocus = function() return true end
				details.Output.scripts.OnClick(details.Output); reagent.scripts.OnClick(reagent)
				assert(#linked == 3, "an item was linked while the window's search box had the keyboard")
				box.HasFocus = nil
				chatOpen = false
				second.scripts.OnClick(second, "LeftButton"); Flush()
				assert(panel.selected == second.recipe and #linked == 3, "with no chat box open, Shift still selects")
			end)
			ChatFrameUtil.TryInsertChatLink, C_TradeSkillUI.GetRecipeSchematic = insert, schematic
			box.HasFocus = nil
			details:Invalidate(); panel:ShowDetails(); Flush()
			assert(ok, err)
		end)
		-- Fails if a row keeps its template's mark: on a controller, Y on it opens the window's menu, whose Share put the recipe
		-- selected in the window's own list in chat (Deck, 71619, 2026-12-28).
		it("no row of ours answers to the window's Y menu", function()
			local rows = 0
			for _, button in ipairs(buttons) do
				if rawget(button, "recipe") then
					rows = rows + 1
					assert(rawget(button, "buttonContext") == nil, "a row carries " .. tostring(button.buttonContext))
				end
			end
			assert(rows > 0, "no rows were made")
		end)
		-- Fails if the panel goes away with nothing found, or if the
		-- empty list says the wrong thing: nothing found yet is a heading and what to do, a search that matches nothing is flat.
		it("stays up with nothing found and says why an empty list is empty", function()
			local panel, empty
			for _, frame in ipairs(made) do if rawget(frame, "CloseButton") then panel = frame end end
			for _, text in ipairs(strings) do if text.text == "There are no results with your current filters." then empty = text end end
			local head = empty and empty.Head
			local box = ProfessionsFrame.CraftingPage.RecipeList.SearchBox
			local foundBefore, metBefore = pns.db.found.recipes, pns.db.met.recipes
			local function Settle() pns.ClearUnlearnedCache(); pns.RequestPanel(); Flush() end
			local function Search(text) box:SetText(text); box.scripts.OnTextChanged(box, true); Flush() end
			local ok, err = pcall(function()
				assert(panel and empty, "the panel and its message exist")
				pns.db.found.recipes, pns.db.met.recipes = { [101] = { { kind = "trainer", count = 1, skill = 30 } } }, {}
				init(300)
				Settle()
				assert(panel:IsShown() and #Names() == 1, "shown with a find")
				pns.db.found.recipes = {}
				Settle()
				assert(panel:IsShown() and empty:IsShown() and head:IsShown() and empty.text ~= "There are no results with your current filters.",
					"up with nothing found, under a heading and what to do")
				pns.db.found.recipes = { [101] = { { kind = "trainer", count = 1, skill = 30 } } }
				Settle()
				assert(panel:IsShown() and #Names() == 1 and not empty:IsShown(), "shown again after a find")
				Search("zzz")
				assert(panel:IsShown() and empty:IsShown() and not head:IsShown() and empty.text == "There are no results with your current filters.",
					"a search matching nothing among finds says the window's own sentence, with no heading")
			end)
			Search("")
			pns.db.found.recipes, pns.db.met.recipes = foundBefore, metBefore
			Settle()
			assert(ok, err)
		end)
		-- Fails if the bar's count or fill is wrong: the text is the list's count, the fill is learned over learned plus listed, nothing
		-- stays the empty frame, and a recipe learned moves both.
		it("the discovery bar counts the unlearned and fills with the learned", function()
			local bar, fullWidth
			-- The client's NEW_RECIPE_LEARNED clears the read, which is the only way the learned count changes.
			local function Relearned()
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "NEW_RECIPE_LEARNED") end
				end
				pns.ClearUnlearnedCache(); pns.RequestPanel(); Flush()
			end
			for _, frame in ipairs(made) do if rawget(frame, "Fill") and rawget(frame, "text") then bar = frame end end
			local foundBefore, metBefore, levelBefore = pns.db.found.recipes, pns.db.met.recipes, pns.options.sourceLevel
			local ok, err = pcall(function()
				pns.db.found.recipes = { [101] = { { kind = "trainer", count = 1, skill = 30 } } }
				-- Six unlearned candidates in the skill line; 101 is known, 102 and later 103 heard from friends.
				local early, late = { [102] = pns.LEVEL.FRIENDS }, { [102] = pns.LEVEL.FRIENDS, [103] = pns.LEVEL.FRIENDS }
				local cases = {
					{ name = "nothing learned", level = pns.LEVEL.SELF, met = early, learned = {}, text = "1 Unlearned" },
					{ name = "some learned", level = pns.LEVEL.FRIENDS, met = early, learned = { 901 }, text = "2 Unlearned", share = 1 / 3 },
					{ name = "more heard and learned", level = pns.LEVEL.FRIENDS, met = late, learned = { 901, 902, 903, 904, 905, 906 }, text = "3 Unlearned", share = 6 / 9 },
				}
				for _, case in ipairs(cases) do
					pns.options.sourceLevel, pns.db.met.recipes = case.level, case.met
					learnedIDs = {}
					for _, id in ipairs(case.learned) do learnedIDs[id] = true end
					Relearned()
					assert(bar.text.text == case.text, ("%s says %q"):format(case.name, bar.text.text))
					assert((bar.Fill.shown == true) == (case.share ~= nil), ("%s fill shown: %s"):format(case.name, tostring(bar.Fill.shown)))
					-- The mask is the bar's width times the share, so two shares keep their ratio.
					if case.share then
						local full = bar.Mask.width / case.share
						fullWidth = fullWidth or full
						assert(math.abs(full - fullWidth) < 0.01, ("%s fill %s is not %s of %s"):format(case.name, tostring(bar.Mask.width), tostring(case.share), tostring(fullWidth)))
					end
				end
				-- A recipe learned after the bar was drawn: the count drops by one and the fill rises (NEW_RECIPE_LEARNED clears the read).
				pns.options.sourceLevel = pns.LEVEL.FRIENDS
				learnedIDs = {}
				Relearned()
				local was = bar.text.text
				pns.db.found.recipes[102] = { { kind = "trainer", count = 1, skill = 30 } }
				learnedIDs[102] = true
				Relearned()
				assert(bar.text.text ~= was and bar.Fill.shown, ("learning did not move the bar: %s then %s"):format(was, bar.text.text))
			end)
			learnedIDs = {}
			pns.db.found.recipes, pns.db.met.recipes, pns.options.sourceLevel = foundBefore, metBefore, levelBefore
			Relearned()
			assert(ok, err)
		end)
		-- The filter arrow beside the discovery bar and its list of boxes (Panel.lua), pressed as the player does. Four recipes stand
		-- in: a trainer's at skill 30, one sold and dropped, a quest's, and one come across with no source.
		describe("the filter arrow", function()
			local saved, bar
			local ALL = "Plans: High,Plans: Near,Plans: Sourced,Plans: Unseen"
			local function Filters() return pns.panel.Filters end
			-- Every recipe the list holds, placed in view or not.
			local function Listed()
				local names = {}
				for _, item in ipairs(pns.panel.List.items) do if item.recipe then names[#names + 1] = item.recipe.name end end
				table.sort(names)
				return table.concat(names, ",")
			end
			local function Open()
				local filters = Filters()
				if not filters.open then filters.arrow.scripts.OnClick(filters.arrow) end
				Flush()
				local entries = {}
				for _, entry in ipairs(filters.entries) do
					if entry:IsShown() then
						entry.list = false -- the stand-in answers every key; a real entry has no list
						entries[#entries + 1] = entry
					end
				end
				return entries
			end
			local function Press(key)
				for _, entry in ipairs(Open()) do if entry.filter and entry.filter.key == key then entry.scripts.OnClick(entry) end end
				Flush()
			end
			local function Ticks()
				local ticks = {}
				for _, entry in ipairs(Open()) do if entry.filter then ticks[#ticks + 1] = entry.checked and "x" or "-" end end
				return table.concat(ticks)
			end
			-- The client's NEW_RECIPE_LEARNED clears the read, which is how the learned recipes change.
			local function Relist(skill)
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "NEW_RECIPE_LEARNED") end
				end
				pns.ClearUnlearnedCache()
				init(skill)
				Flush()
			end
			-- Counted by the read's own line, which only a working build makes.
			local function Reads(withLearned)
				local finished = 0
				for _, line in ipairs(traces) do
					if line:find("recipes read ", 1, true) and line:find("learned=" .. tostring(withLearned), 1, true) then finished = finished + 1 end
				end
				return finished
			end
			local function RowColor(name)
				for _, button in ipairs(buttons) do
					if button:IsShown() and rawget(button, "recipe") and button.Label.text == name then return button.color end
				end
			end
			local function RowOf(name)
				for _, button in ipairs(buttons) do
					if button:IsShown() and rawget(button, "recipe") and button.Label.text == name then return button end
				end
			end
			local function BandOfRow(name)
				local band
				for _, item in ipairs(pns.panel.List.items) do
					if item.band then band = item.band elseif item.recipe.name == name then return band end
				end
			end
			setup(function()
				saved = { found = pns.db.found.recipes, met = pns.db.met.recipes, parent = UIParent, shield = pns.PinShieldOf, learnSkill = pns.seed.learnSkill }
				UIParent = { GetTop = function() return 1200 end, GetWidth = function() return 1600 end, GetEffectiveScale = function() return 1 end, IsShown = function() return true end }
				pns.PinShieldOf = function() end -- RecipePanel.lua's: no entry of this list has a secure button
				-- The stand-in's IsShown reads the parents, as the game's IsVisible does.
				Filters().arrow.IsVisible = function(arrow) local parent = arrow:GetParent(); return rawget(arrow, "shown") ~= false and parent:IsShown() end
				pns.db.found.recipes = { [101] = { { kind = "trainer", count = 1, skill = 30 } },
					[104] = { { kind = "vendor", npc = 7001, count = 1 }, { kind = "drop", npc = 7002, count = 1 } },
					[107] = { { kind = "quest", quest = 5, count = 1 } } }
				pns.db.met.recipes = { [102] = pns.LEVEL.FRIENDS }
				pns.seed.learnSkill = { [901] = 10, [902] = 100 }
				for _, frame in ipairs(made) do if rawget(frame, "Fill") and rawget(frame, "text") then bar = frame end end
				Relist(20)
			end)
			teardown(real(function()
				Filters():Close()
				Filters().arrow.IsVisible = nil
				pns.character.listFilters, learnedIDs = nil, {}
				pns.db.found.recipes, pns.db.met.recipes, UIParent, pns.PinShieldOf, pns.seed.learnSkill = saved.found, saved.met, saved.parent, saved.shield, saved.learnSkill
				Relist(40)
			end))
			-- Fails if a full bar's fill does not end 5 px inside the art on both sides, as the template's 441 px fill sits in its
			-- 451 px art (Blizzard_ProfessionsRankBar.xml), or if the mask stops short of the fill's end.
			it("a full discovery bar's fill ends 5 px inside the art on both sides", function()
				bar:UpdateDiscovery(0, 7)
				local fill, mask = bar.Fill, bar.Mask
				local left = rawget(fill, "points")[1][2]
				local right = bar.width - (left + fill.width)
				local maskRight = left + rawget(mask, "points")[1][4] + mask.width
				bar.shownKey = false
				pns.RequestPanel()
				Flush()
				assert(left == 5 and right == 5, ("the full fill leaves %s px left and %s px right"):format(left, right))
				assert(maskRight >= left + fill.width, ("the full mask ends at %s, the fill at %s"):format(maskRight, left + fill.width))
			end)
			-- Fails if the arrow's visible box is off the bar's visible middle, 13 px under the bar frame's top (Deck, 80c02dc,
			-- 2026-12-08), where the link button's drop puts a button beside the window's bar; the arrow art's own box sits 2 px
			-- above its texture's middle (same screenshot), so the art is drawn 2 lower in its button. Or if it is not right of the bar.
			it("the arrow sits right of the discovery bar, its visible box on the bar's visible middle", function()
				local function Point(frame) return rawget(frame, "points")[1] end
				-- A point's height below the bar's top: TOP points from the top, LEFT, RIGHT and CENTER from the middle.
				local function BelowTop(relPoint, y) return (relPoint:find("TOP") and 0 or bar.height / 2) - y end
				local arrow = Point(Filters().arrow)
				assert(arrow[1] == "LEFT" and arrow[2] == bar and arrow[3]:find("RIGHT") and arrow[4] > 0, "the arrow is right of the bar")
				local icon = Point(Filters().arrow.Icon)
				local artMiddle = BelowTop(arrow[3], arrow[5]) - (icon[3] or 0)
				local visible = artMiddle - 2
				assert(visible == 13, ("the arrow's visible box is centred %s below the bar's top, not 13"):format(visible))
			end)
			-- Fails if the reset mark is not the 23 px template mark scaled from a 22 px tall dropdown button to the arrow's 16
			-- (17 px, its middle 2 px in from the arrow's top right corner): at 23 it covered the arrow (Deck, 60c09e8, 2026-12-08).
			it("the reset mark covers the arrow's corner at the arrow's scale", function()
				local filters = Filters()
				local reset, point = filters.resetButton, rawget(filters.resetButton, "points")[1]
				assert(reset.width == 17 and reset.height == 17, ("the mark is %s by %s"):format(tostring(reset.width), tostring(reset.height)))
				assert(point[1] == "CENTER" and point[2] == filters.arrow and point[3] == "TOPRIGHT" and point[4] == -2 and point[5] == 0,
					("the mark's middle is at %s %s, %s"):format(tostring(point[3]), tostring(point[4]), tostring(point[5])))
			end)
			-- Fails if a press at the arrow's middle, its lower left or its upper left lands on the reset mark, which sits over the arrow as its
			-- child, or if the mark's own middle does not take the press: a stray press would reset every box.
			it("the reset mark takes presses only at the arrow's corner, the arrow keeps its middle", function()
				local filters = Filters()
				local reset, arrow = filters.resetButton, filters.arrow
				local point, insets = rawget(reset, "points")[1], rawget(reset, "hitInsets") or { 0, 0, 0, 0 }
				-- In the arrow's own units, from its bottom left; the mark's middle at the arrow's top right plus its offsets.
				local middleX, middleY = arrow.width + point[4], arrow.height + point[5]
				local function OnMark(x, y)
					return x >= middleX - reset.width / 2 + insets[1] and x <= middleX + reset.width / 2 - insets[2]
						and y >= middleY - reset.height / 2 + insets[4] and y <= middleY + reset.height / 2 - insets[3]
				end
				local cases = {
					{ name = "the arrow's middle", x = arrow.width / 2 - 0.5, y = arrow.height / 2 - 0.5, mark = false },
					{ name = "the arrow's lower left", x = 1, y = 1, mark = false },
					{ name = "the arrow's upper left", x = arrow.width / 2 - 1.5, y = arrow.height - 2, mark = false },
					{ name = "the mark's middle", x = middleX, y = middleY, mark = true },
				}
				for _, case in ipairs(cases) do
					assert(OnMark(case.x, case.y) == case.mark, ("%s %s the mark"):format(case.name, case.mark and "misses" or "hits"))
				end
			end)
			-- Fails if the reset mark or the list's reset entry shows with every box at its default, or not once one is away from it;
			-- if a press of either leaves a box away from its default, saved, rebuilds the list other than once or leaves the list
			-- open; or if the mark works in combat, where the arrow does not.
			it("the reset mark and entry show only away from the defaults, and set every box back", function()
				local filters = Filters()
				local reset = filters.resetButton
				local function Reopen() filters:Close(); return Open() end
				local function Rebuilds(press)
					local start = Builds()
					press()
					Flush()
					return Builds() - start
				end
				local wrong = {}
				local function Check(ok, text) if not ok then wrong[#wrong + 1] = text end end
				Check(not reset:IsShown(), "at the defaults the mark shows")
				local function Last() return Filters().entries[#Filters().slots] end
				Reopen()
				Check(Last().filter, "at the defaults the list has a reset entry")
				Press("quest")
				Check(reset:IsShown(), "with a box changed the mark is hidden")
				local entry = Last()
				Check(not entry.filter and entry:IsShown() and entry.text == "Reset Filters", "with a box changed the open list's last entry is " .. tostring(entry.text))
				local builds = Rebuilds(function() entry.scripts.OnClick(entry) end)
				Check(pns.character.listFilters == nil and not reset:IsShown() and not filters.open and builds == 1,
					("the reset entry leaves %s saved, the mark %s, the list %s, %d rebuilds"):format(tostring(pns.character.listFilters), tostring(reset:IsShown()), tostring(filters.open), builds))
				Press("quest")
				filters:Close()
				InCombatLockdown = function() return true end
				reset.scripts.OnClick(reset)
				InCombatLockdown = function() return false end
				Check(pns.character.listFilters ~= nil, "the mark resets in combat")
				builds = Rebuilds(function() reset.scripts.OnClick(reset) end)
				Check(pns.character.listFilters == nil and not reset:IsShown() and builds == 1, ("the mark leaves %s saved, %d rebuilds"):format(tostring(pns.character.listFilters), builds))
				Check(Listed() == ALL, "after a reset the list shows " .. Listed())
				filters:Close()
				pns.character.listFilters = nil
				assert(#wrong == 0, table.concat(wrong, "; "))
			end)
			-- Fails if the sources are not set off from the reach boxes as a section of Blizzard's menus, a divider then the SOURCES
			-- title (Blizzard_Menu/MenuTemplates.lua:294-303, :568-575), or if either is a box the cursor can stop on.
			it("the source boxes follow a divider and the Sources title, neither a stop", function()
				local filters = Filters()
				Open()
				local slots, wrong = {}, {}
				for index = 1, #filters.slots do
					local entry = filters.entries[index]
					if entry:IsShown() then
						slots[#slots + 1] = entry.filter and entry.filter.key or "reset"
					else
						for _, part in pairs(filters.parts or {}) do
							if part.slot == index then slots[#slots + 1] = part.Text and ("title:" .. tostring(part.Text.text)) or "divider" end
						end
					end
				end
				Filters():Close()
				local want = "available,unavailable,learned,divider,title:Sources,drop,quest,vendor,trainer,faction,unknown"
				assert(table.concat(slots, ",") == want, "the list's slots: " .. table.concat(slots, ","))
			end)
			-- Fails if a source box does not show the mark its rows carry, or a reach box or Unknown shows one; or if
			-- the marks, of different widths, are not centred on one line in a column of the widest mark's width at the entries' right.
			it("each source box shows its rows' mark, the reach boxes none, centred in one column", function()
				local wrong = {}
				local column = 0
				for _, filter in ipairs(pns.LIST_FILTERS) do if filter.mark then column = math.max(column, pns.MarkWidth(filter.mark)) end end
				for _, entry in ipairs(Open()) do
					if entry.filter.mark then
						local points = rawget(entry.Mark.Texture, "points")
						local point = points and points[#points]
						if not (point and point[1] == "CENTER" and point[2] == entry and point[3] == "RIGHT" and point[4] == -column / 2) then
							wrong[#wrong + 1] = entry.filter.key .. " is not centred in the marks' column"
						end
					end
				end
				for _, entry in ipairs(Open()) do
					local key, texture = entry.filter.key, entry.Mark.Texture
					local kind = pns.sourceTypes[key]
					local want = kind and (kind.atlas or kind.texture) or nil
					local shown = texture:IsShown() and (rawget(texture, "atlas") or rawget(texture, "file")) or nil
					if shown ~= want then wrong[#wrong + 1] = ("%s: %s"):format(key, tostring(shown)) end
				end
				Filters():Close()
				assert(#wrong == 0, table.concat(wrong, "; "))
			end)
			-- Fails if a recipe whose item asks for a standing the character lacks counts as Available, if one that a trainer or
			-- another item teaches without it does not, if the details do not say the standing asked, red while short, or if a new
			-- standing changes neither.
			it("a recipe's reputation splits Available and Unavailable, and the details say it", function()
				local FRIENDLY, HONORED = 5, 6
				local kept = { pns.seed.reputation, pns.GetRecipeItems, C_Reputation, ITEM_REQ_REPUTATION, GetText, UnitSex, REPUTATION, RED_FONT_COLOR, HIGHLIGHT_FONT_COLOR }
				local standing, items = {}, nil
				C_Reputation = { GetFactionDataByID = function(id) return standing[id] and { name = "Faction " .. id, reaction = standing[id] } or nil end }
				ITEM_REQ_REPUTATION, REPUTATION = "Requires %s - %s", "Reputation"
				GetText, UnitSex = function(key) return key:match("%d$") end, function() return 2 end
				local function Color(name) return { WrapTextInColorCode = function(_, text) return name .. " " .. text end, GetRGB = function() return 1, 1, 1 end } end
				RED_FONT_COLOR, HIGHLIGHT_FONT_COLOR = Color("red"), Color("white")
				pns.seed.reputation = { [1] = 5290 + HONORED, [2] = 590 + FRIENDLY }
				pns.GetRecipeItems = function() return items end
				local wrong = {}
				for _, case in ipairs({
					{ name = "short", items = { 1 }, standing = { [529] = FRIENDLY }, says = "red Requires Faction 529 - 6" },
					{ name = "met", items = { 1 }, standing = { [529] = HONORED }, met = true, says = "white Requires Faction 529 - 6" },
					{ name = "a faction the client does not name", items = { 1 }, standing = {}, says = "red Requires Reputation - 6" },
					{ name = "another item asks for none", items = { 1, 3 }, standing = {}, met = true },
					{ name = "a trainer teaches it", items = { 1 }, standing = {}, trainer = true, met = true },
					{ name = "either of two, one met", items = { 1, 2 }, standing = { [529] = HONORED }, met = true, says = "white Requires Faction 529 - 6" },
					{ name = "either of two, none met", items = { 1, 2 }, standing = { [529] = FRIENDLY, [59] = 4 }, says = "red Requires Faction 59 - 5" },
				}) do
					items, standing = case.items, case.standing
					for _, frame in ipairs(made) do
						local scripts = rawget(frame, "scripts")
						if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "UPDATE_FACTION") end
					end
					local recipe = { recipeID = 1, sourceTypes = { vendor = true, trainer = case.trainer } }
					local met, faction, needs = pns.ReputationMet(recipe)
					local color = faction and (met and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR)
					local says = faction and color:WrapTextInColorCode(pns.ReputationText(faction, needs)) or nil
					if (met and true or false) ~= (case.met or false) or says ~= case.says then
						wrong[#wrong + 1] = ("%s: %s, %s"):format(case.name, tostring(met), tostring(says))
					end
				end
				-- In the panel: the vendor's recipe leaves Available, and comes back with the standing.
				local sub
				local ok, err = pcall(function()
					standing = { [529] = FRIENDLY }
					pns.GetRecipeItems = function(recipeID) return kept[2](recipeID) end
					local high
					for _, item in ipairs(pns.panel.List.items) do if item.recipe and item.recipe.name == "Plans: High" then high = item.recipe end end
					pns.GetRecipeItems = function(recipeID) if recipeID == high.recipeID then return { 1 } end return kept[2](recipeID) end
					local function Standing(value)
						standing = { [529] = value }
						for _, frame in ipairs(made) do
							local scripts = rawget(frame, "scripts")
							if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "UPDATE_FACTION") end
						end
						Flush()
					end
					Open()
					Press("unavailable")
					Standing(FRIENDLY)
					assert(not Listed():find("Plans: High", 1, true), "short, it is still Available: " .. Listed())
					Standing(HONORED)
					assert(Listed():find("Plans: High", 1, true), "met, it is not Available: " .. Listed())
					local details = pns.panel.Details
					local setText = details.Sub.SetText
					details.Sub.SetText = function(_, text) sub = text end
					details:Fill(high, pns.panel.profession)
					details.Sub.SetText = setText
					assert(sub and sub:find("white Requires Faction 529 - 6", 1, true), "the details say " .. tostring(sub))
				end)
				Filters():Close()
				pns.character.listFilters = nil
				pns.seed.reputation, pns.GetRecipeItems, C_Reputation, ITEM_REQ_REPUTATION, GetText, UnitSex, REPUTATION, RED_FONT_COLOR, HIGHLIGHT_FONT_COLOR = unpack(kept, 1, 9)
				pns.panel.Details:Invalidate()
				init(20)
				Flush()
				assert(ok, err)
				assert(#wrong == 0, table.concat(wrong, "; "))
			end)
			-- Fails if a box is labelled other than in the trainer's or the source marks' words, in another order, or starts other than
			-- ticked but Already Known; if a box does not hide what it names (a recipe of two source types shows while either is
			-- ticked, one with no source follows Unknown); if ticking it again does not bring the list back and save nothing; if a
			-- character's saved choice is not read at the next page; or if any box moves the discovery bar's count.
			it("every box but Already Known starts ticked, and each hides what it names", function()
				local ok, err = pcall(function()
					local labels = {}
					for _, entry in ipairs(Open()) do labels[#labels + 1] = entry.text end
					assert(table.concat(labels, ",") == "Available,Unavailable,Already Known,Drop,Quest,Vendor,Trainer,Horde,Unknown", "labels: " .. table.concat(labels, ","))
					assert(Ticks() == "xx-xxxxxx", "ticks: " .. Ticks())
					assert(Listed() == ALL, "the defaults list: " .. Listed())
					local counted = bar.text.text
					for _, case in ipairs({
						{ off = { "available" }, shows = "Plans: Sourced", ticks = "-x-xxxxxx" },
						{ off = { "unavailable" }, shows = "Plans: High,Plans: Near,Plans: Unseen", ticks = "x--xxxxxx" },
						{ off = { "trainer" }, shows = "Plans: High,Plans: Near,Plans: Unseen", ticks = "xx-xxx-xx" },
						{ off = { "vendor" }, shows = ALL, ticks = "xx-xx-xxx" },
						{ off = { "vendor", "drop" }, shows = "Plans: High,Plans: Near,Plans: Sourced", ticks = "xx--x-xxx" },
						{ off = { "quest" }, shows = "Plans: Near,Plans: Sourced,Plans: Unseen", ticks = "xx-x-xxxx" },
						{ off = { "unknown" }, shows = "Plans: High,Plans: Sourced,Plans: Unseen", ticks = "xx-xxxxx-" },
					}) do
						local name = table.concat(case.off, "+") .. " off"
						for _, key in ipairs(case.off) do Press(key) end
						assert(Listed() == case.shows, name .. " lists " .. Listed())
						assert(Ticks() == case.ticks, name .. " ticks " .. Ticks())
						assert(bar.text.text == counted, name .. " moved the discovery bar: " .. bar.text.text)
						for _, key in ipairs(case.off) do Press(key) end
						assert(Listed() == ALL and pns.character.listFilters == nil, name .. ", ticked again, lists " .. Listed() .. " and saves " .. tostring(pns.character.listFilters))
					end
					Filters():Close()
					pns.character.listFilters = { quest = false } -- a character's saved choice, read by the next page
					init(20)
					Flush()
					assert(Listed() == "Plans: Near,Plans: Sourced,Plans: Unseen" and Ticks() == "xx-x-xxxx", "the saved choice is read: " .. Listed())
				end)
				Filters():Close()
				pns.character.listFilters = nil
				init(20)
				Flush()
				assert(ok, err)
			end)
			-- Fails if Already Known reads the learned recipes while unticked, leaves one out ticked, sets it in another band than its
			-- skill's, draws learned and unlearned rows alike (Blizzard's list colors a learned one apart) or recolors the unlearned
			-- ones, rebuilds the list other than once a press, or moves the discovery bar's count.
			it("Already Known lists learned recipes only while ticked, read only then, in their bands and Blizzard's learned color", function()
				local ok, err = pcall(function()
					learnedIDs = { [901] = true, [902] = true }
					Relist(20)
					assert(Listed() == ALL and Reads(true) == 0, "unticked, no learned recipe is read or listed: " .. Listed())
					local counted, readsBefore = bar.text.text, Reads(false)
					Press("quest")
					Press("quest")
					assert(Reads(false) == readsBefore and Reads(true) == 0, "another box reads nothing")
					local builds = Builds()
					Press("learned")
					assert(Builds() == builds + 1, "a press rebuilds the list once: " .. (Builds() - builds))
					assert((Reads(true) == 1 or not WORKING) and BandOfRow("Known 901") == 1 and BandOfRow("Known 902") == 2, "ticked, learned recipes are read once and listed in their bands: " .. Listed())
					assert(bar.text.text == counted, "the discovery bar still counts the unlearned: " .. bar.text.text)
					-- Learned in the recipe list's learned color, in reach white, out of reach grey (List.lua, NameColor).
					local colors = { ["Known 901"] = PROFESSION_RECIPE_COLOR, ["Plans: Near"] = HIGHLIGHT_FONT_COLOR, ["Plans: Sourced"] = DISABLED_FONT_COLOR }
					for name, want in pairs(colors) do assert(RowColor(name) == want, name .. " is not drawn in its state's color") end
					-- Fails if a known row has no check in the skill-up arrow's slot (fixed, not moved by a recycled row's Optimal lift), an unlearned one has one, or the check is not
					-- the tracker's; or if a known row that could give skill shows an arrow, or either row loses its count.
					local checks = { ["Known 901"] = "ui-questtracker-tracker-check", ["Plans: Near"] = false, ["Plans: Sourced"] = false }
					for name, want in pairs(checks) do
						local row = RowOf(name)
						local known = row.Known
						local shown = known:IsShown() and rawget(known, "atlas") or false
						assert(shown == want, name .. " shows check " .. tostring(shown))
						-- Anchored to the row at the slot's right (SKILL_X -9 + SKILL_WIDTH 26), never to the slot an Optimal arrow lifts.
						local at = known.points[1]
						assert(not want or (at[2] == row and at[3] == "LEFT" and at[4] == 17 and at[5] == -1), name .. "'s check is not fixed in the arrow's slot")
					end
					local cases = {
						{ name = "known", learned = true, arrow = false, count = true },
						{ name = "unlearned", learned = false, arrow = true, count = true },
					}
					local row = RowOf("Known 901")
					local recipe = row.recipe
					local craftable = row.list.CraftableCount
					row.list.CraftableCount = function() return 3 end
					for _, case in ipairs(cases) do
						local shownInfo = setmetatable({ learned = case.learned, canSkillUp = true,
							relativeDifficulty = Enum.TradeskillRelativeDifficulty.Optimal }, { __index = recipe })
						row.shownArrow, row.shownCount = nil, nil
						row:ShowRecipe(shownInfo, nil, pns.panel.profession)
						assert(row.SkillUps:IsShown() == case.arrow, case.name .. " row's arrow shown: " .. tostring(row.SkillUps:IsShown()))
						assert(row.Count:IsShown() == case.count, case.name .. " row's count shown: " .. tostring(row.Count:IsShown()))
					end
					row.list.CraftableCount = craftable
					row:ShowRecipe(recipe, nil, pns.panel.profession)
					Press("available")
					Press("unavailable")
					assert(Listed() == "Known 901,Known 902", "learned recipes follow Already Known alone: " .. Listed())
					Press("available")
					Press("unavailable")
					builds = Builds()
					Press("learned")
					assert(Builds() == builds + 1 and Listed() == ALL and (Reads(true) == 1 or not WORKING), "unticked again lists what it did, rebuilt once, read nothing: " .. Listed())
				end)
				Filters():Close()
				pns.character.listFilters, learnedIDs = nil, {}
				Relist(20)
				assert(ok, err)
			end)
			-- Fails if a list the filters empty closes the panel or says that nothing was discovered, where the window says its own
			-- sentence for its filters.
			it("with every box unticked the panel stays up and says the window's sentence for its filters", function()
				local empty
				for _, text in ipairs(strings) do if text.text == "There are no results with your current filters." then empty = text end end
				pns.character.listFilters = {}
				for _, filter in ipairs(pns.LIST_FILTERS) do if filter.default then pns.character.listFilters[filter.key] = false end end
				pns.RequestPanel()
				Flush()
				local ok, err = pcall(function()
					assert(Listed() == "" and pns.panel:IsShown(), "the panel stays up: " .. Listed())
					assert(empty and empty:IsShown() and not empty.Head:IsShown() and empty.text == PROFESSIONS_NO_JOURNAL_ENTRIES,
						"the window's sentence, with no heading: " .. tostring(empty and empty.text))
				end)
				pns.character.listFilters = nil
				pns.RequestPanel()
				Flush()
				assert(ok, err)
			end)
			-- Fails if up from the list's first item is not the arrow, up from the arrow not the close button, or the arrow's way down
			-- is a jump of ours while closed; if a jump of ours leads into the open list or out of it (it keeps the cursor and
			-- Blizzard's search walks it, Details.lua, ns.MakeDropList); if the cursor in it counts as elsewhere; if Escape, a press
			-- outside, the arrow again or the event before combat leaves the list open or the cursor on a hidden entry instead of
			-- the arrow; if the arrow opens it in combat; if the arrow is a way into the panel from outside, nearer the window than
			-- the list's entry; or if the reset entry is not last once a box changes.
			it("the arrow is one stop between the list's first item and the close button, and its list keeps the cursor and gives it back", function()
				local kept = { SMART_NAV_INPUT_DIRECTION, SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection,
					SmartNavigation_MarkFrameIgnored, SmartNavigation_ClearIgnoreStatus }
				local jumps, ignored = {}, {}
				SmartNavigation_MarkFrameIgnored = function(frame) ignored[frame] = true end
				SmartNavigation_ClearIgnoreStatus = function(frame) ignored[frame] = nil end
				SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
				local UP, DOWN = 1, 2
				SmartNavigation_AddJumpNavigationOverride = function(frame, direction, to) jumps[frame] = jumps[frame] or {}; jumps[frame][direction] = to end
				SmartNavigation_ClearJumpNavigationOverridesInDirection = function(frame, direction) if jumps[frame] then jumps[frame][direction] = nil end end
				local function Jump(frame, direction) return jumps[frame] and jumps[frame][direction] end
				-- Blizzard's SetTargetButtonForFrame (SmartNavigation.lua) selects the button and runs its OnSmartNavSelect.
				local game = { activeInfo = { frame = ProfessionsFrame } }
				function game:SetTargetButtonForFrame(_, button)
					if button then
						self.currentButton = button
						button:OnSmartNavSelect()
					end
				end
				SmartNavigation = game
				local nav, filters, close = pns.panel.Nav, Filters(), pns.panel.CloseButton
				local arrow = filters.arrow
				arrow.list, arrow.scrollFrame = false, false -- a stand-in answers every key, where the game's Button has neither
				local function OutsidePress()
					for _, frame in ipairs(made) do
						local scripts = rawget(frame, "scripts")
						if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "GLOBAL_MOUSE_DOWN") end
					end
					Flush()
				end
				local ok, err = pcall(function()
					nav:Clear() -- the jumps set before these stand-ins are set again through them
					init(20)
					Flush()
					nav:Sync()
					local first = pns.panel.List.frames[1]
					assert(Jump(first, UP) == arrow, "up from the list's first item is not the arrow")
					assert(Jump(arrow, UP) == close, "up from the arrow is not the close button")
					-- Down from the closed arrow goes back into the list, never to the details while the list has a stop in view
					-- (Deck, 2026-12-08: down from the arrow went to the details): to the stop the cursor left for the arrow if it
					-- still shows its row in view, else the first in view, read as the cursor enters the arrow; with none in view no
					-- jump of ours, so the search finds the details or the empty list's reason. Right stays.
					local list = pns.panel.List
					local RIGHT, VIEW_TOP, VIEW_BOTTOM, PITCH = 4, 1000, 800, 40
					local function Place(offset)
						for index, frame in pairs(list.frames) do
							local top = VIEW_TOP - (index - 1) * PITCH + offset
							frame.GetTop, frame.GetBottom = function() return top end, function() return top - PITCH end
						end
					end
					local function On(frame) game:SetTargetButtonForFrame(ProfessionsFrame, frame) end
					local function Name(frame) return frame and tostring(frame.index or frame.navKind) or "the search" end
					list.scroll.GetTop, list.scroll.GetBottom = function() return VIEW_TOP end, function() return VIEW_BOTTOM end
					Place(0)
					nav:Sync()
					-- A on a lower row, then up the list to its first item and up to the arrow: down is that first item.
					local lower
					for index = 5, list.high do
						local frame = list.frames[index]
						if frame and frame:IsShown() and frame.recipe then lower = frame break end
					end
					On(lower)
					lower.scripts.OnClick(lower, "LeftButton")
					Flush()
					local climbed, steps = lower, 0
					while climbed ~= arrow and steps < 30 do
						climbed, steps = Jump(climbed, UP), steps + 1
						On(climbed)
					end
					assert(climbed == arrow, "up from the lower row never reached the arrow")
					assert(Jump(arrow, DOWN) == first, "after walking up from a lower row, down from the arrow is " .. Name(Jump(arrow, DOWN)))
					assert(Jump(arrow, RIGHT) == arrow, "right from the arrow leaves it")
					-- The stop left for the arrow scrolled out of view inside the window of frames: down is the first in view.
					On(list.frames[3])
					Place(3 * PITCH)
					On(arrow)
					assert(Jump(arrow, DOWN) == list.frames[4], "with the stop left out of view, down from the arrow is " .. Name(Jump(arrow, DOWN)))
					Place(0)
					-- A filter change rebuilds the list under the cursor on the arrow: the frame left shows another row now.
					On(list.frames[4])
					On(arrow)
					pns.character.listFilters = { quest = false }
					pns.RequestPanel()
					Flush()
					Place(0)
					nav:Sync()
					assert(Jump(arrow, DOWN) == list.frames[1], "after a filter change, down from the arrow is " .. Name(Jump(arrow, DOWN)))
					pns.character.listFilters = nil
					pns.RequestPanel()
					Flush()
					-- Nothing in view: no jump of ours.
					Place(100 * PITCH)
					On(arrow)
					assert(not Jump(arrow, DOWN), "with no stop in view, down from the arrow is " .. Name(Jump(arrow, DOWN)))
					list.scroll.GetTop, list.scroll.GetBottom = nil, nil
					for _, frame in pairs(list.frames) do frame.GetTop, frame.GetBottom = nil, nil end
					nav.lastFocused, nav.arrowFrom, pns.panel.selected = false, false, false
					nav:Sync()
					nav.zone = "outside"
					nav:ApplyIgnore()
					assert(ignored[arrow] and ignored[pns.panel.Details.Output], "outside the panel the arrow is a way in")
					nav.zone = "list"
					nav:ApplyIgnore()
					assert(not ignored[arrow], "inside the panel the arrow is not reachable")
					local boxes = Open()
					boxes[8].scripts.OnClick(boxes[8])
					Flush()
					local last = filters.entries[#filters.slots]
					local resetLast = not last.filter and last:IsShown()
					boxes[8].scripts.OnClick(boxes[8])
					Flush()
					assert(resetLast, "with a box changed the reset entry is not last")
					filters:Close()
					for _, case in ipairs({
						{ name = "Escape", close = function() filters.menu.scripts.OnKeyDown(filters.menu, "ESCAPE") end },
						{ name = "a press outside", close = OutsidePress },
						{ name = "the arrow again", close = function() arrow.scripts.OnClick(arrow); Flush() end },
						{ name = "combat", close = function()
							for _, frame in ipairs(made) do
								local scripts = rawget(frame, "scripts")
								if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "PLAYER_REGEN_DISABLED") end
							end
							InCombatLockdown = function() return true end
							arrow.scripts.OnClick(arrow)
							Flush()
							InCombatLockdown = function() return false end
							CombatEnds()
						end },
					}) do
						local entries = Open()
						local into = false
						for _, entry in ipairs(entries) do
							into = into or Jump(arrow, DOWN) == entry or Jump(entry, UP) ~= nil or Jump(entry, DOWN) ~= nil
						end
						assert(not into, case.name .. ": a jump of ours leads into or out of the open list")
						game:SetTargetButtonForFrame(ProfessionsFrame, entries[3])
						assert(nav.zone == "filters", case.name .. ": the cursor in the list is in " .. nav.zone)
						case.close()
						assert(not filters.open and not filters.menu:IsShown(), case.name .. ": the list stays open")
						assert(game.currentButton == arrow, case.name .. ": the cursor is not back on the arrow")
						assert(not Jump(arrow, DOWN) and Jump(first, UP) == arrow, case.name .. ": the jumps did not go back to the closed arrow's")
					end
				end)
				InCombatLockdown = function() return false end
				filters:Close()
				nav:Clear() -- while the stand-ins answer, so no jump of the spec's stays recorded for the specs after
				SMART_NAV_INPUT_DIRECTION, SmartNavigation, SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection,
					SmartNavigation_MarkFrameIgnored, SmartNavigation_ClearIgnoreStatus = unpack(kept, 1, 6)
				assert(ok, err)
			end)
			-- Fails if an open list is no popup of Blizzard's frame manager under the Gamepad UI, so B closes the window behind it;
			-- if B's close handler leaves it open or is not taken as handled; if it is a popup when opened with the gamepad's focus
			-- off the windows, or opened or let go while the combat restriction is active; if the restriction's start leaves it
			-- open, or one hidden under the restriction is never let go; if focus moved to another window or off the windows leaves
			-- it open; if one hidden with the panel is never let go or shows again with it; if it carries a field the manager reads outside its taint barrier (dismissOnUnfocus,
			-- FrameControlsManager.lua:672); or if a move of ours takes the cursor out of it (Details.lua, ns.MakeDropList).
			it("an open list is a popup of Blizzard's frame manager: B closes it, and the cursor stays in it", function()
				local filters = Filters()
				local calls, restricted = {}, false
				local manager = { isUIFocused = true, active = false }
				function manager:HandlePopupShown(frame) calls[#calls + 1] = "shown"; self.active = frame end
				function manager:HandlePopupHide(frame) calls[#calls + 1] = "hide"; if self.active == frame then self.active = false end end
				function manager:GetActiveFrame() return self.active end
				local kept = { GamepadMode, C_RestrictedActions, Enum.AddOnRestrictionType, Enum.AddOnRestrictionState, SmartNavigation }
				GamepadMode = { FrameControlsManager = manager }
				C_RestrictedActions = { IsAddOnRestrictionActive = function() return restricted end }
				Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1 }
				Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 }
				local function Event(...)
					for _, frame in ipairs(made) do
						local scripts = rawget(frame, "scripts")
						if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, ...) end
					end
					Flush()
				end
				local ok, err = pcall(function()
					Open()
					filters:Close()
					-- The engine runs OnShow and OnHide as the shown state changes.
					local menu = filters.menu
					assert(rawget(menu, "dismissOnUnfocus") == nil, "the list sets dismissOnUnfocus, which the manager reads unwrapped")
					-- The game's IsShown is the list's own flag, IsVisible its parent's too; the scripts run as seen changes.
					local parentUp = true
					menu.IsShown = function(own) return rawget(own, "shown") == true end
					menu.IsVisible = function(own) return parentUp and own:IsShown() end
					menu.Show = function(own)
						local was = own:IsVisible()
						own.shown = true
						if not was and own:IsVisible() then own.scripts.OnShow(own) end
					end
					menu.Hide = function(own)
						local was = own:IsVisible()
						own.shown = false
						if was then own.scripts.OnHide(own) end
					end
					local cases = {
						{ name = "B", calls = "shown,hide", act = function()
							assert(menu:SmartNavigationCloseHandler() == true, "B's close is not taken as handled")
						end },
						{ name = "opened by the mouse, the gamepad's focus off", focus = false, calls = "", act = function() filters:Close() end },
						{ name = "the restriction's start", calls = "shown,hide", act = function()
							Event("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Combat, Enum.AddOnRestrictionState.Activating)
						end },
						{ name = "another restriction's start", open = true, calls = "shown", act = function()
							Event("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Encounter, Enum.AddOnRestrictionState.Activating)
						end },
						{ name = "hidden under the restriction", calls = "shown,hide", act = function()
							restricted = true
							filters:Close()
							assert(table.concat(calls, ",") == "shown", "let go under the restriction")
							restricted = false
							Event("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Combat, Enum.AddOnRestrictionState.Inactive)
						end },
						{ name = "focus moved to another window", calls = "shown,hide", act = function()
							manager.active = ProfessionsFrame
							menu.UnfocusGamepad()
							Flush() -- a frame later
						end },
						{ name = "the panel hidden by its window or page", calls = "shown,hide", act = function()
							parentUp = false
							menu.scripts.OnHide(menu) -- the list's own flag still set
							pns.panel:Hidden()
							parentUp = true -- the window again: the list stays closed
						end },
						{ name = "the panel hidden before the list's OnHide runs", calls = "shown,hide", act = function()
							parentUp = false
							pns.panel:Hidden() -- the list unseen already, so hiding it runs no OnHide
							parentUp = true
						end },
						{ name = "the gamepad's focus left the windows", calls = "shown,hide", act = function()
							manager.isUIFocused = false -- the list stays the manager's focused frame
							menu.UnfocusGamepad()
							Flush()
						end },
					}
					for _, case in ipairs(cases) do
						wipe(calls)
						manager.isUIFocused = case.focus ~= false
						Open()
						case.act()
						assert(filters.open == (case.open or false) and menu:IsShown() == (case.open or false), case.name .. ": the list is open " .. tostring(filters.open))
						assert(table.concat(calls, ",") == case.calls, case.name .. ": the manager heard " .. table.concat(calls, ","))
						filters:Close()
					end
					wipe(calls)
					restricted = true
					filters.arrow.scripts.OnClick(filters.arrow)
					Flush()
					restricted = false
					assert(not filters.open and #calls == 0, "the arrow opens the list under the restriction")
					restricted = true
					menu:Show() -- shown by any other way
					menu:Hide()
					restricted = false
					assert(#calls == 0, "a list shown under the restriction is given to the manager: " .. table.concat(calls, ","))
					-- A move of ours while the list holds the cursor: only its own stops take it.
					local entries = Open()
					local moved = {}
					SmartNavigation = { activeInfo = { frame = menu }, SetTargetButtonForFrame = function(_, _, button) moved[#moved + 1] = button end }
					local row = pns.panel.List.frames[1]
					assert(not pns.Retarget(row) and #moved == 0, "a move of ours takes the cursor to a row out of the open list")
					assert(pns.Retarget(entries[2]) and moved[1] == entries[2], "a move of ours to the list's own entry is refused")
					SmartNavigation = kept[5]
					filters:Close()
					menu.Show, menu.Hide, menu.IsShown, menu.IsVisible = nil, nil, nil, nil
				end)
				GamepadMode, C_RestrictedActions, SmartNavigation = kept[1], kept[2], kept[5]
				Enum.AddOnRestrictionType, Enum.AddOnRestrictionState = kept[3], kept[4]
				filters:Close()
				assert(ok, err)
			end)
			-- Fails if the list is sized from its labels as cut by the entries it is laid out in, rather than their whole text, so
			-- the widest is clipped; if the widest label's mark gets no room; or if a list that scrolls leaves its widest label
			-- no room beside the bar.
			it("the list is as wide as its widest label, with the bar's room while it scrolls", function()
				local filters, WIDE, NARROW, BAR = Filters(), 100, 10, 8
				local function Width(wideKey)
					filters:Close()
					local entries = Open()
					for _, entry in ipairs(entries) do
						entry.Label.GetUnboundedStringWidth = function() return entry.filter.key == wideKey and WIDE or NARROW end
					end
					filters:Close()
					Open()
					return filters.menu.width
				end
				local ok, err = pcall(function()
					local narrow, wide = Width(nil), Width("quest")
					assert(wide - narrow == WIDE - NARROW, ("the widest label asks %d more, the list grows %d"):format(WIDE - NARROW, wide - narrow))
					local unmarked = Width("learned")
					assert(wide - unmarked > pns.MarkWidth("quest"), ("a widest label with a mark gives it room: %d more"):format(wide - unmarked))
					-- Little room either side of the arrow: the list scrolls.
					local arrow, top = filters.arrow, UIParent.GetTop
					arrow.GetBottom, arrow.GetTop, arrow.GetEffectiveScale = function() return 100 end, function() return 116 end, function() return 1 end
					UIParent.GetTop = function() return 250 end
					filters.menu.scroll.ScrollBar.GetWidth = function() return BAR end
					local scrolled = Width("quest")
					-- A screen narrower than the list: the list is no wider than it.
					local screenWidth = UIParent.GetWidth
					UIParent.GetWidth = function() return 50 end
					local capped = Width("quest")
					UIParent.GetWidth = screenWidth
					arrow.GetBottom, arrow.GetTop, arrow.GetEffectiveScale, UIParent.GetTop = nil, nil, nil, top
					assert(capped == 50, "on a screen 50 wide the list is " .. tostring(capped))
					assert(scrolled - wide == 10 + BAR, ("a scrolling list gives the bar %d, not %d"):format(scrolled - wide, 10 + BAR))
				end)
				filters:Close()
				assert(ok, err)
			end)
			-- Fails if the reach boxes read a lock, an item's tooltip, for each recipe in the one call that filters the list,
			-- where the sliced read reads them; if a lock whose item loads later leaves its recipe in the reach it had while
			-- loading; or if items loaded together rebuild the list more than once.
			it("the reach boxes use the locks the sliced read took, and a lock loaded later moves its recipe", function()
				-- The panel's stand-in for Sources.lua's locks: what each made item's line says, nil while it loads, and what is read
				-- already, cleared by a skill event. Each answer of GetRecipeLock reads an item's tooltip.
				local kept = { get = pns.GetRecipeLock, known = pns.KnownRecipeLock }
				local state, read, itemReads = { [101] = false, [104] = false }, {}, 0
				pns.GetRecipeLock = function(id)
					itemReads = itemReads + 1
					read[id] = state[id]
					return state[id]
				end
				pns.KnownRecipeLock = function(id) return read[id] end
				local list, collect = pns.panel.List, pns.panel.List.CollectRecipes
				local ok, err = pcall(function()
					Relist(20)
					Press("available")
					assert(Listed() == "Plans: Sourced", "unavailable alone, with the quest recipe's lock loading: " .. Listed())
					-- Two items load in one frame (Sources.lua tells for each): the panel asks once.
					local builds = Builds()
					state[107], state[102] = "Requires Weaponsmith", false
					for _, id in ipairs({ 107, 102 }) do
						read[id] = state[id]
						pns.LocksRead()
					end
					Flush()
					assert(Listed() == "Plans: High,Plans: Sourced", "the loaded lock moves its recipe to Unavailable: " .. Listed())
					assert(Builds() == builds + 1, "two items loaded rebuilt the list " .. (Builds() - builds) .. " times")
					-- A skill event clears the locks read; the filters read no item to filter again.
					local inCollect = 0
					list.CollectRecipes = function(...)
						local readsBefore = itemReads
						local found, search = collect(...)
						inCollect = inCollect + itemReads - readsBefore
						return found, search
					end
					wipe(read)
					Press("quest")
					Press("quest")
					assert(inCollect == 0, "the filters read " .. inCollect .. " items")
					assert(Listed() == "Plans: High,Plans: Sourced", "the lock read before still holds: " .. Listed())
				end)
				list.CollectRecipes = collect
				Filters():Close()
				pns.character.listFilters = nil
				pns.GetRecipeLock, pns.KnownRecipeLock = kept.get, kept.known
				Relist(20)
				assert(ok, err)
			end)
			-- Fails if a read whose job a specialization change cleared while it ran caches the summary of the read it wiped, so the
			-- profession is not read again for the new pick.
			it("a read cleared while it runs caches nothing, and the profession is read again", function()
				local kept, changed = pns.GetRecipeLock, false
				pns.GetRecipeLock = function()
					if not changed then
						changed = true
						pns.ForgetSpecialization() -- the read found the pick changed
					end
					return false
				end
				local function ClientReads()
					local seen = 0
					for _, line in ipairs(traces) do if line:find("known ", 1, true) then seen = seen + 1 end end
					return seen
				end
				local readsBefore = ClientReads()
				local ok, err = pcall(function()
					Relist(20)
					assert(changed and ClientReads() - readsBefore == 2, "the client was read " .. (ClientReads() - readsBefore) .. " times")
					assert(Listed() == ALL, "the list after the reread: " .. Listed())
				end)
				pns.GetRecipeLock = kept
				Relist(20)
				assert(ok, err)
			end)
			-- Fails if a read goes on, or starts again, while the page turns to another profession, where the client answers for
			-- another player, or once the page closes; or if the list does not come back after.
			it("a read stops when the profession changes under it or its page closes, and runs again after", function()
				local page = ProfessionsFrame.CraftingPage
				local run, clockNow, kept, changing = RunNextFrame, debugprofilestop, pns.GetRecipeLock, C_TradeSkillUI.IsDataSourceChanging
				local wrong = {}
				for _, case in ipairs({
					{ name = "the profession changes", stop = function()
						C_TradeSkillUI.IsDataSourceChanging = function() return true end
						for _, frame in ipairs(made) do
							local scripts = rawget(frame, "scripts")
							if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "TRADE_SKILL_DATA_SOURCE_CHANGING") end
						end
					end },
					{ name = "the page closes", stop = function() page.scripts.OnHide(page) end },
				}) do
					local queued, reads, tick = {}, 0, 0
					local ok, err = pcall(function()
						pns.ClearUnlearnedCache()
						debugprofilestop = function() tick = tick + 10 return tick end -- every slice ends at its first yield
						RunNextFrame = function(fn) queued[#queued + 1] = fn end
						local first = pns.GetUnlearnedRecipes(pns.panel.profession)
						case.stop()
						pns.GetRecipeLock = function(id) reads = reads + 1 return kept(id) end
						if C_TradeSkillUI.IsDataSourceChanging() then pns.GetUnlearnedRecipes(pns.panel.profession) end -- a redraw asks meanwhile
						for _ = 1, 200 do if #queued == 0 then break end table.remove(queued, 1)() end
						assert(first == nil and reads == 0, "the read went on: " .. reads .. " locks read")
					end)
					pns.GetRecipeLock, RunNextFrame, debugprofilestop, C_TradeSkillUI.IsDataSourceChanging = kept, run, clockNow, changing
					for _, fn in ipairs(queued) do fn() end
					Relist(20)
					if not ok then wrong[#wrong + 1] = case.name .. ": " .. tostring(err) end
					if Listed() ~= ALL then wrong[#wrong + 1] = case.name .. ": the list after is " .. Listed() end
				end
				assert(#wrong == 0, table.concat(wrong, "; "))
			end)
			-- Fails if a learned recipe whose skill-up answer is still loading holds back the list Already Known adds it to, or keeps
			-- its read from the cache, so each request reads the profession again.
			it("a learned recipe still loading holds back neither the list nor the cache", function()
				local ok, err = pcall(function()
					learnedIDs = { [901] = true }
					Relist(20)
					-- A skill point: the learned recipes' skill-up answers are read again once listed, and 901's is not loaded.
					skillRank = skillRank + 1
					for _, frame in ipairs(made) do
						local scripts = rawget(frame, "scripts")
						if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "SKILL_LINES_CHANGED") end
					end
					Flush()
					Press("learned")
					local reads = Reads(true)
					assert(Listed() == "Known 901," .. ALL, "Already Known lists " .. Listed())
					pns.RequestPanel()
					Flush()
					assert(Reads(true) == reads, "a request reads the profession again: " .. (Reads(true) - reads))
				end)
				skillRank = skillRank - 1
				Filters():Close()
				pns.character.listFilters, learnedIDs = nil, {}
				Relist(20)
				assert(ok, err)
			end)
			-- Fails if one list stays open under the other, or if a recipe picked leaves the filter list open over the details it
			-- changes.
			it("one list at a time, and a pick closes the filter list", function()
				local filters, pins, sourceRows = Filters(), pns.panel.Details.Pins, pns.SourceRows
				local ok, err = pcall(function()
					pns.SourceRows = function()
						return { { kind = "vendor", label = "Place 1", target = { name = "Place 1", place = "Zone", mapID = 1401, x = 0.1, y = 0.5 } },
							{ kind = "vendor", label = "Place 2", target = { name = "Place 2", place = "Zone", mapID = 1402, x = 0.2, y = 0.5 } } }
					end
					pns.panel.Details:Fill(pns.panel.selected, pns.panel.profession)
					Open()
					pins.mapMore.scripts.OnClick(pins.mapMore)
					assert(pins.mapOpen and not filters.open and not filters.menu:IsShown(), "Map Pin's list opened over the open filter list")
					filters.arrow.scripts.OnClick(filters.arrow)
					assert(filters.open and not pins.mapOpen and not pins.placeMenu:IsShown(), "the filter list opened over Map Pin's open list")
					local recipe
					for _, item in ipairs(pns.panel.List.items) do if item.recipe and item.recipe ~= pns.panel.selected then recipe = item.recipe end end
					pns.panel:SelectRecipe(recipe)
					assert(not filters.open and not filters.menu:IsShown(), "a pick leaves the filter list open")
				end)
				pns.SourceRows = sourceRows
				filters:Close()
				pins:Close()
				pns.RequestPanel()
				Flush()
				assert(ok, err)
			end)
		end)
		-- The list's frames are those near the view, at their true tops, and follow the scroll (List.lua, ListMixin:Fill). A long list stands in:
		-- 200 recipes of skills 1 to 200, in three bands, in a view of 400 px (about 19 rows).
		describe("a long list", function()
			local scroll, saved
			-- The client's list is read again when it teaches a recipe: the event the game sends.
			local function Reread()
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, "NEW_RECIPE_LEARNED") end
				end
				pns.ClearUnlearnedCache()
				init(300)
				Flush()
			end
			local function Shown()
				local list = {}
				for _, button in ipairs(buttons) do
					local recipe = rawget(button, "recipe")
					if button:IsShown() and recipe then list[#list + 1] = button end
				end
				return list
			end
			local function Count()
				local total = 0
				for _, button in ipairs(buttons) do if button:IsShown() then total = total + 1 end end
				return total
			end
			local function Row(recipeID)
				for _, button in ipairs(Shown()) do if button.recipe.recipeID == recipeID then return button end end
			end
			local function Scroll(offset)
				scroll:SetVerticalScroll(offset)
				Flush()
			end
			setup(function()
				saved = { found = pns.db.found.recipes, met = pns.db.met.recipes, all = C_TradeSkillUI.GetAllRecipeIDs, info = C_TradeSkillUI.GetRecipeInfo }
				local ids = {}
				pns.db.found.recipes, pns.db.met.recipes = {}, {}
				for id = 3001, 3200 do
					ids[#ids + 1] = id
					pns.db.found.recipes[id] = { { kind = "trainer", count = 1, skill = id - 3000 } }
				end
				C_TradeSkillUI.GetAllRecipeIDs = function() return ids end
				C_TradeSkillUI.GetRecipeInfo = function(id)
					return { recipeID = id, name = ("Recipe %04d"):format(id), categoryID = 1, learned = false, maxTrivialLevel = id - 3000, icon = 1,
						relativeDifficulty = Enum.TradeskillRelativeDifficulty.Trivial, canSkillUp = false }
				end
				Reread()
				for _, frame in ipairs(made) do if rawget(frame, "revealed") ~= nil then scroll = frame end end
				-- An earlier spec measured every stand-in as zero; the list's scroll frame has its view again.
				scroll.GetHeight = function(self) return rawget(self, "viewHeight") end
				scroll.GetVerticalScroll = function(self) return rawget(self, "offset") end
				scroll.child.GetHeight = function(frame) return rawget(frame, "height") or 0 end
				scroll.offset = 0
				Reread()
			end)
			teardown(real(function()
				pns.db.found.recipes, pns.db.met.recipes = saved.found, saved.met
				C_TradeSkillUI.GetAllRecipeIDs, C_TradeSkillUI.GetRecipeInfo = saved.all, saved.info
				SmartNavigation = nil
				Reread()
			end))
			-- Fails if a frame is made for every recipe, as the list did: 810 for one list.
			it("makes frames only for the view and its buffer", function()
				assert(scroll and scroll.revealed, "the list is shown")
				local shown = Count()
				-- 19 rows and headings in view, 6 items past each edge, and the rest left out.
				assert(shown > 0 and shown <= 19 + 2 * 6 + 2, "frames shown for 203 items: " .. shown)
			end)
			-- Fails if the list's height is not the whole list's: the bar and the d-pad's centring read it.
			it("the scroll child holds the full height of the list", function()
				-- 200 rows of 21, three headings of 26, the 1 px and 10 px elements of each band, and the list's pads.
				assert(scroll.child.height > 200 * 21, "child height " .. tostring(scroll.child.height))
			end)
			-- Fails if frames do not follow a scroll to the far end of the list, or are left behind at the top.
			it("the frames follow the scroll and are placed at their true tops", function()
				Scroll(scroll:GetVerticalScrollRange())
				local last = Row(3200)
				assert(last, "the last recipe has a frame at the end of the list")
				assert(not Row(3001), "the first recipe's frame went back to the pool")
				assert(Count() <= 19 + 2 * 6 + 2, "frames shown at the end: " .. Count())
				Scroll(0)
				assert(Row(3001) and not Row(3200), "and back at the top")
			end)
			-- Fails if a frame that stays in the window is relabelled or swapped: the gamepad's cursor would change recipe under the player.
			it("a recipe that stays in the window stays on its frame as the list scrolls", function()
				Scroll(2000)
				local kept = 0
				for step = 1, 80 do
					local snapshot = {}
					for _, button in ipairs(Shown()) do snapshot[button.recipe.recipeID] = button end
					Scroll(2000 + step * 7)
					for _, button in ipairs(Shown()) do
						local earlier = snapshot[button.recipe.recipeID]
						if earlier then
							kept = kept + 1
							assert(earlier == button, "a recipe that stayed in the window moved to another frame")
						end
					end
				end
				assert(kept > 80 * 10, "recipes stayed in the window: " .. kept)
			end)
			-- Fails if the frame the gamepad's cursor is on goes back to the pool when the list scrolls away: SmartNavigation reads its
			-- place on the next press, and a pooled frame has none.
			it("the frame under the cursor is never released", function()
				Scroll(2000)
				local cursor = Shown()[8]
				local recipeID = cursor.recipe.recipeID
				SmartNavigation = { currentButton = cursor }
				Scroll(0)
				assert(cursor:IsShown() and cursor.recipe.recipeID == recipeID, "the frame under the cursor stayed, on the same recipe")
				SmartNavigation = { currentButton = nil }
				Scroll(0)
				Scroll(1)
				assert(not (cursor:IsShown() and rawget(cursor, "recipe") and cursor.recipe.recipeID == recipeID), "and goes back once the cursor leaves it")
			end)
			-- Fails if a list emptied under the cursor leaves it on a hidden row, where a press picks a recipe no longer listed; or if
			-- that row answers the press in a fight, while the cursor cannot be moved.
			-- The second list built in one fight let that row go too, and nothing then moved the cursor.
			for _, typed in ipairs({ { "zzz" }, { "zz", "zzz" }, { "e", "zzz" }, { "zzz", "e" } }) do
			it("a list searched for " .. table.concat(typed, ", then ") .. " in a fight puts the cursor on the filter arrow, or on a row it has", function()
				Scroll(0)
				local realNav, restricted, cursor = SmartNavigation, pns.CombatRestricted, Shown()[2]
				local box = ProfessionsFrame.CraftingPage.RecipeList.SearchBox
				SmartNavigation = { activeInfo = { frame = ProfessionsFrame }, currentButton = cursor, SetTargetButtonForFrame = function(self, _, button)
					self.currentButton = button or self.currentButton
				end }
				local ok, err = pcall(function()
					pns.CombatRestricted = function() return true end
					for _, text in ipairs(typed) do
						box:SetText(text)
						box.scripts.OnTextChanged(box, true)
						Flush()
					end
					local empty = typed[#typed] == "zzz"
					assert((#Shown() == 0) == empty, #Shown() .. " rows show")
					local chosen = pns.panel.selected -- the panel's own choice, once it has rows again
					cursor.scripts.OnClick(cursor, "LeftButton")
					assert(pns.panel.selected == chosen, "a press in a fight picked the hidden row's recipe")
					pns.CombatRestricted = restricted
					pns.panel.List:Fill() -- as the fight's end does
					local at = SmartNavigation.currentButton
					assert(empty and at == pns.panel.Filters.arrow or not empty and pns.panel.List.frames[at.index] == at, "the cursor is on a row that is gone")
					assert(not pns.panel.List.orphan, "the row it left is still held")
				end)
				SmartNavigation, pns.CombatRestricted = realNav, restricted
				box:SetText("")
				Reread()
				assert(ok, err)
			end)
			end
			-- Fails if opening or closing a band hands the cursor to another frame: the window then binds its whole button footer
			-- again, 4.1 to 4.4 ms of a 14 to 15 ms frame (Deck, 71346).
			it("a band opened or closed under the cursor keeps the cursor on its frame", function()
				Scroll(0)
				local list, heading = pns.panel.List, nil
				for _, frame in pairs(list.frames) do
					if not frame.isRow and (not heading or frame.index < heading.index) then heading = frame end
				end
				local realNav, selected, band, index = SmartNavigation, 0, heading.band, heading.index
				SmartNavigation = { activeInfo = { frame = ProfessionsFrame }, currentButton = heading, SetTargetButtonForFrame = function(self, _, button)
					if button then self.currentButton, selected = button, selected + 1 end
				end }
				local ok, err = pcall(function()
					for _, state in ipairs({ "closed", "opened" }) do
						heading.scripts.OnClick(heading)
						Flush()
						assert(selected == 0 and SmartNavigation.currentButton == heading, state .. ": the cursor was moved " .. selected .. " times")
						assert(heading:IsShown() and list.frames[index] == heading and heading.band == band, state .. ": its frame does not show the band")
						assert(not list.orphan and not list.wantCursor, state .. ": the list still waits to place the cursor")
					end
				end)
				SmartNavigation = realNav
				list.toggled = {}
				Reread()
				assert(ok, err)
			end)
			-- Fails if the details keep a pin whose name changed: a creature's name read after the row was drawn never reached Map Pin.
			it("a pin whose name arrives later redraws the details", function()
				local realRows, label = pns.SourceRows, "Unknown (Area41)"
				pns.SourceRows = function()
					return { { label = "Drop: Several", place = "Map1429", target = { name = label, place = "Map1429", mapID = 1429, x = 0.1, y = 0.2 } } }
				end
				local ok, err = pcall(function()
					local recipe = { recipeID = 9704, name = "x", isRank = true }
					local _, keyBefore = pns.DetailsMixin.Data({}, recipe, { skillLevel = 0 })
					label = "Kam Deepfury (Area41)"
					local _, keyAfter = pns.DetailsMixin.Data({}, recipe, { skillLevel = 0 })
					assert(keyBefore ~= keyAfter, "the key did not change with the pin's name")
				end)
				pns.SourceRows = realRows
				assert(ok, err)
			end)
			-- Fails if Map Pin's tooltip leaves out a row with no place, such as the auction house's, keeps it for the next recipe,
			-- says the recipe's sources twice when no source has a row, or wraps a row, as the list's tooltip does not. Fails if
			-- anything but the recipe's name is first, on one place's button or several's: the game draws the first line larger.
			it("Map Pin's tooltip says each source row once", function()
				local realTip, realOwn, realDouble, realLines, said = GameTooltip, pns.OwnTooltip, GameTooltip_AddColoredDoubleLine,
					pns.AddSourceLines, {}
				GameTooltip = setmetatable({}, { __index = function() return function() end end })
				pns.OwnTooltip = function() end
				GameTooltip_AddColoredDoubleLine = function(_, left, _, _, _, wrap) said[#said + 1] = left .. (wrap == false and "" or " (wraps)") end
				pns.AddSourceLines = function() said[#said + 1] = "lines" end
				local realTitle, realError, realCombat = GameTooltip_SetTitle, GameTooltip_AddErrorLine, ERR_NOT_IN_COMBAT
				ERR_NOT_IN_COMBAT = "You are in combat"
				GameTooltip_SetTitle = function(_, text) said = { text } end -- it clears the lines
				GameTooltip_AddErrorLine = function(_, text) said[#said + 1] = text end
				local sourceRows, details, shown = pns.SourceRows, pns.panel.Details, {}
				local name = pns.panel.selected.name
				local cases = {
					{ rows = 1, places = 0, button = "mapButton", want = name .. "|Row 1" },
					{ rows = 0, places = 0, button = "mapButton", want = name .. "|lines" },
					{ rows = 2, places = 2, button = "mapMore", want = name .. "|Row 1|Row 2" },
					{ rows = 2, places = 2, button = "mapMore", combat = true, want = name .. "|" .. ERR_NOT_IN_COMBAT .. "|Row 1|Row 2" },
				}
				local ok, err = pcall(function()
					for index, case in ipairs(cases) do
						pns.SourceRows = function()
							local pinRows = {}
							for row = 1, case.rows do
								pinRows[row] = { label = "Row " .. row,
									target = row <= case.places and { name = "Row " .. row, place = "Zone", mapID = 1429, x = row / 10, y = 0.5 } or nil }
							end
							return pinRows
						end
						details:Fill(pns.panel.selected, pns.panel.profession)
						said, details.Pins.combat = {}, case.combat or false
						details.Pins.mapMore.single = false -- the stand-in answers every key; a real frame has none
						details.Pins:ShowTooltip(details.Pins[case.button])
						shown[index] = table.concat(said, "|")
					end
				end)
				details.Pins.combat = false
				GameTooltip_SetTitle, GameTooltip_AddErrorLine, ERR_NOT_IN_COMBAT = realTitle, realError, realCombat
				GameTooltip, pns.OwnTooltip, pns.SourceRows = realTip, realOwn, sourceRows
				GameTooltip_AddColoredDoubleLine, pns.AddSourceLines = realDouble, realLines
				details:Fill(pns.panel.selected, pns.panel.profession)
				assert(ok, err)
				for index, case in ipairs(cases) do assert(shown[index] == case.want, ("case %d said %s"):format(index, tostring(shown[index]))) end
			end)
			-- Fails if a row's sources are added once at the hover: the game builds an item's tooltip again when its data
			-- arrives and drops them, so an uncached item showed none (Mac, build 71139).
			it("a row's tooltip gets its sources on every build of the tooltip", function()
				Scroll(0)
				local row, added = Shown()[3], 0
				local realTip, realBlank, realOwn, realLines = GameTooltip, GameTooltip_AddBlankLineToTooltip, pns.OwnTooltip, pns.AddSourceLines
				local tip
				tip = setmetatable({ GetOwner = function() return row end,
					SetItemByID = function() tooltipPostCalls[Enum.TooltipDataType.Item](tip, {}) end,
					SetSpellByID = function() tooltipPostCalls[Enum.TooltipDataType.Spell](tip, {}) end,
				}, { __index = function() return function() end end })
				GameTooltip, GameTooltip_AddBlankLineToTooltip, pns.OwnTooltip = tip, function() end, function() end
				pns.AddSourceLines = function(tooltip, recipe) if tooltip == tip and recipe == row.recipe then added = added + 1 end end
				local entered, err = pcall(row.scripts.OnEnter, row)
				local atHover = added
				tooltipPostCalls[Enum.TooltipDataType.Item](tip, {}) -- the item's data arrives: the game builds the tooltip again
				local rebuilt = added
				tooltipPostCalls[Enum.TooltipDataType.Item]({ GetOwner = function() return row end }, {}) -- another tooltip
				GameTooltip, GameTooltip_AddBlankLineToTooltip, pns.OwnTooltip, pns.AddSourceLines = realTip, realBlank, realOwn, realLines
				assert(entered, err)
				assert(atHover == 1 and rebuilt == 2 and added == 2, ("sources added at the hover %d, after the rebuild %d, on another tooltip %d"):format(atHover, rebuilt, added - rebuilt))
			end)
			-- Fails if a panel with every band closed gives the gamepad nothing to land on: a heading was never a way in
			-- (the Deck, build 89cf20e: right from the window's pane stayed put).
			it("a heading is the gamepad's way in only when no row is shown", function()
				local nav, list, ignored = pns.panel.Nav, pns.panel.List, {}
				local realMark, realClear = SmartNavigation_MarkFrameIgnored, SmartNavigation_ClearIgnoreStatus
				SmartNavigation_MarkFrameIgnored = function(frame) ignored[frame] = true end
				SmartNavigation_ClearIgnoreStatus = function(frame) ignored[frame] = nil end
				local function Headings()
					local shown, barred = 0, 0
					for _, button in ipairs(buttons) do
						if button:IsShown() and rawget(button, "isRow") == false then
							shown = shown + 1
							if ignored[button] then barred = barred + 1 end
						end
					end
					return shown, barred
				end
				nav.zone, nav.combat = "outside", false
				Scroll(0)
				nav:ApplyIgnore()
				local shown, barred = Headings()
				for _ = 1, 10 do
					if #Shown() == 0 then break end
					for _, button in ipairs(buttons) do
						if button:IsShown() and rawget(button, "isRow") == false and list:IsOpen(button.band) then button.scripts.OnClick(button) end
					end
					Flush()
				end
				nav:ApplyIgnore()
				local closedShown, closedBarred = Headings()
				local rowsLeft = #Shown()
				list.toggled = {}
				Reread()
				SmartNavigation_MarkFrameIgnored, SmartNavigation_ClearIgnoreStatus = realMark, realClear
				assert(shown > 0 and barred == shown, ("with rows shown no heading is a way in (%d of %d barred)"):format(barred, shown))
				assert(rowsLeft == 0 and closedShown > 0 and closedBarred == 0,
					("with every band closed each heading is a way in (%d rows, %d of %d barred)"):format(rowsLeft, closedBarred, closedShown))
			end)
			-- Fails if the first entry into a profession's list lands on the chosen recipe's row, which reads as a pick the player
			-- never made ("First right to our panel selects the first recipe and not the heading", Deck); if a heading stays an
			-- entry once a row was on, against the return row that stops the list creeping (Deck, 16929c4); if the heading
			-- landed on is not the only way back before a row, so each entry centres another heading; or if a view with no
			-- heading, or a list of closed bands, leaves the panel with nothing to land on; if a heading's cursor point sits on the
			-- list's left edge, where Blizzard's nearest search never takes it (SmartNavigation.lua, IsButtonValid: strictly inside);
			-- if another profession's list keeps the row rule, or the player's own pick restored with its profession does not;
			-- or if a rebuild of the same profession, after a row, enters on a heading.
			it("before the first row the gamepad enters on a heading in view, after it on the return row", function()
				local nav, list, ignored = pns.panel.Nav, pns.panel.List, {}
				local realMark, realClear = SmartNavigation_MarkFrameIgnored, SmartNavigation_ClearIgnoreStatus
				SmartNavigation_MarkFrameIgnored = function(frame) ignored[frame] = true end
				SmartNavigation_ClearIgnoreStatus = function(frame) ignored[frame] = nil end
				local VIEW_TOP = 1000
				-- The cursor's anchors as each frame's Setup has Nav:Prepare set them. The harness makes its frames while the game's
				-- navigation is absent, where Prepare sets nothing, so each frame made so far runs its Setup again with it present;
				-- frames made later in this spec run it as the pool makes them.
				local anchors, realNav, realAnchor, realCreate = {}, SmartNavigation, SmartNavigation_SetCustomCursorAnchorPointForFrame, CreateAnchor
				SmartNavigation = setmetatable({ cursorOffsetX = 0 }, { __index = realNav }) -- the fields other paths read stay
				CreateAnchor = function(point, relativeTo, relativePoint, x, y) return { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x, y = y } end
				SmartNavigation_SetCustomCursorAnchorPointForFrame = function(frame, anchor) anchors[frame] = anchor end
				for _, button in ipairs(buttons) do
					if rawget(button, "isRow") ~= nil then button:Setup() end
				end
				-- Blizzard's test of a button in a scroll frame (SmartNavigation.lua:1220-1238, IsButtonValid): the anchor's relative
				-- point on its region, offsets ignored, strictly inside the scroll frame. A list frame's left is its own TOPLEFT point
				-- on the scroll child (List.lua, Place), the child at the scroll frame's left (x 0 here); the title sits 8 px in
				-- (Blizzard_SharedXML ListTemplates.xml:35), its middle the heading's.
				local function Searchable(frame)
					local anchor = anchors[frame]
					if not anchor then return false end
					local left
					for _, point in ipairs(rawget(frame, "points") or {}) do
						if point[1] == "TOPLEFT" and point[2] == list.child then left = point[4] end
					end
					if anchor.relativeTo == frame.ButtonText and frame.ButtonText then left = left and left + 8
					elseif anchor.relativeTo ~= frame then left = nil end
					assert(anchor.relativePoint == "LEFT", "a cursor anchor this stand-in cannot place: " .. tostring(anchor.relativePoint))
					local middle = (frame:GetTop() + frame:GetBottom()) / 2
					return left ~= nil and left > 0 and left < (rawget(list.child, "width") or 0) and middle < scroll:GetTop() and middle > scroll:GetBottom()
				end
				-- Screen edges from each item's place in the content and the scroll's offset.
				-- A pooled frame's old index may be past the list; it has no place, as a frame with no anchors.
				local function Edge(frame, side)
					local item = list.items[rawget(frame, "index")]
					return item and VIEW_TOP + scroll:GetVerticalScroll() - item[side] or nil
				end
				local function Top(frame) return Edge(frame, "top") end
				local function Bottom(frame) return Edge(frame, "bottom") end
				local function InView(frame)
					local middle = (Top(frame) + Bottom(frame)) / 2
					return middle < VIEW_TOP and middle > VIEW_TOP - scroll:GetHeight()
				end
				-- The entries the game's search may land on: shown frames not marked ignored, rows and headings in view.
				local function Entries()
					for _, button in ipairs(buttons) do button.GetTop, button.GetBottom = Top, Bottom end
					scroll.GetTop, scroll.GetBottom = function() return VIEW_TOP end, function(self) return VIEW_TOP - self:GetHeight() end
					nav.zone, nav.combat = "outside", false
					nav:ApplyIgnore()
					local entryRows, headings, headingsInView = {}, {}, 0
					for _, frame in pairs(list.frames) do
						if frame:IsShown() and not frame.isRow and InView(frame) then headingsInView = headingsInView + 1 end
						if frame:IsShown() and not ignored[frame] and Searchable(frame) then
							if frame.isRow then entryRows[#entryRows + 1] = frame else headings[#headings + 1] = frame end
						end
					end
					return entryRows, headings, headingsInView
				end
				-- The lowest row or heading in view, or with top the highest.
				local function InViewFrame(isRow, top)
					for _, button in ipairs(buttons) do button.GetTop, button.GetBottom = Top, Bottom end
					local found
					for index, frame in pairs(list.frames) do
						if frame:IsShown() and frame.isRow == isRow and InView(frame) and (not found or (index < found.index) == (top or false)) then found = frame end
					end
					return found
				end
				-- An offset with no heading's middle in view: inside the long second band.
				local function NoHeadingOffset()
					for offset = 0, scroll:GetVerticalScrollRange(), 20 do
						local clear = true
						for _, item in ipairs(list.items) do
							local middle = (item.top + item.bottom) / 2
							if not item.recipe and middle > offset and middle < offset + scroll:GetHeight() then clear = false end
						end
						if clear then return offset end
					end
				end
				local picked
				local cases = {
					{ name = "first entry", at = 0, run = function() nav:ForgetFocus(true) end,
						check = function(entryRows, headings, inView)
							return #entryRows == 0 and inView > 1 and #headings == inView, "only the headings in view are entries"
						end },
					{ name = "a heading was on, no row yet", at = 0, run = function() nav:ForgetFocus(true); nav:NoteListFocus(InViewFrame(false)) end,
						check = function(entryRows, headings)
							return #entryRows == 0 and #headings == 1 and headings[1].index == nav.lastFocused, "only the heading last on is an entry"
						end },
					{ name = "after a row", at = 0, run = function() nav:ForgetFocus(true); nav:NoteListFocus(InViewFrame(true)) end,
						check = function(entryRows, headings)
							return #headings == 0 and #entryRows == 1 and entryRows[1].index == nav.lastFocused, "only the row last on is an entry"
						end },
					{ name = "another profession, nothing picked there", at = 0, run = function()
							nav:ForgetFocus(true)
							local row = InViewFrame(true, true) -- its heading stays in view once the pick is centred
							row.scripts.OnClick(row, "LeftButton")
							picked = row.recipe.recipeID
							ProfessionsFrame.CraftingPage.Init(ProfessionsFrame.CraftingPage, { professionID = 165, professionName = "Leatherworking", skillLevel = 300, maxSkillLevel = 300 })
							Flush()
						end,
						check = function(entryRows, headings)
							return #entryRows == 0 and #headings > 0, "only headings are entries"
						end },
					{ name = "a search after a row, nothing picked in this profession", at = 0, run = function()
							nav:ForgetFocus(true)
							nav:NoteListFocus(InViewFrame(true))
							local box = ProfessionsFrame.CraftingPage.RecipeList.SearchBox
							box:SetText("recipe 3")
							box.scripts.OnTextChanged(box, true)
							Flush()
						end,
						after = function()
							local box = ProfessionsFrame.CraftingPage.RecipeList.SearchBox
							box:SetText("")
							box.scripts.OnTextChanged(box, true)
							Flush()
						end,
						check = function(entryRows, headings)
							return #headings == 0 and #entryRows > 0, "rows are entries, no heading"
						end },
					{ name = "the first profession again, its pick restored", at = false, run = function() init(300); Flush() end,
						check = function(entryRows, headings)
							return #headings == 0 and #entryRows == 1 and entryRows[1].recipe.recipeID == picked, "only the picked recipe's row is an entry"
						end },
					{ name = "no heading in view", at = NoHeadingOffset, run = function() nav:ForgetFocus(true) end,
						check = function(entryRows, headings, inView)
							return inView == 0 and #headings == 0 and #entryRows > 0, "the rows are entries, as with no first entry rule"
						end },
					{ name = "every band closed", at = 0, run = function()
							nav:ForgetFocus(true)
							for _ = 1, 10 do
								if #Shown() == 0 then break end
								for _, button in ipairs(buttons) do
									if button:IsShown() and rawget(button, "isRow") == false and list:IsOpen(button.band) then button.scripts.OnClick(button) end
								end
								Flush()
							end
							nav:ForgetFocus(true)
						end,
						check = function(entryRows, headings)
							return #entryRows == 0 and #headings > 0, "the headings are entries"
						end },
				}
				local results = {}
				local ok, err = pcall(function()
					-- The first band closed brings the second band's heading into view under it.
					Scroll(0)
					for _, frame in pairs(list.frames) do
						if frame:IsShown() and frame.band == 1 and not frame.isRow then frame.scripts.OnClick(frame) break end
					end
					Flush()
					for _, case in ipairs(cases) do
						if case.at then Scroll(type(case.at) == "function" and case.at() or case.at) end
						case.run()
						local entryRows, headings, inView = Entries()
						if case.after then case.after() end
						local passed, want = case.check(entryRows, headings, inView)
						results[#results + 1] = not passed and ("%s: %s (%d rows, %d headings, %d headings in view)"):format(case.name, want, #entryRows, #headings, inView) or nil
					end
				end)
				for _, button in ipairs(buttons) do button.GetTop, button.GetBottom = nil, nil end
				scroll.GetTop, scroll.GetBottom = nil, nil
				nav:ForgetFocus(true)
				list.toggled = {}
				Reread()
				SmartNavigation_MarkFrameIgnored, SmartNavigation_ClearIgnoreStatus = realMark, realClear
				SmartNavigation, SmartNavigation_SetCustomCursorAnchorPointForFrame, CreateAnchor = realNav, realAnchor, realCreate
				assert(ok, err)
				assert(#results == 0, table.concat(results, "; "))
			end)
			-- Fails if the selection follows frames, not the recipe: scrolled away and back, the chosen recipe's row must look chosen.
			it("the chosen recipe looks chosen on whichever frame shows it", function()
				Scroll(0)
				local marks = {}
				for _, button in ipairs(buttons) do button.SetSelected = function(self, on) marks[self] = on end end
				local row = Row(3001)
				row.scripts.OnClick(row, "LeftButton")
				Flush()
				Scroll(2500)
				Scroll(0)
				local again = Row(3001)
				assert(marks[again] == true, "the row of the chosen recipe is drawn chosen after scrolling away and back")
				for _, button in ipairs(Shown()) do
					if button.recipe.recipeID ~= 3001 then assert(marks[button] == false, "no other row looks chosen") end
				end
			end)
			-- Fails if a pointer resting on the list scrolls it: the wheel moves a partly cut row under the pointer, the client fires its OnEnter a
			-- moment later, and the list scrolled to show the row ("I mouse wheeled and a second later the rows shifted", Mac, build 71139).
			-- The gamepad's cursor arriving on the same row (SelectButton's OnSmartNavSelect) must still bring it into view.
			it("a pointer on a row cut by the view does not scroll the list, the gamepad's cursor does", function()
				Scroll(1000)
				local row = Shown()[8]
				local view = scroll:GetHeight()
				scroll.GetTop, scroll.GetBottom = function() return 1000 end, function() return 1000 - view end
				-- 6 px of the row above the view's top edge
				row.GetTop, row.GetBottom = function() return 1006 end, function() return 986 end
				local offset0 = scroll:GetVerticalScroll()
				local nav = pns.panel.Nav
				nav.lastFocused = false
				local realTip, realBlank, realOwn, realLines = GameTooltip, GameTooltip_AddBlankLineToTooltip, pns.OwnTooltip, pns.AddSourceLines
				pns.OwnTooltip, pns.AddSourceLines = function() end, function() end
				GameTooltip = setmetatable({}, { __index = function() return function() end end }) -- the tooltip is the game's; only the scroll is read
				GameTooltip_AddBlankLineToTooltip = function() end
				local entered, err = pcall(row.scripts.OnEnter, row)
				GameTooltip, GameTooltip_AddBlankLineToTooltip, pns.OwnTooltip, pns.AddSourceLines = realTip, realBlank, realOwn, realLines
				assert(entered, err)
				assert(scroll:GetVerticalScroll() == offset0, "a pointer's OnEnter scrolled the list from " .. offset0 .. " to " .. scroll:GetVerticalScroll())
				-- Blizzard's SmartNavigation remembers a button on select and mouse-down only, never on hover.
				assert(nav.lastFocused == false, "a pointer's OnEnter moved the row the gamepad returns to")
				row:OnSmartNavSelect()
				assert(nav.lastFocused == row.index, "the cursor's select did not note the row to return to")
				assert(scroll:GetVerticalScroll() == offset0 - 6, "the cursor's select did not bring the row into view: " .. scroll:GetVerticalScroll())
				scroll.GetTop, scroll.GetBottom, row.GetTop, row.GetBottom = nil, nil, nil, nil
			end)
			-- Fails if a search that narrows the list leaves frames of the old list showing, or the full list does not come back.
			it("a search narrows the list and the frames follow it", function()
				local box = ProfessionsFrame.CraftingPage.RecipeList.SearchBox
				box:SetText("recipe 3100")
				box.scripts.OnTextChanged(box, true)
				Flush()
				local shown = Shown()
				assert(#shown == 1 and shown[1].recipe.recipeID == 3100, "one recipe is left and one frame shows it: " .. #shown)
				box:SetText("")
				box.scripts.OnTextChanged(box, true)
				Flush()
				assert(#Shown() > 10, "the whole list is back")
			end)
			-- Fails if closing the panel with the cursor on it leaves the right stick on the hidden panel: the stick then scrolled nothing
			-- until Blizzard set its own scroll frame again. In combat the stick may not change, so it goes back once combat ends.
			it("closing the panel gives the right stick back to the window, after combat if it closes in one", function()
				local blizzardScroll, panel = {}, pns.panel
				local navInfo = { frame = ProfessionsFrame, currentScrollFrame = blizzardScroll }
				local jumps = { SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection, SMART_NAV_INPUT_DIRECTION }
				SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = function() end, function() end
				SmartNavigation = { activeInfo = navInfo, SetScrollFrameForFrame = function(_, _, frame) navInfo.currentScrollFrame = frame end }
				for _, case in ipairs({ { name = "out of combat" }, { name = "in combat", combat = true } }) do
					Scroll(0)
					panel.Nav:Entered(Shown()[1])
					local ours = navInfo.currentScrollFrame
					assert(ours == scroll or ours == panel.Details.scroll, case.name .. ": the stick points at the panel while the cursor is on it")
					InCombatLockdown = function() return case.combat == true end
					panel:Hide()
					panel.scripts.OnHide(panel)
					if case.combat then
						assert(navInfo.currentScrollFrame == ours, case.name .. ": the stick changed in combat")
						InCombatLockdown = function() return false end
						panel.Nav:CombatEnded()
					end
					assert(navInfo.currentScrollFrame == blizzardScroll, case.name .. ": the stick stays on the closed panel")
					panel:Show()
					panel:RequestAndNav()
					Flush()
				end
				SmartNavigation_AddJumpNavigationOverride, SmartNavigation_ClearJumpNavigationOverridesInDirection = jumps[1], jumps[2]
				SMART_NAV_INPUT_DIRECTION, SmartNavigation = jumps[3], nil
			end)
		end)
		-- The list's rank rows (Ranks.lua, ns.BandRanks; docs/design.md, "Ranks"). Blacksmithing's rank spells stand in for the seed's,
		-- with a child line (2937) of spells of its own; the cap is the client's max rank for line 164. Two recipes are keyed as a rank
		-- could be: by its band (2) and by its spell (3100).
		describe("rank rows", function()
			local saved, cap
			local SPELLS = { [2018] = "Apprentice", [5101] = "Child Apprentice", [3100] = "Journeyman", [3538] = "Expert", [9785] = "Artisan", [5102] = "Child Journeyman", [5103] = "Child Expert", [5104] = "Child Artisan" }
			local NAMES = { [2] = "Blacksmithing (Journeyman)", [3] = "Blacksmithing (Expert)", [4] = "Blacksmithing (Artisan)" }
			local KEYS = { 2, 3100 }
			local TRAINER, RIVAL, VENDOR, BOOK, QUEST = 91001, 91002, 91003, 16072, 6607
			local uncached, subtexts, waits, descriptions, learnedAt = {}, {}, {}, {}, {}
			-- Every stand-in frame's handler for the event, as the client sends it.
			local function Fire(event, ...)
				for _, frame in ipairs(made) do
					local scripts = rawget(frame, "scripts")
					if scripts and scripts.OnEvent then pcall(scripts.OnEvent, frame, event, ...) end
				end
				Flush()
			end
			local function Reread()
				Fire("NEW_RECIPE_LEARNED")
				pns.ClearUnlearnedCache()
				init(300)
				Flush()
			end
			-- The client's cap moves: the skill event is the only news of it.
			local function Cap(value)
				cap = value
				Fire("SKILL_LINES_CHANGED")
			end
			-- Saved records as a reload brings them; nothing in play writes them this way.
			local function Records(ranks)
				pns.db.ranks[164] = ranks
				pns.RanksChanged()
				Flush()
			end
			-- What the list shows, top to bottom: a heading's band, a row's text.
			local function Shown()
				local shownFrames = {}
				for _, button in ipairs(buttons) do
					if button:IsShown() and (rawget(button, "recipe") or rawget(button, "band")) and rawget(button, "points") then shownFrames[#shownFrames + 1] = button end
				end
				table.sort(shownFrames, function(left, right) return left.points[1][5] > right.points[1][5] end)
				return shownFrames
			end
			local function RankRow(band)
				for _, frame in ipairs(Shown()) do
					local recipe = rawget(frame, "recipe")
					if recipe and frame.Label.text == NAMES[band] then return frame end
				end
			end
			local function Heading(band)
				for _, frame in ipairs(Shown()) do if not rawget(frame, "recipe") and frame.band == band then return frame end end
			end
			local function Marks(row) return table.concat(row.markNames, ",") end
			local function Search(text)
				local box = ProfessionsFrame.CraftingPage.RecipeList.SearchBox
				box:SetText(text)
				box.scripts.OnTextChanged(box, true)
				Flush()
			end
			setup(function()
				saved = { known = ITEM_SPELL_KNOWN, spell = C_Spell, spellMixin = Spell, info = GetProfessionInfo, parens = PARENS_TEMPLATE, icon = QUESTION_MARK_ICON, markup = CreateAtlasMarkup,
					all = C_TradeSkillUI.GetAllRecipeIDs, recipe = C_TradeSkillUI.GetRecipeInfo, rankRows = pns.SourceRows, waypoint = C_Map.CanSetUserWaypointOnMap,
					step = GetTrainerServiceStepIndex, service = GetTrainerServiceInfo, tooltip = C_TooltipInfo, skillReq = GetTrainerServiceSkillReq,
					strings = { ITEM_MIN_SKILL, TRAINER_REQ_LEVEL, TRAINER_REQ_LEVEL_RED, PLAYER_LIST_DELIMITER, REQUIRES_LABEL }, level = UnitLevel }
				pns.seed.rankSpell = { [164] = { [1] = 2018, [2] = 3100, [3] = 3538, [4] = 9785 }, [2937] = { [1] = 5101, [2] = 5102, [3] = 5103, [4] = 5104 } }
				-- A spell's text is empty until its data loads, as the client's.
				C_Spell = { IsSpellDataCached = function(id) return not uncached[id] end, GetSpellName = function() return "Blacksmithing" end,
					GetSpellSubtext = function(id) return not uncached[id] and (subtexts[id] or SPELLS[id]) or "" end, GetSpellTexture = function(id) return id end,
					GetSpellDescription = function(id) return not uncached[id] and (descriptions[id] or "Teaches " .. tostring(SPELLS[id])) or "" end,
					GetSpellLevelLearned = function(id) return learnedAt[id] or 0 end }
				Spell = { CreateFromSpellID = function(_, id) return { ContinueOnSpellLoad = function(_, fn) waits[#waits + 1] = { id, fn } end } end }
				PARENS_TEMPLATE, QUESTION_MARK_ICON, ITEM_SPELL_KNOWN = "(%s)", "question mark", "Already known"
				ITEM_MIN_SKILL, TRAINER_REQ_LEVEL, TRAINER_REQ_LEVEL_RED, PLAYER_LIST_DELIMITER, REQUIRES_LABEL = "%s %d", "Level %d", "Level red %d", ", ", "Requires:"
				CreateAtlasMarkup = function(atlas) return atlas end
				cap = 75
				GetProfessionInfo = function() return "Blacksmithing", 0, 40, cap, 0, 0, 164 end
				-- A trainer offering the next rank's spell.
				GetTrainerServiceStepIndex = function() return 1 end
				GetTrainerServiceInfo = function() return "Blacksmithing", "available" end
				GetTrainerServiceSkillReq = function() return "Blacksmithing", 0, true end
				C_TooltipInfo = { GetTrainerService = function() return { type = Enum.TooltipDataType.Spell, id = pns.seed.rankSpell[164][pns.NextBand(cap)] } end }
				C_TradeSkillUI.GetAllRecipeIDs = function()
					local ids = saved.all()
					for _, id in ipairs(KEYS) do ids[#ids + 1] = id end
					return ids
				end
				C_TradeSkillUI.GetRecipeInfo = function(id)
					if not tContains(KEYS, id) then return saved.recipe(id) end
					return { recipeID = id, name = "Plans: Key " .. id, categoryID = 1, learned = false, maxTrivialLevel = 10, icon = 1,
						relativeDifficulty = Enum.TradeskillRelativeDifficulty.Trivial, canSkillUp = false }
				end
				for _, id in ipairs(KEYS) do pns.db.found.recipes[id] = { { kind = "trainer", count = 1, skill = 10 } } end
				-- Map Pin's rows are RecipePanel.lua's own, read from the panel's data.
				local pinning = setmetatable({}, { __index = pns })
				load("RecipePanel.lua", pinning)
				pns.SourceRows = pinning.SourceRows
				C_Map.CanSetUserWaypointOnMap = function() return true end
				pns.db.npcs[TRAINER] = { name = "Trainer", positions = { [1429] = { x = 0.5, y = 0.5, seen = 1 } } }
				pns.db.npcs[RIVAL] = { name = "Rival", faction = "Horde", positions = { [1429] = { x = 0.5, y = 0.5, seen = 1 } } }
				pns.db.found.items[BOOK] = { { kind = "vendor", npc = VENDOR, seen = 1 } }
				Fire("PLAYER_LOGIN") -- the caps the skill event compares with
				Records(nil)
				Reread()
				for _, button in ipairs(buttons) do button.SetHeaderText = function(self, text) self.title = text end end
			end)
			teardown(real(function()
				C_Spell, Spell, GetProfessionInfo, PARENS_TEMPLATE, QUESTION_MARK_ICON, CreateAtlasMarkup = saved.spell, saved.spellMixin, saved.info, saved.parens, saved.icon, saved.markup
				ITEM_SPELL_KNOWN = saved.known
				C_TradeSkillUI.GetAllRecipeIDs, C_TradeSkillUI.GetRecipeInfo, pns.SourceRows = saved.all, saved.recipe, saved.rankRows
				C_Map.CanSetUserWaypointOnMap, GetTrainerServiceStepIndex, GetTrainerServiceInfo, C_TooltipInfo = saved.waypoint, saved.step, saved.service, saved.tooltip
				GetTrainerServiceSkillReq, UnitLevel = saved.skillReq, saved.level
				ITEM_MIN_SKILL, TRAINER_REQ_LEVEL, TRAINER_REQ_LEVEL_RED, PLAYER_LIST_DELIMITER, REQUIRES_LABEL = unpack(saved.strings, 1, 5)
				pns.seed.rankSpell, pns.db.ranks[164], pns.db.found.items[BOOK] = nil, nil, nil
				for _, id in ipairs(KEYS) do pns.db.found.recipes[id] = nil end
				pns.db.npcs[TRAINER], pns.db.npcs[RIVAL] = nil, nil
				pns.panel.lastPick[164] = nil
				Search("")
				Reread()
				pns.RanksChanged()
				Flush()
			end))
			-- Fails if a rank past the next one reads as in reach (white) with nothing recorded: a rank is learned only after the one
			-- before it. Also if the next one, with nothing recorded, does not.
			it("only the next rank reads as in reach; the ones past it are out of reach whatever is recorded", function()
				Records(nil)
				Cap(75)
				local wrong = {}
				for band, want in pairs({ [2] = HIGHLIGHT_FONT_COLOR, [3] = DISABLED_FONT_COLOR, [4] = DISABLED_FONT_COLOR }) do
					local row = RankRow(band)
					if not row or row.color ~= want then wrong[#wrong + 1] = ("band %d"):format(band) end
				end
				-- A trainer recorded band 3's with requirements the character meets: still past the next.
				Records({ [150] = { spell = 3538, npcs = {}, items = {}, quests = {}, skill = 1, level = 1 } })
				local row = RankRow(3)
				if not row or row.color ~= DISABLED_FONT_COLOR then wrong[#wrong + 1] = "band 3, recorded and met" end
				Records(nil)
				assert(#wrong == 0, "drawn in the wrong reach: " .. table.concat(wrong, ", "))
			end)
			-- Fails if a rank shows once its cap is reached or hides before; if one not reached is not the first row under its band's
			-- heading; if a band that holds only its rank row is left out; if a cap that is no multiple of 75 (90, 165) loses its rank
			-- or the source recorded at it; if the cap's own event or a trainer's record does not redraw the rows; or if the row is not
			-- named as the trainer names a rank: the spell's name, its rank in parentheses (Blizzard_TrainerUI.lua, ClassTrainerFrame_InitServiceButton).
			it("a rank not reached is the first row under its band, whatever the cap, with what a trainer recorded at it", function()
				-- No recipe here is in band 4: its heading shows only with its rank row.
				local cases = { { cap = 75, ranks = { 2, 3, 4 } }, { cap = 90, ranks = { 2, 3, 4 } }, { cap = 150, ranks = { 3, 4 } },
					{ cap = 165, ranks = { 3, 4 } }, { cap = 300, ranks = {} } }
				for _, case in ipairs(cases) do
					Records(nil)
					Cap(case.cap)
					local shownFrames, shown = Shown(), {}
					for index, frame in ipairs(shownFrames) do
						for band, name in pairs(NAMES) do
							if rawget(frame, "recipe") and frame.Label.text == name then
								shown[#shown + 1] = band
								local above = shownFrames[index - 1]
								assert(above and not rawget(above, "recipe") and above.band == band, ("cap %d: %s is not first under its heading"):format(case.cap, name))
							end
						end
					end
					assert(table.concat(shown, ",") == table.concat(case.ranks, ","), ("cap %d: rank rows for bands %s"):format(case.cap, table.concat(shown, ",")))
					assert((Heading(4) ~= nil) == (tContains(case.ranks, 4) and true or false), ("cap %d: band 4's heading"):format(case.cap))
					if case.ranks[1] then
						local next = case.ranks[1]
						assert(Marks(RankRow(next)) == "", ("cap %d: a rank with no record shows %s"):format(case.cap, Marks(RankRow(next))))
						assert(pns.NoteTrainerRank(TRAINER), ("cap %d: the trainer's rank is not recorded"):format(case.cap))
						Flush()
						assert(Marks(RankRow(next)) == "trainer", ("cap %d: the trainer recorded at it shows %s"):format(case.cap, Marks(RankRow(next))))
					end
				end
				Records(nil)
				Cap(75)
			end)
			-- Fails if a child line's page reads headings and rank rows from different lines, or, with no parent given, reads its cap as 0
			-- and lists every rank, Apprentice included.
			it("a child line's headings and rank rows read one line, and its own cap without a parent", function()
				local page = ProfessionsFrame.CraftingPage
				local cases = {
					{ name = "with its parent", id = 2938, parent = 164, title = "Journeyman", first = 2 },
					{ name = "without a parent", id = 2937, title = "Child Journeyman", first = 2 },
				}
				for _, case in ipairs(cases) do
					page.Init(page, { professionID = case.id, parentProfessionID = case.parent, professionName = "Blacksmithing", skillLevel = 40, maxSkillLevel = 75 })
					Flush()
					local heading, rankRows = Heading(case.first), {}
					for _, frame in ipairs(Shown()) do
						local recipe = rawget(frame, "recipe")
						if recipe and frame.Label.text:find("(", 1, true) then rankRows[#rankRows + 1] = frame.Label.text end
					end
					assert(heading and heading.title == case.title, ("%s: band 2's heading says %s"):format(case.name, tostring(heading and heading.title)))
					assert(rankRows[1] == ("Blacksmithing (%s)"):format(case.title), ("%s: band 2's rank row says %s"):format(case.name, tostring(rankRows[1])))
					assert(#rankRows == 3, ("%s: %d rank rows at cap 75"):format(case.name, #rankRows))
				end
				init(300)
				Flush()
			end)
			-- Fails if a rank row's mark is not the type of what was recorded for it (a trainer, a book's own sellers, a quest), or if it
			-- has one with nothing recorded or only the other faction's, if an NPC's faction learned later leaves its mark, or if it shows a
			-- recipe's skill-up arrow or craftable count.
			it("a rank row carries its sources' marks, else none, and no arrow or count", function()
				local function Sources(npcs, items, quests) return { [75] = { npcs = npcs or {}, items = items or {}, quests = quests or {} } } end
				local cases = {
					{ name = "a trainer", ranks = Sources({ [TRAINER] = 1 }), marks = "trainer" },
					{ name = "a book a vendor sells", ranks = Sources(nil, { [BOOK] = 1 }), marks = "vendor" },
					{ name = "a quest", ranks = Sources(nil, nil, { [QUEST] = TRAINER }), marks = "quest" },
					{ name = "a trainer and a book", ranks = Sources({ [TRAINER] = 1 }, { [BOOK] = 1 }), marks = "trainer,vendor" },
					{ name = "the other faction's trainer", ranks = Sources({ [RIVAL] = 1 }), marks = "" },
					{ name = "nothing recorded", marks = "" },
				}
				for _, case in ipairs(cases) do
					Records(case.ranks)
					local row = RankRow(2)
					assert(Marks(row) == case.marks, ("%s: marks %s"):format(case.name, Marks(row)))
					assert(not row.SkillUps:IsShown() and not row.Count:IsShown(), case.name .. ": a rank row shows an arrow or a count")
				end
				Records(Sources({ [TRAINER] = 1 }))
				local function Listed()
					for _, recipe in ipairs(pns.GetListedRecipes(pns.panel.profession)) do if recipe.recipeID == KEYS[2] then return recipe.sourceTypes ~= nil end end
					return false
				end
				local known = pns.db.found.recipes[KEYS[2]]
				pns.db.found.recipes[KEYS[2]] = { { kind = "trainer", npc = TRAINER } }
				pns.SourcesChanged()
				Flush()
				assert(Listed(), "a recipe of this trainer shows no source")
				pns.NoteNPCFaction(TRAINER, "Horde")
				pns.FindsChanged()
				Flush()
				assert(not Listed(), "a trainer found to be the other faction's is still the recipe's source")
				pns.db.found.recipes[KEYS[2]] = known
				assert(Marks(RankRow(2)) == "", "a trainer found to be the other faction's still marks the rank: " .. Marks(RankRow(2)))
				pns.db.npcs[TRAINER].faction = nil
				Records(nil)
			end)
			-- Fails if a rank book seen at a vendor marks its rank only once it is used, before its data loads or not at all; or if one an
			-- older save holds as teaching nothing never does.
			it("a rank book seen at a vendor is its rank's source, unused", function()
				local item = { spell = C_Item.GetItemSpell, cached = C_Item.IsItemDataCachedByID, request = C_Item.RequestLoadItemDataByID }
				local loadedBook, tips = false, C_TooltipInfo.GetItemByID
				C_Item.IsItemDataCachedByID = function() return loadedBook end
				C_Item.RequestLoadItemDataByID = function() end
				C_Item.GetItemSpell = function(id) if id == BOOK and loadedBook then return "Expert Blacksmith", 2552 end end
				C_TooltipInfo.GetItemByID = function() return { lines = { { type = 22, leftText = "Expert" } } } end
				pns.seed.rankTeach = { [2552] = 3538 }
				Cap(75)
				local got = {}
				for index, held in ipairs({ {}, { none = true } }) do
					loadedBook = false
					pns.db.pendingItems[BOOK] = held
					Records(nil)
					Reread()
					local waiting = Marks(RankRow(3))
					loadedBook = true
					for _, frame in ipairs(pns.frames) do
						if frame.events.ITEM_DATA_LOAD_RESULT then frame.script(frame, "ITEM_DATA_LOAD_RESULT", BOOK, true) end
					end
					Flush()
					got[index] = ("%s then %s and %s"):format(waiting, Marks(RankRow(3)), Marks(RankRow(2)))
				end
				C_Item.GetItemSpell, C_Item.IsItemDataCachedByID, C_Item.RequestLoadItemDataByID, C_TooltipInfo.GetItemByID = item.spell, item.cached, item.request, tips
				pns.db.pendingItems[BOOK], pns.seed.rankTeach = nil, {}
				Records(nil)
				assert(got[1] == " then vendor and ", "a new book: " .. got[1])
				assert(got[2] == " then vendor and ", "an older save's book: " .. got[2])
			end)
			-- Fails if a rank's name stays on the band's title once its spell loads, or, with no rank in the spell's data, reads as the bare
			-- profession name on every band.
			it("a rank row is named once its spell loads, and by its band's title while the spell gives no rank", function()
				uncached[3100] = true
				wipe(waits)
				pns.RanksChanged()
				Flush()
				assert(RankRow(2) == nil and Heading(2), "a rank whose spell has not loaded is named before it loads")
				local fallback
				for _, frame in ipairs(Shown()) do if rawget(frame, "recipe") and frame.Label.text == pns.BandTitle(pns.panel.profession, 2) then fallback = frame end end
				assert(fallback and fallback.Label.text == "Skill 76 to 150", "the waiting rank row says " .. tostring(fallback and fallback.Label.text))
				uncached[3100] = nil
				for _, wait in ipairs(waits) do wait[2]() end
				Flush()
				assert(RankRow(2), "the rank row is not named once its spell loads")
				subtexts[3538] = ""
				pns.RanksChanged()
				Flush()
				local expert
				for _, frame in ipairs(Shown()) do if rawget(frame, "recipe") and frame.Label.text == "Skill 151 to 225" then expert = frame end end
				assert(expert and RankRow(3) == nil, "a spell with no rank names the row " .. tostring(expert and expert.Label.text))
				subtexts[3538] = nil
				pns.RanksChanged()
				Flush()
			end)
			-- Fails if a reached rank shows with Already Known off, or reads its spell then (the box off reads only the ranks it
			-- lists); if with the box on a reached rank is not the first row under its band in the learned color with the known check, the unreached
			-- rows change, or the box off again keeps them (the kept rows tell the two states apart); if a learned rank cannot be
			-- chosen with its sources and Map Pin; if a list of only rank rows opens on a reached one while one is not reached; or
			-- if showing them moves the discovery bar's count.
			it("with Already Known ticked the reached ranks show first under their bands in the learned color", function()
				local panel, details = pns.panel, pns.panel.Details
				local bar = panel.DiscoveryBar
				local texture, read = C_Spell.GetSpellTexture, {}
				C_Spell.GetSpellTexture = function(id) read[id] = true; return texture(id) end
				local function Box(on)
					pns.character.listFilters = on and { learned = true } or nil
					pns.RequestPanel()
					Flush()
				end
				local function RankBands()
					local shown = {}
					for index, frame in ipairs(Shown()) do
						local recipe = rawget(frame, "recipe")
						if recipe and recipe.isRank then
							local above = Shown()[index - 1]
							assert(above and not rawget(above, "recipe") and above.band == recipe.band, ("band %d's rank is not first under its heading"):format(recipe.band))
							-- K: the known check shows after the name.
							shown[#shown + 1] = recipe.band .. (frame.color == PROFESSION_RECIPE_COLOR and "L" or "") .. (frame.Known:IsShown() and "K" or "")
						end
					end
					return table.concat(shown, ",")
				end
				local ok, err = pcall(function()
					pns.ClearUnlearnedCache() -- the client's own recipes changed with these specs, and no event says so
					Cap(150)
					wipe(read)
					Records({ [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {} } })
					local counted = bar.text.text
					assert(RankBands() == "3,4", "the box off lists ranks " .. RankBands())
					assert(not (read[2018] or read[3100]), "the box off reads a reached rank's spell")
					Box(true)
					assert(RankBands() == "1LK,2LK,3,4", "the box on lists ranks " .. RankBands())
					assert(bar.text.text == counted, "the reached ranks moved the discovery bar: " .. bar.text.text .. " from " .. counted)
					local row = RankRow(2)
					row.scripts.OnClick(row, "LeftButton")
					Flush()
					local single = details.Pins.mapButton.single
					assert(details.Name.text == NAMES[2], "a learned rank's details name " .. tostring(details.Name.text))
					assert(single and single.label == "Trainer: Trainer", "a learned rank's Map Pin is at " .. tostring(single and single.label))
					-- Every source box off: only rank rows, and the list opens on the first not reached.
					panel.lastPick[164], panel.selected = nil, false
					pns.character.listFilters = { learned = true, trainer = false, vendor = false, quest = false, drop = false, unknown = false }
					pns.RequestPanel()
					Flush()
					assert(RankBands() == "1LK,2LK,3,4", "with only rank rows the list shows " .. RankBands())
					assert(details.Name.text == NAMES[3], "with only rank rows the list opens on " .. tostring(details.Name.text))
					panel.lastPick[164], panel.selected = nil, false
					Box(false)
					assert(RankBands() == "3,4", "the box off again lists ranks " .. RankBands())
					assert(bar.text.text == counted, "the box off again moved the discovery bar: " .. bar.text.text)
				end)
				C_Spell.GetSpellTexture = texture
				pns.character.listFilters = nil
				panel.lastPick[164], panel.selected = nil, false
				Records(nil)
				Cap(75)
				assert(ok, err)
			end)
			-- Fails if the list opens on a rank row while it holds a recipe, if a pick of it is not kept as the profession's last pick, the
			-- way back from the details or through its band closing, if its key is shared with a recipe (both keyed rows would look
			-- chosen), or if its details show reagents, lose its sources and Map Pin (a trainer's, a quest's giver's), or say nothing of
			-- a rank with no source.
			it("a rank row is chosen only as the player's pick, keyed apart from every recipe, and its details show its sources and no reagents", function()
				local panel, page, details = pns.panel, ProfessionsFrame.CraftingPage, pns.panel.Details
				local schematic = C_TradeSkillUI.GetRecipeSchematic
				-- Every recipe needs two reagents.
				local reagents = { { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 1 } } }, { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2 } } } }
				C_TradeSkillUI.GetRecipeSchematic = function() return { reagentSlotSchematics = reagents } end
				Records({ [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {} } })
				-- With band 1 closed, band 2's rank row is the list's first row.
				panel.List.toggled["164:1"] = false
				panel.lastPick[164], panel.selected = nil, false
				pns.RanksChanged()
				Flush()
				assert(details.Name.text ~= NAMES[2], "the list opened on a rank row")
				panel.List.toggled["164:1"] = nil
				pns.RanksChanged()
				Flush()
				local chosen = {}
				for _, button in ipairs(buttons) do button.SetSelected = function(self, on) chosen[self] = on end end
				local row = RankRow(2)
				row.scripts.OnClick(row, "LeftButton")
				Flush()
				for _, frame in ipairs(Shown()) do
					if rawget(frame, "recipe") then assert((chosen[frame] == true) == (frame == row), frame.Label.text .. " looks chosen with the rank row") end
				end
				assert(panel.Nav:BackFrame() == row, "the way back from the details is not the rank row")
				assert(details.Name.text == NAMES[2], "the details name " .. tostring(details.Name.text))
				assert(not details.ReagentsLabel:IsShown(), "the details show reagents")
				for _, button in ipairs(details.reagentRows) do assert(not button:IsShown(), "a reagent row shows") end
				local single = details.Pins.mapButton.single
				assert(single and single.target.mapID == 1429 and single.label == "Trainer: Trainer", "Map Pin is at " .. tostring(single and single.label))
				assert(not details.Sub:IsShown(), "a rank with a source says it has none")
				-- Its band closed and opened again: the pick and its details stay.
				local heading = Heading(2)
				heading.scripts.OnClick(heading)
				Flush()
				assert(details.Name.text == NAMES[2], "closing the rank's band moved the details to " .. tostring(details.Name.text))
				heading = Heading(2)
				heading.scripts.OnClick(heading)
				Flush()
				assert(details.Name.text == NAMES[2] and chosen[RankRow(2)] == true, "opening the rank's band lost the pick")
				-- A quest's giver is its place on the map.
				Records({ [75] = { npcs = {}, items = {}, quests = { [QUEST] = TRAINER } } })
				single = details.Pins.mapButton.single
				assert(single and single.target.mapID == 1429 and single.label == "Quest: Quest Title 6607", "Map Pin for a quest is at " .. tostring(single and single.label))
				local unsourced = RankRow(3)
				unsourced.scripts.OnClick(unsourced, "LeftButton")
				Flush()
				assert(not details.Sub:IsShown(), "a rank with no source says " .. tostring(details.Sub.text))
				row = RankRow(2)
				row.scripts.OnClick(row, "LeftButton")
				Flush()
				-- Another profession, then this one again: its pick comes back, a row to return to.
				page.Init(page, { professionID = 165, professionName = "Other", skillLevel = 40, maxSkillLevel = 75 })
				Flush()
				assert(details.Name.text ~= NAMES[2], "another profession opened on a rank row")
				init(300)
				Flush()
				assert(details.Name.text == NAMES[2], "the rank pick did not come back with its profession: " .. tostring(details.Name.text))
				assert(panel.Nav.rowFocused, "the restored rank pick is no row to return to")
				C_TradeSkillUI.GetRecipeSchematic = schematic
				Records(nil)
			end)
			-- Fails if a rank row's name is not in a recipe's three states: white while what a trainer recorded it requires is met
			-- or nothing is recorded, grey while it is not, the learned color once reached.
			it("a rank row's name follows the three states", function()
				local function Rank(records)
					Records(records)
					for _, frame in ipairs(Shown()) do
						local recipe = rawget(frame, "recipe")
						if recipe and recipe.isRank and recipe.band == 2 then return frame.color end
					end
				end
				local cases = {
					{ name = "nothing recorded", want = HIGHLIGHT_FONT_COLOR },
					{ name = "requirements met", records = { [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {}, skill = 1, level = 1 } }, want = HIGHLIGHT_FONT_COLOR },
					{ name = "skill not met", records = { [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {}, skill = 999 } }, want = DISABLED_FONT_COLOR },
					{ name = "level not met", records = { [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {}, level = 999 } }, want = DISABLED_FONT_COLOR },
				}
				local wrong = {}
				for _, case in ipairs(cases) do
					local color = Rank(case.records)
					if color ~= case.want then wrong[#wrong + 1] = case.name end
				end
				Records(nil)
				assert(#wrong == 0, "rank rows in the wrong color: " .. table.concat(wrong, ", "))
			end)
			-- Fails if a rank's details show only its name (Deck, 2026-12-08: a reached Engineering rank with a trainer showed its
			-- name alone): if its spell's description is not under it once loaded, or shows before; if a reached rank does not say
			-- so as the trainer's used service does; if one with no source shows a source line; or if any shows only its name.
			it("a rank's details show its spell's description, what the records hold and never only its name", function()
				local details = pns.panel.Details
				local trainer = { [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {} } }
				local cases = {
					{ name = "a rank with a trainer", cap = 75, band = 2, records = trainer, description = "Teaches Journeyman" },
					{ name = "its spell still loading", cap = 75, band = 2, records = trainer, loading = 3100, description = "Teaches Journeyman" },
					{ name = "a rank with no source", cap = 75, band = 3, description = "Teaches Expert" },
					{ name = "a reached rank with a trainer", cap = 150, band = 2, learned = true, records = trainer, description = "Teaches Journeyman",
						sub = "Already known" },
					{ name = "a reached rank whose trainer gave requirements", cap = 150, band = 2, learned = true, description = "Teaches Journeyman",
						records = { [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {}, skill = 50, level = 10 } }, sub = "Already known" },
					{ name = "a trainer's requirements, met", cap = 75, band = 2, level = 20, description = "Teaches Journeyman",
						records = { [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {}, skill = 1, level = 10 } }, sub = "Blacksmithing 1, Level 10" },
					{ name = "a trainer's requirements, unmet", cap = 75, band = 2, level = 5, description = "Teaches Journeyman",
						records = { [75] = { npcs = { [TRAINER] = 1 }, items = {}, quests = {}, skill = 999, level = 10 } }, sub = "red:Blacksmithing 999, Level red 10" },
					{ name = "the level from the rank spell alone", cap = 75, band = 2, level = 20, records = trainer, learnedAt = 10,
						description = "Teaches Journeyman", sub = "Requires: Level 10" },
				}
				local red = RED_FONT_COLOR
				RED_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "red:" .. text end }
				local wrong = {}
				local ok, err = pcall(function()
					for _, case in ipairs(cases) do
						Cap(case.cap)
						pns.character.listFilters = case.learned and { learned = true } or nil
						if case.loading then uncached[case.loading] = true end
						UnitLevel = function() return case.level or 1 end
						learnedAt[3100] = case.learnedAt
						wipe(waits)
						Records(case.records)
						local row
						for _, frame in ipairs(Shown()) do
							local recipe = rawget(frame, "recipe")
							if recipe and recipe.isRank and recipe.band == case.band then row = frame end
						end
						row.scripts.OnClick(row, "LeftButton")
						Flush()
						if case.loading then
							if details.Description:IsShown() then wrong[#wrong + 1] = case.name .. ": a description shows before the spell loads" end
							uncached[case.loading] = nil
							for _, wait in ipairs(waits) do wait[2]() end
							Flush()
						end
						local described = details.Description:IsShown() and details.Description.text or nil
						if described ~= case.description then wrong[#wrong + 1] = ("%s: description %s"):format(case.name, tostring(described)) end
						local sub = details.Sub:IsShown() and details.Sub.text or nil
						if sub ~= case.sub then wrong[#wrong + 1] = ("%s: requirement line %s"):format(case.name, tostring(sub)) end
						if not (described or sub) then wrong[#wrong + 1] = case.name .. ": only its name" end
					end
				end)
				pns.character.listFilters = nil
				pns.panel.lastPick[164], pns.panel.selected = nil, false
				RED_FONT_COLOR = red
				wipe(uncached)
				wipe(descriptions)
				wipe(learnedAt)
				Records(nil)
				Cap(75)
				assert(ok, err)
				assert(#wrong == 0, table.concat(wrong, "; "))
			end)
			-- Fails if a rank row ignores the search the list follows, if the list holding only rank rows chooses none, or if a rank is
			-- counted as a recipe on the discovery bar.
			it("a rank row follows the search, is chosen when alone, and is no recipe on the discovery bar", function()
				local panel, bar = pns.panel, nil
				for _, frame in ipairs(made) do if rawget(frame, "Fill") and rawget(frame, "text") then bar = frame end end
				local function Ranks()
					local bands = {}
					for band = 2, 4 do if RankRow(band) then bands[#bands + 1] = band end end
					return table.concat(bands, ",")
				end
				Search("")
				local list = pns.GetListedRecipes(panel.profession)
				assert(Ranks() == "2,3,4" and bar.text.text == ("%d Unlearned"):format(#list), "the bar says " .. bar.text.text .. " with rank rows")
				local recipeRow
				for _, frame in ipairs(Shown()) do if rawget(frame, "recipe") and frame.Label.text:find("Plans", 1, true) then recipeRow = recipeRow or frame end end
				recipeRow.scripts.OnClick(recipeRow, "LeftButton")
				Search("journeyman")
				assert(Ranks() == "2" and #Shown() == 2, "a search for its rank shows " .. #Shown() .. " shownFrames, rank rows " .. Ranks())
				assert(panel.Details.Name.text == NAMES[2], "a list of only a rank row chose " .. tostring(panel.Details.Name.text))
				Search("plans")
				assert(Ranks() == "", "a search for recipes shows rank rows " .. Ranks())
				Search("")
			end)
			-- Fails if a rank row, which is no recipe, is hidden by a box of the filter arrow's list (List.lua, LIST_FILTERS). Every box
			-- turned ticks Already Known, which adds the reached Apprentice rank to the three not reached at cap 75.
			it("a rank row ignores every filter", function()
				pns.character.listFilters = {}
				for _, filter in ipairs(pns.LIST_FILTERS) do pns.character.listFilters[filter.key] = not filter.default end
				Reread()
				local ranks, recipes = 0, 0
				for _, item in ipairs(pns.panel.List.items) do
					if item.recipe and item.recipe.isRank then ranks = ranks + 1 elseif item.recipe then recipes = recipes + 1 end
				end
				pns.character.listFilters = nil
				Reread()
				assert(ranks == 4 and recipes == 0, ("every box turned shows %d rank rows and %d recipes"):format(ranks, recipes))
			end)
			-- Fails if a cap the character's professions do not list, read from the page, leaves the rank rows of the cap they were
			-- built from: the skill event compares only the professions' caps.
			it("a cap seen only on the page moves the rank rows", function()
				local page, professionInfo = ProfessionsFrame.CraftingPage, GetProfessionInfo
				local function RankBands()
					local bands = {}
					for band = 2, 4 do if RankRow(band) then bands[#bands + 1] = band end end
					return table.concat(bands, ",")
				end
				local function Page(maxSkill)
					page.Init(page, { professionID = 164, professionName = "Blacksmithing", skillLevel = 300, maxSkillLevel = maxSkill })
					Flush()
				end
				GetProfessionInfo = function() return "Mining", 0, 40, 75, 0, 0, 186 end -- the professions list no Blacksmithing
				local ok, err = pcall(function()
					Page(75)
					local atFirst = RankBands()
					Page(150)
					assert(atFirst == "2,3,4" and RankBands() == "3,4", ("rank rows at a page cap of 75: %s, then 150: %s"):format(atFirst, RankBands()))
				end)
				GetProfessionInfo = professionInfo
				Reread()
				assert(ok, err)
			end)
		end)
		-- Fails if a recipe of another expansion's skill line shows, however found: 518 Blacksmithing rows came from the client's whole list.
		it("a recipe outside the open skill line never shows", function()
			pns.db.found.recipes[106] = { { kind = "trainer", count = 1, skill = 10 } }
			pns.seed.learnSkill[106] = 10
			pns.ClearUnlearnedCache()
			init(300)
			Flush()
			for _, name in ipairs(Names()) do assert(name ~= "Plans: Later Expansion", "shows a recipe of another skill line") end
			CreateFrame = realCreateFrame
		end)
	end)

	-- 7. Reload is stable
	it("reload keeps the schema, and the ID and last number friends know the account by", function()
		local savedDB, id, last = a.db, a.db.exchange.id, a.db.exchange.last
		RecipeVacuumDB = savedDB; loaded = {}
		local c = { InitSettings = function() end, SourcesChanged = function() end, FindsChanged = function() end }
		for _, file in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Core.lua", "Voice.lua", "Sources.lua", "Events.lua", "Finds.lua", "Record.lua" }) do load(file, c) end
		for _, entry in ipairs(loaded) do if entry[1] == "RecipeVacuum" then entry[2]() end end
		assert(c.db.schema == 34 and c.db.exchange.id == id and c.db.exchange.last == last, "the reload changed them")
	end)

	-- Fails if the logout cleanup leaves a removed probe's table or a typed layout record keyed with its capture time, or removes
	-- a view's record, a typed record keyed by profession and recipe, or a development table still in use. A player's build
	-- loads neither file.
	if WORKING then
		it("the logout cleanup removes old probes' data and keeps what is in use", function()
			local c, nop = boot(nil), function() end
			-- The panel's files are not loaded here; the working build hooks their steps at load.
			c.PanelMixin, c.ListMixin = { Update = nop }, { ShowEmpty = nop }
			c.DetailsMixin, c.PinsMixin, c.NavigationMixin = { Fill = nop }, { Update = nop }, { ApplyIgnore = nop }
			load("LayoutViews.lua", c); load("Troubleshooting.lua", c)
			local saved = c.db
			saved.devMade, saved.devMadeDone, saved.devTaught, saved.devHover = {}, {}, {}, {}
			saved.devLayout = {
				["Mining / Smelt Copper @ 2026-12-01 10:11:12"] = { recipe = "Smelt Copper" },
				["Mining / Smelt Copper"] = { recipe = "Smelt Copper" },
				details = { view = "details" },
				["places @ 2026-12-01 10:11:12"] = { view = "places" },
			}
			saved.devScan = { items = {}, ranks = {} }
			for _, frame in ipairs(frames) do
				if frame.events.PLAYER_LOGOUT then frame.script(frame, "PLAYER_LOGOUT") end
			end
			local wrong = {}
			for _, case in ipairs({
				{ "devMade", saved.devMade == nil }, { "devMadeDone", saved.devMadeDone == nil },
				{ "devTaught", saved.devTaught == nil }, { "devHover", saved.devHover == nil },
				{ "a typed record keyed with its time", saved.devLayout["Mining / Smelt Copper @ 2026-12-01 10:11:12"] == nil },
				{ "a typed record", saved.devLayout["Mining / Smelt Copper"] ~= nil },
				{ "a view's record", saved.devLayout.details ~= nil and saved.devLayout["places @ 2026-12-01 10:11:12"] ~= nil },
				{ "the scan", saved.devScan ~= nil and saved.devScan.ranks == nil },
			}) do if not case[2] then wrong[#wrong + 1] = case[1] end end
			assert(#wrong == 0, table.concat(wrong, "; "))
		end)
	end
	-- Fails if the scan loses a recipe's faction or specialization, keeps one the client did not answer as "none", or never ends.
	if WORKING then
		it("a scan keeps each recipe's faction and specialization, and leaves out what the client did not answer", function()
			local c, nop = boot(nil), function() end
			c.PanelMixin, c.ListMixin = { Update = nop }, { ShowEmpty = nop }
			c.DetailsMixin, c.PinsMixin, c.NavigationMixin = { Fill = nop }, { Update = nop }, { ApplyIgnore = nop }
			load("LayoutViews.lua", c); load("Troubleshooting.lua", c)
			local kept = {}
			for _, name in ipairs({ "ProfessionsFrame", "Professions", "C_TradeSkillUI", "C_TooltipInfo", "C_Timer", "Item" }) do kept[name] = _G[name] end
			local waits, cancelled = {}, 0
			ProfessionsFrame = { IsShown = function() return true end }
			Professions = { GetProfessionInfo = function() return { professionID = 164, professionName = "Blacksmithing" } end }
			-- 1 makes nothing, 2 needs a specialization, 3's item never answers, 4 is another skill line's.
			C_TradeSkillUI = setmetatable({ GetAllRecipeIDs = function() return { 1, 2, 3, 4 } end,
				IsRecipeInSkillLine = function(id) return id ~= 4 end, GetRecipeInfo = nop,
				GetRecipeSchematic = function(id) return { outputItemID = id > 1 and id * 10 or nil } end }, { __index = kept.C_TradeSkillUI })
			C_TooltipInfo = setmetatable({ GetItemByID = function()
				return { lines = { { type = Enum.TooltipDataLineType.UsageRequirement, leftText = "Armorsmith",
					requirementType = Enum.TooltipDataUsageRequirementType.Skill } } }
			end }, { __index = kept.C_TooltipInfo })
			Item = { CreateFromItemID = function(_, id)
				return { ContinueWithCancelOnItemLoad = function(_, fn)
					if id ~= 30 then fn() end
					return function() cancelled = cancelled + 1 end
				end }
			end }
			C_Timer = { NewTicker = function(_, fn)
				local ticker = { Cancel = function(self) self.done = true end }
				for _ = 1, 9 do if not ticker.done then waits[#waits + 1] = function() if not ticker.done then fn() end end end end
				return ticker
			end, After = function(_, fn) waits[#waits + 1] = fn end }
			-- 3's faction line cannot be read: "none" for the session, and not saved.
			c.db.recipeFacts = { faction = {}, spec = {} }
			c.GetRecipeFaction = function(id)
				if id ~= 3 then c.db.recipeFacts.faction[id] = id == 2 and "Horde" or false end
				return c.db.recipeFacts.faction[id] or false
			end
			c.ResetRecipeItems, c.SourcesChanged = nop, nop
			c.db.devScan = { build = select(2, GetBuildInfo()), items = {}, teaches = {}, spec = { [1] = "Rüstungsschmied" }, locale = "deDE" }
			local ok, err = pcall(function()
				for _, command in ipairs(c.commands) do if command.action == "scan" then command.run("") end end
				while #waits > 0 do table.remove(waits, 1)() end
			end)
			for name, value in pairs(kept) do _G[name] = value end
			assert(ok, err)
			local scan = c.db.devScan
			assert(scan.faction[1] == false and scan.faction[2] == "Horde" and scan.faction[3] == nil and scan.faction[4] == nil, "factions")
			assert(scan.spec[1] == false and scan.spec[2] == "Armorsmith" and scan.spec[3] == nil and scan.spec[4] == nil, "specializations")
			assert(cancelled == 1 and scan.timing.totalSeconds, "the scan did not end")
		end)
	end
	-- Fails if a character's saved variable that is not a table stops the addon at load, before the toolkit's loader can run it on empty copies.
	it("a character save that is not a table loads", function()
		RecipeVacuumDB, RecipeVacuumCharDB = nil, false; loaded = {}
		local c = { InitSettings = function() end, SourcesChanged = function() end, FindsChanged = function() end }
		for _, file in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Core.lua", "Voice.lua", "Sources.lua", "Events.lua", "Finds.lua", "Record.lua" }) do load(file, c) end
		local ok, problem = true, nil
		for _, entry in ipairs(loaded) do if entry[1] == "RecipeVacuum" then ok, problem = pcall(entry[2]) end end
		assert(ok and type(c.options) == "table", tostring(problem))
	end)
end)
