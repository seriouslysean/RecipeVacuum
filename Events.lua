local _, ns = ...
local log = ns.module.log
local Readable = ns.toolkit.Readable

-- The seasonal event a vendor comes with, such as the Feast of Winter Veil: which one, its name and whether it is over
-- (docs/design.md, "Event vendors"). Only the calendar says so, and only once it is asked for, which shows no window.

local NEAR_DAYS = 7 -- an event's NPC stood in place two days before the calendar's date (Deck, 71619)
local MONTHS = 12
local HOLIDAY_FILTER = "calendarShowHolidays" -- the player's box in the calendar: off, no call names an event (Blizzard_Calendar/Camelot/CalendarFilterData.lua:6)
local BATTLEGROUND_FILTER = "calendarShowBattlegrounds"
local ANSWER = "CALENDAR_UPDATE_EVENT_LIST"

-- All of this session.
local near = {} -- the seasonal events within NEAR_DAYS of the answer: { id, starts, ends, today }
local asked, told = false, false -- told: the client sent its answer
-- sure: the answer held a holiday of any kind and no entry the client kept back. A battleground's comes every week, so an answer
-- with none is not whole. answered: what is over can show, as it can when the player hides the battlegrounds' holidays.
local sure, answered = false, false
local nameWanted, yearRead = false, false
local opened = {} -- [npcID] = true, once the player had the vendor's window open: it is there, whatever the calendar says
local logged = {} -- [npcID] = true, once its line is written
local waiting = {} -- [npcID] = whether it sells holiday goods, until the calendar is sure
local calendar

function ns.IsHolidayItem(itemID)
	local class, subclass = select(6, C_Item.GetItemInfoInstant(itemID))
	return class == Enum.ItemClass.Miscellaneous and subclass == Enum.ItemMiscellaneousSubclass.Holiday
end

local function EventName(eventID)
	local held = ns.db.eventNames[eventID]
	return held and held.locale == GetLocale() and held.name or nil
end

-- visit(eventID, info) for each seasonal event of a day, its name kept. Returns whether the day has a holiday of any kind, and
-- whether the client kept an entry back.
-- Months are counted from the one Blizzard's calendar shows.
local function ReadDay(year, month, day, visit)
	local shown, any, unread = C_Calendar.GetMonthInfo(), false, false
	local offset = (year - shown.year) * 12 + month - shown.month
	for index = 1, C_Calendar.GetNumDayEvents(offset, day) do
		local event = C_Calendar.GetDayEvent(offset, day, index)
		if not Readable(event) then
			unread = true
		elseif event.calendarType == "HOLIDAY" then
			any = true
			if ns.seed.events[event.eventID] then
				if not EventName(event.eventID) and Readable(event.title) then
					ns.db.eventNames[event.eventID] = { name = event.title, locale = GetLocale() }
				end
				if visit then visit(event.eventID, C_Calendar.GetHolidayInfo(offset, day, index) or {}) end
			end
		end
	end
	return any, unread
end

local function ReadNear()
	local today, held, any, unread = C_DateAndTime.GetCurrentCalendarTime(), {}, false, false
	near = {}
	for days = -NEAR_DAYS, NEAR_DAYS do
		local day = C_DateAndTime.AdjustTimeByDays(today, days)
		local dayAny, dayUnread = ReadDay(day.year, day.month, day.monthDay, function(eventID, info)
			if not held[eventID] then
				held[eventID] = { id = eventID, starts = info.startTime, ends = info.endTime }
				near[#near + 1] = held[eventID]
			end
			if days == 0 then held[eventID].today = true end
		end)
		any, unread = any or dayAny, unread or dayUnread
	end
	sure = any and not unread
	answered = sure or told and not unread and not GetCVarBool(BATTLEGROUND_FILTER)
end

-- CompareCalendarTime answers 1 when its second time is the later one.
local function IsOn(event)
	if not (event.starts and event.ends) then return event.today == true end
	local now = C_DateAndTime.GetCurrentCalendarTime()
	return C_DateAndTime.CompareCalendarTime(event.starts, now) >= 0 and C_DateAndTime.CompareCalendarTime(now, event.ends) > 0
end

-- A year's names once, a month a frame: a vendor only friends told of, or one met in another language, can come with an event
-- far off. Two months in one go took 5.3 ms (Deck, 71619).
local function ReadYear(ahead)
	yearRead = true
	local today = C_DateAndTime.GetCurrentCalendarTime()
	local months = today.year * 12 + today.month - 1 + ahead
	local year, month, shown = math.floor(months / 12), months % 12 + 1, C_Calendar.GetMonthInfo()
	for day = 1, C_Calendar.GetMonthInfo((year - shown.year) * 12 + month - shown.month).numDays do ReadDay(year, month, day) end
	if ahead + 1 < MONTHS then
		RunNextFrame(function() ReadYear(ahead + 1) end)
	else
		ns.FindsChanged()
	end
end

-- event: an ID, or false for a vendor read to come with none. A peer only fills in what this client has not read itself, and
-- the peer read last wins. Returns whether it is news.
function ns.NoteNPCEvent(npcID, event, fromPeer)
	local npc = ns.db.npcs[npcID]
	if not npc or event == nil then return false end
	local held, unverified = npc.event, npc.eventUnverified
	if held == event and (fromPeer or not unverified) or fromPeer and held ~= nil and not unverified then return false end
	npc.event, npc.eventUnverified = event, fromPeer
	return true
end

-- Asked only once the calendar is sure. One seasonal event on names the vendor's. Two leave it open, as nothing says which.
-- None on or near means the vendor stands there without one.
local function Weigh(npcID, sellsHolidayItems)
	local npc, on, count, verdict = ns.db.npcs[npcID], nil, 0, nil
	for _, event in ipairs(near) do
		if IsOn(event) then on, count = event.id, count + 1 end
	end
	if sellsHolidayItems and count == 1 then
		verdict = on
	elseif #near == 0 and npc and npc.event then
		verdict = false
	end
	local news = ns.NoteNPCEvent(npcID, verdict)
	if news or not logged[npcID] then
		logged[npcID] = true
		log.beta("event vendor", "npc", npcID, "holiday_items", sellsHolidayItems, "on", count, "near", #near, "event", verdict or "none",
			"changed", news)
	end
	if news then ns.MarkNPC(npcID) end
	return news
end

local function Read()
	if not GetCVarBool(HOLIDAY_FILTER) then return end
	local started = debugprofilestop()
	ReadNear()
	ns.toolkit:Time(ns.module, "calendar read", started)
	if sure then
		calendar:UnregisterEvent(ANSWER)
		for npcID, sellsHolidayItems in pairs(waiting) do Weigh(npcID, sellsHolidayItems) end
		wipe(waiting)
	end
	if not (sure or told) then return end
	ns.FindsChanged() -- what is over shows from now on
	if nameWanted and not yearRead then ReadYear(0) end
end

local function Answer()
	told = true
	Read()
end

calendar = ns.toolkit:EventFrame(ns.module, { [ANSWER] = Answer }, { later = { [ANSWER] = true } })

local function Ask()
	if asked then return end
	asked = true
	calendar:RegisterEvent(ANSWER)
	C_Calendar.OpenCalendar()
	RunNextFrame(Read) -- a client that kept the calendar over a reload sends no answer (Deck, 71619); never within a draw
end

-- Any vendor's window, its finds tracked or not.
function ns.NoteVendorOpened(npcID)
	if not npcID or opened[npcID] then return end
	opened[npcID] = true
	local npc = ns.GetNPC(npcID)
	if npc and npc.event then ns.FindsChanged() end
end

-- A visit to a vendor with a recipe. Returns whether what is known of it changed.
function ns.NoteEventVisit(npcID, sellsHolidayItems)
	local npc = ns.db.npcs[npcID]
	if not (npc and (sellsHolidayItems or npc.event)) then return false end
	if sure then return Weigh(npcID, sellsHolidayItems) end
	waiting[npcID] = sellsHolidayItems
	Ask()
	return false
end

-- The name of the event a vendor comes with, and whether it is over; nil for one with none. Until the calendar answers it is
-- not over.
function ns.SourceEvent(observation)
	local npc = observation.kind == "vendor" and ns.GetNPC(observation.npc)
	if not (npc and npc.event) or npc.eventUnverified and not ns.toolkit.TakesFriends(ns.options) then return nil end
	local over = answered and not opened[observation.npc]
	for _, event in ipairs(near) do
		if event.id == npc.event and IsOn(event) then over = false end
	end
	local name = EventName(npc.event)
	nameWanted = nameWanted or not name
	Ask()
	if not name and answered and not yearRead then
		yearRead = true
		RunNextFrame(function() ReadYear(0) end) -- never within a draw
	end
	return name or BATTLE_PET_SOURCE_7, over -- "World Event"
end
