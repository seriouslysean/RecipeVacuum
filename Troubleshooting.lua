-- Development commands, probes and the watch behind the working build's log. Only a checkout or a test copy loads this file
-- (docs/dev.md, "Working build").
local addonName, ns = ...

local UseScan -- defined below
local toolkit = ns.toolkit
local log = ns.module.log
local LV = toolkit.LogValue -- a logfmt value

-- Whether the client answers for recipes before a profession is opened, which decides if a list can be read ahead: of some
-- recipes on record, how many come with a name, as learned and in their own skill line. Once a session, before the first open.
local CLOSED_READ_DELAY, CLOSED_READ_RECIPES = 10, 20 -- of each kind, about 1 ms in all
local closedReadDone, professionOpened = false, false
local function MeasureClosedRead()
	if closedReadDone or not ns.db then return end
	closedReadDone = true
	C_Timer.After(CLOSED_READ_DELAY, function()
		if professionOpened or InCombatLockdown() then return end
		local started, asked, named, learned, inLine = debugprofilestop(), 0, 0, 0, 0
		for _, recipes in ipairs({ ns.db.recipeFacts and ns.db.recipeFacts.faction or {}, ns.db.met.recipes }) do
			local left = CLOSED_READ_RECIPES
			for recipeID in pairs(recipes) do
				if left == 0 then break end
				left, asked = left - 1, asked + 1
				local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
				if info and info.name then named = named + 1 end
				if info and info.learned then learned = learned + 1 end
				local line = C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID)
				if line and C_TradeSkillUI.IsRecipeInSkillLine(recipeID, line) then inLine = inLine + 1 end
			end
		end
		log.working("closed read", "asked", asked, "named", named, "learned", learned, "in_line", inLine,
			"all_ids", #(C_TradeSkillUI.GetAllRecipeIDs() or {}), "ready", C_TradeSkillUI.IsTradeSkillReady(), "ms", debugprofilestop() - started)
	end)
end

local function PerfLines()
	return toolkit:TimingLines(ns.module)
end

-- The profession window's opening, for the perf command.
local openStarted, openMs
toolkit:EventFrame(ns.module, {
	TRADE_SKILL_SHOW = function()
		professionOpened = true
		openStarted, openMs = debugprofilestop(), nil
	end,
	TRADE_SKILL_CLOSE = function()
		openStarted = nil
	end,
})
EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
	hooksecurefunc(ProfessionsFrame.CraftingPage, "Init", function()
		if openStarted and C_TradeSkillUI.IsTradeSkillReady() then
			openMs, openStarted = debugprofilestop() - openStarted, nil
			toolkit:TimeMs(ns.module, "profession window open", openMs)
		end
	end)
end)

-- A troubleshooting answer goes in as text; facts go in lines with their own keys.
local function Append(text)
	log.working("command output", "text", text)
end

-- Watch lines go to the log only, so chat stays clear.
local logOnly

local LOG_TAG = ns.module.title .. ": "

-- What the commands say.
local SCAN_BUSY = "Scan in progress! Stand clear!"
local SCAN_START = "Scanners engaged! Sweeping %s schemata!" -- profession
local SCAN_DONE = "Analysis complete! %d of %d unlearned %s recipes traced to their recipe items in %.1f s!"
local SCAN_NO_WINDOW = "Scan aborted! No profession window detected!"
local SCAN_BAD_COUNT = "Scan aborted! Item count exceeds tolerances!"
local SCAN_FAILED = "Scan aborted! Malfunction: %s!" -- the error
local PERF_WINDOW = "Diagnostics complete! Profession window ready in %s!" -- time or "no sample"
local PERF_SCAN = "Last scan logged! %s in %.1f s: item walk %.0f ms over %.1f s for %d IDs!"
local PERF_REQUESTS = "Item requests logged! %d sent, %d answered in %.1f s! Report built in %.1f ms!"
local PERF_NO_SCAN = "No scan on record!"
local NO_SAMPLE = "no sample"

local function Say(line, ...)
	line = select("#", ...) > 0 and line:format(...) or line
	Append(LOG_TAG .. line)
	if not logOnly then toolkit:Debug(line) end
end

-- The working build always watches, so a chat line here would repeat on every window;
-- the player's own line for new finds is the release one.
local function WatchFound(count)
	if count > 0 then
		log.working("watch found", "recipes", count)
	end
end

local IsRecipeItem = ns.IsRecipeItem

-- The watch logs loot windows and spell targets, to learn what Forever reports for loot.

local Describe, Readable = toolkit.Describe, toolkit.Readable

-- Whether the client gives a creature's or fight's name, or a summoner's GUID, never the text: the log takes a name for a player's.
local function TextState(text)
	return text == nil and "none" or not Readable(text) and "secret" or text == "" and "empty" or "readable"
end

local function DescribeAll(...)
	local parts = {}
	for index = 1, select("#", ...) do
		parts[index] = Describe((select(index, ...)))
	end
	return table.concat(parts, " ")
end

-- A dungeon has no map, so a drop there is placed by the instance's ID.
-- Logged for every loot window and roll, recipe or not, to see it work.
local function Where()
	local place = { toolkit:Place(ns.module) }
	local inInstance, kind = IsInInstance()
	if inInstance then
		local name, _, _, _, _, _, _, id = GetInstanceInfo()
		-- zone_text is what the panel shows for a dungeon drop.
		for _, value in ipairs({ "instance_type", kind, "instance_id", Describe(id), "instance_name", Describe(name),
			"zone_text", Describe(Readable(id) and id and GetRealZoneText(id)) }) do
			place[#place + 1] = value
		end
	end
	return unpack(place)
end

-- The Lua type of each value a call gave, in order: the shape of the data, to write the code against.
-- A value the client hides reads "secret".
local function Types(...)
	local types = {}
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		types[index] = issecretvalue and issecretvalue(value) and "secret" or type(value)
	end
	return table.concat(types, ",")
end
-- Each shape of loot is logged once a session, not each item:
-- what kind of slot, what its link and source are, where.
local shapesSeen = {}
local function NewShape(...)
	local key = strjoin("|", tostringall(...))
	if shapesSeen[key] then return false end
	shapesSeen[key] = true
	return true
end
local function LinkKind(link)
	if link == nil then return "none" end
	if not Readable(link) then return "secret" end
	return link:match("|H(%a+):") or "text"
end
-- As a drop's place reads it; false anywhere else.
local function InstanceID()
	local inInstance, kind = IsInInstance()
	local id = inInstance and (kind == "party" or kind == "raid") and select(8, GetInstanceInfo())
	return Readable(id) and id or false
end
local function HasMap()
	return C_Map.GetBestMapForUnit("player") ~= nil
end
-- In order: area loot gives several.
local function SourceKinds(...)
	local kinds = {}
	for index = 1, select("#", ...), 2 do
		local source = select(index, ...)
		kinds[#kinds + 1] = toolkit.GUID(source) or (Readable(source) and "other" or "secret")
	end
	return #kinds > 0 and table.concat(kinds, ",") or "none"
end
-- Any item, since a recipe is rare and the place is read the same way.
function ns.DevRoll(rollID, link)
	local recipe = Readable(link) and IsRecipeItem(link) ~= nil
	if recipe or NewShape("roll", LinkKind(link), InstanceID(), HasMap()) then
		log.working("roll shape", "link", LinkKind(link), "recipe", recipe, "has_map", HasMap(),
			"info", Types(GetLootRollItemInfo(rollID)), Where())
	end
end

-- Group loot measurement: it goes, with its merge into the watch below, once a log answers these
-- (docs/design.md, "Not seen or measured").
-- question closed read: does the client answer for recipes, learned ones too, before a profession is opened?
-- question group loot: can another player's corpse loot be told from a container, chest or lockbox?
-- question opening seen: does an opening line show another player opening a container, chest or lockbox?
-- question loot rules: which loot methods does the client offer, and which does a dungeon group run on?
-- question creature name: does a dungeon creature with no name take one from its encounter, or by ID once outside (Record.lua)?
-- Name measurements: each goes, with its code here and in Record.lua, once a log answers it
-- (docs/design.md, "Loot, quests and vendors").
-- question name lookups: does TOOLTIP_DATA_UPDATE come while a creature's lookup by ID waits, so it could replace the timer?
-- question object name: does UnitName("softinteract") name a looted object whose GUID matches the loot source?
-- question quest giver: is a quest with a recipe reward given or finished by an object?
-- question loot window skipped: can a second body's window open before the first one closes, so its loot is not read?
local groupLoot = {} -- watch handlers, run before the watch's own for the same event
local OTHER_LOOT_FORMATS = { "LOOT_ITEM_MULTIPLE", "LOOT_ITEM", "LOOT_ITEM_WHILE_PLAYER_INELIGIBLE", "LOOT_ITEM_PUSHED_MULTIPLE",
	"LOOT_ITEM_PUSHED", "LOOT_ITEM_BONUS_ROLL_MULTIPLE", "LOOT_ITEM_BONUS_ROLL" }
local LOOT_FORMATS = { LOOT_ITEM_MULTIPLE = true, LOOT_ITEM = true, LOOT_ITEM_WHILE_PLAYER_INELIGIBLE = true }
local GROUP_LOOT_WINDOW = 120 -- seconds within which a roll or an encounter's end counts as just before
local OPENINGS_LOGGED = 30 -- lines a session
local linePatterns, rulesLogged
local rolledAt, encounterAt, lootAt, diedAt, lootOpen = {}, nil, nil, nil, false
local openingAt, openings = nil, 0

-- A multiple format is listed before its single one, which would also match it.
local function LinePattern(format)
	format = format:gsub("%%%d*%$?s", "\1"):gsub("%%%d*%$?d", "\2")
	format = format:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	return "^" .. format:gsub("\1", ".+"):gsub("\2", "%%d+") .. "$"
end

local function MatchedFormat(text)
	if not linePatterns then
		linePatterns = {}
		for _, name in ipairs(OTHER_LOOT_FORMATS) do
			if type(_G[name]) == "string" then linePatterns[#linePatterns + 1] = { name = name, pattern = LinePattern(_G[name]) } end
		end
	end
	for _, line in ipairs(linePatterns) do
		if text:find(line.pattern) then return line.name end
	end
end

local function SecondsSince(at)
	return at and math.floor(GetTime() - at) or "-"
end

local function ReadLootRules()
	local method, threshold = Describe((C_PartyInfo.GetLootMethod())), Describe(GetLootThreshold and GetLootThreshold())
	if not rulesLogged then
		rulesLogged = true
		local offered = {}
		for _, value in pairs(Enum.LootMethod) do
			if C_PartyInfo.IsLootMethodAvailable(value) then offered[#offered + 1] = value end
		end
		table.sort(offered)
		log.working("loot rules", "method", method, "threshold", threshold, "offered", (table.concat(offered, ",")))
	end
	return method, threshold
end

-- Unmeasured on this client: a missing call here must not cost the loot line it rides on.
local function LootRules()
	local ok, method, threshold = pcall(ReadLootRules)
	return ok and method or "error", ok and threshold or "error"
end

local function GroupLoot(text, looter, itemID, recipe)
	local format, readable = MatchedFormat(text), Readable(looter)
	if not format or (readable and looter == UnitGUID("player")) then return end
	-- Timed up to the shape check, to decide whether these reads on every line are worth a cheaper shape.
	local started = debugprofilestop()
	local method, threshold = LootRules()
	local kind = readable and toolkit.GUID(looter)
	-- Hidden is asked first: comparing a hidden value errors.
	local looterKind = Describe(looter) == "<secret>" and "hidden" or looter == nil and "none" or kind and kind ~= "" and kind or "other"
	local instance = InstanceID()
	local rolled = rolledAt[itemID] ~= nil and GetTime() - rolledAt[itemID] < GROUP_LOOT_WINDOW
	local reason = not instance and "not_instance" or not LOOT_FORMATS[format] and "format" or looterKind ~= "Player" and "looter_unknown"
		or rolled and "rolled" or "instance"
	-- A recipe's line is always written; other loot once a session for each shape.
	toolkit:TimeMs(ns.module, "group loot reads", debugprofilestop() - started)
	if not (recipe or NewShape("group loot", instance, reason, format, looterKind, rolled, method, threshold)) then return end
	log.working("group loot", "item", itemID, "recipe", recipe, "instance", instance or "-", "in_instance", (IsInInstance()) and true or false,
		"would_record", recipe and reason == "instance", "reason", reason, "format", format, "looter", looterKind,
		"after_roll", rolled, "roll_s", SecondsSince(rolledAt[itemID]),
		"after_encounter", encounterAt ~= nil and GetTime() - encounterAt < GROUP_LOOT_WINDOW, "encounter_s", SecondsSince(encounterAt),
		"loot_open", lootOpen, "loot_s", SecondsSince(lootAt), "death_s", (SecondsSince(diedAt)),
		"opening_s", (SecondsSince(openingAt)), "method", method, "threshold", threshold)
end

groupLoot.CHAT_MSG_LOOT = function(text, ...)
	local looter = select(11, ...) -- the looter's GUID, the event's twelfth value
	local link = Readable(text) and text:match("|H.-|h.-|h") or nil
	local itemID = link and IsRecipeItem(link)
	if itemID then
		GroupLoot(text, looter, itemID, true)
	elseif link and InstanceID() then
		GroupLoot(text, looter, tonumber(link:match("|Hitem:(%d+)")) or 0, false)
	end
end
groupLoot.LOOT_READY = function() lootAt, lootOpen = GetTime(), true end
groupLoot.LOOT_OPENED = groupLoot.LOOT_READY
groupLoot.LOOT_CLOSED = function() lootOpen = false end
groupLoot.START_LOOT_ROLL = function(rollID)
	local link = GetLootRollItemLink(rollID)
	local recipe = Readable(link) and IsRecipeItem(link)
	if recipe then
		rolledAt[recipe] = GetTime()
		LootRules()
	end
end
groupLoot.ENCOUNTER_END = function() encounterAt = GetTime() end
groupLoot.UNIT_DIED = function() diedAt = GetTime() end
groupLoot.CHAT_MSG_OPENING = function(text)
	openingAt = GetTime()
	if openings >= OPENINGS_LOGGED then return end
	openings = openings + 1
	log.working("opening seen", "readable", Readable(text), "in_instance", (IsInInstance()) and true or false, "loot_open", lootOpen)
end
-- One entry per loot window (both loot events can arrive for one),
-- with the last spell target, which names gathered and chest objects.
local castTarget, lootLogged
local corpsesNamed = {}
local handlers = {
	UNIT_SPELLCAST_SENT = function(unit, target)
		if unit == "player" then castTarget = target end
	end,
	LOOT_CLOSED = function()
		lootLogged, castTarget = nil, nil
	end,
	-- A loot line in chat, once for each kind: the player's own, another
	-- player's, or one whose looter the client hides, in the world or a dungeon.
	-- Another player's plain loot shows nowhere else; no name is logged.
	CHAT_MSG_LOOT = function(text, ...)
		local looter = select(11, ...) -- the looter's GUID, the event's twelfth value
		local link = Readable(text) and text:match("|H.-|h.-|h") or nil
		local itemID = link and IsRecipeItem(link)
		local who = not Readable(looter) and "hidden" or looter == UnitGUID("player") and "mine" or looter and "other" or "none"
		local recipe = itemID ~= nil
		-- A recipe's line is always logged, as its slot and roll are; any other only when its kind is new.
		if not (recipe or NewShape("chat", who, LinkKind(Readable(text) and (link or "") or text), InstanceID(), HasMap())) then return end
		log.working("loot chat", "who", who, "link", link and LinkKind(link) or Readable(text) and "none" or "secret",
			"recipe", recipe, "values", Types(text, ...), "has_map", HasMap(), "instance", (InstanceID()))
	end,
	LOOT_READY = function(...)
		if lootLogged then return end
		lootLogged = true
		local recipes = 0
		for slot = 1, GetNumLootItems() do
			local link = GetLootSlotLink(slot)
			local recipe = link and Readable(link) and IsRecipeItem(link)
			if recipe then recipes = recipes + 1 end
			local source = GetLootSourceInfo(slot)
			local sourceKind = toolkit.GUID(source) or (source == nil and "none" or Readable(source) and "other" or "secret")
			-- Containers opened from bags report an Item GUID with no item ID in it.
			local container = type(source) == "string" and Readable(source)
				and source:find("^Item%-") and C_Item.GetItemIDByGUID and C_Item.GetItemIDByGUID(source)
			-- A recipe's slot is always logged whole; any other slot only when its shape is new this session.
			if recipe then
				log.working("loot slot", "n", slot, "type", Describe(GetLootSlotType(slot)),
					"link", Describe(link), "sources", DescribeAll(GetLootSourceInfo(slot)), "container_item", container or nil)
			elseif NewShape("slot", Describe(GetLootSlotType(slot)), LinkKind(link), SourceKinds(GetLootSourceInfo(slot)), InstanceID()) then
				log.working("loot shape", "type", Describe(GetLootSlotType(slot)), "link", LinkKind(link),
					"source_kinds", SourceKinds(GetLootSourceInfo(slot)), "sources", Types(GetLootSourceInfo(slot)),
					"info", Types(GetLootSlotInfo(slot)), "container", container ~= nil and container ~= false, "instance", (InstanceID()))
			end
			-- What dropped it. In the world, once for each kind and rank (read from the target, when it is the
			-- source and not hidden). In a dungeon the target is hidden, so a boss cannot be told from the
			-- rest: each kind of creature or object is logged once by its ID, to set beside the boss lines.
			local targetGUID = UnitGUID("target")
			local instance = InstanceID()
			local _, sourceID = toolkit.GUID(source)
			local rank = Readable(targetGUID) and Readable(source) and targetGUID == source and UnitClassification("target") or "unknown"
			if NewShape("source", sourceKind, instance, instance and sourceID or rank, IsFishingLoot()) then
				log.working("loot source", "kind", sourceKind, "id", sourceID, "rank", rank,
					"target_state", targetGUID == nil and "none" or Readable(targetGUID) and "readable" or "secret",
					"container_item", container or nil, "fishing", IsFishingLoot(), "has_map", HasMap(), "instance", instance)
			end
			-- Whether the client names a corpse by its GUID, as a dungeon's
			-- target is secret and its drops have no name (unmeasured).
			local creature = type(source) == "string" and Readable(source) and source:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")
			if creature and not corpsesNamed[creature] then
				corpsesNamed[creature] = true -- once a session for each kind of creature
				local tooltip = C_TooltipInfo.GetHyperlink("unit:" .. source)
				local text = tooltip and tooltip.lines and tooltip.lines[1] and tooltip.lines[1].leftText
				log.working("loot name", "id", creature, "name_state", (TextState(text)))
			end
		end
		local targetKind = toolkit.GUID(UnitGUID("target")) or "none"
		if recipes > 0 or NewShape("window", IsFishingLoot(), targetKind, InstanceID(), HasMap()) then
			log.working("loot", "args", DescribeAll(...), "cast_target", Describe(castTarget), "fishing", IsFishingLoot(),
				"target", Describe(UnitGUID("target")), Where())
		end
		WatchFound(recipes)
	end,
}
handlers.LOOT_OPENED = handlers.LOOT_READY
-- A group roll names the item but not what dropped it; the
-- handle is logged in case it matches something later.
handlers.START_LOOT_ROLL = function(rollID, rollTime, lootHandle)
	local link = GetLootRollItemLink(rollID)
	log.working("roll", "id", rollID, "item", Describe(link), "handle", Describe(lootHandle), "time", rollTime,
		"target", Describe(UnitGUID("target")), Where())
	WatchFound(Readable(link) and IsRecipeItem(link) and 1 or 0)
end
-- Whether a boss's loot names the boss for everyone in the group. Nothing about the players is logged.
handlers.ENCOUNTER_END = function(encounterID, encounterName, difficultyID, groupSize, success, units)
	log.working("boss end", "encounter", Describe(encounterID), "name_state", TextState(encounterName), "difficulty", Describe(difficultyID),
		"group", Describe(groupSize), "success", Describe(success), "units", type(units) == "table" and #units or nil, Where())
end
handlers.BOSS_KILL = function(encounterID, encounterName)
	log.working("boss kill", "encounter", Describe(encounterID), "name_state", TextState(encounterName), Where())
end
-- looter: whether the event's looter reads as the player, which the pairing in Record.lua depends on; never the name.
handlers.ENCOUNTER_LOOT_RECEIVED = function(encounterID, itemID, _, _, looter)
	local own = UnitName("player")
	local whose = not (Readable(looter) and Readable(own)) and "hidden"
		or (looter == own or tostring(looter):match("^[^-]+") == own) and "mine" or "other"
	log.working("boss loot", "encounter", Describe(encounterID), "item", Describe(itemID),
		"recipe", Readable(itemID) and IsRecipeItem(itemID) and true or false, "looter", whose,
		"looter_form", Readable(looter) and (tostring(looter):find("-", 1, true) and "with_realm" or tostring(looter):find(" ", 1, true) and "with_space" or "plain") or "-", Where())
end
handlers.LOOT_HISTORY_UPDATE_DROP = function(encounterID, lootListKey)
	local drop = C_LootHistory.GetSortedInfoForDrop(encounterID, lootListKey)
	local encounter, key, item = Describe(encounterID), Describe(lootListKey), (Describe(drop and drop.itemHyperlink))
	if not NewShape("loot history", encounter, key, item) then return end
	log.working("loot history", "encounter", encounter, "key", key, "item", item)
end
-- Vendors and trainers are recorded on window open, so the
-- watch logs the visit once per NPC a session: who and how many items or services.
-- The visit counts its items by class: class spell books are of the Recipe class and are not recorded (Sources.lua,
-- ns.IsRecipeItem).
-- The vendor's faction answers an open question (docs/design.md, "Saves, sharing and speed").
-- A GUID with no NPC ID logs every visit, so one unread GUID does not hide later NPCs.
local function NewVisit(kind)
	local npcID = select(2, toolkit.GUID(UnitGUID("npc")))
	return npcID == nil or NewShape(kind, npcID)
end

-- The holidays the calendar has, to learn whether a vendor's find can be told as an event's (docs/design.md, "Known gaps"). Today's
-- are read at a session's first vendor as the client has them, then again once the calendar is asked for, which shows no window.
-- Then a year of them, to learn how far ahead the client names one. Blizzard's calendar keeps the month it shows, so months are
-- counted from that one.
local CALENDAR_READS = 3 -- a session: the answer can come in parts
local MONTHS_AHEAD = 11
local calendarReads -- nil until the calendar is asked for
local function CalendarTime(time)
	return time and ("%04d-%02d-%02d %02d:%02d"):format(time.year, time.month, time.monthDay, time.hour, time.minute) or "none"
end
-- Returns the day's holidays by event ID, how many events it has and how many of them the client hides.
local function DayHolidays(month, day)
	local events, unread, ids = C_Calendar.GetNumDayEvents(month, day), 0, {}
	for index = 1, events do
		local event = C_Calendar.GetDayEvent(month, day, index)
		if not Readable(event) then
			unread = unread + 1
		elseif event.calendarType == "HOLIDAY" then
			local info = C_Calendar.GetHolidayInfo(month, day, index)
			local id, begins = Describe(event.eventID), CalendarTime(info and info.startTime)
			ids[#ids + 1] = id
			if NewShape("holiday", id) then
				log.working("holiday", "event", id, "title", Describe(event.title), "begins", begins,
					"ends", CalendarTime(info and info.endTime), "day", day, "month_offset", month)
			end
		end
	end
	return ids, events, unread
end
-- The month that many ahead as the calendar's calls count it, and today.
local function CalendarMonth(ahead)
	local today, shown = C_DateAndTime.GetCurrentCalendarTime(), C_Calendar.GetMonthInfo()
	return (today.year - shown.year) * 12 + today.month - shown.month + ahead, today
end
local function LogHolidays(read)
	local month, today = CalendarMonth(0)
	local ids, events, unread = DayHolidays(month, today.monthDay)
	local found = #ids > 0 and table.concat(ids, ",") or "none"
	if NewShape("holidays", read, found) then
		log.working("holidays", "read", read, "found", found, "events", events, "unread", unread, "month_offset", month)
	end
end
-- A month a frame: two took 5.3 ms (Deck, 71619). Each ID is logged with how many months ahead it is first named, and limit is
-- the last day Blizzard's calendar can show. A later answer starts over.
local function LogYear(read, ahead, found)
	if read ~= calendarReads then return end
	local month = CalendarMonth(ahead)
	for day = 1, C_Calendar.GetMonthInfo(month).numDays do
		for _, id in ipairs((DayHolidays(month, day))) do
			if not found[id] then
				found[id] = true
				table.insert(found.list, id .. "@" .. ahead)
			end
		end
	end
	if ahead < MONTHS_AHEAD then
		RunNextFrame(function() LogYear(read, ahead + 1, found) end)
		return
	end
	local list = #found.list > 0 and table.concat(found.list, ",") or "none"
	if NewShape("holidays", "year", list) then
		log.working("holidays", "read", "year", "found", list, "limit", (CalendarTime(C_Calendar.GetMaxCreateDate())))
	end
end
handlers.CALENDAR_UPDATE_EVENT_LIST = function()
	if not calendarReads or calendarReads >= CALENDAR_READS then return end
	calendarReads = calendarReads + 1
	LogHolidays("asked")
	LogYear(calendarReads, 0, { list = {} })
end

handlers.MERCHANT_SHOW = function()
	local recipes, holidayItems, byClass, classes = 0, 0, {}, {}
	for index = 1, GetMerchantNumItems() do
		local itemID = GetMerchantItemID(index)
		local class = itemID and select(6, C_Item.GetItemInfoInstant(itemID)) or "none"
		if itemID and ns.IsHolidayItem(itemID) then holidayItems = holidayItems + 1 end
		if not byClass[class] then classes[#classes + 1] = class end
		byClass[class] = (byClass[class] or 0) + 1
		if IsRecipeItem(itemID) then recipes = recipes + 1 end
	end
	if NewVisit("vendor") then
		table.sort(classes, function(a, b) return byClass[a] > byClass[b] or byClass[a] == byClass[b] and tostring(a) < tostring(b) end)
		for i, class in ipairs(classes) do classes[i] = ("%s:%d"):format(class, byClass[class]) end
		log.working("vendor", "name", Describe(UnitName("npc")), "guid", Describe(UnitGUID("npc")),
			"faction", (UnitFactionGroup("npc")), "player_controlled", Describe(UnitPlayerControlled("npc")),
			"minion", Describe(UnitIsMinion("npc")), "owner_state", TextState(UnitOwnerGUID("npc")), "items", GetMerchantNumItems(), "holiday_items", holidayItems,
			"classes", table.concat(classes, ","), Where())
	end
	WatchFound(recipes)
	if not calendarReads then
		calendarReads = 0
		LogHolidays("unasked")
		C_Calendar.OpenCalendar()
		RunNextFrame(function() LogYear(0, 0, { list = {} }) end) -- a client that kept the calendar over a reload sends no answer
	end
end
-- To tell an NPC that only talks from one that sells, trains or gives quests. An option's ID is the same in every language.
handlers.GOSSIP_SHOW = function()
	if not NewVisit("gossip") then return end
	local options = {}
	for _, option in ipairs(C_GossipInfo.GetOptions()) do
		table.insert(options, Describe(option.gossipOptionID) .. " " .. Describe(option.name))
	end
	log.working("gossip", "name", Describe(UnitName("npc")), "guid", Describe(UnitGUID("npc")),
		"quests", C_GossipInfo.GetNumAvailableQuests(), "options", #options > 0 and table.concat(options, "; ") or "none", Where())
end
handlers.TRAINER_SHOW = function()
	if not NewVisit("trainer open") then return end
	log.working("trainer open", "name", Describe(UnitName("npc")), "guid", Describe(UnitGUID("npc")),
		"faction", (UnitFactionGroup("npc")), "profession_trainer", IsTradeskillTrainer() and true or false,
		"services", GetNumTrainerServices(), Where())
end
for event, handler in pairs(groupLoot) do
	local own = handlers[event]
	handlers[event] = own and function(...) handler(...) return own(...) end or handler
end

-- Whether the soft-interact unit names an object while it is looted; the loot path names one only by its opening cast's
-- target (question "object name"). Nothing here is saved or shown.
local OBJECT_NAMES_LOGGED = 30 -- lines a session
local OPEN_CAST_SECONDS = 6 -- as Record.lua's
local objectNames, castHiddenAt = 0, nil
toolkit:EventFrame(ns.module, {
	UNIT_SPELLCAST_SENT = function(unit, target)
		if unit == "player" and not Readable(target) then castHiddenAt = GetTime() end
	end,
})
local function NameState(value)
	if Readable(value) then return value ~= "" and "readable" or "empty" end
	return Describe(value) == "<secret>" and "hidden" or "empty"
end
function ns.ProbeObjectName(id, guid, lootName)
	if objectNames >= OBJECT_NAMES_LOGGED then return end
	objectNames = objectNames + 1
	local softGUID, softName = UnitGUID("softinteract"), (UnitName("softinteract"))
	local loot = lootName and "readable" or castHiddenAt and GetTime() - castHiddenAt <= OPEN_CAST_SECONDS and "hidden" or "empty"
	local soft = Readable(softGUID) and (softGUID == guid and "match" or "other") or NameState(softGUID) == "hidden" and "hidden" or "none"
	local softState, same = NameState(softName), "-"
	if loot == "readable" and softState == "readable" then same = lootName == softName end
	log.working("object name", "id", id, "loot_name", loot, "soft_guid", soft, "soft_name", softState, "same", same,
		"instance", (InstanceID()))
end

-- Whether a quest with a recipe reward is given or finished by anything but a creature, an object above all: such a
-- quest is said by its title (docs/design.md, "Known gaps"). Names and GUIDs are never logged, only the GUID's type.
local questGivers = {} -- [questID] = true once logged this session
function ns.ProbeQuestGiver(event, questID, guid, unitType, giverItem)
	if unitType == "Creature" or questGivers[questID] then return end
	questGivers[questID] = true
	local name = UnitName("questnpc")
	log.working("quest giver", "event", event, "type", unitType or (Describe(guid) == "<secret>" and "hidden" or "none"),
		"name_readable", Readable(name) and name ~= "", "giver_item", giverItem ~= nil, "instance", (InstanceID()))
end

-- Where the cursor goes when it leaves the made item. After a d-pad move the outgoing callbacks name the direction; any
-- other move is named "other" a frame after the made item is deselected.
function ns.WatchMadeItem(nav, output)
	local noted = false
	if not (SmartNavigation_RegisterOutgoingDirNavCallback and SMART_NAV_INPUT_DIRECTION) or InCombatLockdown() then return end
	local function Left(dir)
		local to = SmartNavigation.currentButton
		log.working("made left", "dir", dir, "to", to and (to.navKind or to.index) or "none")
	end
	for name, direction in pairs(SMART_NAV_INPUT_DIRECTION) do
		SmartNavigation_RegisterOutgoingDirNavCallback(output, direction, function()
			noted = true
			Left(name)
		end)
	end
	output.OnSmartNavDeselect = function()
		nav:Left()
		noted = false
		RunNextFrame(function() if not noted then Left("other") end end)
	end
end

handlers.PLAYER_ENTERING_WORLD = MeasureClosedRead

-- Read by Core.lua as the log starts. Their lines go to the log only, and the toolkit reports an error as a malfunction.
ns.workingEvents = {}
for event, handler in pairs(handlers) do
	ns.workingEvents[event] = function(...)
		logOnly = true
		local ok, problem = pcall(handler, ...)
		logOnly = nil
		if not ok then error(Describe(problem), 0) end
	end
end

-- Called by Core once saved data is loaded; an ADDON_LOADED callback here could run before it.
-- A scan from this game build is used from the session start, ahead of the seed.
function ns.UseKeptScan()
	local scan = ns.db.devScan
	if scan and scan.teaches and scan.build == select(2, GetBuildInfo()) then
		UseScan(scan)
	end
end

-- Seeding scan: every recipe item and the recipe it teaches (docs/dev.md, "Seeding").
local SCAN_FRAME_MS = 4 -- ms of work per frame
local SCAN_STEP = 500 -- IDs between clock checks
local SCAN_GAP = 50000 -- stop after this many IDs in a row with no item
local SCAN_CAP = 2000000
local LOAD_BATCH = 50 -- items requested per tick
local LOAD_INTERVAL = 0.1
local LOAD_TIMEOUT = 5 -- seconds to wait for the last answers
local NO_ANSWER = 0 -- saved for an item the game never answered
local ITEM_LIMIT = 10000 -- more than this means the walk went wrong; load nothing
local MISSING_LINES = 200 -- unlearned recipes without an item listed in the log

-- Only items that teach a recipe; nothing is written to the seed or the saved links.
function UseScan(scan)
	local scanned = {}
	for itemID, recipeID in pairs(scan.teaches) do
		if type(recipeID) == "number" and recipeID > 0 then
			scanned[itemID] = recipeID
		end
	end
	ns.scanned = scanned
	ns.ResetRecipeItems()
end

local scanning
-- Phase timings are kept in devScan.timing.
local scanStarted

local function Timing(scan)
	scan.timing = scan.timing or {}
	return scan.timing
end

local function Report(scan)
	scanning = nil
	local reportStart = debugprofilestop()
	local taught, known, none = {}, 0, 0
	for itemID, recipeID in pairs(scan.teaches) do
		if recipeID and recipeID ~= NO_ANSWER then
			taught[recipeID] = itemID
			known = known + 1
		elseif recipeID == false then
			none = none + 1
		end
	end
	log.working("scan items", "recipe_items", #scan.items, "teach", known, "teach_none", none,
		"unanswered", #scan.items - known - none)
	if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then
		Say(SCAN_NO_WINDOW)
		return
	end
	local profession = Professions.GetProfessionInfo()
	local unlearned, withItem, without = 0, 0, {}
	for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
		local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
		if info and not info.learned and C_TradeSkillUI.IsRecipeInSkillLine(recipeID, profession.professionID) then
			unlearned = unlearned + 1
			if taught[recipeID] then
				withItem = withItem + 1
			else
				table.insert(without, { recipeID, info.name or "?" })
			end
		end
	end
	log.working("scan profession", "name", profession.professionName or "?", "unlearned", unlearned,
		"with_item", withItem, "without_item", #without)
	table.sort(without, function(a, b) return a[1] < b[1] end)
	for index = 1, math.min(#without, MISSING_LINES) do
		log.working("scan no item", "id", without[index][1], "name", without[index][2])
	end
	-- Used at once as this session's layer, so the list redraws with the items it found.
	UseScan(scan)
	ns.SourcesChanged()
	local timing = Timing(scan)
	timing.reportMs, timing.totalSeconds = debugprofilestop() - reportStart, GetTime() - scanStarted
	timing.profession = profession.professionName
	Say(SCAN_DONE, withItem, unlearned, profession.professionName or UNKNOWN, timing.totalSeconds)
end

-- The faction and the specialization each recipe of the open profession asks for, kept with the scan for the seed: `faction`
-- as recipeFacts holds it, `spec` the made item's own line in this client's language, false for none of either. One
-- the client does not answer is left out, and the next scan asks it again.
local function ReadFacts(scan, after)
	local profession = ProfessionsFrame and ProfessionsFrame:IsShown() and Professions.GetProfessionInfo()
	if not profession then return after() end
	scan.faction, scan.spec = scan.faction or {}, scan.locale == GetLocale() and scan.spec or {}
	scan.locale = GetLocale()
	local waiting, asked = {}, 0
	local function ReadSpec(recipeID, itemID)
		local tooltip = C_TooltipInfo.GetItemByID(itemID)
		if not (tooltip and tooltip.lines and tooltip.lines[1]) then return end
		scan.spec[recipeID] = false
		for _, line in ipairs(tooltip.lines) do
			if ns.IsSpecializationLine(line) then scan.spec[recipeID] = line.leftText end
		end
	end
	local function ReadRecipe(recipeID)
		if scan.faction[recipeID] == nil then
			ns.GetRecipeFaction(recipeID)
			scan.faction[recipeID] = ns.db.recipeFacts.faction[recipeID] -- a line it cannot read is "none" for the session alone
		end
		if scan.spec[recipeID] ~= nil then return end
		local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
		if not schematic then return end
		local itemID = schematic.outputItemID
		if not itemID then
			scan.spec[recipeID] = false
			return
		end
		asked = asked + 1
		local answered = false
		local cancel = Item:CreateFromItemID(itemID):ContinueWithCancelOnItemLoad(function()
			answered, waiting[recipeID] = true, nil
			ReadSpec(recipeID, itemID)
		end)
		if not answered then waiting[recipeID] = cancel end
	end
	local recipes, at = {}, 0
	for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
		if C_TradeSkillUI.IsRecipeInSkillLine(recipeID, profession.professionID) then recipes[#recipes + 1] = recipeID end
	end
	local function Finish()
		local factions, specs, unread = 0, 0, 0
		for _, cancel in pairs(waiting) do cancel() end
		for _, recipeID in ipairs(recipes) do
			if scan.faction[recipeID] then factions = factions + 1 end
			if scan.spec[recipeID] then specs = specs + 1 end
			if scan.faction[recipeID] == nil or scan.spec[recipeID] == nil then unread = unread + 1 end
		end
		log.working("scan facts", "id", profession.professionID, "recipes", #recipes, "faction", factions, "specialization", specs, "unread", unread, "items_asked", asked)
		after()
	end
	local ticker
	ticker = C_Timer.NewTicker(LOAD_INTERVAL, function()
		local started = debugprofilestop()
		while at < #recipes and debugprofilestop() - started < SCAN_FRAME_MS do
			at = at + 1
			local ok, problem = pcall(ReadRecipe, recipes[at])
			if not ok then log.working("scan facts failed", "id", recipes[at], "problem", (Describe(problem))) end
		end
		if at >= #recipes then
			ticker:Cancel()
			C_Timer.After(next(waiting) and LOAD_TIMEOUT or 0, Finish)
		end
	end)
end

-- An item is asked once per build.
local function ReadTaught(scan)
	local pending = {}
	for _, itemID in ipairs(scan.items) do
		if scan.teaches[itemID] == nil then
			pending[#pending + 1] = itemID
		end
	end
	local timing = Timing(scan)
	timing.asked, timing.answered, timing.loadSeconds = #pending, 0, 0
	local function Facts()
		ReadFacts(scan, function()
			local ok, problem = pcall(Report, scan)
			if not ok then
				scanning = nil
				Say(SCAN_FAILED, Describe(problem))
			end
		end)
	end
	if #pending == 0 then return Facts() end
	local requested, answered, finished, started = 0, 0, false, GetTime()
	-- Loads still waiting at the end are cancelled, so no
	-- callback stays registered, and remembered as unanswered.
	local waiting = {}
	local function Finish()
		if finished then return end
		finished = true
		for itemID, cancel in pairs(waiting) do
			cancel()
			-- An item already loaded answers at once, before its cancel handle is stored.
			if scan.teaches[itemID] == nil then scan.teaches[itemID] = NO_ANSWER end
		end
		timing.answered, timing.loadSeconds = answered, GetTime() - started
		log.working("scan load", "asked", #pending, "answered", answered, "seconds", timing.loadSeconds)
		Facts()
	end
	local ticker
	ticker = C_Timer.NewTicker(LOAD_INTERVAL, function()
		for _ = 1, LOAD_BATCH do
			requested = requested + 1
			local itemID = pending[requested]
			if not itemID then
				ticker:Cancel()
				C_Timer.After(LOAD_TIMEOUT, Finish)
				return
			end
			local item = Item:CreateFromItemID(itemID)
			waiting[itemID] = item:ContinueWithCancelOnItemLoad(function()
				waiting[itemID] = nil
				-- An answer that still carries no data counts as none.
				local recipeID = ns.GetTaughtRecipe(itemID)
				scan.teaches[itemID] = recipeID == nil and NO_ANSWER or recipeID
				answered = answered + 1
				if answered == #pending then Finish() end
			end)
		end
	end)
end

local function WalkItems()
	local found = {}
	local id, lastItem, existing, cpu, started = 0, 0, 0, 0, GetTime()
	-- Each pass ends on the clock or on done, and done is certain by SCAN_CAP.
	local function Walk()
		local frameStart = debugprofilestop()
		local done = false
		while not done and debugprofilestop() - frameStart < SCAN_FRAME_MS do
			for _ = 1, SCAN_STEP do
				id = id + 1
				local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(id)
				if classID then
					existing, lastItem = existing + 1, id
					if classID == Enum.ItemClass.Recipe then
						found[#found + 1] = id
					end
				end
			end
			done = id - lastItem > SCAN_GAP or id >= SCAN_CAP
		end
		cpu = cpu + (debugprofilestop() - frameStart)
		return done
	end
	local ticker
	ticker = C_Timer.NewTicker(0, function()
		-- An error must end the walk, not repeat every frame.
		local ok, done = pcall(Walk)
		if ok and not done then return end
		ticker:Cancel()
		if not ok then
			scanning = nil
			Say(SCAN_FAILED, Describe(done))
			return
		end
		log.working("scan walk", "ids", id, "items", existing, "highest", lastItem, "recipe_items", #found,
			"work_ms", cpu, "seconds", GetTime() - started)
		-- Loading costs a server request per item, so start only when the count is believable.
		if #found == 0 or #found > ITEM_LIMIT then
			scanning = nil
			Say(SCAN_BAD_COUNT)
			return
		end
		ns.db.devScan = { build = select(2, GetBuildInfo()), items = found, teaches = {},
			timing = { walkMs = cpu, walkSeconds = GetTime() - started, walkedIDs = id } }
		ReadTaught(ns.db.devScan)
	end)
end

-- The item list and what each item teaches are kept per game
-- build, so a second profession asks the server nothing.
local function Scan()
	if scanning then
		Say(SCAN_BUSY)
		return
	end
	if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then
		Say(SCAN_NO_WINDOW)
		return
	end
	Say(SCAN_START, Professions.GetProfessionInfo().professionName or UNKNOWN)
	scanning, scanStarted = true, GetTime()
	local scan = ns.db.devScan
	if scan and scan.build == select(2, GetBuildInfo()) and scan.items and scan.teaches then
		-- The item walk is reused, so its cost here is nothing.
		Timing(scan).walkMs, Timing(scan).walkSeconds, Timing(scan).walkedIDs = 0, 0, 0
		ReadTaught(scan)
	else
		WalkItems()
	end
end

local ageFacts = false -- set by nofacts, for the logout
toolkit:EventFrame(ns.module, {
	PLAYER_LOGOUT = function()
		if ageFacts and ns.db.recipeFacts then ns.db.recipeFacts.build = 0 end
		-- Data of removed probes, so it does not stay in the saved file.
		if ns.db.devScan then ns.db.devScan.ranks = nil end
		ns.db.devHover, ns.db.devHoverLog, ns.db.devSpecLines, ns.db.devChatColors = nil, nil, nil, nil
		ns.db.devMade, ns.db.devMadeDone, ns.db.devTaught = nil, nil, nil
		-- A typed record keyed with its capture time is never replaced, so each stays until removed here.
		for key, record in pairs(ns.db.devLayout or {}) do
			if not record.view and key:find(" @ %d+%-%d+%-%d+ %d+:%d+:%d+$") then ns.db.devLayout[key] = nil end
		end
	end,
})

-- Each command logs the toolkit's header plus the open
-- profession, runs, then shows its lines; "log" only shows them.
local function ProfessionLine()
	local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
	local profession = page and page:IsVisible() and Professions.GetProfessionInfo()
	return { profession and ("profession %s (id %d) skill %d/%d"):format(profession.professionName or "?",
		profession.professionID or 0, profession.skillLevel or 0, profession.maxSkillLevel or 0)
		or "no open crafting page" }
end


local troubleshooting = {}

-- Development commands, each removed once its question is answered; perf backs the performance claims.
-- Item probe: saves an item's tooltip lines with every plain field, to learn what the game says about
-- items the addon cannot place yet (profession rank books first).
table.insert(troubleshooting, { "item", "Save an item's tooltip data to the log", function(text)
	local itemID = tonumber(text)
	if not itemID then
		return ns.toolkit:Debug("item probe needs=item_id example=\"/recipevacuum item 16083\"")
	end
	if not C_Item.IsItemDataCachedByID(itemID) then
		C_Item.RequestLoadItemDataByID(itemID)
		return ns.toolkit:Debug("item probe requested=true next=run_again")
	end
	local tooltip = C_TooltipInfo.GetItemByID(itemID)
	ns.db.devItems = ns.db.devItems or {}
	local lines = {}
	for index, line in ipairs(tooltip and tooltip.lines or {}) do
		local fields = {}
		for key, value in pairs(line) do
			if type(value) ~= "table" and type(value) ~= "function" then
				fields[#fields + 1] = key .. "=" .. tostring(value)
			end
		end
		table.sort(fields)
		lines[index] = table.concat(fields, " | ")
	end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
	local spellName, spellID = C_Item.GetItemSpell(itemID)
	lines[#lines + 1] = ("class %s subclass %s | item spell %s %s"):format(tostring(classID), tostring(subclassID),
		tostring(spellID), tostring(spellName))
	ns.db.devItems[itemID] = lines
	ns.toolkit:Debug(("item probe saved_lines=%d id=%d next=reload"):format(#lines - 1, itemID))
end, quiet = true })
-- Rank sources for this session only, so the list's rank rows and their details can be checked without visiting
-- trainers: Expert books with their vendors, Artisan Fishing's quest, and a trainer where the player stands for the
-- open profession's next rank, added over the recorded ones; running it again adds nothing more. Any other rank not
-- reached keeps what was recorded, else no mark.
local MOCK_BOOK_VENDORS = {
	-- item, npc, name, faction, uiMapID, x, y
	{ 16072, 3955, "Shandrina", "Alliance", 1440, 0.494, 0.670 },
	{ 16072, 12033, "Wulan", "Horde", 1443, 0.262, 0.698 },
	{ 16084, 2805, "Deneb Walker", "Alliance", 1417, 0.270, 0.588 },
	{ 16084, 13476, "Balai Lok'Wein", "Horde", 1445, 0.364, 0.304 },
}
-- As a witnessed use would record it: skill line, cap it raises from.
local MOCK_BOOK_RANKS = { [16072] = { 185, 150 }, [16084] = { 129, 150 } } -- Cooking, First Aid
-- Artisan Fishing: quest 6607 from Nat Pagle (npc 12919, both
-- factions) rewards spell 18248; skill line 356, from 225.
local MOCK_QUEST_RANK = { quest = 6607, npc = 12919, name = "Nat Pagle", map = 1445, x = 0.584, y = 0.600,
	skillLine = 356, fromCap = 225 }
local MOCK_TRAINER = -1 -- an NPC ID no creature has
-- The mock's NPCs and book sources, read through the two lookups it wraps; never saved.
local mockNPCs, mockItems
table.insert(troubleshooting, { "mockranks", "Add test rank sources for this session", function()
	local now = GetServerTime()
	if not mockNPCs then
		mockNPCs, mockItems = {}, {}
		local GetNPC, GetItemSources = ns.GetNPC, ns.GetItemSources
		function ns.GetNPC(npcID)
			return GetNPC(npcID) or mockNPCs[npcID]
		end
		function ns.GetItemSources(itemID)
			local list = GetItemSources(itemID)
			for _, observation in ipairs(mockItems[itemID] or {}) do list[#list + 1] = observation end
			return list
		end
	end
	wipe(mockItems)
	for _, row in ipairs(MOCK_BOOK_VENDORS) do
		local itemID, npcID, name, faction, mapID, x, y = unpack(row)
		mockNPCs[npcID] = { name = name, faction = faction, positions = { [mapID] = { x = x, y = y, seen = now } } }
		mockItems[itemID] = mockItems[itemID] or {}
		table.insert(mockItems[itemID], { kind = "vendor", npc = npcID, faction = faction, seen = now })
	end
	-- A session-only overlay, read over the saved records (ns.BandRanks), so a real rank learned meanwhile is never touched.
	ns.rankOverlay = {}
	local function Add(skillLine, fromCap)
		ns.rankOverlay[skillLine] = ns.rankOverlay[skillLine] or {}
		local sources = ns.rankOverlay[skillLine][fromCap] or { npcs = {}, items = {}, quests = {} }
		ns.rankOverlay[skillLine][fromCap] = sources
		return sources
	end
	for itemID, rank in pairs(MOCK_BOOK_RANKS) do
		Add(rank[1], rank[2]).items[itemID] = now
	end
	local quest = MOCK_QUEST_RANK
	mockNPCs[quest.npc] = { name = quest.name, positions = { [quest.map] = { x = quest.x, y = quest.y, seen = now } } }
	Add(quest.skillLine, quest.fromCap).quests[quest.quest] = quest.npc
	local profession = ns.panel and ns.panel.profession
	local skillLine = profession and ns.RankLine(profession)
	local cap = skillLine and ns.RankCap(profession)
	local mapID, x, y = ns.GetPlayerLocation()
	local trainer = cap and ns.RankSpells(profession)[ns.NextBand(cap)] and x -- a next rank the game knows
	if trainer then
		mockNPCs[MOCK_TRAINER] = { name = ns.sourceTypes.trainer.label, positions = { [mapID] = { x = x, y = y, seen = now } } }
		Add(skillLine, cap).npcs[MOCK_TRAINER] = now
	end
	ns.SourcesChanged()
	ns.toolkit:Debug(("mock ranks added=expert_books,nat_pagle_quest trainer_line=%s from_cap=%s scope=session")
		:format(tostring(trainer and skillLine or "none"), tostring(trainer and cap or "none")))
end, quiet = true })

-- Drops the facts cache, so the next unlearned-recipe build runs cold.
-- Compare that build's "unlearned recipes" timing with one after a plain reload.
table.insert(troubleshooting, { "nofacts", "Age the recipe facts as a game update does, for a timing test", function()
	ageFacts = true -- as the session ends, or this session would drop them and answer from memory
	ns.toolkit:Debug("facts aged=true next=reload")
end, quiet = true })
table.insert(troubleshooting, { "perf", "Show how long the window and its lookups took", function()
	local function Ms(value)
		return value and ("%.1f ms"):format(value) or NO_SAMPLE
	end
	for _, line in ipairs(PerfLines()) do
		Append(line)
	end
	Say(PERF_WINDOW, Ms(openMs))
	local timing = ns.db.devScan and ns.db.devScan.timing
	if timing and timing.totalSeconds then
		Say(PERF_SCAN, timing.profession or UNKNOWN, timing.totalSeconds, timing.walkMs or 0,
			timing.walkSeconds or 0, timing.walkedIDs or 0)
		Say(PERF_REQUESTS, timing.asked or 0, timing.answered or 0, timing.loadSeconds or 0, timing.reportMs or 0)
	else
		Say(PERF_NO_SCAN)
	end
end })
-- Layout measuring: Blizzard's profession window and our panel, each element relative to its pane's
-- own top-left in the pane's own scale, read only (tools/layout-diff.lua prints the differences).

local function Number(value)
	if type(value) == "number" and Readable(value) then return value end
end

-- The object may not have the method, or may hold a secret.
local function Read(object, method, ...)
	if not (object and object[method]) then return end
	local ok, first, second, third, fourth = pcall(object[method], object, ...)
	if ok and Readable(first) then return first, second, third, fourth end
end

local function ScaleOf(region)
	return Number(Read(region, "GetEffectiveScale") or Read(Read(region, "GetParent"), "GetEffectiveScale"))
end

local function Path(root, path)
	local value = root
	for key in path:gmatch("[^.]+") do
		if type(value) ~= "table" then return end
		value = value[key]
	end
	return value
end

-- From the pane's top-left (y grows downward), in the pane's scale, plus text or art facts.
local function Measure(region, pane)
	if not (region and pane) then return { missing = true } end
	local scale, paneScale = ScaleOf(region), ScaleOf(pane)
	local left, top, width, height = Number(Read(region, "GetLeft")), Number(Read(region, "GetTop")),
		Number(Read(region, "GetWidth")), Number(Read(region, "GetHeight"))
	local paneLeft, paneTop = Number(Read(pane, "GetLeft")), Number(Read(pane, "GetTop"))
	if not (scale and paneScale and left and top and width and height and paneLeft and paneTop) then return { missing = true } end
	local result = { left = (left * scale - paneLeft * paneScale) / paneScale, top = (paneTop * paneScale - top * scale) / paneScale,
		width = width * scale / paneScale, height = height * scale / paneScale, shown = Read(region, "IsShown") and true or false }
	if Read(region, "IsObjectType", "FontString") then
		local object = Read(region, "GetFontObject")
		local _, size, flags = Read(region, "GetFont")
		result.fontObject = Read(object, "GetName") or "?"
		result.fontSize, result.fontFlags = Number(size), flags or ""
		local stringWidth, stringHeight = Number(Read(region, "GetStringWidth")), Number(Read(region, "GetStringHeight"))
		result.stringWidth = stringWidth and stringWidth * scale / paneScale
		result.stringHeight = stringHeight and stringHeight * scale / paneScale
		result.lines = Number(Read(region, "GetNumLines"))
		result.justifyH, result.justifyV = Read(region, "GetJustifyH"), Read(region, "GetJustifyV")
		result.wrapWidth = result.width
		result.wordWrap = Read(region, "CanWordWrap") and true or false
	elseif Read(region, "IsObjectType", "Texture") then
		result.atlas = Read(region, "GetAtlas")
		local texture = Read(region, "GetTexture")
		result.texture = result.atlas == nil and (type(texture) == "string" or type(texture) == "number") and texture or nil
		-- The atlas's own size, and the slice margins only where it is nine-sliced.
		local info = result.atlas and C_Texture.GetAtlasInfo(result.atlas)
		result.atlasWidth, result.atlasHeight = info and info.width, info and info.height
		local cutLeft, cutTop, cutRight, cutBottom = Read(region, "GetTextureSliceMargins")
		if (Number(cutLeft) or 0) + (Number(cutTop) or 0) + (Number(cutRight) or 0) + (Number(cutBottom) or 0) > 0 then
			result.sliceLeft, result.sliceTop, result.sliceRight, result.sliceBottom = cutLeft, cutTop, cutRight, cutBottom
			result.sliceMode = Read(region, "GetTextureSliceMode")
		end
	end
	return result
end

local function ByTop(a, b)
	return (Number(Read(a, "GetTop")) or 0) > (Number(Read(b, "GetTop")) or 0)
end

local function ShownFrames(list)
	local found = {}
	for _, frame in ipairs(list) do
		if Read(frame, "IsShown") then found[#found + 1] = frame end
	end
	table.sort(found, ByTop)
	return found
end

-- The first two recipe rows with no heading between them, so their pitch is the row spacing alone.
local function AdjacentRows(rowList, headingList)
	for index = 1, #rowList - 1 do
		local upper, lower = Number(Read(rowList[index], "GetTop")), Number(Read(rowList[index + 1], "GetTop"))
		local between = false
		for _, heading in ipairs(headingList) do
			local top = Number(Read(heading, "GetTop"))
			between = between or (top and upper and lower and top < upper and top > lower)
		end
		if not between then return rowList[index], rowList[index + 1] end
	end
	return rowList[1]
end

-- Split into headings and rows by the keys their templates declare.
local function BlizzardListFrames(scrollBox)
	local headings, rows = {}, {}
	if scrollBox and scrollBox.ForEachFrame then
		pcall(scrollBox.ForEachFrame, scrollBox, function(frame)
			if frame.SkillUps then rows[#rows + 1] = frame elseif frame.RankBar and frame.Label then headings[#headings + 1] = frame end
		end)
	end
	return ShownFrames(headings), ShownFrames(rows)
end

local function RegionBy(frame, atlas)
	if not (frame and frame.GetRegions) then return end
	for _, region in ipairs({ frame:GetRegions() }) do
		if region.GetAtlas and region:GetAtlas() == atlas then return region end
	end
end

-- Our frames to measure beside Blizzard's.
local function PanelParts()
	local panel = ns.panel
	local detail = panel and panel.Details
	local pins = detail and detail.Pins
	local area = panel and panel.List
	local frames = area and area.frames or {}
	local order, rows, headings = {}, {}, {}
	for index in pairs(frames) do order[#order + 1] = index end
	table.sort(order)
	for _, index in ipairs(order) do
		local list = frames[index].isRow and rows or headings
		list[#list + 1] = frames[index]
	end
	return { panel = panel, listArea = area, scroll = area and area.scroll, detailScroll = detail and detail.scroll, rankBar = panel and panel.DiscoveryBar, detail = detail, rows = rows, headings = headings,
		reagentRows = detail and detail.reagentRows, mapButton = pins and pins.mapButton or nil, mapMore = pins and pins.mapMore or nil }
end

local function LayoutRecord(parts, view)
	local page = ProfessionsFrame.CraftingPage
	local form, list, window = page.SchematicForm, page.RecipeList, ProfessionsFrame
	local record = { pairs = {} }
	local function Pair(pane, measure, blizzard, ours)
		record.pairs[#record.pairs + 1] = { pane = pane, measure = measure, blizzard = blizzard, ours = ours }
		for side, values in pairs({ blizzard = blizzard, ours = ours }) do
			if values.missing and not view then log.working("layout missing", "measure", measure, "side", side, "pane", pane) end
		end
	end
	local function Both(pane, measure, blizzardPane, blizzardRegion, oursPane, oursRegion)
		Pair(pane, measure, Measure(blizzardRegion, blizzardPane), Measure(oursRegion, oursPane))
	end

	local detail = parts.detail
	local function Detail(measure, blizzardRegion, oursRegion)
		Both("detail", measure, form, blizzardRegion, detail, oursRegion)
	end
	Detail("pane", form, detail)
	-- Blizzard draws the border whole; ours is nine-sliced.
	Detail("pane border", RegionBy(form, "common-insideframe"), detail.Border)
	Detail("pane art", form.Background, detail.Background)
	Detail("icon", form.OutputIcon, detail.Output)
	Detail("icon art", Path(form, "OutputIcon.Icon"), Path(detail, "Output.Icon"))
	Detail("icon border", Path(form, "OutputIcon.IconBorder"), Path(detail, "Output.IconBorder"))
	Detail("name", form.OutputText, detail.Name)
	Detail("requirement", form.OutputSubText, detail.Sub)
	Detail("Reagents label", Path(form, "Reagents.Label"), detail.ReagentsLabel)
	local slots = Read(form, "GetSlotsByReagentType", Enum.CraftingReagentType.Basic) or Read(form, "GetSlots") or {}
	local buttons = {}
	for _, slot in ipairs(ShownFrames(slots)) do buttons[#buttons + 1] = slot end
	local mine = ShownFrames(parts.reagentRows)
	local last
	for index = 1, math.max(#buttons, #mine) do
		local slot, button = buttons[index], mine[index]
		Detail(("reagent %d icon"):format(index), slot and slot.Button, button)
		Detail(("reagent %d name"):format(index), slot and slot.Name, button and button.Text)
		last = index
	end
	-- Gaps and the bottom margin come from the same measured edges, so both sides use one rule.
	local function Edges(regions, pane)
		local edges = {}
		for index, region in ipairs(regions) do
			local box = Measure(region, pane)
			edges[index] = not box.missing and box or nil
		end
		return edges
	end
	local function Gaps(blizzardEdges, oursEdges, name)
		local function Value(edges, index)
			local first, second = edges[index], edges[index + 1]
			if first and second then return { height = second.top - (first.top + first.height) } end
			return { missing = true }
		end
		for index = 1, math.max(#blizzardEdges, #oursEdges, 2) - 1 do
			Pair("detail", name:format(index), Value(blizzardEdges, index), Value(oursEdges, index))
		end
	end
	local blizzardIcons, oursIcons = {}, {}
	for index = 1, last or 0 do
		blizzardIcons[index] = buttons[index] and buttons[index].Button
		oursIcons[index] = mine[index]
	end
	local blizzardEdges, oursEdges = Edges(blizzardIcons, form), Edges(oursIcons, detail)
	Gaps(blizzardEdges, oursEdges, "gap below reagent %d icon")
	local function Margin(edges, pane)
		local lowest = edges[last or 0]
		local paneBox = Measure(pane, pane)
		if not (lowest and not paneBox.missing) then return { missing = true } end
		return { height = paneBox.height - (lowest.top + lowest.height) }
	end
	Pair("detail", "bottom content margin", Margin(blizzardEdges, form), Margin(oursEdges, detail))
	local action = parts.mapMore and parts.mapMore:IsShown() and parts.mapMore or parts.mapButton
	Both("detail", "action button", form, page.CreateButton, detail, action)

	local area = parts.listArea
	local function List(measure, blizzardRegion, oursRegion)
		Both("list", measure, list, blizzardRegion, area, oursRegion)
	end
	List("pane", list, area)
	List("scroll area", list.ScrollBox, parts.scroll)
	List("scroll bar", list.ScrollBar, parts.scroll.ScrollBar)
	local blizzardHeadings, blizzardRows = BlizzardListFrames(list.ScrollBox)
	local oursHeadings, oursRows = ShownFrames(parts.headings), ShownFrames(parts.rows)
	List("heading", blizzardHeadings[1], oursHeadings[1])
	List("heading text", blizzardHeadings[1] and blizzardHeadings[1].Label, oursHeadings[1] and oursHeadings[1].Label)
	List("first row", blizzardRows[1], oursRows[1])
	List("row text", blizzardRows[1] and blizzardRows[1].Label, oursRows[1] and oursRows[1].Label)
	local function Inset(frame)
		local box, text = Measure(frame, list), Measure(frame and frame.Label, list)
		if box.missing or text.missing then return { missing = true } end
		return { left = text.left - box.left, top = text.top - box.top }
	end
	local function InsetOurs(frame)
		local box, text = Measure(frame, area), Measure(frame and frame.Label, area)
		if box.missing or text.missing then return { missing = true } end
		return { left = text.left - box.left, top = text.top - box.top }
	end
	Pair("list", "heading text inset", Inset(blizzardHeadings[1]), InsetOurs(oursHeadings[1]))
	Pair("list", "row text inset", Inset(blizzardRows[1]), InsetOurs(oursRows[1]))
	local function Pitch(rowList, headingList, pane)
		local upper, lower = AdjacentRows(rowList, headingList)
		local first, second = Measure(upper, pane), Measure(lower, pane)
		if first.missing or second.missing then return { missing = true } end
		return { height = second.top - first.top }
	end
	Pair("list", "row-to-row pitch", Pitch(blizzardRows, blizzardHeadings, list), Pitch(oursRows, oursHeadings, area))

	-- The details' icon is the pane's own portrait, so it pairs with the window's.
	local rank = page.RankBar
	local function Rank(measure, blizzardRegion, oursRegion)
		Both("rank bar", measure, window, blizzardRegion, parts.panel, oursRegion)
	end
	Rank("bar", rank, parts.rankBar)
	Rank("bar art", rank.Background, parts.rankBar.Background)
	Rank("bar border", rank.Border, parts.rankBar.Border)
	Rank("bar fill", rank.Fill, parts.rankBar.Fill)
	Rank("bar text", Path(rank, "Rank.Text"), Path(parts.rankBar, "text"))
	-- The toggle against the link button it follows: the same square, and its place from the frames' lefts.
	Both("toggle", "button", window, page.LinkButton, window, Path(parts.panel, "Toggle"))
	Both("toggle", "square", window, Path(page, "LinkButton.Background"), window, Path(parts.panel, "Toggle.Background"))
	Both("toggle", "icon", window, Path(page, "LinkButton.Icon"), window, Path(parts.panel, "Toggle.Icon"))
	Both("portrait", "portrait", window, Path(window, "PortraitContainer.portrait"), parts.panel, Path(parts.panel, "PortraitContainer.portrait"))
	Both("portrait", "portrait box", window, Path(window, "PortraitContainer"), parts.panel, Path(parts.panel, "PortraitContainer"))
	Pair("portrait", "details icon against the window's portrait", Measure(Path(window, "PortraitContainer.portrait"), window),
		Measure(detail.Output, detail))
	return record
end

-- nil with the reason when the two are not both on screen with a recipe selected.
local function RecordLayout(view)
	local parts = PanelParts()
	local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
	-- The details are measured only while a recipe is selected in ours; the rest is measured either way.
	-- The overview tab's section edges, so our list and details can split where its bottom row starts.
	local book = ProfessionsFrame and ProfessionsFrame.BookPage
	if book and book:IsVisible() then
		-- The sections sit in the page's content frame (ProfessionsContentFrame).
		local content = book.ProfessionsContentFrame or book
		local found = 0
		for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1" }) do
			local region = content[key]
			if region then found = found + 1 end
			local scale = region and region:GetEffectiveScale()
			local top, bottom = region and region:GetTop(), region and region:GetBottom()
			log.working("layout edge", "name", "blizzard overview " .. key, "top", top and top * scale,
				"bottom", bottom and bottom * scale)
		end
		local scale = ProfessionsFrame:GetEffectiveScale()
		log.working("layout edge", "name", "blizzard window", "top", ProfessionsFrame:GetTop() * scale,
			"bottom", ProfessionsFrame:GetBottom() * scale)
		return { pairs = {}, profession = "overview", overview = found }
	end
	if not (page and page:IsVisible() and parts.panel and parts.panel:IsShown()) then
		return nil, "Open a profession, then run it again."
	end
	local profession = Professions.GetProfessionInfo()
	local started = debugprofilestop()
	local ok, record = pcall(LayoutRecord, parts, view)
	if not ok then
		return nil, "Layout failed: " .. tostring(record)
	end
	record.profession, record.professionID, record.time = profession.professionName or "?", profession.professionID, GetServerTime()
	record.build = select(2, GetBuildInfo())
	record.version = C_AddOns.GetAddOnMetadata(addonName, "Version")
	record.windowScale, record.panelScale = ProfessionsFrame:GetEffectiveScale(), parts.panel:GetEffectiveScale()
	-- On screen, in pixels from the bottom, so ours can be lined up with the crafting
	-- page's own sections by a script. Each is top and bottom, or nil when not shown.
	local function Edge(name, region)
		-- A texture has no scale of its own: its frame's.
		local scale = region and (region.GetEffectiveScale and region:GetEffectiveScale() or region:GetParent():GetEffectiveScale())
		local shown = region and region:IsVisible()
		local top, bottom = shown and region:GetTop(), shown and region:GetBottom()
		local left, right = shown and region:GetLeft(), shown and region:GetRight()
		record.edges[#record.edges + 1] = { name = name, top = top and top * scale, bottom = bottom and bottom * scale,
			left = left and left * scale, right = right and right * scale }
		-- A record taken by itself writes one line in all (below); the typed command also traces each edge.
		if not view then
			log.working("layout edge", "name", name, "top", top and top * scale, "bottom", bottom and bottom * scale,
				"left", left and left * scale, "right", right and right * scale)
		end
	end
	record.edges = {}
	local form = page.SchematicForm
	Edge("blizzard window", ProfessionsFrame)
	Edge("blizzard recipe list", page.RecipeList)
	Edge("blizzard recipe list rows", page.RecipeList and page.RecipeList.ScrollBox)
	Edge("blizzard schematic", form)
	Edge("blizzard reagents label", form and form.Reagents and form.Reagents.Label)
	Edge("blizzard create button", page.CreateButton)
	Edge("ours panel", parts.panel)
	Edge("ours rank bar", parts.rankBar)
	Edge("ours list", parts.listArea)
	Edge("ours list rows", parts.scroll)
	Edge("ours details", parts.detail)
	Edge("ours reagents label", parts.detail and parts.detail.ReagentsLabel)
	Edge("ours map pin", parts.mapButton and parts.mapButton:IsShown() and parts.mapButton or parts.mapMore)
	-- The map pin can be reported shown yet not seen: record every frame of ours over its
	-- centre, with level and strata, and the button's own regions, so what hides it is measured.
	local pin = parts.mapButton and parts.mapButton:IsShown() and parts.mapButton or parts.mapMore
	local x, y
	if pin and pin:IsVisible() and not view then
		x, y = pin:GetCenter()
		if not x then log.working("layout pin unplaced", "points", (pin:GetNumPoints())) end
	end
	if x then
		local function Walk(frame)
			for _, kid in ipairs({ frame:GetChildren() }) do
				if kid ~= pin and kid:IsVisible() then
					local left, right, top, bottom = kid:GetLeft(), kid:GetRight(), kid:GetTop(), kid:GetBottom()
					if left and right and top and bottom and x >= left and x <= right and y >= bottom and y <= top then
						log.working("layout pin cover", "type", kid:GetObjectType(), "level", kid:GetFrameLevel(),
							"strata", kid:GetFrameStrata(), "pin_level", pin:GetFrameLevel(), "pin_strata", pin:GetFrameStrata(),
							"parent_is_panel", kid:GetParent() == parts.panel, "debug", (kid:GetDebugName()))
					end
					Walk(kid)
				end
			end
		end
		Walk(parts.panel)
		for _, region in ipairs({ pin:GetRegions() }) do
			local isTexture = region:GetObjectType() == "Texture"
			log.working("layout pin region", "type", region:GetObjectType(), "shown", region:IsShown(),
				"alpha", region:GetAlpha(), "layer", (region:GetDrawLayer()), "width", region:GetWidth(), "height", region:GetHeight(),
				"atlas", isTexture and region:GetAtlas() or nil, "texture", isTexture and region:GetTexture() or nil,
				"text", not isTexture and region.GetText and region:GetText() or nil)
		end
	end
	local function Bar(name, bar)
		Edge(name .. " up arrow", bar and bar.Back)
		Edge(name .. " down arrow", bar and bar.Forward)
		Edge(name .. " track", bar and bar.Track)
	end
	Bar("blizzard list bar", page.RecipeList and page.RecipeList.ScrollBar)
	Bar("ours list bar", parts.scroll and parts.scroll.ScrollBar)
	Bar("ours details bar", parts.detailScroll and parts.detailScroll.ScrollBar)
	Edge("ours first heading", parts.headings and parts.headings[1])
	Edge("ours details box", parts.detail)
	Edge("blizzard list art", page.RecipeList and page.RecipeList.Background)
	Edge("blizzard list inset", page.RecipeList and page.RecipeList.BackgroundNineSlice)
	Edge("blizzard schematic border", RegionBy(form, "common-insideframe"))
	Edge("blizzard schematic art", form and form.Background)
	Edge("blizzard schematic nine slice", form and form.NineSlice)
	Edge("blizzard create all button", page.CreateAllButton)
	Edge("blizzard window bg", ProfessionsFrame.Bg)
	Edge("blizzard window nine slice", ProfessionsFrame.NineSlice)
	Edge("ours list clip", parts.listArea and parts.listArea.Clip)
	Edge("ours list art", parts.listArea and parts.listArea.Background)
	Edge("ours details border", parts.detail and parts.detail.Border)
	Edge("ours details art", parts.detail and parts.detail.Background)
	Edge("ours made item ring", parts.detail and parts.detail.Output)
	Edge("ours map pin", parts.mapButton)
	Edge("ours more places", parts.mapMore)
	Edge("ours panel bg", parts.panel and parts.panel.Bg)
	Edge("ours panel nine slice", parts.panel and parts.panel.NineSlice)
	-- The pieces of each gold border, so its inner boundary is a measure: the top edge's bottom, the
	-- bottom edge's top, the left edge's right and the right edge's left. Corners only for the windows.
	local function Pieces(name, nineSlice, withCorners)
		for _, piece in ipairs({ "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }) do
			Edge(name .. " " .. piece, type(nineSlice) == "table" and nineSlice[piece] or nil)
		end
		for _, piece in ipairs(withCorners and { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner" } or {}) do
			Edge(name .. " " .. piece, type(nineSlice) == "table" and nineSlice[piece] or nil)
		end
	end
	Pieces("blizzard window", ProfessionsFrame.NineSlice, true)
	Pieces("ours panel", parts.panel and parts.panel.NineSlice, true)
	Pieces("blizzard list inset", page.RecipeList and page.RecipeList.BackgroundNineSlice)
	Pieces("blizzard schematic", form and form.NineSlice)
	-- Frame level and strata decide what draws over the gold border; a texture takes its frame's.
	record.levels = {}
	local function Level(name, object)
		local frame = object and (object.GetFrameLevel and object or object.GetParent and object:GetParent())
		if frame then record.levels[name] = { level = frame:GetFrameLevel(), strata = frame:GetFrameStrata() } end
	end
	local detail = parts.detail
	Level("blizzard window", ProfessionsFrame)
	Level("blizzard window nine slice", ProfessionsFrame.NineSlice)
	Level("blizzard crafting page", page)
	Level("blizzard schematic", form)
	Level("ours panel", parts.panel)
	Level("ours panel nine slice", parts.panel and parts.panel.NineSlice)
	Level("ours panel glow", parts.panel and parts.panel.FrameGlow)
	Level("ours list", parts.listArea)
	Level("ours list rows", parts.scroll)
	Level("ours details", detail)
	Level("ours details art", detail and detail.Background)
	Level("ours details border", detail and detail.Border)
	Level("ours made item ring", detail and detail.Output)
	Level("ours map pin", parts.mapButton)
	ns.db.devLayout = ns.db.devLayout or {}
	record.recipe = parts.detail.recipeID and parts.detail.Name:GetText() or "no recipe selected"
	record.when = date("%Y-%m-%d %H:%M:%S")
	-- Keyed by view, or a typed record by profession and recipe, so a later record replaces the earlier one.
	record.view = view
	local key = view and ("view / " .. view) or (record.profession .. " / " .. record.recipe)
	ns.db.devLayout[key] = record
	local ms = debugprofilestop() - started
	toolkit:TimeMs(ns.module, "layout record", ms)
	log.working("layout recorded", "view", view, "ms", ms, "measures", #record.pairs + #record.edges)
	return record
end

table.insert(troubleshooting, { "layout", "Record Blizzard's profession window and our panel layout", function()
	local record, reason = RecordLayout()
	if not record then return ns.toolkit:Debug("layout not_recorded reason=" .. LV(reason)) end
	if record.overview then
		return ns.toolkit:Debug(("layout overview recorded sections=%d next=logout"):format(record.overview))
	end
	ns.toolkit:Debug(("layout recorded measures=%d profession=%s next=reload"):format(#record.pairs, LV(record.profession)))
end, quiet = true })

-- The layout is also recorded by itself, once a session for each view named here, a frame after it is fully drawn. Each
-- view's `ready` only reads the panel.
local function PanelPart(key)
	local panel = ns.panel
	return panel and panel:IsShown() and panel[key]
end
local LAYOUT_VIEWS = {
	{ name = "empty", ready = function()
		local list = PanelPart("List")
		return list and list.scroll.revealed and list.empty:IsShown() or false
	end },
	-- A recipe chosen, the details filled and every reagent's item data arrived, no menu over them.
	{ name = "details", ready = function()
		local list, detail = PanelPart("List"), PanelPart("Details")
		return list and detail and list.scroll.revealed and not list.empty:IsShown() and detail:IsShown() and detail.recipeID
			and next(detail.itemWait) == nil and not (detail.Pins.placeMenu and detail.Pins.placeMenu:IsShown()) and true or false
	end },
	{ name = "places", ready = function()
		local detail = PanelPart("Details")
		return detail and detail.Pins.placeMenu and detail.Pins.placeMenu:IsShown() or false
	end },
}
-- Its timing reaches 8.3 ms in a session (Deck, 0ce4a4a) and no slow frame names it: each new longest run says where it ran.
local longestIgnore = 3
hooksecurefunc(ns.NavigationMixin, "ApplyIgnore", function(nav)
	if nav.ms <= longestIgnore then return end
	longestIgnore = nav.ms
	log.working("nav ignore longest", "ms", nav.ms, "zone", nav.zone, "marked", nav.marked, "combat", nav.combat, "shown", (nav.panel:IsShown()))
end)

-- When the toolkit takes a picture, by the test page's step. A step whose proof is off the screen by the time its line is
-- written has no row: an auto-looted window is gone.
ns.toolkit:PictureWhen(ns.module, {
	{ "rv-close", "panel left", to = "toggle", moved = true },
	{ "rv-close-lost", "panel left", to = "toggle", moved = false },
})

-- The game's own refusal of a move it cannot trust (EnsureIsSecure), logged
-- with what the cursor was on, so a Deck run shows whether a move onto one of
-- the window's frames was refused.
if DisplayInterfaceActionBlockedMessage then
	local lastBlocked = -math.huge
	hooksecurefunc("DisplayInterfaceActionBlockedMessage", function()
		-- One refused move repeats the message up to 385 times in three seconds (Deck, 71346): a line for each burst.
		local quiet = GetTime() - lastBlocked
		lastBlocked = GetTime()
		if quiet < 1 then return end
		local cursor, panel = SmartNavigation and SmartNavigation.currentButton, ns.panel
		log.working("action blocked", "index", cursor and cursor.index or 0, "recipe", cursor and cursor.recipe and cursor.recipe.recipeID or 0,
			"frames", panel and panel.List.made or 0, "first", panel and panel.List.low or 1, "last", panel and panel.List.high or 0)
	end)
end
local check = ns.NewViewRecorder(LAYOUT_VIEWS, function(view)
	return not InCombatLockdown() and RecordLayout(view) ~= nil
end, function() return not InCombatLockdown() end, RunNextFrame, function(view, tries) -- combat is a wait, not a failed try
	log.working("layout gave up", "view", view, "tries", tries)
end)
-- After each step that can finish a view.
for _, hook in ipairs({ { ns.PanelMixin, "Update" }, { ns.ListMixin, "ShowEmpty" },
	{ ns.DetailsMixin, "Fill" }, { ns.PinsMixin, "Update" } }) do
	hooksecurefunc(hook[1], hook[2], check)
end
table.insert(troubleshooting, { "scan", "Find the recipe items for the open profession's recipes", Scan, quiet = true })

ns.commands = ns.commands or {}
for _, command in ipairs(troubleshooting) do
	local action, description, run = command[1], command[2], command[3]
	-- Quiet commands print to chat only, so the profession window stays in view.
	table.insert(ns.commands, { action = action, usage = command.usage, description = description, troubleshooting = true,
		run = command.quiet and run or toolkit:LoggedCommand(ns.module, action, run, ProfessionLine) })
end

-- The client reads saved variables after the addon's last file (this one) and before ADDON_LOADED,
-- so the gap between the two is that read, plus any other addon's files in between.
local filesDone = debugprofilestop()
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	toolkit:TimeMs(ns.module, "saved variables load", debugprofilestop() - filesDone)
end)
