-- GPL-3.0 with additional terms under section 7: README.md, "License".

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

-- True when the trainer offers a rank this character lacks. A "used" step is one already known,
-- which a trainer the character has outgrown still shows.
function ns.NoteTrainerRank(npcID)
	local step = GetTrainerServiceStepIndex()
	if not step then
		return false
	end
	local _, serviceType = GetTrainerServiceInfo(step)
	if serviceType == "used" or serviceType == "header" then
		return false
	end
	local tooltip = C_TooltipInfo.GetTrainerService(step)
	local spellID = tooltip and tooltip.type == Enum.TooltipDataType.Spell and tooltip.id
	local skillLine = spellID and ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(spellID))
	if not skillLine then
		return false
	end
	-- A profession the character lacks has no cap: its next rank is the first, from 0.
	local sources = RankSources(skillLine, ns.GetProfessionCaps()[skillLine] or 0)
	sources.npcs[npcID] = GetServerTime()
	sources.spell = spellID -- names the rank
	return true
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
	local sources = RankSources(skillLine, before)
	if book then
		sources.items[book.item] = GetServerTime()
	elseif quest.giver then
		local giver = quest.giver
		ns.NoteNPC(ns.db.npcs, giver[1], giver[2], giver[3], giver[4], giver[5], GetServerTime())
		ns.NoteNPCFaction(giver[1], giver.faction)
		sources.quests[quest.quest] = giver[1]
	end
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
		for skillLine, cap in pairs(caps) do
			local before = knownCaps[skillLine] or 0 -- a profession just learned rose from 0
			if cap > before then
				rises, line, from = rises + 1, skillLine, before
			end
		end
		if rises == 1 then
			CreditRise(line, from)
		elseif rises > 1 then
			recentBook, recentQuest = nil, nil
		end
		knownCaps = caps
	end,
})
