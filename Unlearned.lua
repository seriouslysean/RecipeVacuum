-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

-- A category keeps its header when a recipe in it is learned or has a
-- known source; the rest share this one, last. The game's category IDs are
-- positive and -1 is its Favorites header (Blizzard_Professions.lua).
local MISCELLANEOUS_CATEGORY_ID = -2

-- Two stages, each cleared by what changes its inputs: the client's answer (learning a recipe;
-- a rank or cap change only refreshes difficulty) and our source summaries.
-- Window opens and source switches change neither.
local reads = {} -- stage one, [professionID] = { candidates, established, complete, skillChanges }
local cache = {} -- stage two, [professionID] = categories of a complete read
local jobs = {} -- [professionID] = { co, slices, ms, worst, stage, stageMs }
local partial = {} -- [professionID] = categories of a finished read whose data was incomplete, handed to the next call once
local listed = {} -- [professionID] = { categories, list, learned }, built with the read
-- The first slice shares its frame with the panel's other work, so it stays
-- well under the 5 ms frame bar. Later frames are the read's own and take more,
-- which shortens the wait for a first list (docs/design.md, "List").
local SLICE_MS, LATER_SLICE_MS = 2, 3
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

local function ForgetSummaries(reason)
	wipe(cache)
	wipe(jobs) -- a running read sees its job gone and stops
	wipe(partial)
	ns.toolkit:Trace(ns.module, "summaries cleared", "reason", reason)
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
		if snapshot == skillSnapshot then
			ns.toolkit:Trace(ns.module, "skills unchanged", "event", "SKILL_LINES_CHANGED")
			return
		end
		skillSnapshot = snapshot
		skillChanges = skillChanges + 1
		ForgetSummaries("a rank or cap change")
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

-- The unlearned recipes that pass the show rule, flat in skill-up order, and the learned count
-- for the discovery bar.
local function BuildListed(professionID, categories, learned, job)
	local list = {}
	for _, category in ipairs(categories) do
		for _, recipeInfo in ipairs(category.recipes) do
			Yield(job)
			if ns.IsListed(recipeInfo) then
				table.insert(list, recipeInfo)
			end
		end
	end
	table.sort(list, SortRecipes)
	local entry = { categories = categories, list = list, learned = learned }
	listed[professionID] = entry
	return entry
end

-- Stage one: the client's unlearned candidates (another faction's
-- left out) and the categories its learned recipes establish.
local function ReadClient(professionID, job)
	local candidates, established = {}, {}
	local playerFaction = UnitFactionGroup("player")
	local indexComplete, factionsComplete = true, true
	local knownCount, knownNew, unsourced, line = 0, 0, 0, nil
	local learnedChains, learnedCount = {}, 0 -- one per recipe chain, as a candidate is, so a rank's versions count once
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
			if recipeInfo and recipeInfo.learned then
				established[recipeInfo.categoryID] = true
				if not learnedChains[recipeInfo.recipeID] then
					learnedChains[recipeInfo.recipeID] = true
					learnedCount = learnedCount + 1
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
	return { candidates = candidates, established = established, learned = learnedCount, complete = indexComplete and factionsComplete, skillChanges = skillChanges }
end

-- A rank or cap change moves only each recipe's difficulty and whether it can raise skill.
-- The change is marked read only once every candidate answered: a nil answer (not loaded yet)
-- would keep the old difficulty under the new stamp. True when it did.
local function RefreshSkill(professionID, read, job)
	local answered = true
	for _, recipeInfo in ipairs(read.candidates) do
		Yield(job)
		local fresh = C_TradeSkillUI.GetRecipeInfo(recipeInfo.recipeID)
		-- A table without its name or difficulty is not loaded yet: it must not blank a good difficulty.
		if fresh and fresh.name and fresh.relativeDifficulty ~= nil then
			recipeInfo.relativeDifficulty, recipeInfo.canSkillUp = fresh.relativeDifficulty, fresh.canSkillUp
		else
			answered = false
		end
	end
	if answered then read.skillChanges = skillChanges end
	ns.toolkit:Trace(ns.module, "difficulty reread", "id", professionID, "recipes", #read.candidates, "complete", answered)
	return answered
end

-- Sources first, since one known source keeps its whole category's header.
local function Summarize(professionID, read, job)
	local established = {}
	for categoryID in pairs(read.established) do established[categoryID] = true end
	local seen, rows = {}, {}
	for _, recipeInfo in ipairs(read.candidates) do
		Yield(job)
		if not seen[recipeInfo.recipeID] then
			seen[recipeInfo.recipeID] = true
			-- The game's own fold (case and accents, any language); string.lower knows only A to Z.
			recipeInfo.searchName = CaseAccentInsensitiveParse(recipeInfo.name)
			ns.SummarizeSources(recipeInfo)
			if recipeInfo.sourceTypes then
				established[recipeInfo.categoryID] = true
			end
			table.insert(rows, recipeInfo)
		end
	end

	local categories, byID = {}, {}
	for _, recipeInfo in ipairs(rows) do
		Yield(job)
		local categoryID = established[recipeInfo.categoryID] and recipeInfo.categoryID or MISCELLANEOUS_CATEGORY_ID
		local category = byID[categoryID]
		if not category then
			local categoryInfo = categoryID == MISCELLANEOUS_CATEGORY_ID
				and { categoryID = categoryID, name = MISCELLANEOUS, uiOrder = math.huge }
				or C_TradeSkillUI.GetCategoryInfo(categoryID)
			if categoryInfo then
				category = { info = categoryInfo, recipes = {} }
				byID[categoryID] = category
				table.insert(categories, category)
			end
		end
		if category then
			table.insert(category.recipes, recipeInfo)
		end
	end

	BuildListed(professionID, categories, read.learned, job)
	return categories
end

-- Returns the categories and whether the client's data was complete; job is nil outside a sliced run.
local function Read(professionID, job)
	-- Recorded recipe items link to their recipes first, so their sources count below.
	Stage(job, "links")
	local linksComplete = not next(ns.db.pendingItems) or ns.LinkPending(job and function() Yield(job) end)
	Yield(job)
	local read = reads[professionID]
	local skillComplete = true
	if not read then
		Stage(job, "client")
		read = ReadClient(professionID, job)
		-- An incomplete answer is not kept: names or factions are still loading.
		if read.complete then reads[professionID] = read end
	elseif read.skillChanges ~= skillChanges then
		Stage(job, "difficulty")
		skillComplete = RefreshSkill(professionID, read, job)
	end
	Stage(job, "summaries")
	return Summarize(professionID, read, job), read.complete and linksComplete and skillComplete
end

local function StagePairs(job)
	local names, out = {}, {}
	for name in pairs(job.stageMs) do names[#names + 1] = name end
	table.sort(names)
	for _, name in ipairs(names) do out[#out + 1], out[#out + 2] = name:lower() .. "_ms", job.stageMs[name] end
	return out
end

-- True once finished. A job cleared meanwhile stops without a result.
local function Slice(professionID, job)
	if jobs[professionID] ~= job then return true end
	job.sliceStart = debugprofilestop()
	job.mark = job.sliceStart
	local ok, categories, complete = coroutine.resume(job.co)
	Charge(job)
	local ms = debugprofilestop() - job.sliceStart
	job.slices, job.ms = job.slices + 1, job.ms + ms
	if ms > job.worst then job.worst, job.worstStage = ms, job.stage end
	--@debug@
	ns.PerfMs("unlearned slice", ms)
	--@end-debug@
	if not ok then
		jobs[professionID] = nil
		geterrorhandler()(categories)
		return true
	end
	if coroutine.status(job.co) ~= "dead" then return false end
	jobs[professionID] = nil
	if complete then
		cache[professionID] = categories
	else
		partial[professionID] = categories
	end
	ns.toolkit:Trace(ns.module, "recipes read", "id", professionID, "slices", job.slices, "ms", job.ms, "wait_ms", debugprofilestop() - job.started,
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

-- Categories, each { info, recipes }, unsorted. nil while the client loads or the read runs across frames;
-- the panel is asked to draw again when it ends.
function ns.GetUnlearnedRecipes(professionInfo)
	local professionID = professionInfo.professionID
	if not C_TradeSkillUI.IsTradeSkillReady() then
		return nil
	end
	if cache[professionID] then
		return cache[professionID]
	end
	if partial[professionID] then
		local categories = partial[professionID]
		partial[professionID] = nil
		return categories
	end
	if jobs[professionID] then
		return nil
	end
	local job = { slices = 0, ms = 0, worst = 0, sliceStart = 0, mark = 0, stage = "start", stageMs = {}, started = debugprofilestop() }
	job.co = coroutine.create(function() return Read(professionID, job) end)
	jobs[professionID] = job
	if not Slice(professionID, job) then
		RunNextFrame(function() NextSlice(professionID, job) end)
		return nil
	end
	return cache[professionID] or partial[professionID] and ns.GetUnlearnedRecipes(professionInfo)
end

-- The second result is true once the client's data was complete; the third is how many recipes
-- the character has learned in it.
function ns.GetListedRecipes(professionInfo)
	local categories = ns.GetUnlearnedRecipes(professionInfo)
	if not categories then
		return nil
	end
	local professionID = professionInfo.professionID
	local entry = listed[professionID]
	if not (entry and entry.categories == categories) then
		entry = BuildListed(professionID, categories, reads[professionID] and reads[professionID].learned or 0)
	end
	return entry.list, cache[professionID] ~= nil, entry.learned
end

-- The rank caps are 75, 150, 225 and 300; band 1 is skill 1 to 75.
local RANK_BAND = 75

function ns.BandOf(skill)
	return math.max(1, math.ceil(skill / RANK_BAND))
end

-- The band whose rank a character learns next at this cap: the first band whose top the cap has not reached. Cap 75
-- learns band 2's, Journeyman; a cap that is no multiple of 75 still names the band of its next rank.
function ns.NextBand(cap)
	return math.floor(cap / RANK_BAND) + 1
end

-- The profession's line as caps and recorded ranks are kept: the parent's where the client gives one.
function ns.RankLine(profession)
	return ns.ProfessionLine(profession.professionID, nil, profession.parentProfessionID)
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
