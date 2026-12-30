local _, ns = ...

-- Ranks come only from what the client shows, so no rank list ships.

-- A cap that rises this soon after a book use or quest turn-in is taken as
-- caused by it: the client sends SKILL_LINES_CHANGED right after the rank
-- is learned. Unmeasured; short so play in between is not blamed.
local CAUSE_SECONDS = 5

local function RankSources(skillLine, fromCap)
	local byLine = ns.db.ranks[skillLine]
	if not byLine then
		byLine = {}
		ns.db.ranks[skillLine] = byLine
	end
	local sources = byLine[fromCap]
	if not sources then
		sources = { npcs = {}, items = {}, quests = {} }
		byLine[fromCap] = sources
	end
	return sources
end

-- The rank at the trainer's step, or nil and true while its tooltip has no spell yet. A "used" step is one already known, which a trainer the character has
-- outgrown still shows, and the only step of one whose rank is known; only the seed places it, as the caps are past it.
function ns.ReadTrainerRank(step)
	if not step then
		return nil
	end
	local _, serviceType, _, reqLevel = GetTrainerServiceInfo(step)
	if serviceType == "header" then
		return nil
	end
	local tooltip = C_TooltipInfo.GetTrainerService(step)
	local spellID = tooltip and tooltip.type == Enum.TooltipDataType.Spell and tooltip.id
	if not spellID then
		return nil, true -- no answer yet, unlike a step that is no rank
	end
	local skillLine, cap
	local seeded = ns.SeededRank(spellID)
	if seeded then
		-- The seed names the rank's line and band: the client can give a child line with no parent, whose cap is not
		-- among the caps, and a purchase restarts the scan on the next rank before the caps may have risen.
		skillLine, cap = ns.EffectiveLine(seeded.line), ns.BandCap(seeded.band)
	elseif serviceType == "used" then
		return nil
	else
		skillLine = ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(spellID))
		if not skillLine then
			return nil
		end
		skillLine = ns.EffectiveLine(skillLine)
		-- A profession the character lacks has no cap: its next rank is the first, from 0.
		cap = ns.GetProfessionCaps()[skillLine] or 0
		-- One cap learns one rank: a record at this cap naming another spell is a cap not yet risen after a purchase.
		local kept = ns.db.ranks[skillLine] and ns.db.ranks[skillLine][cap]
		if kept and kept.spell and kept.spell ~= spellID then
			return nil
		end
	end
	-- What the trainer requires for it, as its own line reads them (Blizzard_TrainerUI.lua:618-645): a level above 1, a
	-- skill above 0; neither is given anywhere without a trainer open.
	local _, skillRank = GetTrainerServiceSkillReq(step)
	return { spell = spellID, line = skillLine, cap = cap, level = reqLevel and reqLevel > 1 and reqLevel or nil,
		skill = skillRank and skillRank > 0 and skillRank or nil }
end

-- True when this trainer is new to the rank, which chat counts as a source.
function ns.SaveTrainerRank(npcID, rank)
	local sources = RankSources(rank.line, rank.cap)
	local news = sources.npcs[npcID] == nil
	sources.npcs[npcID] = GetServerTime()
	sources.spell = rank.spell -- names the rank
	if rank.level then sources.level = rank.level end
	if rank.skill then sources.skill = rank.skill end
	if ns.GatherRank then ns.GatherRank(rank) end -- Gather.lua
	ns.RanksChanged()
	return news
end

-- Files a rank book under its rank once its data names it, seen anywhere and used or not: its sources stay the finds' own
-- (RankEntries). False for an item that is none.
function ns.FileRankBook(itemID)
	local rank = ns.BookRank(itemID)
	if not rank then return false end
	RankSources(rank.line, ns.BandCap(rank.band)).items[itemID] = GetServerTime()
	ns.RanksChanged()
	return true
end

-- True when the trainer's step is a rank, kept as a source of it; false and true while its tooltip has no spell yet.
-- The third value is true when the trainer is new to the rank, and the fourth is the rank's profession.
function ns.NoteTrainerRank(npcID)
	local rank, unanswered = ns.ReadTrainerRank(GetTrainerServiceStepIndex())
	if not rank then
		return false, unanswered
	end
	return true, nil, ns.SaveTrainerRank(npcID, rank), rank.line
end

-- A cap rise is credited only when it is unambiguous: one profession's
-- cap rose, exactly one cause is recent, and no trainer window is open (a
-- rank bought there is the trainer's). Anything else is not guessed.
local recentBook, recentQuest, knownCaps, atTrainer
hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
	-- Read straight after the call; the server removes a used book later, with BAG_UPDATE.
	local itemID = C_Container.GetContainerItemID(bag, slot)
	-- A recipe item that teaches a recipe never raises a cap; only one known to teach none can.
	-- One whose data has not loaded is not taken for a book.
	if itemID and ns.IsRecipeItem(itemID) and not ns.GetSeededRecipe(itemID) and ns.GetTaughtRecipe(itemID) == false then
		recentBook = { item = itemID, at = GetTime() }
	end
end)

local completing -- the quest and NPC at the open completion window

local function Recent(cause)
	return cause and GetTime() - cause.at <= CAUSE_SECONDS and cause or nil
end

local function CreditRise(skillLine, before)
	local book, quest = Recent(recentBook), Recent(recentQuest)
	recentBook, recentQuest = nil, nil
	if atTrainer or (book and quest) or not (book or quest) or not ns.options.selfFound then
		return
	end
	local rank = book and ns.BookRank(book.item)
	-- A book the character could not use stays recent, and the rise is another's.
	if rank and (rank.line ~= skillLine or rank.band ~= ns.NextBand(before)) then return end
	local sources = RankSources(skillLine, before)
	if book then
		sources.items[book.item] = GetServerTime()
	elseif quest.giver then
		local giver = quest.giver
		local changed = ns.NoteVisit({ npcID = giver[1], name = giver[2], mapID = giver[3], x = giver[4], y = giver[5], seen = GetServerTime(),
			npcFaction = giver.faction })
		if changed then ns.FindsChanged() end
		sources.quests[quest.quest] = giver[1]
	end
	ns.RanksChanged()
end

ns.toolkit:EventFrame(ns.module, {
	PLAYER_LOGIN = function()
		knownCaps = ns.GetProfessionCaps()
	end,
	TRAINER_SHOW = function() atTrainer = true end,
	TRAINER_CLOSED = function() atTrainer = false end,
	QUEST_COMPLETE = function()
		local unitType, npcID = ns.toolkit.GUID(UnitGUID("questnpc"))
		local mapID, x, y = ns.GetPlayerLocation()
		local readable = ns.toolkit.Readable
		local name, faction = UnitName("questnpc"), UnitFactionGroup("questnpc")
		completing = unitType == "Creature" and { quest = GetQuestID(), giver = { npcID,
			readable(name) and name or nil, mapID, x, y, faction = readable(faction) and faction or nil } } or nil
	end,
	QUEST_TURNED_IN = function(questID)
		-- The giver counts only for the quest whose completion window it was.
		local giver = completing and completing.quest == questID and completing.giver or nil
		recentQuest, completing = { quest = questID, giver = giver, at = GetTime() }, nil
	end,
	SKILL_LINES_CHANGED = function()
		if not (knownCaps and ns.db) then return end
		-- Every rise first, then credit: two at once are ambiguous.
		local caps, rises, line, from = ns.GetProfessionCaps(), 0, nil, nil
		-- The rank rows read caps alone, so a skill point leaves them be.
		local moved = false
		for skillLine, cap in pairs(caps) do moved = moved or knownCaps[skillLine] ~= cap end
		for skillLine in pairs(knownCaps) do moved = moved or caps[skillLine] == nil end
		if moved then ns.RanksChanged() end
		for skillLine, cap in pairs(caps) do
			-- A line the last read lacked rose from a cap not known: the caps of a profession just learned, or of one
			-- the last read missed, so it counts as a rise but is never credited.
			local before = knownCaps[skillLine]
			if cap > (before or 0) then
				rises, line, from = rises + 1, skillLine, before
			end
		end
		if rises == 1 and from then
			CreditRise(line, from)
		elseif rises > 0 then
			recentBook, recentQuest = nil, nil
		end
		knownCaps = caps
	end,
})

-- The rank rows of the list (docs/design.md, "Ranks"): [the page's professionID][withLearned] = { cap, ranks }: the ranks the
-- character's cap (ns.RankCap) has not reached, by band, and with Already Known ticked the reached ones too. Each is shaped as a recipe for the list, its details and the source lookups, keyed by -band: recipe IDs are
-- spell IDs, all positive, so the key never equals one, and a profession has one rank a band.
-- Read when the list is laid out and kept until a cap, a recorded rank, a source, an NPC's faction or a rank's name changes.
local bandRanks = {}
local spellWaits = {} -- [spellID] = true while its name loads

function ns.RanksChanged()
	wipe(bandRanks)
	if ns.RequestPanel then ns.RequestPanel() end
end

-- What a rank's recorded sources say: a trainer, a rank book's own sources (its sellers), a quest's giver.
-- The other faction's NPCs are left out, as for recipes; each source once, however many records name it.
local function RankEntries(recorded)
	local entries, trainers, books, quests = {}, {}, {}, {}
	for _, sources in ipairs(recorded) do
		for npcID in pairs(sources.npcs) do trainers[npcID] = true end
		for itemID in pairs(sources.items) do books[itemID] = true end
		for questID, giver in pairs(sources.quests) do quests[questID] = giver end
	end
	local function Add(observation)
		if not ns.IsOtherFactionNPC(observation) then entries[#entries + 1] = observation end
	end
	for npcID in pairs(trainers) do Add({ kind = "trainer", npc = npcID }) end
	for itemID in pairs(books) do
		for _, observation in ipairs(ns.GetItemSources(itemID)) do Add(observation) end
	end
	for questID, giver in pairs(quests) do Add({ kind = "quest", quest = questID, npc = giver }) end
	return entries
end

-- The trainer's form: the rank spell's name, its rank in parentheses after it (Blizzard_TrainerUI.lua,
-- ClassTrainerFrame_InitServiceButton); the band's title until the spell's data loads, with no rank read, or with no
-- spell known.
local function RankName(profession, band, spellID)
	if spellID and C_Spell.IsSpellDataCached(spellID) then
		local name, rank = C_Spell.GetSpellName(spellID), C_Spell.GetSpellSubtext(spellID)
		if name and rank and rank ~= "" then return ("%s %s"):format(name, PARENS_TEMPLATE:format(rank)) end
	elseif spellID and not spellWaits[spellID] then
		spellWaits[spellID] = true
		Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
			spellWaits[spellID] = nil
			ns.RanksChanged()
		end)
	end
	return ns.BandTitle(profession, band)
end

-- The lowest a trainer was recorded to require, else nil; the level also from the rank spell's own data.
local function Required(recorded, key)
	local lowest
	for _, sources in ipairs(recorded) do
		local value = sources[key]
		if value and (not lowest or value < lowest) then lowest = value end
	end
	return lowest
end

local function MakeRank(profession, band, recorded, spellID, learned)
	local entries = RankEntries(recorded)
	local level = Required(recorded, "level")
	if not level and spellID then
		local learnedAt = C_Spell.GetSpellLevelLearned(spellID)
		if learnedAt and learnedAt > 1 then level = learnedAt end
	end
	local types
	for _, observation in ipairs(entries) do
		types = types or {}
		types[observation.kind] = true
	end
	local name = RankName(profession, band, spellID)
	return { recipeID = -band, isRank = true, band = band, learned = learned, name = name, searchName = CaseAccentInsensitiveParse(name),
		spellID = spellID or false, icon = spellID and C_Spell.GetSpellTexture(spellID) or QUESTION_MARK_ICON,
		entries = #entries > 0 and entries or nil, sourceTypes = types, skillReq = Required(recorded, "skill"), levelReq = level }
end

-- The ranks of a profession the game or the records know, whose cap the character has not reached, in band order; with
-- withLearned, the reached ones too, marked learned. Only the rows asked for are read.
-- Records are kept by the cap at the time (NoteTrainerRank, CreditRise): each is the rank of the band that cap learns next.
-- The cap is the client's for the rank line, else the open page's own; with neither, no rank is listed.
function ns.BandRanks(profession, withLearned)
	withLearned = withLearned and true or false
	local cap = ns.RankCap(profession)
	local byState = bandRanks[profession.professionID] or {}
	bandRanks[profession.professionID] = byState
	local kept = byState[withLearned]
	-- A cap seen only on the page moves no cap of the skill event's, so the rows hold to the cap they were built from.
	if kept and kept.cap == cap then return kept.ranks end
	local ranks = {}
	byState[withLearned] = { cap = cap, ranks = ranks }
	local skillLine = ns.RankLine(profession)
	if not cap then return ranks end
	local byBand = {} -- [band] = the records of its rank
	-- ns.rankOverlay: the working build's test sources, over the saved ones and never saved.
	for _, byCap in ipairs({ ns.db.ranks[skillLine] or {}, ns.rankOverlay and ns.rankOverlay[skillLine] or {} }) do
		for recordCap, sources in pairs(byCap) do
			local band = ns.NextBand(recordCap)
			byBand[band] = byBand[band] or {}
			table.insert(byBand[band], sources)
		end
	end
	local spells, bands = ns.RankSpells(profession), {}
	for band in pairs(spells) do bands[band] = true end
	for band in pairs(byBand) do bands[band] = true end
	local first = ns.NextBand(cap)
	for band in pairs(bands) do
		if withLearned or band >= first then
			local recorded, named = byBand[band] or {}, spells[band]
			for _, sources in ipairs(recorded) do named = named or sources.spell end
			ranks[#ranks + 1] = MakeRank(profession, band, recorded, named, band < first)
		end
	end
	table.sort(ranks, function(left, right) return left.band < right.band end)
	return ranks
end
