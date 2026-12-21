-- Upgrades a save from beta 9 (schema 26) and from beta 10 (schema 29) and checks that no find is lost or changed; and one
-- from before the oldest read (docs/data.md, "Schema numbers").
-- RV_OLD_SAVE=<a save below schema 26> RV_SAVE=<a save from 26 on> busted
local repo = os.getenv("RV_REPO") or "."
local tooOld = os.getenv("RV_OLD_SAVE") or repo .. "/tests/fixtures/schema2.lua"
local current = os.getenv("RV_SAVE") or repo .. "/tests/fixtures/current.lua"
local VERSION = os.getenv("RV_BUILD") == "release" and "v1.0.0" or "@project-version@"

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

	-- One load of the addon's files a migration reads, in TOC order, then its saved variables.
	local function Login()
		loaded, said = {}, {}
		local ns = { InitSettings = function() end }
		for _, f in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Data/Seed.lua", "Core.lua", "Voice.lua", "Sources.lua", "Finds.lua" }) do
			assert(loadfile(repo .. "/" .. f))("RecipeVacuum", ns)
			if f:find("Work.lua", 1, true) then ns.toolkit.StartLog = function() end end -- it needs the whole client
		end
		for _, fn in ipairs(loaded) do fn() end
		return ns
	end

	setup(function()
		function tDeleteItem(t, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end
		EventUtil = { ContinueOnAddOnLoaded = function(_, fn) loaded[#loaded + 1] = fn end }
		C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Version" and VERSION or "Recipe Vacuum" end }
		GetBuildInfo = function() return "1.60.1", "71037" end
		GetServerTime = function() return 1795470000 end
		C_Map = { GetMapInfo = function(id) return { name = "Map" .. id } end }
		CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end, HookScript = function() end, Hide = function() end } end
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

	-- Fails if an upgrade drops or changes what the player found or was sent, the places and names it is shown with, the ranks,
	-- what was come across, or the collection's ID, revision and cursors, by which friends' clients know it; or says a reset.
	it("a beta 9 and a beta 10 save keep every find", function()
		local KEPT = { "found", "shared", "npcs", "objects", "ranks", "met", "itemRecipe", "recipeItems", "pendingItems", "characters" }
		local wrong = {}
		for _, schema in ipairs({ 26, 29 }) do
			dofile(current)
			local account = RecipeVacuumDB
			account.schema = schema
			if schema == 29 then account.auctioneers = { [8671] = { faction = "Alliance", map = 1455, x = 0.3, y = 0.25, seen = 1795400600 } } end
			local before = Copy(account)
			RecipeVacuumCharDB = { schema = schema, character = 1, sourceLevel = 2, alertLevel = 2 }
			local db = Login().db
			if db.schema ~= 31 or RecipeVacuumDB ~= db then wrong[#wrong + 1] = schema .. ": not upgraded" end
			for _, key in ipairs(KEPT) do
				if before[key] == nil or not Same(db[key], before[key]) then wrong[#wrong + 1] = schema .. ": " .. key end
			end
			for _, key in ipairs({ "id", "revision", "received" }) do -- the kit's share adds keys of its own
				if not Same(db.exchange[key], before.exchange[key]) then wrong[#wrong + 1] = schema .. ": exchange " .. key end
			end
			if schema == 29 and not Same(db.auctioneers, before.auctioneers) then wrong[#wrong + 1] = "29: auctioneers" end
			if next(db.learnedReads) or next(db.trainerSpells) or db.unsourcedKnown then wrong[#wrong + 1] = schema .. ": trainers are not read again" end
			if #said > 0 then wrong[#wrong + 1] = schema .. ": said " .. said[1] end
		end
		assert(#wrong == 0, table.concat(wrong, "; "))
	end)

	-- Fails if a save from before beta 9 is read as if it were of this shape, or started again without a word.
	it("a save from before beta 9 starts again, and says so", function()
		dofile(tooOld)
		RecipeVacuumCharDB = nil
		local db = Login().db
		assert(db.schema == 31 and db.sources == nil and next(db.found.items) == nil and next(db.found.recipes) == nil, "the old save was read")
		assert(#said == 1 and said[1]:find("Your recipe finds have been reset!", 1, true), "said " .. tostring(said[1]))
	end)

	-- Fails if a character last played before beta 9 costs the account its finds.
	it("a character from before beta 9 leaves the account's finds", function()
		dofile(current)
		local found = Copy(RecipeVacuumDB.found)
		RecipeVacuumCharDB = { schema = 23, character = 2, sourceLevel = 1, panelClosed = true }
		local ns = Login()
		assert(Same(ns.db.found, found), "the account's finds changed")
		assert(ns.character.schema == 31 and ns.character.panelClosed == nil and ns.options.sourceLevel == 2, "the old character table was read")
	end)
end)
