-- Options save per character and each character's first load starts from the account's options (docs/data.md, "Layers").
local repo = os.getenv("RV_REPO") or "."

local G = getfenv(0)
local function real(fn)
	return function(...) setfenv(fn, G); return fn(...) end
end

describe("options per character", function()
	local busted_it, busted_setup = it, setup
	local function it(name, fn) busted_it(name, real(fn)) end
	local function setup(fn) busted_setup(real(fn)) end

	local loaded
	local ClientG = getfenv(assert(loadstring("")))

	-- One login: the game hands the addon the saved tables it has, nil for a character it has none for.
	local function login(account, character)
		loaded = {}
		-- The saved variables belong in the client's own global table, where the addon and the kit read them.
		ClientG.RecipeVacuumDB, ClientG.RecipeVacuumCharDB = account, character
		local ns = { Perf = function() end, PerfMs = function() end,
			StartWorkingLog = function() end }
		for _, f in ipairs({ "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua", "Data/Seed.lua", "Core.lua", "Voice.lua", "Sources.lua", "Finds.lua", "Settings.lua" }) do
			assert(loadfile(repo .. "/" .. f))("RecipeVacuum", ns)
		end
		-- The options page itself needs the client's Settings; the source rows, which set the level a load ends on, do not.
		ns.InitSettings = ns.LevelRows
		for _, fn in ipairs(loaded) do fn() end
		return ns
	end

	setup(function()
		function tDeleteItem(t, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end
		EventUtil = { ContinueOnAddOnLoaded = function(_, fn) loaded[#loaded + 1] = fn end }
		C_AddOns = { GetAddOnMetadata = function() return "Recipe Vacuum" end }
		GetBuildInfo = function() return "1.60.1", "71037" end
		GetServerTime = function() return 1795470000 end
		C_Map = { GetMapInfo = function(id) return { name = "Map" .. id } end }
		CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end, HookScript = function() end, Hide = function() end } end
		wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
		ChatTypeInfo = { MONSTER_SAY = { r = 1, g = 1, b = 0.62 } }
		SlashCmdList = {}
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

	-- The options an account saved before schema 15; the player had picked Public and turned alerts off.
	local function oldAccount()
		return { schema = 14, sourceLevel = 3, shareFinds = false, selfFound = true, announceNewFinds = false,
			met = { recipes = { [101] = 3 }, items = {} } }
	end

	it("a first load copies the account's options and takes them off the account", function()
		local account = oldAccount()
		local ns = login(account, nil)
		assert(ns.options.sourceLevel == 2, "Public is not offered: it loads as Friends")
		assert(ns.toolkit:SharesFinds(ns.module) == false and account.shareFinds == false, "the account's sharing choice holds, for the account")
		assert(ns.options.alertLevel == ns.ALERT.OFF, "the account's alerts turned off are copied as None")
		assert(account.sourceLevel == nil, "the account no longer holds the option")
		assert(account.met.recipes[101] == 3, "a recipe met at Public stays saved")
	end)

	-- Fails if a new install takes in other players' finds before its player chose, or asks a player who already had options.
	it("a new install waits on Self Found until its player chooses, and a player with options is not asked", function()
		local fresh = login(nil, nil)
		assert(fresh.options.levelPicked == false and fresh.options.sourceLevel == 1, "a new install waits on Self Found")
		assert(fresh.toolkit:SharesFinds(fresh.module) == true, "its own finds are sent from the start")
		local kept = login(RecipeVacuumDB, { schema = 15, sourceLevel = 2 })
		assert(kept.options.levelPicked == true and kept.options.sourceLevel == 2, "a character with options is not asked")
		assert(login(oldAccount(), nil).options.levelPicked == true, "an account with options to start from is not asked")
	end)

	-- Fails if a character saved on Solo Self Found, which is not offered, loads on it, or an account from before the marks
	-- stops at a step that wrote them.
	it("a character saved on Solo Self Found loads on Self Found", function()
		local account = { schema = 16, found = { recipes = { [101] = { { kind = "vendor", npc = 5 } } }, items = {} },
			met = { recipes = { [202] = 1 }, items = {} } }
		local old = login(account, { schema = 16, sourceLevel = 0 })
		assert(old.options.sourceLevel == 1, "Solo Self Found is not offered, so a character saved on it is on Self Found")
		assert(old.db.schema == 25 and old.db.metBy == nil and account.found.recipes[101][1].by == nil,
			"the steps that wrote the marks stopped the upgrade, or a mark survived it")
	end)

	-- Fails if a character whose table is behind an account already upgraded keeps fromBefore on its own later login.
	it("a character table behind the account loses fromBefore on its own login", function()
		local account = { schema = 22, found = { recipes = { [101] = { { kind = "vendor", npc = 5 } } }, items = {} } }
		local later = login(account, { schema = 21, character = 2, sourceLevel = 1, fromBefore = true })
		assert(later.options.fromBefore == nil and later.options.schema == 25, "the character kept fromBefore")
		assert(account.found.recipes[101][1].npc == 5, "the account's finds changed on a character's login")
	end)

	-- Fails if a character with Show Chat Alerts off has alerts after the fold into Chat Alerts, or one with them on loses its level.
	it("a character's Show Chat Alerts folds into Chat Alerts", function()
		local account = { schema = 22, newCharacter = { announceNewFinds = false } }
		local wrong = {}
		for _, case in ipairs({
			{ name = "off", saved = { announceNewFinds = false, alertLevel = 3 }, level = 0 },
			{ name = "on, at Everything", saved = { announceNewFinds = true, alertLevel = 3 }, level = 3 },
		}) do
			local saved = { schema = 22, character = 1, sourceLevel = 2, levelPicked = true }
			for key, value in pairs(case.saved) do saved[key] = value end
			local options = login(account, saved).options
			if options.alertLevel ~= case.level or options.announceNewFinds ~= nil then wrong[#wrong + 1] = case.name end
		end
		assert(#wrong == 0, "folded wrong " .. table.concat(wrong, "; "))
		assert(account.newCharacter.alertLevel == 0 and account.newCharacter.announceNewFinds == nil, "the account's start value did not fold")
	end)

	-- Fails if a character save the kit set aside, which loads as a first run, is not one: it would skip the account's start
	-- options, and on a new install the first choice.
	it("a character save that is not a table starts as a new character", function()
		ClientG.DEFAULT_CHAT_FRAME = { AddMessage = function() end } -- the kit says the repair
		local wrong = {}
		for _, case in ipairs({
			{ name = "on an account with start options", account = { schema = 22, newCharacter = { sourceLevel = 2, alertLevel = 0 } },
				check = function(options) return options.alertLevel == 0 and options.levelPicked == true end },
			{ name = "on a new install", account = nil,
				check = function(options) return options.levelPicked == false and options.sourceLevel == 1 end },
		}) do
			local ns = login(case.account, "damaged")
			if not case.check(ns.options) then wrong[#wrong + 1] = case.name end
		end
		ClientG.DEFAULT_CHAT_FRAME = nil
		assert(#wrong == 0, "not a first load " .. table.concat(wrong, "; "))
	end)

	-- Fails if a save fault is not said for its cause: a save that is not a table, once at the login that backs it up; a
	-- save from a newer version, at each login while it is there.
	it("a save fault says its own line, as often as its cause holds", function()
		local said = {}
		ClientG.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }
		local function Heard(report)
			local count = 0
			for _, text in ipairs(said) do if text:find(report, 1, true) then count = count + 1 end end
			return count
		end
		local jammed, newer = "Malfunction detected! Saved entries unreadable! Backed up and starting over!",
			"Mismatch detected! Saved entries are calibrated for the latest Recipe Vacuum! Upgrade required!"
		local wrong = {}
		for _, case in ipairs({
			{ name = "a save that is not a table", account = function() return "damaged" end, line = jammed, other = newer, times = 1 },
			{ name = "a save from a newer version", account = function() return { schema = 99 } end, line = newer, other = jammed, times = 2 },
		}) do
			said = {}
			local account = case.account()
			login(account, nil)
			login(ClientG.RecipeVacuumDB, ClientG.RecipeVacuumCharDB) -- the next login, on what the first left
			if Heard(case.line) ~= case.times or Heard(case.other) ~= 0 then
				wrong[#wrong + 1] = ("%s: said %d times, the other line %d"):format(case.name, Heard(case.line), Heard(case.other))
			end
		end
		ClientG.DEFAULT_CHAT_FRAME = nil
		assert(#wrong == 0, table.concat(wrong, "; "))
	end)

	-- Fails if a character with Share My Finds on could send what a character with it off found (kit decision 0103).
	it("Share My Finds off on one character is off on the next", function()
		local account = { schema = 17, found = { recipes = {}, items = {} } }
		local first = login(account, { schema = 17, sourceLevel = 2, shareFinds = false })
		assert(first.toolkit:SharesFinds(first.module) == false, "off on the character that chose it")
		local second = login(account, { schema = 17, sourceLevel = 2, shareFinds = true })
		assert(second.toolkit:SharesFinds(second.module) == false and account.shareFinds == false, "and off on another, whatever that one held")
		assert(second.share:Offer("O"):find(" 0%-0 A+ 0$"), "so a peer is offered no collection, no generation and no revision")
	end)

	-- Fails if an old save at Self Found, whose player was never asked about sending, loads with it off.
	it("a save from before Share My Finds still sends", function()
		local ns = login({ schema = 7, shareWithFriends = false }, nil)
		assert(ns.options.sourceLevel == ns.LEVEL.SELF and ns.toolkit:SharesFinds(ns.module) == true, "the old level turned sending off")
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

	-- Fails if the start value an older schema set aside for new characters can switch the account's answer back.
	it("a new character cannot switch Share My Finds for the account", function()
		local account = { schema = 17, found = { recipes = {}, items = {} }, shareFinds = true,
			newCharacter = { sourceLevel = 2, shareFinds = false } }
		local new = login(account, nil)
		assert(account.newCharacter.shareFinds == nil and account.shareFinds == false, "the old start value is taken back once, off winning")
		account.shareFinds = true -- the options' answer, given after
		local later = login(account, nil)
		assert(later.toolkit:SharesFinds(later.module) and not later.share:Offer("O"):find(" 0%-0 A+ 0$"),
			"and a character made later leaves the account's answer alone: its finds are offered")
		assert(new ~= nil)
	end)

	it("a second character keeps its own option after the first changes it", function()
		local account = oldAccount()
		local first = login(account, nil)
		first.options.sourceLevel = 1 -- the options page's choice, on the first character
		first.options.panelClosed = true -- the panel's close button, on the first character
		local firstSaved = ClientG.RecipeVacuumCharDB
		local second = login(account, nil)
		assert(second.options.sourceLevel == 2, "a new character starts from the account's value, not the first character's change")
		assert(second.options.panelClosed == nil, "a new character's panel starts open")
		second.options.alertLevel = second.ALERT.ALL
		local again = login(account, firstSaved)
		assert(again.options.sourceLevel == 1, "the first character keeps its change")
		assert(again.options.panelClosed == true, "the first character's panel stays closed after a reload")
		assert(firstSaved.alertLevel == first.ALERT.OFF, "the second character's change stays off the first")
	end)
end)
