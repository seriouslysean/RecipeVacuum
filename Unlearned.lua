local _, ns = ...
local L = ns.L

-- Two stages, each cleared by what changes its inputs: the client's answer (learning a recipe) and our source summaries.
-- Window opens, source switches and skill-ups change neither: a rank or cap change moves only each recipe's difficulty,
-- asked again as a row draws (ns.FreshDifficulty).
local reads = {} -- stage one, [professionID] = { candidates, learnedRecipes, learned, complete }
-- Stage two, [professionID] = { rows, learned, byID }: rows is every candidate, byID both by recipe; learned is the learned recipes' rows, summarized only
-- while Already Known is ticked (List.lua, LIST_FILTERS), else false.
local cache = {} -- of a complete read
local jobs = {} -- [professionID] = { co, withLearned, slices, ms, worst, stage, stageMs }
local partial = {} -- [professionID] = the summary of a finished read whose data was incomplete, handed to the next call once
local listed = {} -- [professionID] = { rows, withLearned, list, learned, unlearned, locksAt }, built with the read
-- The first slice shares its frame with the panel's other work, so it stays
-- well under the 5 ms frame bar. Later frames are the read's own and take more,
-- which shortens the wait for a first list (docs/design.md, "List").
local SLICE_MS, LATER_SLICE_MS = 2, 3
local touched = ns.touched -- what finds changed since the summaries were last right (Core.lua)
local skillChanges = 0 -- raised when a profession's rank or cap changed, which moves every recipe's difficulty

-- Tells a skill event that moved nothing.
local function SkillSnapshot()
	local parts = {}
	for _, index in pairs({ GetProfessions() }) do
		local _, _, rank, maxRank, _, _, skillLine = GetProfessionInfo(index)
		parts[#parts + 1] = ("%s:%s:%s"):format(tostring(skillLine), tostring(rank), tostring(maxRank))
	end
	table.sort(parts)
	return table.concat(parts, ",")
end
local skillSnapshot

local clearedFor = {} -- [reason] = true once its line is written this session
local function ForgetSummaries(reason)
	for _, ids in pairs(touched) do wipe(ids) end
	if not (next(cache) or next(jobs) or next(partial)) then return end
	wipe(cache)
	wipe(jobs) -- a running read sees its job gone and stops
	wipe(partial)
	if not clearedFor[reason] then
		clearedFor[reason] = true
		ns.toolkit:Trace(ns.module, "summaries cleared", "reason", reason)
	end
end

ns.toolkit:EventFrame(ns.module, {
	NEW_RECIPE_LEARNED = function()
		wipe(reads)
		ForgetSummaries("NEW_RECIPE_LEARNED")
		ns.ClearRecipeLocks()
	end,
	SKILL_LINES_CHANGED = function()
		ns.ClearRecipeLocks(true)
		local snapshot = SkillSnapshot()
		-- A specialization picked moves no rank: only the rows drawn again find it.
		if ns.panel then ns.panel:AskAgain() end
		if snapshot == skillSnapshot then return end
		skillSnapshot = snapshot
		skillChanges = skillChanges + 1
	end,
})

function ns.ClearUnlearnedCache()
	ForgetSummaries("new sources")
end

-- A picked specialization's recipe no longer reads met. Only a profession's read of the client
-- finds the new pick, and the reads are kept by the window's skill line, not the pick's profession.
function ns.ForgetSpecialization()
	wipe(reads)
	ForgetSummaries("a specialization changed")
	if ns.RequestPanel then ns.RequestPanel() end
end

function ns.SkillChanges()
	return skillChanges
end

-- Asks for the difficulty again when the skill moved since it was read. False while the client has no answer: the old one
-- is kept, never blanked, and the next draw asks again.
function ns.FreshDifficulty(recipeInfo)
	if recipeInfo.isRank or recipeInfo.skillRead == skillChanges then return true end
	local fresh = C_TradeSkillUI.GetRecipeInfo(recipeInfo.recipeID)
	if not (fresh and fresh.name and fresh.relativeDifficulty ~= nil) then return false end
	recipeInfo.relativeDifficulty, recipeInfo.canSkillUp, recipeInfo.skillRead = fresh.relativeDifficulty, fresh.canSkillUp, skillChanges
	return true
end

-- The skill to learn it where known, else the trivial level, the nearest threshold the client gives.
function ns.SkillOf(recipeInfo)
	return recipeInfo.requiredSkill or recipeInfo.maxTrivialLevel
end

local function SortRecipes(left, right)
	local leftSkill, rightSkill = ns.SkillOf(left), ns.SkillOf(right)
	if leftSkill ~= rightSkill then
		return leftSkill < rightSkill
	end
	local nameOrder = strcmputf8i(left.name, right.name)
	if nameOrder ~= 0 then
		return nameOrder < 0
	end
	return left.recipeID < right.recipeID
end

-- The time since the last mark goes to the stage that was running, so the trace names the slow one.
local function Charge(job)
	if not job then return end
	local now = debugprofilestop()
	job.stageMs[job.stage] = (job.stageMs[job.stage] or 0) + now - job.mark
	job.mark = now
end

local function Stage(job, name)
	if job then
		Charge(job)
		job.stage = name
	end
end

local function Yield(job)
	if job and debugprofilestop() - job.sliceStart >= (job.slices == 0 and SLICE_MS or LATER_SLICE_MS) then
		Charge(job)
		coroutine.yield()
	end
end

-- The unlearned recipes that pass the show rule, and with Already Known every learned one too, flat in skill-up
-- order; the learned and unlearned counts for the discovery bar, which the filter never moves.
local function BuildListed(professionID, rows, learnedRows, learned, withLearned, job, locksAt)
	local list = {}
	for _, recipeInfo in ipairs(rows) do
		Yield(job)
		if ns.IsListed(recipeInfo) then
			table.insert(list, recipeInfo)
		end
	end
	local unlearned = #list
	-- A learned recipe was found by the character, so the show rule, which keeps out what was never found, passes it.
	if withLearned then
		for _, recipeInfo in ipairs(learnedRows or {}) do
			table.insert(list, recipeInfo)
		end
	end
	-- One step a slice cannot split: the client's Lua cannot yield inside table.sort. Its time is the `sort` stage.
	Stage(job, "sort")
	table.sort(list, SortRecipes)
	local entry = { rows = rows, withLearned = withLearned, list = list, learned = learned, unlearned = unlearned,
		locksAt = locksAt or skillChanges }
	listed[professionID] = entry
	return entry
end

local function Summary(recipeInfo)
	ns.SummarizeSources(recipeInfo)
	-- Read here, across slices, for the reach filters (docs/design.md, "Filter arrow"); nil while its item loads.
	if not recipeInfo.learned and ns.IsListed(recipeInfo) then recipeInfo.lockReason = ns.GetRecipeLock(recipeInfo.recipeID) or nil end
end

-- The recipes the finds name, nil when an item's recipe is not linked yet: only a whole read links it.
local function TouchedRecipes()
	if next(touched.npcs) then
		for _, layer in ipairs({ ns.db.found, ns.db.shared }) do
			for _, bucket in ipairs({ "recipes", "items" }) do
				for id, observations in pairs(layer[bucket]) do
					for _, observation in ipairs(observations) do
						if touched.npcs[ns.SourceNPC(observation) or false] then ns.Touch(bucket, id) end
					end
				end
			end
		end
	end
	local ids = {}
	for recipeID in pairs(touched.recipes) do ids[recipeID] = true end
	for itemID in pairs(touched.items) do
		local recipeID, item = ns.GetSeededRecipe(itemID) or ns.db.itemRecipe[itemID], ns.db.pendingItems[itemID]
		if recipeID then
			ids[recipeID] = true
		elseif not (item and item.none) then
			return nil
		end
	end
	return ids
end

-- Works out again only the recipes the finds since the last time name, and moves each to its place in a new list.
function ns.RedoTouched()
	if not next(cache) and not next(jobs) and not next(partial) then return ForgetSummaries() end
	local ids = not (next(jobs) or next(partial)) and TouchedRecipes()
	if not ids then return ForgetSummaries("new sources") end
	for _, bucket in pairs(touched) do wipe(bucket) end
	for professionID, summary in pairs(cache) do
		local redone = {}
		for recipeID in pairs(ids) do
			local recipeInfo = summary.byID[recipeID]
			if recipeInfo then
				Summary(recipeInfo)
				redone[recipeInfo] = true
			end
		end
		local entry = listed[professionID]
		if next(redone) and entry.rows == summary.rows then
			local list, unlearned = {}, entry.unlearned
			for _, recipeInfo in ipairs(entry.list) do
				if not redone[recipeInfo] then
					list[#list + 1] = recipeInfo
				elseif not recipeInfo.learned then
					unlearned = unlearned - 1
				end
			end
			for recipeInfo in pairs(redone) do
				if recipeInfo.learned and entry.withLearned or not recipeInfo.learned and ns.IsListed(recipeInfo) then
					local at = 1
					while list[at] and SortRecipes(list[at], recipeInfo) do at = at + 1 end
					table.insert(list, at, recipeInfo)
					if not recipeInfo.learned then unlearned = unlearned + 1 end
				end
			end
			listed[professionID] = { rows = entry.rows, withLearned = entry.withLearned, list = list, learned = entry.learned,
				unlearned = unlearned, locksAt = entry.locksAt }
		end
	end
end

-- Stage one: the client's unlearned candidates (another faction's
-- left out) and its learned recipes.
local function ReadClient(professionID, job)
	local candidates = {}
	local playerFaction = ns.PlayerFaction()
	local indexComplete, factionsComplete = true, true
	local knownCount, knownNew, unsourced, line = 0, 0, 0, nil
	local learnedChains, learnedCount = {}, 0 -- one per recipe chain, as a candidate is, so a rank's versions count once
	local learnedRecipes = {} -- the chains' first recipes, listed with Already Known
	Stage(job, "ids")
	local ids = C_TradeSkillUI.GetAllRecipeIDs()
	Stage(job, "client")
	for _, recipeID in ipairs(ids) do
		Yield(job)
		local recipeInfo = C_TradeSkillUI.GetRecipeInfo(recipeID)
		-- A recipe without its name is as unloaded as no recipe: the sort and the search fold read the name.
		if not (recipeInfo and recipeInfo.name) then
			indexComplete = false
		-- The window's open skill line, so another expansion's
		-- recipes of the same profession are not candidates.
		elseif C_TradeSkillUI.IsRecipeInSkillLine(recipeID, professionID) then
			-- A learned recipe is read only to find a picked specialization, and only until one is found;
			-- unlearned ones are read when listed.
			if recipeInfo.learned and not ns.HasSpecialization(recipeID) then
				ns.ReadSpecialization(recipeID)
			end
			if recipeInfo.learned then
				knownCount = knownCount + 1
				if ns.NoteKnown(recipeID) then knownNew = knownNew + 1 end
				-- A known recipe with no trainer source makes the profession's done trainers ask once more.
				line = line or ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID))
				if ns.NoteUnsourced(line, recipeID) then unsourced = unsourced + 1 end
			end
			recipeInfo = Professions.GetFirstRecipe(recipeInfo)
			if recipeInfo then recipeInfo.skillRead = skillChanges end
			if recipeInfo and recipeInfo.learned then
				if not learnedChains[recipeInfo.recipeID] then
					learnedChains[recipeInfo.recipeID] = true
					learnedCount = learnedCount + 1
					learnedRecipes[learnedCount] = recipeInfo
				end
			elseif recipeInfo then
				local faction = ns.GetRecipeFaction(recipeInfo.recipeID)
				if faction == nil then
					factionsComplete = false
				end
				-- Blizzard never lists other-faction versions.
				if not (faction and faction ~= playerFaction) then
					table.insert(candidates, recipeInfo)
				end
			end
		end
	end
	ns.toolkit:Trace(ns.module, "known", "id", professionID, "found", knownCount, "new", knownNew, "no_trainer", unsourced, "line", line)
	return { candidates = candidates, learnedRecipes = learnedRecipes, learned = learnedCount,
		complete = indexComplete and factionsComplete }
end

-- Learned recipes are summarized only for Already Known: with the filter off nothing reads them.
local function Summarize(professionID, read, job, withLearned)
	local locksAt = skillChanges -- a skill-up while this runs has the locks read again (ReadLocks)
	local byID, rows = {}, {}
	for _, recipeInfo in ipairs(read.candidates) do
		Yield(job)
		if not byID[recipeInfo.recipeID] then
			byID[recipeInfo.recipeID] = recipeInfo
			-- The game's own fold (case and accents, any language); string.lower knows only A to Z.
			recipeInfo.searchName = CaseAccentInsensitiveParse(recipeInfo.name)
			Summary(recipeInfo)
			table.insert(rows, recipeInfo)
		end
	end

	local learnedRows = false
	if withLearned then
		Stage(job, "learned")
		learnedRows = {}
		for _, recipeInfo in ipairs(read.learnedRecipes) do
			Yield(job)
			recipeInfo.searchName = CaseAccentInsensitiveParse(recipeInfo.name)
			Summary(recipeInfo)
			byID[recipeInfo.recipeID] = recipeInfo
			learnedRows[#learnedRows + 1] = recipeInfo
		end
	end

	BuildListed(professionID, rows, learnedRows, read.learned, withLearned, job, locksAt)
	return { rows = rows, learned = learnedRows, byID = byID }
end

-- Returns the summary and whether the client's data was complete; job is nil outside a sliced run.
local function Read(professionID, job, withLearned)
	-- Recorded recipe items link to their recipes first, so their sources count below.
	Stage(job, "links")
	local linksComplete = not next(ns.db.pendingItems) or ns.LinkPending(job and function() Yield(job) end)
	Yield(job)
	local read = reads[professionID]
	if not read then
		Stage(job, "client")
		read = ReadClient(professionID, job)
		-- An incomplete answer is not kept: names or factions are still loading.
		if read.complete then reads[professionID] = read end
	end
	Stage(job, "summaries")
	return Summarize(professionID, read, job, withLearned), read.complete and linksComplete
end

local function StagePairs(job)
	local names, out = {}, {}
	for name in pairs(job.stageMs) do names[#names + 1] = name end
	table.sort(names)
	for _, name in ipairs(names) do out[#out + 1], out[#out + 2] = name:lower() .. "_ms", job.stageMs[name] end
	return out
end

-- The page closed or turns to another profession, maybe another player's: what is left to read is not this character's.
-- What is read already is kept, and the page asks again when it shows.
function ns.CancelReads(reason)
	if not next(jobs) then return end
	wipe(jobs)
	ns.toolkit:Trace(ns.module, "recipe read cancelled", "reason", reason)
end

-- True once finished. A job cleared meanwhile stops without a result.
local function Slice(professionID, job)
	if jobs[professionID] ~= job then return true end
	job.sliceStart = debugprofilestop()
	job.mark = job.sliceStart
	local ok, summary, complete = coroutine.resume(job.co)
	Charge(job)
	local ms = debugprofilestop() - job.sliceStart
	job.slices, job.ms = job.slices + 1, job.ms + ms
	if ms > job.worst then job.worst, job.worstStage = ms, job.stage end
	--@debug@
	ns.PerfMs("unlearned slice", ms)
	--@end-debug@
	if not ok then
		jobs[professionID] = nil
		geterrorhandler()(summary)
		return true
	end
	if coroutine.status(job.co) ~= "dead" then return false end
	-- Cleared while it ran (a specialization the read found changed): its summary is of the read it wiped.
	if jobs[professionID] ~= job then return true end
	jobs[professionID] = nil
	if complete then
		cache[professionID], partial[professionID] = summary, nil
	else
		partial[professionID] = summary
	end
	ns.toolkit:Trace(ns.module, "recipes read", "id", professionID, "learned", job.withLearned, "slices", job.slices, "ms", job.ms, "wait_ms", debugprofilestop() - job.started,
		"worst_slice_ms", job.worst, "worst_stage", job.worstStage, "cached", complete and true or false, unpack(StagePairs(job)))
	return true
end

local function NextSlice(professionID, job)
	if Slice(professionID, job) then
		-- The panel held back while the read ran.
		if ns.RequestPanel then ns.RequestPanel() end
	else
		RunNextFrame(function() NextSlice(professionID, job) end)
	end
end

-- A summary serves Already Known only if it holds the learned rows; one without them still serves it off.
local function Serves(summary, withLearned)
	return summary and (summary.learned or not withLearned) and true or false
end

-- Every candidate, unsorted, and with withLearned the learned recipes' rows. nil while the
-- client loads or the read runs across frames; the panel is asked to draw again when it ends. Ticking Already Known
-- reads the summaries again with the learned rows, as a new source does; unticking it reads nothing.
function ns.GetUnlearnedRecipes(professionInfo, withLearned)
	local professionID = professionInfo.professionID
	if C_TradeSkillUI.IsDataSourceChanging() or not C_TradeSkillUI.IsTradeSkillReady() then
		return nil
	end
	local summary = cache[professionID]
	if Serves(summary, withLearned) then
		return summary.rows, summary.learned
	end
	summary = partial[professionID]
	if Serves(summary, withLearned) then
		partial[professionID] = nil
		return summary.rows, summary.learned
	end
	if jobs[professionID] then
		return nil -- one without the learned rows ends first, and its end asks the panel again
	end
	local job = { withLearned = withLearned and true or false, slices = 0, ms = 0, worst = 0, sliceStart = 0, mark = 0, stage = "start", stageMs = {},
		started = debugprofilestop() }
	job.co = coroutine.create(function() return Read(professionID, job, job.withLearned) end)
	jobs[professionID] = job
	if not Slice(professionID, job) then
		RunNextFrame(function() NextSlice(professionID, job) end)
		return nil
	end
	if Serves(cache[professionID], withLearned) or Serves(partial[professionID], withLearned) then
		return ns.GetUnlearnedRecipes(professionInfo, withLearned)
	end
	return nil
end

-- A skill event can come of a specialization picked, which locks and unlocks recipes. Only a row drawn reads its lock
-- again, so the rest are read here, a slice a frame.
local function ReadLocks(entry, at, moved)
	local started, locksAt = debugprofilestop(), entry.locksAt
	while at <= #entry.list do
		local recipeInfo = entry.list[at]
		if not recipeInfo.learned then
			local lock = ns.GetRecipeLock(recipeInfo.recipeID)
			if lock ~= nil and (lock or nil) ~= recipeInfo.lockReason then recipeInfo.lockReason, moved = lock or nil, true end
		end
		at = at + 1
		if debugprofilestop() - started >= LATER_SLICE_MS then break end
	end
	if at > #entry.list then
		if moved then ns.LocksRead() end
	else
		RunNextFrame(function() if entry.locksAt == locksAt then ReadLocks(entry, at, moved) end end)
	end
end

-- The second result is true once the client's data was complete; the third is how many recipes the character
-- has learned in it, the fourth how many of the list are unlearned.
function ns.GetListedRecipes(professionInfo, withLearned)
	withLearned = withLearned and true or false
	local rows, learnedRows = ns.GetUnlearnedRecipes(professionInfo, withLearned)
	if not rows then
		return nil
	end
	local professionID = professionInfo.professionID
	local entry = listed[professionID]
	if not (entry and entry.rows == rows and entry.withLearned == withLearned) then
		entry = BuildListed(professionID, rows, learnedRows, reads[professionID] and reads[professionID].learned or 0, withLearned)
	end
	if entry.locksAt ~= skillChanges then
		entry.locksAt = skillChanges
		RunNextFrame(function() ReadLocks(entry, 1) end)
	end
	local complete = cache[professionID] ~= nil and cache[professionID].rows == rows
	return entry.list, complete, entry.learned, entry.unlearned
end

local RANK_BAND = ns.RANK_BAND

function ns.BandOf(skill)
	return math.max(1, math.ceil(skill / RANK_BAND))
end

-- The profession's line as caps and recorded ranks are kept: the parent's where the client gives one.
function ns.RankLine(profession)
	return ns.ProfessionLine(profession.professionID, nil, profession.parentProfessionID)
end

-- The rank line's cap from the character's professions, else the page's when they do not list the line. Rank rows are
-- built from it and kept while it holds (Ranks.lua, ns.BandRanks).
function ns.RankCap(profession)
	return ns.GetProfessionCaps()[ns.RankLine(profession)] or profession.maxSkillLevel
end

-- The rank spells by band, from the seed: the rank line's, else the open line's own. Headings and rank rows both read it.
function ns.RankSpells(profession)
	local spells = ns.seed and ns.seed.rankSpell
	return spells and (spells[ns.RankLine(profession)] or spells[profession.professionID]) or {}
end

-- The rank its rank spell names, else the skill range. onLoad runs when that spell's data arrives:
-- ranks above the character's are not loaded until asked for.
function ns.BandTitle(profession, band, onLoad)
	local spellID = ns.RankSpells(profession)[band]
	if spellID then
		-- A rank spell is named after its profession; the rank (Apprentice, Journeyman) is its subtext.
		local name = C_Spell.GetSpellSubtext(spellID)
		if name and name ~= "" then
			return name
		end
		if onLoad and not C_Spell.IsSpellDataCached(spellID) then
			Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(onLoad)
		end
	end
	local first = (band - 1) * RANK_BAND + 1
	return L["Skill %d to %d"]:format(first, first + RANK_BAND - 1)
end
