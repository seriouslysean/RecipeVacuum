-- A made-up saved file at the current schema (tests/simulate_spec.lua; tests/upgrade_spec.lua makes the older shapes from it).
-- Every name and ID is invented; it holds one source of each recorded kind, a friend's texts, a rank and the dev fields a
-- working build leaves behind.
RecipeVacuumDB = {
	schema = 32, characters = 1, sourceLevel = 2, selfFound = true, alertLevel = 2,
	met = { recipes = { [3276] = 2 }, items = { [5002] = 3 } },
	found = {
		recipes = {
			[3273] = { { kind = "trainer", npc = 200, skill = 1, cost = 100, faction = "Alliance", seen = 1795400000, build = 71139, rev = 1 } },
		},
		items = {
			[5000] = { { kind = "vendor", npc = 201, price = 500, limited = false, faction = "Alliance", seen = 1795400100, build = 71139, rev = 2 } },
			[5003] = { { kind = "quest", quest = 1199, npc = 202, finisher = 202, choice = true, seen = 1795400200, build = 71139, rev = 3 } },
			[5004] = { { kind = "drop", npc = 203, map = 1429, area = 41, x = 0.5, y = 0.5, count = 2, seen = 1795400300, build = 71139, rev = 4 } },
		},
	},
	npcs = {
		[200] = { name = "Test Trainer", faction = "Alliance", positions = { [1429] = { x = 0.4, y = 0.6, seen = 1795400000 } } },
		[201] = { name = "Test Vendor", faction = "Alliance", positions = { [1429] = { x = 0.5, y = 0.5, seen = 1795400100 } } },
		[202] = { name = "Test Giver", faction = "Alliance", positions = { [1429] = { x = 0.3, y = 0.3, seen = 1795400200 } } },
		[203] = { name = "Test Creature", positions = { [1429] = { x = 0.5, y = 0.5, seen = 1795400300 } } },
		[205] = { name = "Rank Trainer", positions = { [1429] = { x = 0.45, y = 0.55, seen = 1795400500 } } },
	},
	objects = {},
	ranks = { [185] = { [0] = { npcs = { [205] = 1795400500 }, items = {}, quests = {}, spell = 2550 } } },
	trainerSpells = { ["Test Service"] = { [1] = 3273 } }, learnedReads = { [200] = true }, auctioneers = {},
	itemRecipe = {}, recipeItems = {}, pendingItems = {},
	-- The friend's vendor 204 sells item 5005 on map 1453.
	exchange = { format = "3h", id = "tsxyo01a2b", last = 4,
		players = { tsxyo09z8y = { last = 1795400400, heard = 1795400400, size = 18, "v5o.14d.cvqg.a:3v1" } } },
	devLog = { "2026-11-25 12:00:00 session: test" }, devLogRun = 1, watch = true,
}
