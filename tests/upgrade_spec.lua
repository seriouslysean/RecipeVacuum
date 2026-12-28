-- Upgrades a save from beta 9 (schema 26), from beta 10 (schema 29) and from schema 31, and checks that no find of the player's
-- own is lost or changed; and one from before the oldest read (docs/data.md, "Schema").
-- RV_OLD_SAVE=<a save below schema 26> RV_SAVE=<a save from 26 on> busted
local repo = os.getenv("RV_REPO") or "."
local tooOld = os.getenv("RV_OLD_SAVE") or repo .. "/tests/fixtures/schema2.lua"
local current = os.getenv("RV_SAVE") or repo .. "/tests/fixtures/current.lua"
local WORKING = os.getenv("RV_BUILD") ~= "release"
local VERSION = WORKING and "@project-version@" or "v1.0.0"

-- The client's globals must be the real ones: the addon files read them from there, while busted gives
-- each spec function a private environment that would hide them.
local G = getfenv(0)
local function real(fn)
	return function(...) setfenv(fn, G); return fn(...) end
end

describe("upgrade of an old save", function()
	local busted_it, busted_setup = it, setup
	local function it(name, fn) busted_it(name, real(fn)) end
	local function setup(fn) busted_setup(real(fn)) end

	local loaded, said
	local GRIMOIRE, BLUEPRINT = 9214, 273097 -- in Data/Seed.lua: only the blueprint's spell asks for a skill
	local UNSEEDED = 980001 -- a class spell's book the seed does not name, whose wait nothing else ends

	-- One load of the addon's files a migration reads, in TOC order, then its saved variables.
	local function Login()
		loaded, said = {}, {}
		local ns = { InitSettings = function() end }
		for _, f in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Data/Seed.lua", "Core.lua", "Voice.lua", "Sources.lua", "Events.lua", "Finds.lua", WORKING and "Gather.lua" or nil }) do
			assert(loadfile(repo .. "/" .. f))("RecipeVacuum", ns)
			if f:find("Work.lua", 1, true) then ns.toolkit.StartLog = function() end end -- it needs the whole client
		end
		for _, fn in ipairs(loaded) do fn() end
		return ns
	end

	setup(function()
		function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end end
		debugprofilestop = function() return 0 end -- the checkout build times itself
		function tDeleteItem(t, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end
		EventUtil = { ContinueOnAddOnLoaded = function(_, fn) loaded[#loaded + 1] = fn end }
		C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Version" and VERSION or "Recipe Vacuum" end }
		GetBuildInfo = function() return "1.60.1", "71037" end
		GetServerTime = function() return 1795470000 end
		C_Map = { GetMapInfo = function(id) return { name = "Map" .. id } end }
		-- A class spell's book, a book that teaches a craft and, from 990000, items the client does not know; the rest are recipe items.
		Enum = { ItemClass = { Recipe = 9 }, ItemRecipeSubclass = { Book = 0, Tailoring = 2 } }
		C_Item = { GetItemInfoInstant = function(id)
			if id < 990000 then return id, nil, nil, nil, nil, 9, (id == GRIMOIRE or id == BLUEPRINT or id == UNSEEDED) and 0 or 2 end
		end }
		CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end, HookScript = function() end, Hide = function() end } end
		C_Timer = { After = function() end } -- a friend's texts are read on a later frame, which never comes here
		wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
		ChatTypeInfo = { MONSTER_SAY = { r = 1, g = 1, b = 0.62 } }
		-- The real toolkit library, through the real LibStub, prints the addon's chat lines.
		SlashCmdList = {}
		DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }
		function CreateColor(r, g, b) return { r = r, g = g, b = b } end
		RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.49, b = 0.04 } }
		IsLoggedIn = function() return false end
		dofile(repo .. "/Libs/LibStub/LibStub.lua")
		GetLocale = GetLocale or function() return "enUS" end -- the client's language
		geterrorhandler = geterrorhandler or function() return error end
		dofile(repo .. "/Libs/AceLocale-3.0/AceLocale-3.0.lua")
		assert(loadfile(repo .. "/Locales/enUS.lua"))("RecipeVacuum", {})
		dofile(repo .. "/Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua")
	end)

	local function Same(a, b)
		if type(a) ~= "table" or type(b) ~= "table" then return a == b end
		for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
		for key in pairs(b) do if a[key] == nil then return false end end
		return true
	end
	local function Copy(value)
		if type(value) ~= "table" then return value end
		local copy = {}
		for key, item in pairs(value) do copy[key] = Copy(item) end
		return copy
	end

	-- The current save as the given schema held it: friends' finds beside the player's own, what they told of NPCs and an object,
	-- each player's report, and the exchange of that toolkit.
	local function Older(schema)
		dofile(current)
		local account = RecipeVacuumDB
		account.schema = schema
		local told = { x = 0.6, y = 0.4, seen = 1795400400, unverified = true }
		account.shared = { recipes = {}, items = { [5005] = { { kind = "vendor", npc = 90204, price = 900, seen = 1795400400, build = 71139,
			at = { price = 1795400400 }, reports = { peerA = { friend = true, seen = 1795400400, price = 900 } } } } } }
		account.npcs[90204] = { faction = "Horde", factionUnverified = true, factionSeen = 1795400400, positions = { [1453] = told } }
		account.npcs[90205] = { name = "Looked Up", locale = "enUS", positions = { [1453] = told } }
		account.objects[90206] = { positions = { [1453] = told } }
		account.found.items[90207] = { { kind = "quest", quest = 77, finisher = 90207, seen = 1, rev = 9000 } }
		account.found.items[90208] = { { kind = "drop", object = 90208, seen = 1, rev = 9001 } }
		account.npcs[90207] = { faction = "Horde", factionUnverified = true, factionSeen = 5, positions = { [1453] = told, [1429] = { x = 0.1, y = 0.2, seen = 5 } } }
		account.objects[90208] = { positions = {} }
		account.npcs[90209], account.ranks[185][75] = { positions = {} }, { npcs = { [90209] = 6 }, items = {}, quests = {} }
		account.found.items[90207][1].at, account.found.items[90207][1].reports = { finisher = 1 }, {}
		account.found.recipes[90210] = { { kind = "trainer", npc = 200, skill = 75, cost = 90, build = 71139, version = "v1", interface = 16001, finderClass = 1,
			finderRace = 7, finderLevel = 20, finderSkills = "164:210", seen = 2, rev = 9002 } }
		account.found.items[90211] = { { kind = "vendor", npc = 90212, price = 45, limited = true, missed = 7, spellID = 3, seen = 3, rev = 9003 } }
		account.npcs[90212] = { positions = {}, reads = { [1] = { seen = 4, build = 71139, version = "v1" } } }
		-- A vendor only a friend told of, whose window the player read whole.
		account.npcs[90213] = { faction = "Horde", factionUnverified = true, positions = { [1453] = told }, reads = { [1] = { seen = 8 } } }
		account.ranks[185][150] = { npcs = { [205] = 5 }, items = {}, quests = {}, spell = 3413, skill = 125, level = 20 }
		account.exchange = { id = "1795400000-12345", revision = 9001, received = { peerA = 12 }, reread = 1 }
		if schema < 31 then
			for _, key in ipairs({ "sourceLevel", "selfFound", "alertLevel", "openMap" }) do account[key] = nil end
			account.newCharacter = { sourceLevel = 1, selfFound = true, alertLevel = 2 }
		end
		if schema < 30 then
			account.trainerSpells, account.learnedReads = { ["Test Service"] = 3273 }, { [200] = true }
			account.unsourcedKnown = { [1] = { [3299] = true } }
		end
		account.auctioneers = schema > 26 and { [8671] = { faction = "Alliance", map = 1455, x = 0.3, y = 0.25, seen = 1795400600 } } or nil
		return account
	end

	-- The player's own finds in the order they were numbered, without the numbers, which a new exchange gives anew.
	local function Numbered(found)
		local list = {}
		for bucket, ids in pairs(found) do
			for id, observations in pairs(ids) do
				for _, observation in ipairs(observations) do
					list[#list + 1] = { bucket = bucket, id = id, find = Copy(observation), rev = observation.rev }
				end
			end
		end
		table.sort(list, function(one, two) return one.rev < two.rev end)
		for _, entry in ipairs(list) do entry.rev, entry.find.rev = nil, nil end -- a sorted list says their order
		return list
	end

	-- What the finds held for building the addon alone, by find, taken off them.
	local GATHERED = { "price", "cost", "count", "choice", "missed", "finderClass", "finderRace", "finderLevel", "finderSkills",
		"build", "interface", "version" }
	local function TakeOff(found)
		local taken = {}
		for bucket, ids in pairs(found) do
			for id, observations in pairs(ids) do
				for index, observation in ipairs(observations) do
					local record = {}
					for _, field in ipairs(GATHERED) do record[field], observation[field] = observation[field], nil end
					observation.spellID, observation.giverItem = nil, nil
					if next(record) then taken[bucket .. id .. " " .. index] = record end
				end
			end
		end
		return taken
	end

	-- Fails if an upgrade from any shape a player has drops or changes what the player found, the places and names of it, the
	-- ranks, what was come across or an option; loses in a working build what a find held for building the addon, or keeps it in a
	-- player's; keeps a friend's find, or anything only friends told; leaves the old exchange,
	-- by which no one is heard any more; or says a reset.
	it("a save from beta 9, beta 10 or the last working build keeps every own find and nothing of friends'", function()
		local KEPT = { "ranks", "met", "itemRecipe", "recipeItems", "pendingItems", "characters" }
		local wrong = {}
		for _, schema in ipairs({ 26, 29, 31 }) do
			local account = Older(schema)
			local before = Copy(account)
			local function Wrong(what) wrong[#wrong + 1] = schema .. ": " .. what end
			RecipeVacuumCharDB = { schema = schema, character = 1, sourceLevel = 2, alertLevel = 2, panelClosed = true }
			local ns = Login()
			local db = ns.db
			if db.schema ~= 34 or RecipeVacuumDB ~= db then Wrong("not upgraded") end
			for _, key in ipairs(KEPT) do
				if before[key] == nil or not Same(db[key], before[key]) then Wrong(key) end
			end
			before.found.items[90207][1].at, before.found.items[90207][1].reports = nil, nil
			local taken, reads = TakeOff(before.found), before.npcs[90212].reads
			for _, npc in pairs(before.npcs) do npc.reads = nil end
			local own = Numbered(before.found)
			if not Same(Numbered(db.found), own) then Wrong("found") end
			if WORKING then
				local gathered = {}
				for bucket, ids in pairs(db.found) do
					for id, observations in pairs(ids) do
						for index, observation in ipairs(observations) do
							local record = ns.GetGathered(observation, id)
							if next(record) then gathered[bucket .. id .. " " .. index] = record end
						end
					end
				end
				if not Same(gathered, taken) then Wrong("what was gathered") end
				if not Same(db.devFinds.reads[90212], reads) or not db.devFinds.reads[90213] then Wrong("a vendor's reads") end
				if (db.devFinds.base or {}).recipes or not Same(db.devFinds.required[90210], { skill = 75 })
					or not Same(db.devFinds.required[3413], { skill = 125, level = 20 }) then Wrong("what a trainer asks") end
			elseif db.devFinds then Wrong("a player's build gathers") end
			for id, npc in pairs(before.npcs) do
				if id < 90000 and not Same(db.npcs[id], npc) then Wrong("npc " .. id) end
			end
			if not Same(db.npcs[90207], { positions = { [1429] = { x = 0.1, y = 0.2, seen = 5 } } }) then Wrong("an own find's NPC") end
			if not Same(db.npcs[90205], { name = "Looked Up", locale = "enUS", positions = {} }) then Wrong("a name read here") end
			if not db.objects[90208] then Wrong("an own find's object") end
			if not db.npcs[90209] then Wrong("a rank's trainer") end
			if db.npcs[90212].reads then Wrong("a vendor's reads are still on it") end
			if db.npcs[90204] or db.npcs[90213] or db.objects[90206] then Wrong("what only friends told is kept") end
			if next(db.shared.items) or next(db.shared.recipes) then Wrong("a friend's find is kept") end
			local exchange = db.exchange
			if exchange.format ~= "3h" or exchange.received or exchange.last ~= #own or next(exchange.players) then Wrong("the old exchange is kept") end
			if schema > 26 and not Same(db.auctioneers, before.auctioneers) then Wrong("auctioneers") end
			if schema < 30 and (next(db.learnedReads) or next(db.trainerSpells) or db.unsourcedKnown) then Wrong("trainers are not read again") end
			if db.sourceLevel ~= 2 or db.alertLevel ~= 2 or ns.character.panelClosed ~= true then Wrong("options") end
			if #said > 0 then Wrong("said " .. said[1]) end
		end
		assert(#wrong == 0, table.concat(wrong, "; "))
	end)

	-- Fails if a class spell's book stays among the finds, or a craft's book or an item this client does not know is lost with it.
	it("class spell books leave a save, and nothing else does", function()
		dofile(current)
		RecipeVacuumCharDB = nil
		local db = RecipeVacuumDB
		db.schema = 32
		local before = Copy(db.found)
		for rev, itemID in ipairs({ GRIMOIRE, UNSEEDED, BLUEPRINT, 990001 }) do
			db.found.items[itemID] = { { kind = "vendor", npc = 201, seen = 3, rev = 9000 + rev } }
			if itemID ~= GRIMOIRE and itemID ~= UNSEEDED then before.items[itemID] = Copy(db.found.items[itemID]) end
			db.met.items[itemID], db.pendingItems[itemID] = 2, {}
		end
		local after = Login().db
		assert(after.schema == 34 and Same(after.found, before), "the finds are not the ones to keep")
		for _, book in ipairs({ GRIMOIRE, UNSEEDED }) do assert(not after.met.items[book] and not after.pendingItems[book], "a class spell's book still waits") end
		assert(after.met.items[BLUEPRINT] and after.met.items[990001] and after.pendingItems[990001], "a recipe item was lost")
	end)

	-- Fails if a find at a vendor a player placed or that vendor's spot stays in a save, or if another vendor of the same item, or a
	-- drop of a creature an item summons, goes with it.
	it("a vendor a player placed leaves a save, and nothing else does", function()
		dofile(current)
		RecipeVacuumCharDB = nil
		local BOT, SUMMONED = 254695, 204070 -- in Data/Seed.lua, "placed"
		local db = RecipeVacuumDB
		db.schema = 33
		local vendor, drop = { kind = "vendor", npc = 201, seen = 3, rev = 9001 }, { kind = "drop", npc = SUMMONED, seen = 3, rev = 9002 }
		db.found.items[21219], db.found.items[21220] = nil, { vendor, drop }
		db.npcs[SUMMONED] = { name = "Soboz", positions = {} }
		local found, npcs = Copy(db.found), Copy(db.npcs)
		db.found.items[21219] = { { kind = "vendor", npc = BOT, seen = 3, rev = 9003 } }
		table.insert(db.found.items[21220], 1, { kind = "vendor", npc = BOT, seen = 3, rev = 9004 })
		db.npcs[BOT] = { name = "Repair Bot", positions = { [1434] = { x = 0.3, y = 0.7, seen = 3 } } }
		local after = Login().db
		assert(after.schema == 34 and Same(after.found, found), "the finds are not the ones to keep")
		assert(Same(after.npcs, npcs), "the placed vendor's spot is kept, or another's is lost")
	end)

	-- Fails if a save a schema 32 test build took `limited` off does not get it back, or loses what else is gathered.
	if WORKING then
		it("limited stock comes back to the finds of a test build's save", function()
			dofile(current)
			RecipeVacuumCharDB = nil
			local db = RecipeVacuumDB
			db.schema = 32
			db.found.items[90211] = { { kind = "vendor", npc = 90212, seen = 3, rev = 9003 } }
			db.devFinds = { sources = { ["vendor npc 90212"] = { [90211] = { limited = true, price = 45 } } } }
			local ns = Login()
			local record = ns.db.devFinds.sources["vendor npc 90212"][90211]
			assert(ns.db.found.items[90211][1].limited == true and record.limited == nil and record.price == 45, "limited is not on the find")
		end)
	end

	-- Fails if a save from before beta 9 is read as if it were of this shape, or started again without a word.
	it("a save from before beta 9 starts again, and says so", function()
		dofile(tooOld)
		RecipeVacuumCharDB = nil
		local db = Login().db
		assert(db.schema == 34 and db.sources == nil and next(db.found.items) == nil and next(db.found.recipes) == nil, "the old save was read")
		assert(#said == 1 and said[1]:find("Your recipe finds have been reset!", 1, true), "said " .. tostring(said[1]))
	end)

	-- Fails if a character last played before beta 9 costs the account its finds.
	it("a character from before beta 9 leaves the account's finds", function()
		dofile(current)
		local found = Copy(RecipeVacuumDB.found)
		RecipeVacuumCharDB = { schema = 23, character = 2, sourceLevel = 1, panelClosed = true }
		local ns = Login()
		assert(Same(ns.db.found, found), "the account's finds changed")
		assert(ns.character.schema == 34 and ns.character.panelClosed == nil and ns.options.sourceLevel == 2, "the old character table was read")
	end)
end)
