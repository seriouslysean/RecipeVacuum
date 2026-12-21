-- Upgrades an old save (schema 1 or 2) to the current schema and checks nothing recorded by ID is lost; and a schema 20 rank record.
-- RV_OLD_SAVE=<saved file> busted        (defaults to tests/fixtures/schema2.lua; RV_REPO defaults to .)
local repo = os.getenv("RV_REPO") or "."
local saved = os.getenv("RV_OLD_SAVE") or repo .. "/tests/fixtures/schema2.lua"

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

	local db, oldItems, oldLinks, loaded

	-- One load of the addon's files a migration reads, in TOC order, then its saved variables.
	local function Login(waiting)
		local ns = { Perf = function() end, PerfMs = function() end, InitSettings = function() end, StartWorkingLog = function() end }
		for _, f in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Data/Seed.lua", "Core.lua", "Voice.lua", "Sources.lua", "Finds.lua" }) do
			assert(loadfile(repo .. "/" .. f))("RecipeVacuum", ns)
		end
		for _, fn in ipairs(waiting) do fn() end
		return ns
	end

	setup(function()
		function tDeleteItem(t, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end
		loaded = {}
		EventUtil = { ContinueOnAddOnLoaded = function(_, fn) loaded[#loaded + 1] = fn end }
		C_AddOns = { GetAddOnMetadata = function() return "Recipe Vacuum" end }
		GetBuildInfo = function() return "1.60.1", "71037" end
		GetServerTime = function() return 1795470000 end
		C_Map = { GetMapInfo = function(id) return { name = "Map" .. id } end }
		CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end, HookScript = function() end, Hide = function() end } end
		wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
		ChatTypeInfo = { MONSTER_SAY = { r = 1, g = 1, b = 0.62 } }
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
		dofile(repo .. "/Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua")
		dofile(saved)

		-- What the old save holds, read before the migration changes it.
		oldItems, oldLinks = {}, {}
		for key in pairs(RecipeVacuumDB.sources or {}) do
			local itemID = type(key) == "string" and tonumber(key:match("^item:(%d+)$"))
			if itemID then oldItems[itemID] = true end
		end
		for itemID, recipeID in pairs(RecipeVacuumDB.itemRecipe or {}) do oldLinks[itemID] = recipeID end

		db = Login(loaded).db
	end)

	it("schema is current, old tables gone", function()
		assert(db.schema == 30 and db.unsourcedKnown == nil and db.sources == nil and db.found.trainerNames == nil, "schema is current, old tables gone")
	end)

	it("every recipe item recorded by ID is kept", function()
		local itemsKept = next(oldItems) ~= nil
		for itemID in pairs(oldItems) do
			itemsKept = itemsKept and (db.found.items[itemID] or db.shared.items[itemID]) ~= nil
		end
		assert(itemsKept, "every recipe item recorded by ID is kept")
	end)

	-- Links made from names are queued to be made again from the item's tooltip data (schema 6).
	it("old item to recipe links are queued for relinking by ID", function()
		local linksQueued = next(db.itemRecipe) == nil
		for itemID in pairs(oldLinks) do linksQueued = linksQueued and db.pendingItems[itemID] ~= nil end
		assert(linksQueued, "old item to recipe links are queued for relinking by ID")
	end)

	-- Fails if schema 5 keeps an NPC that no saved source names.
	it("an NPC no source names is dropped", function()
		local named, strays = {}, 0
		for _, layer in ipairs({ db.found, db.shared }) do
			for _, bucket in ipairs({ layer.recipes, layer.items }) do
				for _, list in pairs(bucket) do for _, o in ipairs(list) do
					if o.npc then named[o.npc] = true end
					if o.finisher then named[o.finisher] = true end
				end end
			end
		end
		for _, byCap in pairs(db.ranks) do for _, sources in pairs(byCap) do
			for npcID in pairs(sources.npcs) do named[npcID] = true end
			for _, giver in pairs(sources.quests) do named[giver] = true end
		end end
		for id in pairs(db.npcs) do if not named[id] then strays = strays + 1 end end
		assert(strays == 0, "an NPC no source names is dropped")
	end)

	-- Every self-found observation names a known NPC and has its own revision, up to the counter.
	local count, sound = 0, true
	it("observations, each with an NPC and a revision", function()
		local revisions = {}
		for _, bucket in ipairs({ db.found.recipes, db.found.items }) do
			for _, observations in pairs(bucket) do
				for _, observation in ipairs(observations) do
					count = count + 1
					sound = sound and observation.kind ~= nil and db.npcs[observation.npc] ~= nil
						and observation.rev ~= nil and not revisions[observation.rev]
					revisions[observation.rev or 0] = true
				end
			end
		end
		assert(count > 0 and sound, ("%d observations, each with an NPC and a revision"):format(count))
	end)
	it("revision counter covers every observation", function()
		assert(db.exchange.revision == count, "revision counter covers every observation")
	end)

	-- Fails if schema 22 keeps a character mark (a find's by, metBy, a character's fromBefore), or drops or alters a find; or
	-- keeps the map on a peer's trainer or vendor row, or changes another shared row.
	it("a schema 21 save loses its character marks and keeps every find as it was", function()
		local function Finds()
			return { recipes = { [7001] = { { kind = "trainer", npc = 9001, skill = 50, seen = 100, rev = 1 } } },
				items = { [5000] = { { kind = "vendor", npc = 201, price = 500, seen = 200, rev = 2 },
					{ kind = "drop", npc = 77, map = 1429, x = 0.5, y = 0.25, area = 40, count = 3, seen = 300, rev = 3 } } } }
		end
		local found = Finds()
		found.recipes[7001][1].by = { [0] = true }
		found.items[5000][1].by = { [1] = true, [2] = true }
		-- A peer's rows: a trainer's and a vendor's map goes, a quest's and a drop's stays.
		local function Shared(withStray)
			local stray = withStray and 1429 or nil
			return { recipes = { [7003] = { { kind = "trainer", npc = 9003, map = stray, seen = 50, at = { npc = 50, map = withStray and 50 or nil } } } },
				items = { [5001] = { { kind = "vendor", npc = 9004, map = stray, seen = 50, at = { npc = 50, map = withStray and 50 or nil } },
					{ kind = "quest", quest = 9005, map = 1429, seen = 50, at = { quest = 50, map = 50 } },
					{ kind = "drop", npc = 9006, map = 1429, seen = 50, at = { npc = 50, map = 50 } } } } }
		end
		RecipeVacuumDB = { schema = 21, found = found, shared = Shared(true), met = { recipes = { [7002] = 1 }, items = {} },
			metBy = { recipes = { [7002] = { [1] = true } }, items = {} }, exchange = { revision = 3 } }
		RecipeVacuumCharDB = { schema = 21, character = 1, sourceLevel = 1, fromBefore = true }
		wipe(loaded)
		local ns = Login(loaded)
		local function Same(a, b)
			if type(a) ~= "table" or type(b) ~= "table" then return a == b end
			for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
			for key in pairs(b) do if a[key] == nil then return false end end
			return true
		end
		assert(ns.db.metBy == nil and ns.options.fromBefore == nil, "a character mark survived the upgrade")
		assert(Same(ns.db.found, Finds()), "a find was dropped or altered, or kept its character")
		assert(Same(ns.db.shared, Shared(false)), "a peer's trainer or vendor row kept its map, or another shared row changed")
	end)

	-- Fails if migration 24 leaves a place or faction that may be a peer's to be sent as the account's own, or marks one that
	-- is the account's own.
	it("a schema 23 place or faction that may be a peer's is unverified", function()
		RecipeVacuumDB = { schema = 23,
			found = { recipes = {}, items = { [5000] = { { kind = "vendor", npc = 201, seen = 200 }, { kind = "vendor", npc = 202, seen = 200 } } } },
			shared = { recipes = {}, items = { [5000] = { { kind = "vendor", npc = 201, seen = 90 } } } },
			npcs = { [201] = { faction = "Horde", positions = { [1429] = { x = 0.5, y = 0.5, seen = 50 }, [1453] = { x = 0.5, y = 0.5, seen = 200 } } },
				[202] = { faction = "Horde", positions = { [1429] = { x = 0.5, y = 0.5, seen = 200 } } } } }
		RecipeVacuumCharDB = nil
		wipe(loaded)
		local npcs = Login(loaded).db.npcs
		assert(npcs[201].positions[1429].unverified and npcs[201].factionUnverified, "what may be a peer's is not marked")
		assert(not (npcs[201].positions[1453].unverified or npcs[202].positions[1429].unverified or npcs[202].factionUnverified),
			"the account's own is marked")
	end)

	-- Fails if migration 21 stops moving a rank record from a child line at cap 0 to the line and band the seed names for its
	-- spell: Journeyman Mining (2576, Mining 186, band 2) was saved at ranks[2946][0].
	it("a schema 20 rank record on a child line at cap 0 moves to its seeded line and band", function()
		RecipeVacuumDB = { schema = 20, ranks = { [2946] = { [0] = { spell = 2576, npcs = { [5392] = 1 }, items = {}, quests = {} } } } }
		RecipeVacuumCharDB = nil
		wipe(loaded)
		local ranks = Login(loaded).db.ranks
		local moved = ranks[186] and ranks[186][75]
		assert(ranks[2946] == nil and moved and moved.spell == 2576 and moved.npcs[5392] == 1,
			"the record is not at Mining's band 2: " .. tostring(ranks[2946] and "still on 2946" or "missing"))
	end)
end)
