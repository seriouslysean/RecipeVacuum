local _, ns = ...

-- Only Enum.ItemClass.Recipe items are kept, so other loot costs one item-class check.

local COORDINATE_PRECISION = 1000

local function Round(value)
	return math.floor(value * COORDINATE_PRECISION + 0.5) / COORDINATE_PRECISION
end

function ns.GetPlayerLocation()
	local mapID = C_Map.GetBestMapForUnit("player")
	local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
	if not position then
		return mapID
	end
	local x, y = position:GetXY()
	-- A position the client hides is no position: Round would do arithmetic on it.
	if not (ns.toolkit.Readable(x) and ns.toolkit.Readable(y)) then
		return mapID
	end
	mapID, x, y = ns.ZonePosition(mapID, x, y)
	return mapID, Round(x), Round(y)
end
local GetPlayerLocation = ns.GetPlayerLocation

local BUILD, INTERFACE, VERSION = ns.BUILD, ns.INTERFACE, ns.VERSION
local Readable, GUID = ns.toolkit.Readable, ns.toolkit.GUID
-- A hidden value is nil here: a bare test of one is a Lua error on this client.
local function Visible(value)
	return Readable(value) and value or nil
end

-- nil for anything but a creature, or when the client hides it.
local function TalkedNPCID()
	local unitType, npcID = GUID(UnitGUID("npc"))
	if unitType == "Creature" then return npcID end
end

-- nil when the client hides it (secret values); NoteVisit saves it only for an NPC with a recipe.
local function CurrentNPC()
	local npcID = TalkedNPCID()
	if not npcID then
		return nil
	end
	local seen = GetServerTime()
	local mapID, x, y = GetPlayerLocation()
	return { field = "npc", value = npcID, npcID = npcID, faction = (UnitFactionGroup("player")), seen = seen,
		name = Visible(UnitName("npc")), mapID = mapID, x = x, y = y, npcFaction = Visible((UnitFactionGroup("npc"))) }
end

-- Runs before the visit's first recipe is saved, new or not, so a known trainer still refreshes its position and a scan
-- cut short keeps whose recipes it read. A place or faction first read here goes out again with the finds that name the
-- NPC, which friends hold without it. Returns whether either was news.
function ns.NoteVisit(npc)
	local placed = ns.NoteNPC(ns.db.npcs, npc.npcID, npc.name, npc.mapID, npc.x, npc.y, npc.seen)
	local sided = ns.NoteNPCFaction(npc.npcID, npc.npcFaction)
	if not (placed or sided) then return false end
	for ref, bucket in pairs({ recipe = ns.db.found.recipes, item = ns.db.found.items }) do
		for id, observations in pairs(bucket) do
			for _, observation in ipairs(observations) do
				-- A drop goes out with its own place.
				if observation.npc == npc.npcID and observation.kind ~= "drop" then ns.MarkFind(observation, ref, id) end
			end
		end
	end
	return true
end

-- field identifies the source: object, container, fishing, zone, instance, quest or npc.
local function Source(field, value)
	return { field = field, value = value, faction = (UnitFactionGroup("player")), seen = GetServerTime() }
end

-- Compared on every sighting; a missing field keeps its
-- saved value. npc is a detail for quests (the giver).
local DETAIL_FIELDS = { "faction", "skill", "cost", "price", "limited", "spellID", "choice", "npc",
	"finisher", "giverItem", "map", "x", "y", "area", "instance" }

-- Recipes only seen before whose first source was just saved, by kind, for the announcement.
local located = {}

-- Returns whether the source is news, new here and not yet on the player's list, and whether anything besides the seen
-- time changed, which bumps the revision.
local function Save(bucket, id, kind, npc, details)
	local observations = ns.db.found[bucket][id]
	if not observations then
		observations = {}
		ns.db.found[bucket][id] = observations
	end
	local observation = ns.FindSource(observations, { kind = kind, [npc.field] = npc.value,
		map = details.map, area = details.area, instance = details.instance })
	local isNew = observation == nil
	if isNew then
		observation = { kind = kind, [npc.field] = npc.value }
		local class, race, level, skills = ns.toolkit.CharacterFacts()
		-- A level the client has not answered yet is left out: a peer refuses a row whose level is 0.
		observation.finderClass, observation.finderRace, observation.finderLevel = class, race, level > 0 and level or nil
		observation.finderSkills = skills ~= "" and skills or nil
		table.insert(observations, observation)
	end
	details.faction = npc.faction
	local changed = isNew
	if kind == "drop" then
		-- Each loot window is one more time seen. A repeat alone is not a new revision: farming would
		-- add one per kill, and every reply walks them. The count goes out with the next real change.
		observation.count = (observation.count or 0) + 1
	end
	for _, field in ipairs(DETAIL_FIELDS) do
		if details[field] ~= nil and observation[field] ~= details[field] then
			observation[field] = details[field]
			changed = true
		end
	end
	-- Asked once the giver is on it: a quest's is a detail.
	local news = isNew and not ns.WasListed(bucket, id, observation)
	if news and ns.Traces(bucket, id, observation, ns.VisibleLayers()) then located[kind] = (located[kind] or 0) + 1 end
	-- A sighting under a newer game or addon version goes out again: it is the only word a peer gets that the source
	-- still holds. By Interface, not build: builds move too often to send every find again for each.
	local renewed = observation.interface ~= INTERFACE or observation.version ~= VERSION
	-- Back after a whole read without it: stock that comes and goes. This sighting would hide that read.
	if npc.lastRead and observation.seen and observation.seen < npc.lastRead then observation.missed = npc.lastRead end
	-- Nothing is deleted on absence: a visit only refreshes seen time, build and versions.
	observation.seen, observation.build, observation.interface, observation.version = npc.seen, BUILD, INTERFACE, VERSION
	if changed or renewed then
		ns.MarkFind(observation, bucket == "items" and "item" or "recipe", id)
	end
	return news, changed
end

-- A source with no name is said by where the player stands, never as "Unknown".
local function InDungeon()
	local inInstance, instanceType = IsInInstance()
	return inInstance and (instanceType == "party" or instanceType == "raid") or false
end

-- Inside a dungeon, the name its drops' details show.
local function Here()
	if InDungeon() then
		return ns.DropPlaceName("instance", select(8, GetInstanceInfo()))
	end
	local mapID = C_Map.GetBestMapForUnit("player")
	local mapInfo = mapID and C_Map.GetMapInfo(mapID)
	return mapInfo and mapInfo.name
end

-- "from" a giver, "in" a place (docs/voice.md, "In and from"); chosen by which kind of value fills the slot.
local INTAKE = {
	giver = { line = ns.voice.intake, located = ns.voice.intakeLocated, locatedOne = ns.voice.intakeLocatedOne },
	place = { line = ns.voice.intakeIn, located = ns.voice.intakeInLocated, locatedOne = ns.voice.intakeInLocatedOne },
}

-- giver: the creature, NPC, object, container or quest the sources came from, nil when none may be shown; the line then says
-- the place, or where the player stands. The rest are the kinds whose first sources this visit traced.
local function Announce(count, giver, place, ...)
	local first = 0
	for index = 1, select("#", ...) do
		local kind = select(index, ...)
		first, located[kind] = first + (located[kind] or 0), nil
	end
	if count > 0 and ns.options.alertLevel ~= ns.ALERT.OFF then
		local lines = giver and INTAKE.giver or INTAKE.place
		local name = giver or place or Here() or GetRealZoneText() or UNKNOWN
		if first > 0 then
			local origins = math.min(first, count)
			ns.toolkit:Say(ns.module, origins == 1 and count > 1 and lines.locatedOne or lines.located, count, name, origins)
		else
			ns.toolkit:Say(ns.module, lines.line, count, name)
		end
	end
end

local function NotePendingItem(itemID)
	if not ns.db.itemRecipe[itemID] and not ns.GetSeededRecipe(itemID) then
		ns.db.pendingItems[itemID] = ns.db.pendingItems[itemID] or {}
	end
end

local function IsRecipeItem(itemID)
	return itemID ~= nil and ns.IsRecipeItem(itemID) ~= nil
end

-- Some NPCs teach recipes without the profession trainer flag, so a service counts
-- only when its spell belongs to a profession. The scan never sets a filter: a
-- filter change rebuilds Blizzard's trainer list (TRAINER_UPDATE), which flickers.
local TRAINER_SERVICE_TYPES = { "available", "unavailable", "used" }

-- Saved per account by NPC and service name: the name is only a key into what the tooltip said,
-- and the recipe is matched by the spell's ID. A trainer is read once, on any character.
local trainerMisses = {} -- "npcID:service name" = reads that gave no spell this session
local trainerJob

-- The first read of a trainer is a tooltip per service, so it runs in steps one frame apart.
-- A step ends before a tooltip would pass the 5 ms frame bar, so the budget is the bar less one tooltip:
-- about 1.5 ms a service, 23 to 33 ms a first read (Deck, build 71037).
local TRAINER_STEP_MS = 3
local TRAINER_MAX_RESTARTS = 5 -- the list changed under a scan this many times: stop, and the next update asks again
local FinishScan
local LearnedStep
local QueueLearned
-- Our own filter change fires TRAINER_UPDATE; those are counted and not taken for the player's change.
local LEARNED_SETTLE = 0.5 -- seconds
local ownWindow, ownUpdates

local function CachedSpell(npcID, name)
	local byName = ns.db.trainerSpells[npcID]
	return byName and byName[name]
end

-- Also returns the ms the read took and whether a tooltip was read. A tooltip's id is
-- a spell ID only when its type is Spell. One trainer's services of a name teach the
-- same spell; one that gave no spell is asked again only up to MAX_ITEM_ATTEMPTS.
local function ReadServiceSpell(npcID, name, index)
	local spellID = CachedSpell(npcID, name)
	if spellID then return spellID, 0, false end
	local key = npcID .. ":" .. name
	if (trainerMisses[key] or 0) >= ns.MAX_ITEM_ATTEMPTS then return nil, 0, false end
	local started = debugprofilestop()
	local tooltip = C_TooltipInfo.GetTrainerService(index)
	local ms = debugprofilestop() - started
	spellID = tooltip and tooltip.type == Enum.TooltipDataType.Spell and tooltip.id
	if spellID then
		local byName = ns.db.trainerSpells[npcID]
		if not byName then
			byName = {}
			ns.db.trainerSpells[npcID] = byName
		end
		byName[name] = spellID
	else
		trainerMisses[key] = (trainerMisses[key] or 0) + 1
		if trainerMisses[key] >= ns.MAX_ITEM_ATTEMPTS then
			ns.toolkit:Trace(ns.module, "trainer service skipped", "name", name, "npc", npcID, "misses", trainerMisses[key], "reason", "no_spell")
		end
	end
	return spellID, ms, true
end

local function EndTrainerJob(job)
	if trainerJob == job then trainerJob = nil end
end

-- A scan that ends early still saved what it read, so the visit's count and sources follow.
local function AbortTrainerJob(job, reason)
	if trainerJob ~= job then return end
	ns.toolkit:Trace(ns.module, "trainer scan stopped", "service", job.index, "of", job.services, "reason", reason, "kept_new", job.count)
	EndTrainerJob(job)
	FinishScan(job.count, job.npc, job.changed)
end

local function Skip(job, reason)
	job.skipped[reason] = (job.skipped[reason] or 0) + 1
end

local function SkippedPairs(skipped)
	local reasons, out = {}, {}
	for reason in pairs(skipped) do reasons[#reasons + 1] = reason end
	table.sort(reasons)
	for _, reason in ipairs(reasons) do
		out[#out + 1], out[#out + 2] = "skipped_" .. reason:gsub("[^%w]+", "_"):lower(), skipped[reason]
	end
	if #out == 0 then out[1], out[2] = "skipped", 0 end
	return out
end

-- Only read, never set.
local function HiddenTypes()
	local hidden = {}
	for _, serviceType in ipairs(TRAINER_SERVICE_TYPES) do
		if not GetTrainerServiceTypeFilter(serviceType) then
			hidden[#hidden + 1] = serviceType
		end
	end
	return #hidden > 0 and table.concat(hidden, ",") or "none"
end

-- Once a scan, through its restarts.
local function NoteTrainerVisit(job)
	if job.visited then return end
	job.visited = true
	job.changed = ns.NoteVisit(job.npc) or job.changed
end

local function ReadTrainerService(job, index)
	local npc = job.npc
	local name, serviceType, _, _, _, category = GetTrainerServiceInfo(index)
	if not name then
		Skip(job, "no name yet")
	elseif serviceType == "header" then
		Skip(job, "header")
	elseif index == job.stepIndex then
		Skip(job, "rank step")
	elseif not category or category == "" then
		Skip(job, "no category")
	else
		local _, skillRank = GetTrainerServiceSkillReq(index)
		local cost = GetTrainerServiceCost(index)
		local spellID, tooltipMs = ReadServiceSpell(npc.npcID, name, index)
		job.tooltipMs = job.tooltipMs + tooltipMs
		if not spellID then
			Skip(job, "no spell")
		elseif job.professionTrainer or C_TradeSkillUI.GetTradeSkillLineForRecipe(spellID) then
			-- Blizzard hides a learned row's cost and skill, so 0 on a
			-- "used" row is "not shown" and never saved over a real value.
			local details = { skill = skillRank, cost = cost }
			if serviceType == "used" then
				if not (skillRank and skillRank > 0) then details.skill = nil end
				if not (cost and cost > 0) then details.cost = nil end
			end
			NoteTrainerVisit(job)
			local news, updated = Save("recipes", spellID, "trainer", npc, details)
			job.line = job.line or ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(spellID))
			job.recipes = job.recipes + 1
			job.changed = job.changed or updated
			if news then job.count = job.count + 1 end
		else
			Skip(job, "not a profession")
		end
	end
end

local function TrainerStep(job)
	if trainerJob ~= job then return end -- the window closed or another trainer opened
	local started = debugprofilestop()
	-- The player changed a filter, or a purchase moved the list: the indices read so far are stale, so
	-- read again from the top. Services already read are in the spell cache, so a restart is cheap.
	if job.stale then
		job.stale = nil
		job.restarts = job.restarts + 1
		if job.restarts > TRAINER_MAX_RESTARTS then
			AbortTrainerJob(job, ("the list kept changing through %d restarts"):format(TRAINER_MAX_RESTARTS))
			return
		end
		ns.toolkit:Trace(ns.module, "trainer list changed", "service", job.index, "of", job.services, "restart", job.restarts)
		job.services, job.stepIndex = GetNumTrainerServices(), GetTrainerServiceStepIndex()
		job.index, job.first, job.recipes, job.tooltipMs = 1, 1, 0, 0
		wipe(job.skipped)
	end
	job.steps = job.steps + 1
	while job.index <= job.services and (job.index == job.first or debugprofilestop() - started < TRAINER_STEP_MS) do
		ReadTrainerService(job, job.index)
		job.index = job.index + 1
	end
	local stepMs = debugprofilestop() - started
	job.ms = job.ms + stepMs
	job.worstMs = math.max(job.worstMs, stepMs)
	--@debug@
	ns.PerfMs("trainer scan step", stepMs)
	--@end-debug@
	if job.index <= job.services then
		job.first = job.index
		RunNextFrame(function() TrainerStep(job) end)
		return
	end
	-- One step a frame: the rank read is a tooltip, the finish saves and redraws.
	local function Closing(name, work, after)
		RunNextFrame(function()
			if trainerJob ~= job then return end
			if job.stale then return TrainerStep(job) end
			local closeStart = debugprofilestop()
			work()
			local ms = debugprofilestop() - closeStart
			job.closingMs = job.closingMs + ms
			--@debug@
			ns.PerfMs("trainer scan " .. name, ms)
			--@end-debug@
			if after then after() end
		end)
	end
	Closing("rank", function()
		-- Blizzard's trainer window shows the next rank apart, as its skill step.
		if job.professionTrainer and ns.NoteTrainerRank(job.npc.npcID) then NoteTrainerVisit(job) end
	end, function()
		-- The job ends as its count is handed over: a visit that ends first finishes it itself, and says it at the close.
		RunNextFrame(function()
			if trainerJob ~= job then return end
			if job.stale then return TrainerStep(job) end
			local finishStart = debugprofilestop()
			FinishScan(job.count, job.npc, job.changed)
			EndTrainerJob(job)
			local ms = debugprofilestop() - finishStart
			--@debug@
			ns.PerfMs("trainer scan finish", ms)
			ns.PerfMs("trainer scan tooltips", job.tooltipMs)
			--@end-debug@
			ns.toolkit:Trace(ns.module, "trainer scan", "services", job.services, "steps", job.steps, "ms", job.ms,
				"tooltip_ms", job.tooltipMs or 0, "worst_step_ms", job.worstMs, "close_ms", job.closingMs, "finish_ms", ms,
				"recipes", job.recipes, "new", job.count, "filters_off", HiddenTypes(), "restarts", job.restarts,
				unpack(SkippedPairs(job.skipped)))
			QueueLearned(job.npc, job.recipes > 0, job.line)
		end)
	end)
end

-- Learned ("used") services: atomic one-frame passes, each with "used" on only
-- inside its own frame. A pass reads tooltips for as long as LEARNED_PASS_MS allows,
-- and always at least one, so it never starves (docs/design.md, "Trainers").
-- Each further pass costs two more filter calls, more than the tooltips it puts off (docs/design.md, "Trainers").
local LEARNED_PASS_MS = 20
local FRAME_BAR_MS = 5 -- the kit's frame bar; a pass whose filter calls alone are over it is the named atomic exception
local LEARNED_MAX_PASSES = 300 -- no trainer lists this many services
local learned = {} -- [npcID] = { attempts, done, visit }, this session only
-- A trainer read to the end is done for the account. Characters differ only in
-- which rows are hidden as learned, so a character asks again only when it knows
-- a recipe of that profession with no trainer source recorded since the read.
local function CharacterKey() return ns.Me() or 0 end

local function UnsourcedRev(line)
	local mine = ns.db.unsourcedKnown[CharacterKey()]
	local byLine = mine and line and mine[line]
	return byLine and byLine.rev or 0
end

local function HasTrainerSource(recipeID)
	for _, observation in ipairs(ns.db.found.recipes[recipeID] or {}) do
		if observation.kind == "trainer" then return true end
	end
	return false
end

-- True when it is new for this character, which makes done trainers of that profession ask once more.
function ns.NoteUnsourced(line, recipeID)
	if not line or HasTrainerSource(recipeID) then return false end
	local key = CharacterKey()
	local mine = ns.db.unsourcedKnown[key] or {}
	ns.db.unsourcedKnown[key] = mine
	local byLine = mine[line] or { rev = 0, ids = {} }
	mine[line] = byLine
	if byLine.ids[recipeID] then return false end
	byLine.ids[recipeID], byLine.rev = true, byLine.rev + 1
	return true
end
-- A read runs at most once per trainer window shown, so a pass that finds nothing
-- waits for a later visit instead of toggling the filter again when the scan finishes.
local visitSerial = 0
local learnedQueued -- one at a time
local learnedJob

local ownTimer, ownNpc

local function EndOwnWindow(reason)
	if not ownWindow then return end
	if ownTimer then ownTimer:Cancel() end
	ownTimer, ownWindow = nil, nil
	ns.toolkit:Trace(ns.module, "trainer updates", "npc", ownNpc, "count", ownUpdates or 0, "reason", reason, "used_filter", (GetTrainerServiceTypeFilter("used")))
end

-- Read only, to compare before and after our filter calls. No value may be nil: a hole in the list
-- shortens it, and the next key then lands where a value goes.
local function SelectionPairs(prefix)
	local window = ClassTrainerFrame
	local button = window and window.isFocused and SmartNavigation and SmartNavigation:GetCurrentButton()
	prefix = prefix or ""
	return { prefix .. "selection", GetTrainerSelectionIndex() or "-", prefix .. "window_service", window and window.selectedService or "-",
		prefix .. "focused", window and window.isFocused or false, prefix .. "cursor_service", button and button.displayIndex or "-" }
end

local function Joined(first, second)
	local out = {}
	for _, list in ipairs({ first, second }) do
		for index = 1, #list do out[#out + 1] = list[index] end
	end
	return out
end

local function AtTrainer(npc)
	return TalkedNPCID() == npc.npcID
end

local function LearnedState(npcID)
	local state = learned[npcID]
	if not state then
		state = { attempts = 0 }
		learned[npcID] = state
	end
	return state
end

-- The trainer is asked again on a later visit unless every service was read.
local function EndLearned(job, reason)
	if learnedJob ~= job then return end
	learnedJob, learnedQueued = nil, nil
	local state = job.state
	if reason == "done" then
		state.done = not job.gap or state.attempts >= ns.MAX_ITEM_ATTEMPTS
		if not job.gap then
			local read = ns.db.learnedReads[job.npc.npcID] or { revs = {} }
			read.line = job.line or read.line
			read.revs[CharacterKey()] = UnsourcedRev(read.line)
			ns.db.learnedReads[job.npc.npcID] = read
		end
	elseif reason == "the player shows learned services" then
		state.done = true -- the window lists them, so the scan reads them
	end
	if job.saved > 0 or job.rankSaved then job.changed = ns.NoteVisit(job.npc) or job.changed end
	FinishScan(job.count, job.npc, job.changed)
	-- Stays open a moment after the last pass, for the deferred updates.
	if ownWindow then
		if ownTimer then ownTimer:Cancel() end
		local timer
		timer = C_Timer.NewTimer(LEARNED_SETTLE, function()
			if ownTimer == timer then EndOwnWindow("settled") end
			ns.toolkit:Trace(ns.module, "trainer settled", "npc", job.npc.npcID, unpack(SelectionPairs()))
		end)
		ownTimer = timer
	end
	ns.toolkit:Trace(ns.module, "trainer read", "npc", job.npc.npcID, "result", reason, "passes", job.passes, "used", job.seen,
		"tooltips", job.tooltips, "tooltip_ms", job.tooltipMs, "cached", job.cached, "saved", job.saved, "new", job.count,
		"ms", job.ms, "worst_pass_ms", job.worstMs, "over_bar", job.exceptions, "bar_ms", FRAME_BAR_MS, "list_changes", job.restarts,
		"updates_inside", job.during, "updates_between", job.after, "attempt", state.attempts, "done", state.done and true or false,
		"rank", job.rank and job.rank.spell or (job.rank == false and "none" or "-"),
		unpack(SkippedPairs(job.skipped)))
end

local function LearnedStopReason(job)
	if not AtTrainer(job.npc) then return "the window closed or another trainer opened" end
	if InCombatLockdown() then return "combat" end
	if GetTrainerServiceTypeFilter("used") then return "the player shows learned services" end
	local shown = GetNumTrainerServices()
	if job.shown and shown ~= job.shown then
		-- The player changed a filter or bought something; the next
		-- pass walks the new list by name, so only the count is kept.
		job.restarts = job.restarts + 1
		ns.toolkit:Trace(ns.module, "trainer list moved", "npc", job.npc.npcID, "from", job.shown, "to", shown, "change", job.restarts)
		if job.restarts > TRAINER_MAX_RESTARTS then return ("the list kept changing through %d changes"):format(TRAINER_MAX_RESTARTS) end
	end
	if job.passes >= LEARNED_MAX_PASSES then return "the pass cap" end
end

-- Rows are named in the walk and read by index in the same
-- frame, because indices exist only while the filter is on.
local function LearnedPass(job)
	if learnedJob ~= job then return end
	local reason = LearnedStopReason(job)
	if reason then
		ns.toolkit:Trace(ns.module, "trainer read stopped", "npc", job.npc.npcID, "reason", reason)
		return EndLearned(job, reason)
	end
	local npc = job.npc
	local logging = ns.toolkit:IsLogging(ns.module)
	local selectionBefore = logging and SelectionPairs("before_") or {}
	job.passes = job.passes + 1
	job.after = job.after + (ownUpdates - job.updatesAtEnd)
	local updatesBefore = ownUpdates
	local started = debugprofilestop()
	SetTrainerServiceTypeFilter("used", true)
	local onMs = debugprofilestop() - started
	local tipMs, tooltips, cached, pending, resolved, processed = 0, 0, 0, 0, {}, 0
	local shownDuring, usedRows, left = 0, 0, 0
	local ok, failure = pcall(function()
		local stepIndex = GetTrainerServiceStepIndex()
		shownDuring = GetNumTrainerServices()
		local rows = {}
		for serviceIndex = 1, shownDuring do
			local name, serviceType, _, _, _, category = GetTrainerServiceInfo(serviceIndex)
			if serviceType == "used" then
				usedRows = usedRows + 1
				if not name then
					job.gap = true
					Skip(job, "no name yet")
				elseif serviceIndex == stepIndex or not category or category == "" then
					job.done[name] = true -- a rank, not a recipe
					-- Read while the filter is on. The step has no index once learned rows are hidden again.
					if serviceIndex == stepIndex and job.professionTrainer and job.rank == nil then
						local rank, unanswered = ns.ReadTrainerRank(serviceIndex)
						if unanswered then
							job.gap = true
							Skip(job, "no spell")
						else
							job.rank = rank or false
						end
					end
				elseif not job.done[name] then
					rows[#rows + 1] = { index = serviceIndex, name = name }
				end
			end
		end
		pending = #rows
		for _, row in ipairs(rows) do
			local spellID = CachedSpell(npc.npcID, row.name)
			if processed > 0 and tipMs >= LEARNED_PASS_MS then
				left = left + 1
			else
				processed = processed + 1
				if spellID then
					cached = cached + 1
				else
					local read, ms
					spellID, ms, read = ReadServiceSpell(npc.npcID, row.name, row.index)
					tipMs = tipMs + ms
					if read then tooltips = tooltips + 1 end
				end
				job.done[row.name] = true
				if spellID then
					local _, skillRank = GetTrainerServiceSkillReq(row.index)
					resolved[#resolved + 1] = { spellID = spellID, skill = skillRank, cost = GetTrainerServiceCost(row.index) }
				else
					job.gap = true
					Skip(job, "no spell")
				end
			end
		end
	end)
	local offStarted = debugprofilestop()
	local restored, restoreFailure = pcall(SetTrainerServiceTypeFilter, "used", false)
	local offMs = debugprofilestop() - offStarted
	local filterBack = GetTrainerServiceTypeFilter("used")
	local during = ownUpdates - updatesBefore
	job.during, job.updatesAtEnd = job.during + during, ownUpdates
	job.shown = GetNumTrainerServices()
	local atomicMs = debugprofilestop() - started
	if not ok then geterrorhandler()(failure) end
	if not restored then geterrorhandler()(restoreFailure) end
	if job.rank and not job.rankSaved then
		job.rankSaved = true
		ns.SaveTrainerRank(npc.npcID, job.rank)
		job.line, job.changed = job.line or job.rank.line, true
	end
	for _, row in ipairs(resolved) do
		if job.professionTrainer or C_TradeSkillUI.GetTradeSkillLineForRecipe(row.spellID) then
			job.line = job.line or ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(row.spellID))
			-- 0 is "not shown", never a value to save over a real one.
			local details = {}
			if row.skill and row.skill > 0 then details.skill = row.skill end
			if row.cost and row.cost > 0 then details.cost = row.cost end
			local news, updated = Save("recipes", row.spellID, "trainer", npc, details)
			job.saved = job.saved + 1
			job.changed = job.changed or updated
			if news then job.count = job.count + 1 end
		else
			Skip(job, "not a profession")
		end
	end
	local passMs = debugprofilestop() - started
	job.ms, job.worstMs = job.ms + passMs, math.max(job.worstMs, passMs)
	job.seen, job.tooltips, job.cached, job.tooltipMs = job.seen + #resolved, job.tooltips + tooltips, job.cached + cached, job.tooltipMs + tipMs
	--@debug@
	ns.PerfMs("trainer learned pass", passMs)
	--@end-debug@
	local exception = passMs - tipMs > FRAME_BAR_MS
	if exception then job.exceptions = job.exceptions + 1 end
	ns.toolkit:Trace(ns.module, "trainer pass", "n", job.passes, "npc", npc.npcID, "used", usedRows, "to_read", pending,
		"tooltips", tooltips, "cached", cached, "left", left, "filter_on_ms", onMs, "tooltip_ms", tipMs, "filter_off_ms", offMs,
		"window_ms", atomicMs, "ms", passMs, "atomic", exception and true or false,
		"updates_inside", during, "updates_between", job.after, "filter_back", filterBack and true or false,
		unpack(Joined(selectionBefore, logging and SelectionPairs("after_") or {})))
	if not ok or not restored or filterBack then
		return EndLearned(job, "an error")
	end
	-- A read begun on an empty list has no proof the list had arrived, so no row at all is no answer.
	if job.unproven and shownDuring == 0 then job.gap = true end
	if left > 0 then
		RunNextFrame(function() LearnedPass(job) end)
	else
		EndLearned(job, "done")
	end
end

-- Once per trainer and session, only when the player hides "used", at a
-- profession trainer, out of combat, and still there. hadRecipes: the scan
-- saved a recipe here (some NPCs teach recipes without the trainer flag).
function LearnedStep(npc, hadRecipes, line, unproven)
	if trainerJob or not AtTrainer(npc) then -- a running rescan queues this again at its end
		learnedQueued = nil
		return
	end
	local state = LearnedState(npc.npcID)
	if state.visit == visitSerial then
		ns.toolkit:Trace(ns.module, "trainer read skipped", "npc", npc.npcID, "reason", "read_this_visit", "attempt", state.attempts)
		learnedQueued = nil
		return
	end
	if state.done then
		learnedQueued = nil
		return
	end
	if not (IsTradeskillTrainer() or hadRecipes) then
		ns.toolkit:Trace(ns.module, "trainer read skipped", "npc", npc.npcID, "reason", "not_profession_trainer")
		learnedQueued = nil
		return
	end
	if InCombatLockdown() then
		ns.toolkit:Trace(ns.module, "trainer read skipped", "npc", npc.npcID, "reason", "combat")
		learnedQueued = nil
		return
	end
	if GetTrainerServiceTypeFilter("used") then
		state.done = true
		learnedQueued = nil
		return -- the window shows them, so the scan read them
	end
	state.attempts = state.attempts + 1
	state.visit = visitSerial
	if state.attempts > ns.MAX_ITEM_ATTEMPTS then
		state.done = true
		learnedQueued = nil
		ns.toolkit:Trace(ns.module, "trainer read skipped", "npc", npc.npcID, "reason", "attempts", "attempts", state.attempts - 1)
		return
	end
	local job = { npc = npc, line = line, unproven = unproven, state = state, professionTrainer = IsTradeskillTrainer(), done = {}, skipped = {},
		passes = 0, seen = 0, tooltips = 0, cached = 0, saved = 0, count = 0, changed = false, gap = false, ms = 0, worstMs = 0, tooltipMs = 0,
		exceptions = 0, restarts = 0, during = 0, after = 0, updatesAtEnd = 0 }
	learnedJob = job
	if ownTimer then ownTimer:Cancel() end
	ownTimer, ownWindow, ownUpdates, ownNpc = nil, true, 0, npc.npcID
	ns.toolkit:Trace(ns.module, "trainer read start", "npc", npc.npcID, "services", GetNumTrainerServices(),
		"attempt", state.attempts, unpack(ns.toolkit:IsLogging(ns.module) and SelectionPairs() or {}))
	LearnedPass(job)
end

function QueueLearned(npc, hadRecipes, line, unproven)
	if learnedQueued then return end
	-- No learned row can exist without the profession. Not kept as done, so a character who has it still reads.
	if line and not ns.GetProfessionCaps()[line] then
		ns.toolkit:Trace(ns.module, "trainer read skipped", "npc", npc.npcID, "reason", "no_profession", "line", line)
		return
	end
	local read = ns.db.learnedReads[npc.npcID]
	if not read and learned[npc.npcID] and learned[npc.npcID].done then return end -- this session's reads ran out on gaps
	if read then
		local rev, seen = UnsourcedRev(read.line or line), read.revs[CharacterKey()] or 0
		if rev <= seen then
			ns.toolkit:Trace(ns.module, "trainer read skipped", "npc", npc.npcID, "reason", "done", "line", read.line or line, "unsourced_rev", rev, "read_at", seen)
			return
		end
		ns.toolkit:Trace(ns.module, "trainer read again", "npc", npc.npcID, "new_unsourced", rev - seen, "line", read.line or line)
	end
	if read then learned[npc.npcID] = nil end -- a re-ask is a fresh read
	learnedQueued = npc.npcID
	RunNextFrame(function() LearnedStep(npc, hadRecipes, line, unproven) end)
end

--@debug@
local trainerShownAt -- until the visit's first list is read
--@end-debug@
local listUpdated = false -- an empty list after the window's own update is its answer, not a list still to come

-- False when the window has no services yet; the caller asks again on the next update.
local function RecordTrainer()
	if not ns.options.selfFound then
		return true
	end
	--@debug@
	local started = debugprofilestop()
	--@end-debug@
	local professionTrainer = IsTradeskillTrainer()
	local npc = CurrentNPC()
	if not npc then
		-- The client can hide the NPC's GUID at the show.
		ns.toolkit:Trace(ns.module, "trainer waits", "reason", "no_creature")
		return false
	end
	if trainerJob or learnedJob then
		ns.toolkit:Trace(ns.module, "trainer busy", "job", trainerJob and "scan" or "read")
		return true
	end
	local services = GetNumTrainerServices()
	--@debug@
	if services > 0 and trainerShownAt then
		ns.toolkit:Trace(ns.module, "trainer list", "npc", npc.npcID, "services", services, "wait_ms", (GetTime() - trainerShownAt) * 1000)
		trainerShownAt = nil
	end
	--@end-debug@
	if services == 0 then
		-- Still empty after the window's own update: the character knows all this trainer
		-- teaches and hides learned services, so the learned read is the whole visit.
		if listUpdated and professionTrainer and not GetTrainerServiceTypeFilter("used") then
			ns.toolkit:Trace(ns.module, "trainer list empty", "npc", npc.npcID)
			QueueLearned(npc, false, nil, true)
			return true
		end
		return false
	end
	local job = { npc = npc, professionTrainer = professionTrainer, index = 1, first = 1, services = services,
		-- A profession rank has no category.
		stepIndex = GetTrainerServiceStepIndex(), count = 0, recipes = 0, changed = false, steps = 0, ms = 0, worstMs = 0, tooltipMs = 0, closingMs = 0, restarts = 0, skipped = {} }
	trainerJob = job
	local hidden = HiddenTypes()
	if hidden ~= "none" then
		-- Services of a hidden type are not in the list, and
		-- their count is unknown without changing the filter.
		ns.toolkit:Trace(ns.module, "trainer filters", "off", hidden)
	end
	--@debug@
	ns.Perf("trainer scan start", started)
	--@end-debug@
	TrainerStep(job)
	return true
end

-- MERCHANT_UPDATE reads again, since a row's details can arrive after the window opens.
local missingItems = {}
local function RecordVendor()
	if not ns.options.selfFound then
		return 0
	end
	local npc = CurrentNPC()
	if not npc then
		return 0
	end
	local count, recipes = 0, 0
	local changed = false
	local items = GetMerchantNumItems()
	local whole = items > 0
	-- By filter, as one can hide stock: the client resets it on each opening to a value no source gives.
	local filter = GetMerchantFilter()
	local known = ns.db.npcs[npc.npcID]
	local last = known and known.reads and known.reads[filter]
	npc.lastRead = last and last.seen
	for index = 1, items do
		local itemID = GetMerchantItemID(index)
		if not itemID then whole = false end
		if IsRecipeItem(itemID) then
			local info = C_MerchantFrame.GetItemInfo(index)
			if not info then
				missingItems[itemID] = true
				whole = false
			end
			if info then
				NotePendingItem(itemID)
				if recipes == 0 then changed = ns.NoteVisit(npc) end
				local news, updated = Save("items", itemID, "vendor", npc, {
					spellID = info.spellID,
					price = info.price,
					limited = info.numAvailable >= 0,
				})
				recipes = recipes + 1
				changed = changed or updated
				if news then count = count + 1 end
			end
		end
	end
	-- A recipe of this vendor last seen before this read was not listed.
	local entry = whole and ns.db.npcs[npc.npcID]
	if entry then
		entry.reads = entry.reads or {}
		entry.reads[filter] = { seen = npc.seen, build = BUILD, version = VERSION }
	end
	return count, npc, items > 0, changed
end

-- Late names within the visit coalesce into one report; filter
-- changes also fire TRAINER_UPDATE, so wait for service names.
local SCAN_DELAY = 0.2
local frame
local record, timer, visitNPC
local newSources = 0

local function FinishVisit()
	if timer then
		timer:Cancel()
		timer = nil
	end
	if trainerJob then
		AbortTrainerJob(trainerJob, "the visit ended")
	end
	if learnedJob then
		ns.toolkit:Trace(ns.module, "trainer read stopped", "npc", learnedJob.npc.npcID, "reason", "visit_ended")
		EndLearned(learnedJob, "the visit ended")
	end
	EndOwnWindow("the visit ended")
	Announce(newSources, visitNPC and ns.NPCName(visitNPC.npcID), nil, "trainer", "vendor")
	newSources, visitNPC, record = 0, nil, nil
	wipe(missingItems)
	frame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
end

function FinishScan(count, npc, changed)
	if next(missingItems) then
		frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	else
		frame:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
	end
	if count > 0 then
		newSources, visitNPC = newSources + count, npc
	end
	if count > 0 or changed then
		ns.SourcesChanged()
	end
end

local function Scan()
	timer = nil
	wipe(missingItems)
	if record == RecordTrainer then
		return RecordTrainer()
	end
	--@debug@
	local perfStart = debugprofilestop()
	--@end-debug@
	local count, npc, ready, changed = record()
	--@debug@
	ns.Perf("vendor scan", perfStart)
	--@end-debug@
	FinishScan(count, npc, changed)
	return ready
end

local function OnVisitEvent(event, itemID)
	if event == "TRAINER_UPDATE" and ownWindow then
		ownUpdates = ownUpdates + 1
		return
	end
	if event == "TRAINER_SHOW" or event == "MERCHANT_SHOW" then
		FinishVisit()
		if event == "TRAINER_SHOW" then visitSerial, listUpdated = visitSerial + 1, false end
		--@debug@
		trainerShownAt = event == "TRAINER_SHOW" and GetTime() or nil
		--@end-debug@
		record = event == "TRAINER_SHOW" and RecordTrainer or RecordVendor
		if not ns.options.selfFound or Scan() then
			return
		end
	elseif (event == "TRAINER_CLOSED" and record == RecordTrainer)
		or (event == "MERCHANT_CLOSED" and record == RecordVendor) then
		FinishVisit()
	elseif trainerJob and (event == "TRAINER_UPDATE" or (event == "TRAINER_SERVICE_INFO_NAME_UPDATE" and trainerJob.skipped["no name yet"])) then
		-- A filter, a purchase or a late service name restarts a running scan from the top
		-- (read services cost no tooltip): the timer would find the job still running.
		trainerJob.stale = true
		return
	elseif not ((record == RecordTrainer and (event == "TRAINER_SERVICE_INFO_NAME_UPDATE" or event == "TRAINER_UPDATE"))
		or (record == RecordVendor and (event == "MERCHANT_UPDATE" or missingItems[itemID]))) then
		return
	elseif record == RecordTrainer then
		listUpdated = true
	end
	if record and not timer then
		timer = C_Timer.NewTimer(SCAN_DELAY, Scan)
	end
end

-- Measurement for the neutral house test (docs/design.md, "The other faction's vendors"). The AuctionHouse table
-- (1.60.1.71427) gives the faction houses DepositRate 5 and Blackwater 25, but no API names the house that is open.
-- Common trade goods and a vendor drink, one listing for 12 hours each.
local PROBE_ITEMS = { 2589, 4306, 2770, 2447, 2318, 159 }

local function BagItemDeposit()
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
			if location:IsValid() and C_AuctionHouse.IsSellItemValid(location, false) then
				local itemID = C_Item.GetItemID(location)
				return itemID, C_AuctionHouse.CalculateItemDeposit(location, 1, 1) or false,
					select(11, C_Item.GetItemInfo(itemID)) or false
			end
		end
	end
	return false, false, false
end

local function ProbeAuctionHouse()
	for _, itemID in ipairs(PROBE_ITEMS) do
		ns.toolkit:Trace(ns.module, "house deposit", "item", itemID,
			"deposit", C_AuctionHouse.CalculateCommodityDeposit(itemID, 1, 1) or false,
			"deposit_48h", C_AuctionHouse.CalculateCommodityDeposit(itemID, 3, 1) or false,
			"sell", select(11, C_Item.GetItemInfo(itemID)) or false)
	end
	local bagItem, bagDeposit, bagSell = BagItemDeposit()
	local tag, localized = UnitFactionGroup("npc")
	local pvpType, subZonePvP, zoneFaction = C_PvP.GetZonePVPInfo()
	ns.toolkit:Trace(ns.module, "house probe", "faction_tag", tag or "none", "faction_text", localized or "none",
		"reaction", UnitReaction("npc", "player") or false, "npc_pvp", UnitIsPVP("npc"),
		"classification", UnitClassification("npc") or false,
		"pvp_type", pvpType or false, "subzone_pvp", subZonePvP, "zone_faction", zoneFaction or false,
		"owned", C_AuctionHouse.GetNumOwnedAuctions(), "favorites", C_AuctionHouse.FavoritesAreAvailable(),
		"copper", C_AuctionHouse.SupportsCopperValues(), "auto_price", C_AuctionHouse.ShouldAutoPopulatePrice(),
		"bag_item", bagItem, "bag_deposit", bagDeposit, "bag_sell", bagSell)
end

-- Own auctioneers only: sharing them waits on cairn:y6259. The faction is the game's reading, false when it gives none;
-- which reading a Blackwater auctioneer gives is not yet measured (docs/design.md, "The other faction's vendors").
local function RecordAuctioneer()
	local npcID = TalkedNPCID()
	if not (npcID and ns.options.selfFound) then return end
	local faction = UnitFactionGroup("npc")
	-- Readable is false for nil too, and nil is a reading here.
	if faction ~= nil and not Readable(faction) then return end
	local mapID, x, y = GetPlayerLocation()
	if not (mapID and x) then return end
	mapID, x, y = ns.ZonePosition(mapID, x, y)
	local areas = C_MapExplorationInfo.GetExploredAreaIDsAtPosition(mapID, CreateVector2D(x, y))
	ns.db.auctioneers[npcID] = { faction = faction or false, map = mapID, x = x, y = y, area = areas and areas[1],
		seen = GetServerTime() }
	ns.toolkit:Trace(ns.module, "auctioneer", "npc", npcID, "faction", faction or "none", "map", mapID,
		"area", areas and areas[1] or false)
	ProbeAuctionHouse()
end

local visitHandlers = { AUCTION_HOUSE_SHOW = function() if ns.db then RecordAuctioneer() end end }
for _, event in ipairs({ "TRAINER_SHOW", "TRAINER_SERVICE_INFO_NAME_UPDATE", "TRAINER_UPDATE", "TRAINER_CLOSED", "MERCHANT_SHOW",
	"MERCHANT_UPDATE", "MERCHANT_CLOSED", "GET_ITEM_INFO_RECEIVED" }) do
	visitHandlers[event] = function(...)
		if ns.db then OnVisitEvent(event, ...) end
	end
end
-- The item event is asked for only while a scan waits on item data.
frame = ns.toolkit:EventFrame(ns.module, visitHandlers, { later = { GET_ITEM_INFO_RECEIVED = true } })

-- Sources come from GetLootSourceInfo; fishing is kept by zone.
local castTarget, castAt, lootRead
-- An object's name is the target of the cast that opened it. Opening, mining and herb
-- casts run at most about five seconds, so an older cast was at something else.
local OPEN_CAST_SECONDS = 6

local function DropPlace(mapID, x, y)
	if InDungeon() then
		return nil, select(8, GetInstanceInfo())
	end
	local areas = mapID and x and C_MapExplorationInfo.GetExploredAreaIDsAtPosition(mapID, CreateVector2D(x, y))
	return areas and areas[1], nil
end

-- A dungeon hides its corpses' names; an encounter's end lists its bosses by creature ID and name.
local bossNames = {} -- [creatureID] = name, for the session: a wipe's run back is a loading screen too

local function NoteBosses(units)
	local named, listed = 0, 0
	for _, entry in ipairs(Readable(units) and units or {}) do
		listed = listed + 1
		local unit = Visible(entry)
		local id, name = unit and Visible(unit.creatureID), unit and Visible(unit.creatureName)
		if id and name and name ~= "" then
			bossNames[id], named = name, named + 1
		end
	end
	ns.toolkit:Trace(ns.module, "encounter names", "readable", named > 0, "count", named, "units", listed)
end

-- When ENCOUNTER_END lists no readable bosses, the fight's own name still is (Deadmines, build 71139): it is held for the
-- creature that dropped a recipe the encounter's loot event names. The two events came in the same second, in either order.
local ENCOUNTER_LOOT_SECONDS = 5
local encounterNames = {} -- [encounterID] = name of a won encounter, for the session
local unnamedDrops = {} -- [itemID] = { id = creatureID, at = GetTime() }, the last unnamed dungeon creature it dropped from
local encounterLoot = {} -- [itemID] = { encounter = encounterID, at = GetTime() }, a loot event before its drop

-- Outside a dungeon a creature is asked for by ID: the client fills the name in its own language. An ask can come back
-- empty while the client loads the creature, so one with no answer is asked at once, then again after gaps that double
-- from LOOKUP_FIRST_GAP (1, 2, 4 ... 64 s, about two minutes in all), then its window closes for the session.
local CREATURE_LINK = "unit:Creature-0-0-0-0-%d-0000000000"
local LOOKUP_FIRST_GAP = 1 -- seconds between a creature's first ask and its second
local LOOKUP_ASKS = 8 -- asks in a creature's window: the first, and one after each of seven doubling gaps
local SHOWN_ASK_SECONDS = 30 -- after its window, a creature shown to the player is asked once more at most this often
local LOOKUPS_PER_FRAME = 2 -- a tooltip read each; a few keep a frame well under the 4 ms budget (List.lua)
-- [creatureID] = { asks = in its window, tries = in all, first = GetTime() of the first, due = GetTime() of the next,
-- closed = the window is over, shownAt = GetTime() of the last ask after it, again = one ask after it waits }, this session.
local lookups = {}
local lookupFrame, lookupTimer, passQueued
local lookupFailed = false -- the client refused the link once: no more asks this session
-- The open windows' numbers for one log line once they close: whether TOOLTIP_DATA_UPDATE could replace the timer.
local batch = { asked = 0, named = 0, unnamed = 0, longest = 0, updates = 0, matched = 0 }
local waitingData = {} -- [dataInstanceID] = true, of an ask still waiting
local watchingUpdates = false
-- Each dungeon's creatures that left it with no name, by instance ID, for its "Analysis complete!" line (docs/voice.md):
-- held in memory until said at a transition once none of them is still asked. open = [creatureID] = true while asked;
-- credits = [creatureID] = sources the drop lines counted from it; sources = the credits of those a lookup named;
-- named, fellBack, unnamed = its creatures by how their lookups ended. dungeonOrder: first dropped first.
local dungeons, dungeonOrder = {}, {}

local function NameTrace(id, route, result, attempt, had, first)
	ns.toolkit:Trace(ns.module, "creature name", "id", id, "route", route, "result", result, "attempt", attempt,
		"after_s", first and math.floor(GetTime() - first + 0.5) or 0, "had", had, "instance", (InDungeon()))
end

-- A fight can name a group of creatures, so its name is only held: it shows inside as nothing, and outside only if the
-- creature's lookups end with no name of its own (docs/data.md, "Observations").
local function NameFromEncounter(id, encounterID)
	local had, name = ns.NameStanding(ns.GetNPC(id)), encounterNames[encounterID]
	local result = not name and "hidden" or ns.NoteFightName(ns.db.npcs, id, name) and "held" or "kept"
	NameTrace(id, "encounter", result, 1, had)
end

local function NewLookup()
	return { asks = 0, tries = 0, due = 0 }
end

local function DungeonRun(instance)
	local run = dungeons[instance]
	if not run then
		run = { open = {}, credits = {}, sources = 0, named = 0, fellBack = 0, unnamed = 0 }
		dungeons[instance] = run
		table.insert(dungeonOrder, instance)
	end
	return run
end

-- A source the drop line counted from an unnamed creature in this dungeon; said once a lookup names the creature.
local function CreditDrop(instance, id)
	local credits = DungeonRun(instance).credits
	credits[id] = (credits[id] or 0) + 1
end

-- The creature's lookups ended: "named" by a lookup, "fellBack" to its fight's name, or "unnamed" (no name, or one it
-- got some other way). Only a lookup's name counts its sources.
local function EndDungeonCreature(id, outcome)
	for instance, run in pairs(dungeons) do
		if run.open[id] then
			run.open[id] = nil
			if outcome == "named" then run.sources = run.sources + (run.credits[id] or 0) end
			run.credits[id], run[outcome] = nil, run[outcome] + 1
			if not next(run.open) then
				ns.toolkit:Trace(ns.module, "dungeon names", "instance", instance, "named", run.named, "fell_back", run.fellBack,
					"unnamed", run.unnamed, "sources", run.sources)
			end
		end
	end
end

local function NoteUnnamedDrop(itemID, id, instance)
	if not lookups[id] or lookups[id].closed then lookups[id] = NewLookup() end -- each run out of a dungeon asks again
	lookups[id].dungeon, DungeonRun(instance).open[id] = true, true
	local loot = encounterLoot[itemID]
	if loot and GetTime() - loot.at <= ENCOUNTER_LOOT_SECONDS then
		encounterLoot[itemID] = nil
		return NameFromEncounter(id, loot.encounter)
	end
	unnamedDrops[itemID] = { id = id, at = GetTime() }
end

-- Encounter 0 came for an ordinary creature's rare item (docs/design.md, "Loot, quests and vendors").
-- The event comes for every looter in the group; only the player's own loot pairs with the player's drop.
local function OnEncounterLoot(encounterID, itemID, _, _, looter)
	encounterID, itemID, looter = Visible(encounterID), Visible(itemID), Visible(looter)
	local own = UnitName("player")
	if not (looter and Readable(own) and (looter == own or looter:match("^[^-]+") == own)) then return end
	if not (ns.db and encounterID and encounterID ~= 0 and IsRecipeItem(itemID)) then return end
	local drop = unnamedDrops[itemID]
	if drop and GetTime() - drop.at <= ENCOUNTER_LOOT_SECONDS then
		unnamedDrops[itemID] = nil
		NameFromEncounter(drop.id, encounterID)
	else
		encounterLoot[itemID] = { encounter = encounterID, at = GetTime() }
	end
end

local function OnEncounterEnd(encounterID, encounterName, _, _, success, units)
	encounterID, encounterName = Visible(encounterID), Visible(encounterName)
	if Visible(success) == 1 and encounterID and encounterName and encounterName ~= "" then
		encounterNames[encounterID] = encounterName
	end
	NoteBosses(units)
end

-- Ends the creature's window with no name: a fight's name held for it shows from now on. Returns whether one did.
local function CloseLookup(id, entry, now)
	entry.closed, entry.shownAt = true, now
	batch.unnamed = batch.unnamed + 1
	local npc = ns.db.npcs[id]
	local had = ns.NameStanding(npc)
	if had == "held" then
		ns.ShowFightName(npc)
		NameTrace(id, "fallback", "shown", entry.tries, had, entry.first)
	end
	if entry.dungeon then EndDungeonCreature(id, (had == "held" or had == "fallback") and "fellBack" or "unnamed") end
	return had == "held"
end

-- One ask of the client. Returns whether a shown name changed.
local function LookUp(id, entry, now)
	local again = entry.again
	entry.again, entry.tries = nil, entry.tries + 1
	if not again then
		entry.asks = entry.asks + 1
		if entry.asks == 1 then entry.first, batch.asked = now, batch.asked + 1 end
	end
	local had, result, shown = ns.NameStanding(ns.GetNPC(id)), "kept", false
	if had == "own" then
		lookups[id] = nil
		if not entry.closed then
			batch.named = batch.named + 1
			if entry.dungeon then EndDungeonCreature(id, "unnamed") end -- named some other way, not by its lookup
		end
	elseif lookupFailed then
		if not entry.closed then return CloseLookup(id, entry, now) end
		entry.shownAt = now
		return false
	else
		-- The link is made up from the ID, which no client documentation promises to accept.
		local ok, data = pcall(C_TooltipInfo.GetHyperlink, CREATURE_LINK:format(id))
		data = ok and Visible(data) or nil
		local lines = data and Visible(data.lines)
		local line = lines and Visible(lines[1])
		local text = line and line.leftText
		result = not ok and "error" or text == nil and "empty" or not Readable(text) and "hidden" or text == "" and "empty"
			or text == UNKNOWNOBJECT and "unknown"
			-- The client's own wait text while it loads the creature: never a name.
			or (text == RETRIEVING_DATA or text == RETRIEVING_ITEM_INFO) and "retrieving" or "named"
		if not ok then lookupFailed = true end
		if result == "named" then
			ns.NoteNPC(ns.db.npcs, id, text)
			lookups[id] = nil
			if not entry.closed then
				batch.named, batch.longest = batch.named + 1, math.max(batch.longest, now - (entry.first or now))
				if entry.dungeon then EndDungeonCreature(id, "named") end
			end
		else
			local dataID = data and Visible(data.dataInstanceID)
			if dataID then waitingData[dataID] = true end
			if again then
				entry.shownAt = now
			elseif entry.asks >= LOOKUP_ASKS or not ok then
				shown = CloseLookup(id, entry, now)
			else
				entry.due = now + LOOKUP_FIRST_GAP * 2 ^ (entry.asks - 1)
			end
		end
	end
	NameTrace(id, again and "shown" or "lookup", result, entry.tries, had, entry.first)
	return result == "named" or shown
end

-- Counted only while a lookup waits: whether the game's own signal could stand in for the timer.
local function WatchUpdates(on)
	if on == watchingUpdates or not lookupFrame then return end
	watchingUpdates = on
	if on then lookupFrame:RegisterEvent("TOOLTIP_DATA_UPDATE") else lookupFrame:UnregisterEvent("TOOLTIP_DATA_UPDATE") end
end

local function OnTooltipDataUpdate(dataInstanceID)
	batch.updates = batch.updates + 1
	local id = Visible(dataInstanceID)
	if id and waitingData[id] then batch.matched = batch.matched + 1 end
end

local Pass

local function QueuePass()
	if passQueued then return end
	passQueued = true -- the next frame, never inside the tooltip or list draw that asked
	RunNextFrame(function() Pass() end)
end

-- Inside a dungeon or in combat nothing is asked and no window is spent; leaving (PLAYER_ENTERING_WORLD,
-- PLAYER_REGEN_ENABLED) calls this again. One timer serves the whole queue, set for its next due ask.
local function Schedule()
	if lookupTimer then lookupTimer:Cancel() end
	lookupTimer = nil
	if not ns.db or InDungeon() or InCombatLockdown() then return WatchUpdates(false) end
	local now, soonest, open = GetTime(), nil, false
	for _, entry in pairs(lookups) do
		local due = entry.again and now or not entry.closed and entry.due
		if due then soonest = math.min(soonest or due, due) end
		open = open or not entry.closed
	end
	WatchUpdates(open)
	if not open and batch.asked > 0 then
		ns.toolkit:Trace(ns.module, "name lookups", "updates", batch.updates, "updates_matched", batch.matched, "asked", batch.asked,
			"named", batch.named, "unnamed", batch.unnamed, "longest_s", (math.floor(batch.longest + 0.5)))
		for key in pairs(batch) do batch[key] = 0 end
		wipe(waitingData)
	end
	if not soonest then return end
	if soonest <= now then
		QueuePass()
	else
		lookupTimer = C_Timer.NewTimer(soonest - now, function() Pass(soonest) end)
	end
end

-- at: when the timer was set for; a timer that fires a moment early still asks what it was set for.
function Pass(at)
	passQueued = nil
	if not ns.db or InDungeon() or InCombatLockdown() then return Schedule() end
	local now, asked, named = math.max(GetTime(), at or 0), 0, false
	for id, entry in pairs(lookups) do
		if asked < LOOKUPS_PER_FRAME and (entry.again or not entry.closed and entry.due <= now) then
			asked = asked + 1
			named = LookUp(id, entry, now) or named
		end
	end
	if named then ns.SourcesChanged() end
	Schedule()
end

-- At a transition (Heard.lua, SayHeard), one line for each dungeon none of whose creatures is still asked, first
-- dropped first, then forgotten; a dungeon still asking waits for a later transition. Its level is the shared line's.
function ns.SayDungeonNames()
	local index = 1
	while dungeonOrder[index] do
		local instance = dungeonOrder[index]
		local run = dungeons[instance]
		if next(run.open) then
			index = index + 1
		else
			table.remove(dungeonOrder, index)
			dungeons[instance] = nil
			local options = ns.options
			local result = run.sources == 0 and "nothing_named" or options.alertLevel == ns.ALERT.OFF and "alerts_off"
				or "said"
			ns.toolkit:Trace(ns.module, "dungeon line", "instance", instance, "count", run.sources, "result", result)
			if result == "said" then ns.toolkit:Say(ns.module, ns.voice.identified, run.sources, ns.DropPlaceName("instance", instance)) end
		end
	end
end

-- A creature a player is shown whose name this client did not read in its own language. After
-- its window it is asked once more at most every SHOWN_ASK_SECONDS, so a row the player looks at can still fill in.
function ns.QueueNameLookup(id)
	if ns.NameStanding(ns.GetNPC(id)) == "own" then return end
	local entry, now = lookups[id], GetTime()
	if not entry then
		lookups[id] = NewLookup()
	elseif entry.closed and not entry.again and now - entry.shownAt >= SHOWN_ASK_SECONDS then
		entry.again = true
	else
		return
	end
	QueuePass()
end

--@debug@
-- Whether the soft-interact unit names an object while it is looted; the loot path names one only by its opening cast's
-- target. Nothing here is saved or shown (Troubleshooting.lua, question "object name").
local OBJECT_NAMES_LOGGED = 30 -- lines a session
local objectNames, castHiddenAt = 0, nil
local function NameState(value)
	if Readable(value) then return value ~= "" and "readable" or "empty" end
	return ns.toolkit.Describe(value) == "<secret>" and "hidden" or "empty"
end
local function TraceObjectName(id, guid, lootName)
	if objectNames >= OBJECT_NAMES_LOGGED then return end
	objectNames = objectNames + 1
	local softGUID, softName = UnitGUID("softinteract"), (UnitName("softinteract"))
	local loot = lootName and "readable" or castHiddenAt and GetTime() - castHiddenAt <= OPEN_CAST_SECONDS and "hidden" or "empty"
	local soft = Readable(softGUID) and (softGUID == guid and "match" or "other") or NameState(softGUID) == "hidden" and "hidden" or "none"
	local softState, same = NameState(softName), "-"
	if loot == "readable" and softState == "readable" then same = lootName == softName end
	ns.toolkit:Trace(ns.module, "object name", "id", id, "loot_name", loot, "soft_guid", soft, "soft_name", softState, "same", same,
		"instance", (InDungeon()))
end
--@end-debug@

local function LootSource(guid)
	if not Readable(guid) then
		return nil
	end
	if IsFishingLoot() then
		local mapID, x, y = GetPlayerLocation()
		return mapID and Source("fishing", mapID), { map = mapID, x = x, y = y }, C_Spell.GetSpellName(ns.FISHING_SPELL_ID)
	end
	local unitType, id = GUID(guid)
	local mapID, x, y = GetPlayerLocation()
	if (unitType == "Creature" or unitType == "Vehicle") and id then
		-- The target's GUID and name can be secret (unit identity restricted); comparing one errors.
		local targetGUID = UnitGUID("target")
		local name = Readable(targetGUID) and targetGUID == guid and UnitName("target") or nil
		if not Readable(name) then name = nil end
		name = name or bossNames[id]
		ns.NoteNPC(ns.db.npcs, id, name, mapID, x, y, GetServerTime())
		local area, instance = DropPlace(mapID, x, y)
		return Source("npc", id), { map = mapID, x = x, y = y, area = area, instance = instance }, ns.NPCName(id)
	elseif unitType == "GameObject" and id then
		local name = castAt and GetTime() - castAt <= OPEN_CAST_SECONDS and castTarget or nil
		--@debug@
		TraceObjectName(id, guid, name)
		--@end-debug@
		ns.NoteNPC(ns.db.objects, id, name, mapID, x, y, GetServerTime())
		local area, instance = DropPlace(mapID, x, y)
		return Source("object", id), { map = mapID, x = x, y = y, area = area, instance = instance },
			name or ns.NameShown(ns.db.objects[id]) and ns.db.objects[id].name or nil
	elseif unitType == "Item" then
		local itemID = C_Item.GetItemIDByGUID(guid)
		return itemID and Source("container", itemID), {}, itemID and C_Item.GetItemNameByID(itemID)
	end
end

-- By time, so a roll on the same item adds nothing.
local lootedAt = {}

-- The character's level and skills for a find's log line, read only while a log is kept.
local function FinderPairs()
	if ns.toolkit:IsLogging(ns.module) then
		return "level", UnitLevel("player"), "skills", (select(4, ns.toolkit.CharacterFacts()))
	end
end

local function ReadLoot()
	if lootRead or not ns.db or not ns.options.selfFound then
		return
	end
	lootRead = true
	local counted, newItems, names, changed, unnamed = {}, {}, {}, false, false
	-- The drop line's count, each recipe item credited once to an unnamed dungeon creature it came from.
	local credited, announced = {}, ns.options.alertLevel ~= ns.ALERT.OFF
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotType(slot) == Enum.LootSlotType.Item and GetLootSlotLink(slot)
		local itemID = link and ns.IsRecipeItem(link)
		if itemID then
			local sources = { GetLootSourceInfo(slot) }
			for index = 1, #sources, 2 do
				local source, details, name = LootSource(sources[index])
				local unnamedHere = source and source.field == "npc" and details.instance
					and ns.NameStanding(ns.db.npcs[source.value]) ~= "own"
				if unnamedHere then NoteUnnamedDrop(itemID, source.value, details.instance) end
				local key = source and ("%d %s %s"):format(itemID, source.field, tostring(source.value))
				if not key then ns.toolkit:Trace(ns.module, "drop skipped", "item", itemID, "reason", "no_source") end
				if key and not counted[key] then
					counted[key] = true
					NotePendingItem(itemID)
					lootedAt[itemID] = GetTime()
					local news, updated = Save("items", itemID, "drop", source, details)
					ns.toolkit:Trace(ns.module, "drop kept", "item", itemID, "from", source.field, "id", source.value, "named", name ~= nil,
						"map", details.map, "area", details.area, "instance", details.instance, "new", news, FinderPairs())
					changed = changed or updated
					if news then
						newItems[itemID] = true
						-- A dungeon hides its creatures' names; the line names the place instead.
						if name then names[name] = true else unnamed = true end
						if unnamedHere and announced and not credited[itemID] then
							credited[itemID] = true
							CreditDrop(details.instance, source.value)
						end
					end
				end
			end
		end
	end
	local count, onlyName = 0, nil
	for _ in pairs(newItems) do count = count + 1 end
	for name in pairs(names) do onlyName = onlyName == nil and name or false end
	Announce(count, not unnamed and onlyName or nil, nil, "drop")
	if changed then
		ns.SourcesChanged()
	end
end

--@debug@
-- Whether a quest with a recipe reward is given or finished by anything but a creature, an object above all: such a
-- quest is said by its title (docs/design.md, "Known gaps"). Names and GUIDs are never logged, only the GUID's type.
local questGivers = {} -- [questID] = true once logged this session
local function TraceQuestGiver(event, questID, guid, unitType, giverItem)
	if ns.tester or unitType == "Creature" or questGivers[questID] then return end
	questGivers[questID] = true
	local name = UnitName("questnpc")
	ns.toolkit:Trace(ns.module, "quest giver", "event", event, "type", unitType or (ns.toolkit.Describe(guid) == "<secret>" and "hidden" or "none"),
		"name_readable", Readable(name) and name ~= "", "giver_item", giverItem ~= nil, "instance", (InDungeon()))
end
--@end-debug@

-- QUEST_DETAIL has the giver, QUEST_COMPLETE the finisher;
-- an item-started quest reports an Item GUID as giver.
local function ReadQuest(event)
	if not (ns.db and ns.options.selfFound) then
		return
	end
	local questID = GetQuestID()
	if not questID or questID == 0 then
		return
	end
	local details, questNPC = {}, nil
	local guid = UnitGUID("questnpc")
	local unitType, id = GUID(guid)
	if unitType then
		if unitType == "Creature" and id then
			local mapID, x, y = GetPlayerLocation()
			questNPC = { npcID = id, name = Visible(UnitName("questnpc")), mapID = mapID, x = x, y = y, seen = GetServerTime(),
				npcFaction = Visible((UnitFactionGroup("questnpc"))) }
			details[event == "QUEST_COMPLETE" and "finisher" or "npc"] = id
			-- A quest's place is where it is given; the turn-in may be elsewhere.
			if event == "QUEST_DETAIL" then details.map = mapID end
		elseif unitType == "Item" and event == "QUEST_DETAIL" then
			details.giverItem = C_Item.GetItemIDByGUID(guid)
		end
	end
	local count, changed = 0, false
	for _, kind in ipairs({ "reward", "choice" }) do
		local total = kind == "reward" and GetNumQuestRewards() or GetNumQuestChoices()
		for index = 1, total do
			local _, _, _, _, _, itemID = GetQuestItemInfo(kind, index)
			if IsRecipeItem(itemID) then
				--@debug@
				TraceQuestGiver(event, questID, guid, unitType, details.giverItem)
				--@end-debug@
				NotePendingItem(itemID)
				if questNPC then
					changed = ns.NoteVisit(questNPC)
					questNPC = nil
				end
				local rowDetails = CopyTable(details)
				rowDetails.choice = kind == "choice"
				local news, updated = Save("items", itemID, "quest", Source("quest", questID), rowDetails)
				changed = changed or updated
				if news then count = count + 1 end
			end
		end
	end
	local npcID = details.npc or details.finisher
	local giver = ns.NPCName(npcID) or details.giverItem and C_Item.GetItemNameByID(details.giverItem)
	-- A quest named for its reward reads as the recipe, so its title comes last.
	if not giver and not (npcID and InDungeon()) then giver = C_QuestLog.GetTitleForQuestID(questID) end
	Announce(count, giver, nil, "quest")
	if changed then
		ns.SourcesChanged()
	end
end

-- A roll names no creature, so the find is kept by its place,
-- saved a moment later so the player's own loot counts first.
local ROLL_SETTLE = 1 -- seconds
local ROLL_AFTER_LOOT = 120 -- a roll this soon after looting the same item is that drop

-- Inside a dungeon the dungeon is the whole place: what dropped it is unknown.
-- A roll on a drop the player already holds with its creature is saved, but is no news: the list shows the creature's.
local function SaveInstanceDrop(itemID, instance)
	NotePendingItem(itemID)
	local news, updated = Save("items", itemID, "drop", Source("instance", instance), { instance = instance })
	Announce(news and 1 or 0, nil, GetRealZoneText(instance), "drop")
	if updated then
		ns.SourcesChanged()
	end
end

local function ReadRoll(itemID, mapID, area, instance)
	if not (ns.db and ns.options.selfFound) then
		return
	end
	local looted = lootedAt[itemID]
	local skipped = looted and GetTime() - looted < ROLL_AFTER_LOOT and "looted" or not (mapID or instance) and "no_place" or nil
	ns.toolkit:Trace(ns.module, "roll read", "item", itemID, "instance", instance or false, "recorded", skipped == nil,
		"reason", skipped or (instance and "instance" or "zone"), "map", mapID or false, "area", area or false, FinderPairs())
	if skipped then
		return
	end
	if instance then
		return SaveInstanceDrop(itemID, instance)
	end
	NotePendingItem(itemID)
	-- An earlier roll with no area keeps none: its place is who it is, and a friend may hold it already.
	local news, updated = Save("items", itemID, "drop", Source("zone", mapID), { map = mapID, area = area })
	local mapInfo = C_Map.GetMapInfo(mapID)
	Announce(news and 1 or 0, nil, mapInfo and mapInfo.name, "drop")
	if updated then
		ns.SourcesChanged()
	end
end

lookupFrame = ns.toolkit:EventFrame(ns.module, {
	START_LOOT_ROLL = function(rollID)
		-- Read now: a roll everyone answers at once is gone, and its link with it, before the wait ends.
		local link = GetLootRollItemLink(rollID)
		--@debug@
		-- Every roll's shape, recipe or not; an error in the log line must not lose the roll.
		if ns.DevRoll and Readable(link) then pcall(ns.DevRoll, rollID, link) end
		--@end-debug@
		local itemID = Readable(link) and ns.IsRecipeItem(link)
		if itemID then
			-- The place too: the player can leave the dungeon before the wait ends.
			local mapID, x, y = GetPlayerLocation()
			local area, instance = DropPlace(mapID, x, y)
			C_Timer.After(ROLL_SETTLE, function() ReadRoll(itemID, mapID, area, instance) end)
		end
	end,
	UNIT_SPELLCAST_SENT = function(unit, target)
		if unit == "player" and ns.toolkit.Readable(target) then
			castTarget, castAt = target ~= "" and target or nil, GetTime()
		--@debug@
		elseif unit == "player" then
			castHiddenAt = GetTime()
		--@end-debug@
		end
	end,
	LOOT_READY = ReadLoot,
	LOOT_OPENED = ReadLoot,
	LOOT_CLOSED = function()
		lootRead, castTarget, castAt = nil, nil, nil
	end,
	QUEST_DETAIL = function() ReadQuest("QUEST_DETAIL") end,
	QUEST_COMPLETE = function() ReadQuest("QUEST_COMPLETE") end,
	ENCOUNTER_END = OnEncounterEnd,
	ENCOUNTER_LOOT_RECEIVED = OnEncounterLoot,
	PLAYER_ENTERING_WORLD = Schedule,
	PLAYER_REGEN_ENABLED = Schedule,
	TOOLTIP_DATA_UPDATE = OnTooltipDataUpdate,
}, { later = { TOOLTIP_DATA_UPDATE = true } })
