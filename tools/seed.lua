-- Builds Data/Seed.lua from what the working build read in game and from Blizzard's item table (docs/dev.md, "Seeding").
-- The tables only grow unasked: a read that would remove or change a pair writes nothing and lists the
-- differences; --accept as a third argument is for once they are checked.
local savedPath, outPath, accept = arg[1], arg[2], arg[3] == "--accept"
assert(savedPath and outPath, "usage: luajit tools/seed.lua <saved variables file> <output file> [--accept]")
-- wago.tools names a build by its full version; the client is WoW Forever (product wowf), whose version is this and the seed's build.
local GAME_VERSION = "1.60.1"
dofile(savedPath)
local db = assert(RecipeVacuumDB, "no RecipeVacuumDB in this file")

local current = {}
local existing = loadfile(outPath)
if existing then
	local holder = {}
	existing("RecipeVacuum", holder)
	current = holder.seed or {}
end

-- The item scan: pairs plus the counts for the header. Without a scan, the current table is kept as it is.
local taught, taughtNote
local scan = db.devScan
if scan and scan.items and scan.teaches then
	local nothing, unanswered, count = 0, 0, 0
	taught = {}
	for _, itemID in ipairs(scan.items) do
		local recipeID = scan.teaches[itemID]
		if type(recipeID) == "number" and recipeID > 0 then
			taught[itemID], count = recipeID, count + 1
		elseif recipeID == false then
			nothing = nothing + 1
		else
			unanswered = unanswered + 1
		end
	end
	taughtNote = ("Game build %s: %d recipe items, %d teach a recipe, %d teach nothing, %d gave no answer."):format(
		tostring(scan.build), #scan.items, count, nothing, unanswered)
else
	taught = current.taught or {}
	taughtNote = current.taughtNote or "Kept from the previous seed."
end

-- The CSV's rows, each a list of fields; a quoted field may hold commas, line breaks and doubled quotes.
-- The same reader as the toolkit's tools/glossary.lua.
local function CsvRows(text)
	local position = 1
	return function()
		if position > #text then return nil end
		local fields = {}
		while true do
			local value
			if text:sub(position, position) == '"' then
				value, position = "", position + 1
				while true do
					local quote = assert(text:find('"', position, true), "unclosed quote in the table")
					value = value .. text:sub(position, quote - 1)
					position = quote + 1
					if text:sub(position, position) ~= '"' then break end
					value, position = value .. '"', position + 1
				end
			else
				local stop = text:find("[,\r\n]", position) or (#text + 1)
				value, position = text:sub(position, stop - 1), stop
			end
			fields[#fields + 1] = value
			local mark = text:sub(position, position)
			position = position + 1
			if mark == "\r" and text:sub(position, position) == "\n" then position = position + 1 end
			if mark ~= "," then return fields end
		end
	end
end

-- The skill each recipe is learned at: the lowest RequiredSkillRank among the recipe items that teach it.
-- A rank of 0 is no requirement and gives nothing, so the panel treats the recipe as unknown rather than free.
local build = scan and tonumber(scan.build) or current.build or 0
-- Beside it, the recipe items another player can pass on: not bound, or bound only when equipped or used.
local learnSkill, learnNote
local TRADABLE_BINDS = { [0] = true, [2] = true, [3] = true } -- Enum.ItemBind None, OnEquip, OnUse
local tradable, tradableNote = {}
-- And the reputation an item asks for: its faction's ID times 10, plus the standing as C_Reputation counts it, 1 Hated to
-- 8 Exalted. The table counts from 0 (docs/data.md, "Reputation").
local reputation, reputationNote = {}
do
	local url = ("https://wago.tools/db2/ItemSparse/csv?build=%s.%d"):format(GAME_VERSION, build)
	local csv = assert(io.popen("curl -fsS " .. ("%q"):format(url))):read("*a")
	assert(csv ~= "", "no table from " .. url)
	local idColumn, rankColumn, bindColumn, factionColumn, standingColumn
	local ranks, itemsRead = {}, 0
	for fields in CsvRows(csv) do
		if not idColumn then
			for index, name in ipairs(fields) do
				if name == "ID" then idColumn = index elseif name == "RequiredSkillRank" then rankColumn = index
				elseif name == "Bonding" then bindColumn = index elseif name == "MinFactionID" then factionColumn = index
				elseif name == "MinReputation" then standingColumn = index end
			end
			assert(idColumn and rankColumn and bindColumn and factionColumn and standingColumn,
				"ItemSparse has no ID, RequiredSkillRank, Bonding, MinFactionID or MinReputation column")
		else
			local itemID = tonumber(fields[idColumn])
			if itemID and taught[itemID] then
				itemsRead = itemsRead + 1
				ranks[itemID] = tonumber(fields[rankColumn]) or 0
				if TRADABLE_BINDS[tonumber(fields[bindColumn])] then tradable[itemID] = 1 end
				local factionID = tonumber(fields[factionColumn]) or 0
				if factionID > 0 then reputation[itemID] = factionID * 10 + tonumber(fields[standingColumn]) + 1 end
			end
		end
	end
	learnSkill = {}
	local unlisted = 0
	for itemID, recipeID in pairs(taught) do
		local rank = ranks[itemID]
		if rank == nil then
			unlisted = unlisted + 1
		elseif rank > 0 and (learnSkill[recipeID] == nil or rank < learnSkill[recipeID]) then
			learnSkill[recipeID] = rank
		end
	end
	local recipes = {}
	for _, recipeID in pairs(taught) do recipes[recipeID] = true end
	local recipeCount, skillCount = 0, 0
	for _ in pairs(recipes) do recipeCount = recipeCount + 1 end
	for _ in pairs(learnSkill) do skillCount = skillCount + 1 end
	learnNote = ("Game build %d: %d of %d taught recipes have a required skill; %d recipe items are not in ItemSparse."):format(
		build, skillCount, recipeCount, unlisted)
	local tradableCount = 0
	for _ in pairs(tradable) do tradableCount = tradableCount + 1 end
	tradableNote = ("Game build %d: %d of %d recipe items that teach a recipe can be traded."):format(build, tradableCount, itemsRead)
	local reputationCount = 0
	for _ in pairs(reputation) do reputationCount = reputationCount + 1 end
	reputationNote = ("Game build %d: %d of %d recipe items that teach a recipe ask for a reputation."):format(build, reputationCount, itemsRead)
end

-- A table's rows from wago.tools, each given to visit as a function that reads a column as a number and one that reads it as text.
local function EachRow(name, wanted, visit, locale)
	local url = ("https://wago.tools/db2/%s/csv?build=%s.%d&locale=%s"):format(name, GAME_VERSION, build, locale or "enUS")
	local csv = assert(io.popen("curl -fsS " .. ("%q"):format(url))):read("*a")
	assert(csv ~= "", "no table from " .. url)
	local columns, row
	local function Text(column) return row[columns[column]] end
	local function Column(column) return tonumber(Text(column)) end
	for fields in CsvRows(csv) do
		if not columns then
			columns = {}
			for index, title in ipairs(fields) do columns[title] = index end
			for _, title in ipairs(wanted) do assert(columns[title], name .. " has no " .. title .. " column") end
		else
			row = fields
			visit(Column, Text)
		end
	end
end

-- The creatures a player places: SpellEffect rows of Effect 28 (SUMMON) name the creature in EffectMiscValue_0. The spell is a
-- player's when an item casts it or a skill line teaches it, itself or through a spell that triggers it.
local SUMMON_EFFECT = 28
local placed, placedNote = {}
-- The rank spells: SpellEffect rows of Effect 118 (SKILL_STEP) name the skill line in EffectMiscValue_0 and the step in
-- EffectBasePointsF (Blacksmithing 164: Apprentice 2018 step 1, Journeyman 3100 step 2). Where two spells share a step
-- (Forever's added 1235xxx spells beside the classic ones), the lowest spell ID is kept, the classic rank spell.
local SKILL_STEP_EFFECT = 118
local rankSpell, rankSpellFlat = {}, {}
local rankNote
-- The rank books' spells: a spell an item casts whose Effect 36 (LEARN_SPELL) teaches a rank spell. The client names the
-- item's spell (C_Item.GetItemSpell), and no call says what that one teaches.
local LEARN_EFFECT = 36
local rankTeach, rankTeachNote = {}
do
	local steps, ties = 0, 0
	local ranks, learns = {}, {} -- [rank spell] = true, { { spell, the spell it teaches } }
	local summons, triggeredBy = {}, {} -- { { spell, creature } }, [spell] = { the spells that trigger it }
	EachRow("SpellEffect", { "SpellID", "Effect", "EffectMiscValue_0", "EffectBasePointsF", "EffectTriggerSpell" }, function(Column)
		local spellID, effect, triggered = Column("SpellID"), Column("Effect"), Column("EffectTriggerSpell")
		if effect == SKILL_STEP_EFFECT then
			local line, step = Column("EffectMiscValue_0"), Column("EffectBasePointsF")
			if spellID and line and step then
				ranks[spellID] = true
				rankSpell[line] = rankSpell[line] or {}
				local old = rankSpell[line][step]
				if old then ties = ties + 1 end
				if not old or spellID < old then rankSpell[line][step] = spellID end
			end
		elseif effect == SUMMON_EFFECT and (Column("EffectMiscValue_0") or 0) > 0 then
			summons[#summons + 1] = { spellID, Column("EffectMiscValue_0") }
		elseif effect == LEARN_EFFECT then
			learns[#learns + 1] = { spellID, triggered }
		end
		if (triggered or 0) > 0 then
			triggeredBy[triggered] = triggeredBy[triggered] or {}
			table.insert(triggeredBy[triggered], spellID)
		end
	end)
	local cast, players = {}, {} -- [an item's effect row] = its spell, [a player's spell] = true
	EachRow("ItemEffect", { "ID", "SpellID" }, function(Column) cast[Column("ID")] = Column("SpellID") end)
	EachRow("ItemXItemEffect", { "ItemEffectID" }, function(Column)
		local spellID = cast[Column("ItemEffectID")]
		if spellID then players[spellID] = true end
	end)
	local teachCount, kept = 0, {}
	for _, bySteps in pairs(rankSpell) do
		for _, spellID in pairs(bySteps) do kept[spellID] = true end
	end
	for _, learn in ipairs(learns) do
		local spellID, taughtID = learn[1], learn[2]
		if players[spellID] and ranks[taughtID] then
			assert(kept[taughtID], ("spell %d teaches rank spell %d, which rankSpell leaves out"):format(spellID, taughtID))
			assert(not rankTeach[spellID], ("spell %d teaches two rank spells"):format(spellID))
			rankTeach[spellID], teachCount = taughtID, teachCount + 1
		end
	end
	rankTeachNote = ("Game build %d: %d spells of items teach a rank spell (Effect %d)."):format(build, teachCount, LEARN_EFFECT)
	EachRow("SkillLineAbility", { "Spell" }, function(Column) players[Column("Spell")] = true end)
	local placedCount = 0
	for _, summon in ipairs(summons) do
		local spellID, npcID = summon[1], summon[2]
		local ours = players[spellID]
		for _, trigger in ipairs(triggeredBy[spellID] or {}) do ours = ours or players[trigger] end
		if ours and not placed[npcID] then placed[npcID], placedCount = 1, placedCount + 1 end
	end
	placedNote = ("Game build %d: %d creatures summoned by a player's item or learned spell (Effect %d)."):format(build, placedCount, SUMMON_EFFECT)
	for line, bySteps in pairs(rankSpell) do
		for step, spellID in pairs(bySteps) do
			steps = steps + 1
			rankSpellFlat[line * 100 + step] = spellID
		end
	end
	rankNote = ("Game build %d: %d rank spells (Effect %d), %d steps with two spells took the lower ID."):format(build, steps, SKILL_STEP_EFFECT, ties)
end

-- The seasonal events a vendor can come with: Holidays rows of the calendar's seasonal filter type that have a name and that the
-- calendar shows. Flag 2 hides a row (Enum.HolidayFlags.DontShowInCalendar). Their names come along in every language the table
-- has, as the calendar names no event further off than the next month; one that reads as the English is left out.
local SEASONAL_FILTER = 3
local LOCALES = { "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
local events, eventsNote = {}
local eventNamesFlat = {}
do
	local byName = {}
	EachRow("Holidays", { "ID", "HolidayNameID", "CalendarFilterType", "Flags" }, function(Column)
		if Column("CalendarFilterType") == SEASONAL_FILTER and Column("HolidayNameID") > 0 and Column("Flags") % 4 < 2 then
			events[Column("ID")] = {}
			byName[Column("HolidayNameID")] = events[Column("ID")]
		end
	end)
	for _, locale in ipairs(LOCALES) do
		EachRow("HolidayNames", { "ID", "Name_lang" }, function(Column, Text)
			local names, name = byName[Column("ID")], Text("Name_lang")
			if names and name ~= "" and name ~= names.enUS then names[locale] = name end
		end, locale)
	end
	for eventID, names in pairs(events) do
		assert(names.enUS, "no name for event " .. eventID)
		for locale, name in pairs(names) do eventNamesFlat[eventID .. " " .. locale] = name end
	end
	local eventCount = 0
	for _ in pairs(events) do eventCount = eventCount + 1 end
	eventsNote = ("Game build %d: %d seasonal events the calendar names."):format(build, eventCount)
end

-- Compare the table with the seed on disk.
local function Differences(name, fresh, old)
	local added, problems = 0, {}
	for key, value in pairs(fresh) do
		if old[key] == nil then
			added = added + 1
		elseif old[key] ~= value then
			problems[#problems + 1] = ("  %s %s: %s -> %s"):format(name, key, old[key], value)
		end
	end
	for key, value in pairs(old) do
		if fresh[key] == nil then
			problems[#problems + 1] = ("  %s %s (%s) is no longer read"):format(name, key, value)
		end
	end
	table.sort(problems)
	return added, problems
end

local function Count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local taughtAdded, taughtProblems = Differences("taught item", taught, current.taught or {})
local skillAdded, skillProblems = Differences("learn skill of recipe", learnSkill, current.learnSkill or {})
local tradableAdded, tradableProblems = Differences("tradable item", tradable, current.tradable or {})
local reputationAdded, reputationProblems = Differences("reputation of item", reputation, current.reputation or {})
print(("reputation: %d items, %d added, %d removed or changed"):format(Count(reputation), reputationAdded, #reputationProblems))
print(("tradable: %d items, %d added, %d removed or changed"):format(Count(tradable), tradableAdded, #tradableProblems))
print(("taught: %d pairs, %d added, %d removed or changed"):format(Count(taught), taughtAdded, #taughtProblems))
local placedAdded, placedProblems = Differences("placed creature", placed, current.placed or {})
print(("placed: %d creatures, %d added, %d removed or changed"):format(Count(placed), placedAdded, #placedProblems))
local currentNames = {}
for eventID, names in pairs(current.events or {}) do
	for locale, name in pairs(names) do currentNames[eventID .. " " .. locale] = name end
end
local eventsAdded, eventsProblems = Differences("name of seasonal event", eventNamesFlat, currentNames)
print(("events: %d events, %d names, %d added, %d removed or changed"):format(Count(events), Count(eventNamesFlat), eventsAdded, #eventsProblems))
local currentFlat = {}
for line, bySteps in pairs(current.rankSpell or {}) do
	for step, spellID in pairs(bySteps) do currentFlat[line * 100 + step] = spellID end
end
local rankAdded, rankProblems = Differences("rank spell of skill line * 100 + step", rankSpellFlat, currentFlat)
print(("rankSpell: %d pairs, %d added, %d removed or changed"):format(Count(rankSpellFlat), rankAdded, #rankProblems))
local teachAdded, teachProblems = Differences("rank taught by spell", rankTeach, current.rankTeach or {})
print(("rankTeach: %d pairs, %d added, %d removed or changed"):format(Count(rankTeach), teachAdded, #teachProblems))
print(("learnSkill: %d pairs, %d added, %d removed or changed"):format(Count(learnSkill), skillAdded, #skillProblems))
if #taughtProblems + #skillProblems + #rankProblems + #teachProblems + #tradableProblems + #reputationProblems + #placedProblems + #eventsProblems > 0 and not accept then
	for _, line in ipairs(taughtProblems) do print(line) end
	for _, line in ipairs(skillProblems) do print(line) end
	for _, line in ipairs(rankProblems) do print(line) end
	for _, line in ipairs(teachProblems) do print(line) end
	for _, line in ipairs(tradableProblems) do print(line) end
	for _, line in ipairs(reputationProblems) do print(line) end
	for _, line in ipairs(placedProblems) do print(line) end
	for _, line in ipairs(eventsProblems) do print(line) end
	print("nothing written: check these against the game, then run again with --accept")
	os.exit(1)
end

-- Eight pairs to a line keeps the file small without one unreadable line.
local function Rows(lines, t)
	local keys = {}
	for key in pairs(t) do keys[#keys + 1] = key end
	table.sort(keys)
	local row = {}
	for index, key in ipairs(keys) do
		row[#row + 1] = ("[%d]=%d,"):format(key, t[key])
		if #row == 8 or index == #keys then
			lines[#lines + 1] = "\t\t" .. table.concat(row, " ")
			row = {}
		end
	end
end

local lines = {
	"local _, ns = ...",
	"",
	"-- Generated by tools/seed.lua from the game client; do not edit (docs/dev.md, \"Seeding\").",
	"-- taught: " .. taughtNote,
	"-- learnSkill: " .. learnNote,
	"-- rankSpell: " .. rankNote,
	"-- rankTeach: " .. rankTeachNote,
	"-- tradable: " .. tradableNote,
	"-- reputation: " .. reputationNote,
	"-- placed: " .. placedNote,
	"-- events: " .. eventsNote,
	("ns.seed = { build = %d, taughtNote = %q, learnNote = %q, rankNote = %q,"):format(build, taughtNote, learnNote, rankNote),
	"\ttaught = {",
}
Rows(lines, taught)
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "\tlearnSkill = {"
Rows(lines, learnSkill)
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "\ttradable = {"
Rows(lines, tradable)
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "\treputation = {"
Rows(lines, reputation)
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "\tplaced = {"
Rows(lines, placed)
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "\tevents = {"
local eventIDs = {}
for eventID in pairs(events) do eventIDs[#eventIDs + 1] = eventID end
table.sort(eventIDs)
for _, eventID in ipairs(eventIDs) do
	local names = {}
	for _, locale in ipairs(LOCALES) do
		if events[eventID][locale] then names[#names + 1] = ("%s=%q,"):format(locale, events[eventID][locale]) end
	end
	lines[#lines + 1] = ("\t\t[%d]={ %s },"):format(eventID, table.concat(names, " "))
end
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "\trankSpell = {"
local seedLines = {}
for line in pairs(rankSpell) do seedLines[#seedLines + 1] = line end
table.sort(seedLines)
for _, line in ipairs(seedLines) do
	local steps = {}
	for step in pairs(rankSpell[line]) do steps[#steps + 1] = step end
	table.sort(steps)
	local parts = {}
	for _, step in ipairs(steps) do parts[#parts + 1] = ("[%d]=%d,"):format(step, rankSpell[line][step]) end
	lines[#lines + 1] = ("\t\t[%d]={ %s },"):format(line, table.concat(parts, " "))
end
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "\trankTeach = {"
Rows(lines, rankTeach)
lines[#lines + 1] = "\t},"
lines[#lines + 1] = "}"
lines[#lines + 1] = ""
local out = assert(io.open(outPath, "w"))
out:write(table.concat(lines, "\n"))
out:close()
print(("wrote %s"):format(outPath))
