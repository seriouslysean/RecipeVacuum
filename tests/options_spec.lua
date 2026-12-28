-- Options save on the account, or on a character that keeps its own; the panel's open state and the list's filters stay on the character (docs/data.md, "Layers").
local repo = os.getenv("RV_REPO") or "."
local VERSION = os.getenv("RV_BUILD") == "release" and "v1.0.0" or "@project-version@"

local G = getfenv(0)
local function real(fn)
	return function(...) setfenv(fn, G); return fn(...) end
end

describe("options on the account", function()
	local busted_it, busted_setup = it, setup
	local function it(name, fn) busted_it(name, real(fn)) end
	local function setup(fn) busted_setup(real(fn)) end

	local loaded
	local said = {} -- the chat lines
	local ClientG = getfenv(assert(loadstring("")))

	-- One login: the game hands the addon the saved tables it has, nil for a character it has none for.
	local function login(account, character)
		loaded = {}
		-- The saved variables belong in the client's own global table, where the addon and the toolkit read them.
		ClientG.RecipeVacuumDB, ClientG.RecipeVacuumCharDB = account, character
		local ns = {}
		for _, f in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Data/Seed.lua", "Core.lua", "Voice.lua", "Sources.lua", "Events.lua", "Finds.lua", "Settings.lua" }) do
			assert(loadfile(repo .. "/" .. f))("RecipeVacuum", ns)
			if f:find("Work.lua", 1, true) then ns.toolkit.StartLog = function() end end -- it needs the whole client
		end
		-- The options page itself needs the client's Settings; the source rows, which set the level a load ends on, do not.
		ns.InitSettings = ns.LevelRow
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
		CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end, HookScript = function() end, Hide = function() end } end
		wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
		ChatTypeInfo = { MONSTER_SAY = { r = 1, g = 1, b = 0.62 } }
		SlashCmdList = {}
		DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }
		function CreateColor(r, g, b) return { r = r, g = g, b = b } end
		RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.49, b = 0.04 } }
		IsLoggedIn = function() return false end
		dofile(repo .. "/Libs/LibStub/LibStub.lua")
		GetLocale = GetLocale or function() return "enUS" end
		geterrorhandler = geterrorhandler or function() return error end
		dofile(repo .. "/Libs/AceLocale-3.0/AceLocale-3.0.lua")
		assert(loadfile(repo .. "/Locales/enUS.lua"))("RecipeVacuum", {})
		dofile(repo .. "/Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua")
	end)

	-- Fails if a new install does not start on Friends with alerts at Sources, or is told that its finds were reset.
	it("a new install starts on Friends with alerts at Sources", function()
		said = {}
		local ns = login(nil, nil)
		assert(ns.options.sourceLevel == ns.LEVEL.FRIENDS and ns.options.alertLevel == ns.ALERT.SOURCES,
			("level %s, alerts %s"):format(tostring(ns.options.sourceLevel), tostring(ns.options.alertLevel)))
		assert(ns.db.schema == 34 and ns.character.schema == 34 and #said == 0, "said " .. tostring(said[1]))
	end)

	-- Fails if an answer is lost or changed on its way up, one is left on the character, or a level from before schema 29 is
	-- taken.
	it("schema 31 gives the account the answers of the character that logs in", function()
		local wrong = {}
		for _, case in ipairs({
			{ name = "beta 10, every answer its own", schema = 29,
				saved = { sourceLevel = 1, selfFound = false, alertLevel = 3, openMap = false }, want = { 1, false, 3, false } },
			{ name = "beta 9, at Self Found", schema = 26,
				saved = { sourceLevel = 1, selfFound = true, alertLevel = 0, openMap = true, levelPicked = true }, want = { 2, true, 0, true } },
			{ name = "stamped 28", schema = 28, saved = { sourceLevel = 1, alertLevel = 1 }, want = { 2, nil, 1, nil } },
			{ name = "from before the alert levels", schema = 29, saved = { sourceLevel = 1 }, want = { 1, nil, 2, nil } },
		}) do
			local character = { schema = case.schema, character = 1, panelClosed = true, listFilters = { drop = false } }
			for key, value in pairs(case.saved) do character[key] = value end
			local ns = login({ schema = case.schema, characters = 1, newCharacter = { sourceLevel = 2, alertLevel = 1 } }, character)
			for index, key in ipairs({ "sourceLevel", "selfFound", "alertLevel", "openMap" }) do
				if ns.options[key] ~= case.want[index] or ns.db[key] ~= case.want[index] then
					wrong[#wrong + 1] = ("%s: %s is %s"):format(case.name, key, tostring(ns.options[key]))
				end
				if ns.character[key] ~= nil then wrong[#wrong + 1] = case.name .. ": the character keeps " .. key end
			end
			if ns.db.newCharacter or ns.character.levelPicked ~= nil then wrong[#wrong + 1] = case.name .. ": an old key stays" end
			if not (ns.character.panelClosed and ns.character.listFilters.drop == false and ns.character.character == 1) then
				wrong[#wrong + 1] = case.name .. ": the character's own state is lost"
			end
		end
		assert(#wrong == 0, table.concat(wrong, "; "))
	end)

	-- Fails if a later character's old answers replace the account's, or stay in its table.
	it("a character that logs in later takes the account's answers", function()
		login({ schema = 29 }, { schema = 29, character = 1, sourceLevel = 1, alertLevel = 0 })
		local later = login(ClientG.RecipeVacuumDB, { schema = 29, character = 2, sourceLevel = 2, alertLevel = 3, panelClosed = true })
		assert(later.options.sourceLevel == 1 and later.options.alertLevel == 0, "the later character's answers replaced the account's")
		assert(later.character.sourceLevel == nil and later.character.alertLevel == nil and later.character.panelClosed, "its own table is wrong")
	end)

	-- Fails if a new character that is the first to log in on an old account does not start from what the account gave new
	-- characters, or is told that its finds were reset.
	it("a new character on an old account starts from the account's start options", function()
		said = {}
		local ns = login({ schema = 26, newCharacter = { sourceLevel = 1, selfFound = false, alertLevel = 0 } }, nil)
		assert(ns.options.sourceLevel == 2 and ns.options.selfFound == false and ns.options.alertLevel == 0,
			"started from " .. tostring(ns.options.sourceLevel) .. ", " .. tostring(ns.options.alertLevel))
		local bare = login({ schema = 29 }, nil)
		assert(bare.options.sourceLevel == 2 and bare.options.alertLevel == 1, "with no start options, not the defaults")
		assert(#said == 0, "said " .. tostring(said[1]))
	end)

	-- Fails if a save fault is not said for its cause: one that cannot be read, or from before the oldest read, once at the
	-- login that starts it again, and not for a character's own table, which holds no finds; one from a newer version at each login while it is there, and left as it is.
	it("a save fault says its own line, as often as its cause holds", function()
		local function Heard(report)
			local count = 0
			for _, text in ipairs(said) do if text:find(report, 1, true) then count = count + 1 end end
			return count
		end
		local fresh, newer = "Malfunction detected! Memory banks unreadable! Your recipe finds have been reset!",
			"Mismatch detected! Memory banks tuned to a newer model! Upgrade to resume storing finds!"
		local wrong = {}
		for _, case in ipairs({
			{ name = "a save that is not a table", account = "damaged", line = fresh, other = newer, times = 1 },
			{ name = "a save from before beta 9", account = { schema = 25 }, line = fresh, other = newer, times = 1 },
			{ name = "a character that is not a table", character = "damaged", line = fresh, other = newer, times = 0 },
			{ name = "a save from a newer version", account = { schema = 99 }, line = newer, other = fresh, times = 2 },
		}) do
			said = {}
			local ns = login(case.account, case.character)
			if ns.options.sourceLevel ~= 2 or ns.options.alertLevel ~= 1 then wrong[#wrong + 1] = case.name .. ": not on the defaults" end
			login(ClientG.RecipeVacuumDB, ClientG.RecipeVacuumCharDB) -- the next login, on what the first left
			if Heard(case.line) ~= case.times or Heard(case.other) ~= 0 then
				wrong[#wrong + 1] = ("%s: said %d times, the other line %d"):format(case.name, Heard(case.line), Heard(case.other))
			end
			if case.times == 2 and ClientG.RecipeVacuumDB ~= case.account then wrong[#wrong + 1] = case.name .. ": replaced" end
		end
		assert(#wrong == 0, table.concat(wrong, "; "))
	end)

	-- Fails if a log does not say the choices a report needs, or the line raises.
	it("the log's state line says the level, the alerts and the filters turned off", function()
		local ns = login(nil, nil)
		ns.LIST_FILTERS = { { key = "drop" }, { key = "quest" } }
		ns.ListFilter = function(key) return key == "drop" end
		ns.options.sourceLevel, ns.options.alertLevel = ns.LEVEL.SELF, ns.ALERT.OFF
		local facts, pairsList = {}, { ns.module.state() }
		for index = 1, #pairsList, 2 do facts[pairsList[index]] = pairsList[index + 1] end
		assert(facts.level == ns.LEVEL.SELF and facts.alerts == ns.ALERT.OFF and facts.filters_off == "quest",
			("level %s, alerts %s, filters %s"):format(tostring(facts.level), tostring(facts.alerts), tostring(facts.filters_off)))
	end)

	-- Fails if Chat Alerts, which friends' finds use too, is greyed while Track Personal Finds is off.
	it("Chat Alerts does not wait on Track Personal Finds", function()
		local ns = login(nil, nil)
		local alerts
		local page = setmetatable({ RegisterModule = function() return {} end, RegisterCommands = function() end, FinishModule = function() end,
			BuildOptions = function(_, _, _, sections)
				for _, section in ipairs(sections) do for _, row in ipairs(section.rows) do if row.key == "alertLevel" then alerts = row end end end
			end }, { __index = ns.toolkit })
		ns.toolkit, ns.InitSettings = page, nil
		assert(loadfile(repo .. "/Settings.lua"))("RecipeVacuum", ns)
		ns.InitSettings()
		assert(alerts and alerts.under == nil, "Chat Alerts sits under " .. tostring(alerts and alerts.under))
	end)

	-- Fails if an option set on one character is not there on the next, or the panel's state crosses to it.
	it("characters share the options and keep their own panel", function()
		local first = login(nil, nil)
		first.options.sourceLevel = 1 -- the options page's choice
		first.character.panelClosed = true -- the panel's close button
		first.character.listFilters = { drop = false }
		local account, firstSaved = ClientG.RecipeVacuumDB, ClientG.RecipeVacuumCharDB
		local second = login(account, nil)
		assert(second.options.sourceLevel == 1, "the second character does not have the account's choice")
		assert(second.character.panelClosed == nil and second.character.listFilters == nil, "a new character's panel starts closed or filtered")
		local again = login(ClientG.RecipeVacuumDB, firstSaved)
		assert(again.character.panelClosed == true and again.character.listFilters.drop == false, "the first character's panel changed")
	end)

	-- Fails if a character that keeps its own options reads or changes the account's, another character gets them, or finds
	-- leave the account with them.
	it("a character can keep its own options, and the account's stay", function()
		local account = login(nil, nil).db
		account.sourceLevel, account.alertLevel, account.selfFound, account.openMap = 2, 1, true, true
		local own = { schema = account.schema, characterSettings = true, settings = { sourceLevel = 1, alertLevel = 0, selfFound = false, openMap = false } }
		local ns = login(account, own)
		local options = ns.options
		assert(options.sourceLevel == 1 and options.alertLevel == 0 and options.selfFound == false and options.openMap == false,
			"the character does not have its own options")
		assert(not ns.toolkit.TakesFriends(options), "friends' finds show for a character on its own finds")
		options.alertLevel = 3
		assert(own.settings.alertLevel == 3 and account.alertLevel == 1, "the character's change went to the account")
		assert(ns.db == account and ns.db.found and not own.found, "finds are not on the account")
		local other = login(account, nil)
		assert(other.options.sourceLevel == 2 and other.options.alertLevel == 1 and other.options.selfFound == true, "another character has them")
		own.characterSettings = false
		assert(login(account, own).options.alertLevel == 1 and own.settings.alertLevel == 3, "off, not the account's, or the character's are gone")
	end)
end)
