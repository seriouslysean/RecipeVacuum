-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...

-- Recipes come across without a known source: chat links, nearby loot, shown professions.
-- Only the recipe and its level are kept, never who or which channel.
local LEVEL = ns.LEVEL
local Readable = ns.toolkit.Readable

-- A link in any chat is something the player saw, so every channel counts at Self Found.
-- Loot lines include the player's own loot, which the recorder already saves with its source.
local CHAT_EVENTS = {
	"CHAT_MSG_LOOT",
	"CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
	"CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
	"CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL",
}

-- Windows that show the player many items at once; recipes first seen while one is open are
-- said when it closes. The bags have no one event, so they are asked of IsAnyBagOpen.
local WINDOW_OPENED = {
	AUCTION_HOUSE_SHOW = "auction", BANKFRAME_OPENED = "bank", GUILDBANKFRAME_OPENED = "guildbank", TRADE_SHOW = "trade", MAIL_SHOW = "mail",
}
local WINDOW_CLOSED = {
	AUCTION_HOUSE_CLOSED = "auction", BANKFRAME_CLOSED = "bank", GUILDBANKFRAME_CLOSED = "guildbank", TRADE_CLOSED = "trade", MAIL_CLOSED = "mail",
}
-- A sighting credits the most recently opened window that is not the bags and is still open,
-- and the bags only when none is. Each window says its own count when it closes.
local BAGS = "bags"
-- A recipe linked in chat, or listed in another player's profession, is
-- no window's: each kind keeps its own count, said at the player's next
-- transition (a window closing, a new zone, leaving a group).
local HEARD = { "channel", "group", "guild", "whisper", "nearby", "linked" }
local CHAT_KIND = {
	CHAT_MSG_CHANNEL = "channel", CHAT_MSG_PARTY = "group", CHAT_MSG_PARTY_LEADER = "group", CHAT_MSG_RAID = "group",
	CHAT_MSG_RAID_LEADER = "group", CHAT_MSG_INSTANCE_CHAT = "group", CHAT_MSG_INSTANCE_CHAT_LEADER = "group",
	CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "guild", CHAT_MSG_WHISPER = "whisper", CHAT_MSG_BN_WHISPER = "whisper",
	CHAT_MSG_SAY = "nearby", CHAT_MSG_YELL = "nearby",
}
local LINKED = "linked"
local SEEN_LINES = { bags = ns.voice.seenBags, bank = ns.voice.seenBank, guildbank = ns.voice.seenGuildbank, auction = ns.voice.seenAuction,
	trade = ns.voice.seenTrade, mail = ns.voice.seenMail, linked = ns.voice.seenLinked, channel = ns.voice.heardChannel,
	group = ns.voice.heardGroup, guild = ns.voice.heardGuild, whisper = ns.voice.heardWhisper, nearby = ns.voice.heardNearby }
local openWindows = {}  -- [window] = true while open, the bags included
local openOrder = {}    -- the windows other than the bags, oldest first
local counts = {}       -- [window] = recipes first met while it was the credited window
-- Recipe items sighted under a window before their data loaded: a search lists items
-- the client has not met, and their recipes are known only when the load answers, often
-- after the window closes. The line waits for them at most this long. Unmeasured.
local DEFERRED_WAIT = 3
local deferred = {}     -- [itemID] = the window it was sighted under
local late = {}         -- [itemID] = when its window spoke without it
local LATE = "late" -- not a window: a recipe that answers after its window spoke is kept and never said
local closing = {}      -- [window] = token while its closed window waits for deferred items
local closeToken = 0

-- Chat is said only at Everything; a linked profession is a window, said at Sightings.
local CHAT_LEVEL = { channel = ns.ALERT.ALL, group = ns.ALERT.ALL, guild = ns.ALERT.ALL, whisper = ns.ALERT.ALL, nearby = ns.ALERT.ALL }

local function Unanswered(window)
	local unanswered = 0
	for _, owner in pairs(deferred) do
		if owner == window then unanswered = unanswered + 1 end
	end
	return unanswered
end

local function Say(window)
	local count = counts[window] or 0
	counts[window] = nil
	local announce = ns.options.announceNewFinds and ns.options.alertLevel >= (CHAT_LEVEL[window] or ns.ALERT.SIGHTINGS)
	ns.toolkit:Trace(ns.module, "window closed", "window", window, "counted", count, "said", count == 0 and "no_new" or announce and "yes" or "alerts_off")
	if count > 0 and announce then
		ns.toolkit:Say(ns.module, SEEN_LINES[window], count)
	end
end

-- Said once nothing waits, or the wait is up; a window
-- opened meanwhile keeps the count for its own close.
local function EndClosing(window, token)
	if not closing[window] or (token and token ~= closing[window]) then
		return
	end
	closing[window] = nil
	if openWindows[window] then
		-- Its ids stay, for the load results to credit to the open window.
		ns.toolkit:Trace(ns.module, "window reopened", "window", window, "unanswered", (Unanswered(window)))
		return
	end
	local unanswered = Unanswered(window)
	if unanswered > 0 then
		ns.toolkit:Trace(ns.module, "window waits", "window", window, "unanswered", unanswered)
	end
	for itemID, owner in pairs(deferred) do
		if owner == window then
			deferred[itemID] = nil
			late[itemID] = GetTime() -- its answer is still taken, without a line
		end
	end
	Say(window) -- the count as it stands; a recipe that answers later joins the list without a line
end

-- Every count kept outside a window is said, one line for each kind.
local function SayHeard()
	for _, kind in ipairs(HEARD) do
		if counts[kind] then Say(kind) end
	end
end

local function OpenWindow(window)
	if not openWindows[window] then
		openWindows[window] = true
		if window ~= BAGS then table.insert(openOrder, window) end
		ns.toolkit:Trace(ns.module, "window opened", "window", window)
	else
		ns.toolkit:Trace(ns.module, "window opened", "window", window, "again", "true")
	end
end

-- A closing window says its own line once the items it saw have answered, whatever else is still open.
local function CloseWindow(window)
	if not openWindows[window] then
		ns.toolkit:Trace(ns.module, "window closed", "window", window, "was_open", "false")
		return
	end
	openWindows[window] = nil
	SayHeard()
	for index, open in ipairs(openOrder) do
		if open == window then table.remove(openOrder, index) break end
	end
	if Unanswered(window) > 0 then
		closeToken = closeToken + 1
		local token = closeToken
		closing[window] = token
		ns.toolkit:Trace(ns.module, "window closed", "window", window, "waits", "items_loading")
		C_Timer.After(DEFERRED_WAIT, function() EndClosing(window, token) end)
		return
	end
	Say(window)
end

-- The bags have no one open or close event and the client does not always send BAG_CLOSED,
-- so their state is asked of IsAnyBagOpen whenever it can have changed.
local function SyncBags()
	local open = IsAnyBagOpen()
	if open then
		if not openWindows[BAGS] then OpenWindow(BAGS) end
	elseif openWindows[BAGS] then
		CloseWindow(BAGS)
	end
end

local function Target()
	local latest = openOrder[#openOrder]
	if latest then
		return latest
	end
	SyncBags()
	return openWindows[BAGS] and BAGS or nil
end

-- The bag's frame is hidden as the event fires; ask again once the client has settled.
local QueueBagSync = ns.toolkit:Coalesce(ns.module, SyncBags, nil, "bag sync")

-- The bag frames named in Blizzard_UIPanels_Game ContainerFrame.xml; the hooks only read.
local hookedBagFrames = {}
local function HookBagFrames()
	local names = { "ContainerFrameCombinedBags" }
	for index = 1, tonumber(NUM_CONTAINER_FRAMES) or 0 do names[#names + 1] = "ContainerFrame" .. index end
	for _, name in ipairs(names) do
		local bagFrame = _G[name]
		if bagFrame and not hookedBagFrames[name] then
			hookedBagFrames[name] = true
			bagFrame:HookScript("OnShow", QueueBagSync)
			bagFrame:HookScript("OnHide", QueueBagSync)
		end
	end
end

-- One refresh after a burst of new recipes, and only when the chosen level shows them.
local REFRESH_DELAY = 1
local QueueRefresh = ns.toolkit:Coalesce(ns.module, function() ns.SourcesChanged() end, REFRESH_DELAY, "sources refresh")

local function HasProfession(recipeID, caps)
	return (caps or ns.GetProfessionCaps())[ns.ProfessionLine(C_TradeSkillUI.GetTradeSkillLineForRecipe(recipeID))] ~= nil
end

-- Trainers save the recipe; vendors, drops and quests save its items.
local function SourceKnown(recipeID)
	if ns.db.found.recipes[recipeID] then return true end
	for _, itemID in ipairs(ns.GetRecipeItems(recipeID) or {}) do
		if ns.db.found.items[itemID] then return true end
	end
	return false
end

-- Counted toward the open window's closing line once: a repeat sighting is not counted again.
local function Note(bucket, id, level, window, caps)
	local met = ns.db.met[bucket]
	local mine = level == LEVEL.SELF and not ns.IsMine(ns.db.metBy[bucket], id)
	if mine then ns.MarkMine(ns.db.metBy[bucket], id) end
	if met[id] and met[id] <= level then return end
	met[id] = level
	if level == LEVEL.SELF and bucket == "recipes" then
		window = window or Target()
		if not window then
			ns.toolkit:Trace(ns.module, "recipe seen", "id", id, "counted", "false", "reason", "no_window")
		elseif window == LATE then
			ns.toolkit:Trace(ns.module, "recipe seen", "id", id, "counted", "false", "reason", "answered_late")
		elseif SourceKnown(id) then
			-- Its source line already said it: a recipe bought from a vendor lands in the bags right after.
			ns.toolkit:Trace(ns.module, "recipe seen", "id", id, "counted", "false", "reason", "source_known")
		elseif HasProfession(id, caps) then
			counts[window] = (counts[window] or 0) + 1
			ns.toolkit:Trace(ns.module, "recipe seen", "id", id, "window", window)
		else
			ns.toolkit:Trace(ns.module, "recipe seen", "id", id, "counted", "false", "reason", "other_profession")
		end
	end
	if level <= math.max(ns.options.sourceLevel, LEVEL.SELF) then QueueRefresh() end
end

-- A recipe any character on the account knows is met at Self Found: knowing it is seeing it.
-- One table write, no window count and no refresh; true when it is new.
function ns.NoteKnown(recipeID)
	local met = ns.db.met.recipes
	ns.MarkMine(ns.db.metBy.recipes, recipeID)
	if met[recipeID] == LEVEL.SELF then return false end
	met[recipeID] = LEVEL.SELF
	return true
end

-- A line without a link costs one plain search.
local function OnChat(message, kind)
	if not Readable(message) or not message:find("|H", 1, true) then
		return
	end
	local level = LEVEL.SELF
	for id in message:gmatch("|Hitem:(%d+)") do
		local linkedID = tonumber(id)
		local itemID = ns.IsRecipeItem(linkedID)
		if itemID then
			local recipeID = ns.GetSeededRecipe(itemID) or ns.db.itemRecipe[itemID]
			if recipeID then
				-- A loot line has no kind: it is the player's own window at work (mail, a trade, the auction house).
				Note("recipes", recipeID, level, kind)
			else
				Note("items", itemID, level)
				ns.db.pendingItems[itemID] = ns.db.pendingItems[itemID] or {} -- linked by ns.LinkPending
			end
		end
	end
	for id in message:gmatch("|Henchant:(%d+)") do
		local spellID = tonumber(id)
		if C_TradeSkillUI.GetTradeSkillLineForRecipe(spellID) then
			Note("recipes", spellID, level, kind)
		end
	end
end

-- Another player's shown profession lists every recipe they know, which the player saw for themselves.
-- The walk is sliced like the unlearned read, at least one recipe a frame.
local shownPending
local shownRun = 0 -- a newer profession shown ends the walk of an older one
local SHOWN_STEP_MS = 2
-- Full passes whose missing count did not shrink. TRADE_SKILL_LIST_UPDATE repeats every few seconds,
-- so at ns.MAX_ITEM_ATTEMPTS the walk ends, as an item that never answers does.
local shownStalls, shownLastMissing = 0, nil

-- The walk is over a snapshot of the list, so it is done only once a pass found info for every id:
-- the next list update walks again. Notes are idempotent, so a repeat pass costs only reads.
local function ReadShownStep(run, ids, at, started, learned, missing)
	if run ~= shownRun then return end
	local stepStart = debugprofilestop()
	local count = #ids
	while at <= count do
		-- The window closed or switched, or its data is reloading:
		-- shownPending is still set, so the next update walks again.
		if not C_TradeSkillUI.IsTradeSkillReady() then return end
		local recipeInfo = C_TradeSkillUI.GetRecipeInfo(ids[at])
		-- A table without its name is not loaded yet: not an answer.
		if not (recipeInfo and recipeInfo.name) then
			missing = missing + 1
		elseif recipeInfo.learned then
			learned = learned + 1
			-- No caps given: an early read can come back empty, so they are read where the recipe is counted.
			Note("recipes", ids[at], LEVEL.SELF, LINKED)
		end
		at = at + 1
		if debugprofilestop() - stepStart >= SHOWN_STEP_MS then break end
	end
	--@debug@
	ns.PerfMs("heard shown profession step", debugprofilestop() - stepStart)
	--@end-debug@
	if at <= count then
		RunNextFrame(function() ReadShownStep(run, ids, at, started, learned, missing) end)
	else
		-- Ids the list gained after the snapshot are not read yet either.
		missing = missing + math.max(0, #C_TradeSkillUI.GetAllRecipeIDs() - count)
		local gaveUp = false
		if missing == 0 then
			shownPending = nil
		else
			shownStalls = (shownLastMissing and missing >= shownLastMissing) and shownStalls + 1 or 0
			shownLastMissing = missing
			if shownStalls >= ns.MAX_ITEM_ATTEMPTS then
				shownPending, gaveUp = nil, true
			end
		end
		ns.toolkit:Trace(ns.module, "shown profession", "recipes", count, "learned", learned, "missing", missing, "next", gaveUp and "given_up" or missing > 0 and "reread" or "done", "ms", debugprofilestop() - started)
	end
end

local function ReadShownProfession()
	if not shownPending or not C_TradeSkillUI.IsTradeSkillReady() then
		return
	end
	local linked = C_TradeSkillUI.IsTradeSkillLinked()
	local guild = C_TradeSkillUI.IsTradeSkillGuild() or C_TradeSkillUI.IsTradeSkillGuildMember()
	if not (linked or guild) then
		shownPending = nil
		return
	end
	shownRun = shownRun + 1
	ReadShownStep(shownRun, C_TradeSkillUI.GetAllRecipeIDs(), 1, debugprofilestop(), 0, 0)
end

-- A recipe item seen in the bags or on any item tooltip is met at Self Found, but says nothing of
-- where it came from. An item whose data is still loading is read again on the next sighting.
local itemsDone = {} -- [itemID] = true once read this session, a recipe or not
local itemAttempts = {} -- [itemID] = reads that got no answer; some recipe items never answer

local function NoteSeenItem(itemID, loadAnswered, silent)
	if itemsDone[itemID] then
		return
	end
	if not ns.IsRecipeItem(itemID) then
		itemsDone[itemID] = true
		return
	end
	local recipeID = ns.GetSeededRecipe(itemID) or ns.db.itemRecipe[itemID]
	-- A load answer still gets through; a fresh sighting past the cap does not ask the client again.
	if recipeID == nil then
		if (itemAttempts[itemID] or 0) >= ns.MAX_ITEM_ATTEMPTS and not loadAnswered then
			return
		end
		recipeID = ns.GetTaughtRecipe(itemID)
	end
	local window = silent and LATE or deferred[itemID] or Target()
	if recipeID ~= nil then
		itemsDone[itemID] = true
		deferred[itemID] = nil
		if recipeID then
			Note("recipes", recipeID, LEVEL.SELF, window)
		end
	else
		itemAttempts[itemID] = (itemAttempts[itemID] or 0) + 1
		if itemAttempts[itemID] >= ns.MAX_ITEM_ATTEMPTS then
			ns.toolkit:Trace(ns.module, "item skipped", "id", itemID, "attempts", itemAttempts[itemID], "reason", "no_answer")
		end
		if window then
			deferred[itemID] = window -- read again when its data loads, for the window that saw it
		end
	end
end

-- Bag reads are allowed in combat.
local function ReadBags()
	local lastBag = NUM_BAG_SLOTS + (Enum.BagIndex and Enum.BagIndex.ReagentBag and 1 or 0)
	for bag = 0, lastBag do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local itemID = C_Container.GetContainerItemID(bag, slot)
			if itemID then
				NoteSeenItem(itemID)
			end
		end
	end
end

-- Its tabs as the window lists them (Camelot BankFrame.lua, GetNumPagesForBankType),
-- or its single container on a client without tabs.
local function ReadBank()
	local containers = {}
	if C_Bank and C_Bank.FetchPurchasedBankTabData and Enum.BankType then
		for _, bankType in ipairs({ Enum.BankType.Character, Enum.BankType.Account }) do
			for _, tab in ipairs(bankType and C_Bank.FetchPurchasedBankTabData(bankType) or {}) do containers[#containers + 1] = tab.ID end
		end
	end
	if #containers == 0 and Enum.BagIndex and Enum.BagIndex.Characterbanktab then containers[1] = Enum.BagIndex.Characterbanktab end
	local items, recipes = 0, 0
	for _, bag in ipairs(containers) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local itemID = C_Container.GetContainerItemID(bag, slot)
			if itemID then
				items = items + 1
				if ns.IsRecipeItem(itemID) then recipes = recipes + 1 end
				NoteSeenItem(itemID)
			end
		end
	end
	ns.toolkit:Trace(ns.module, "bank read", "containers", #containers, "items", items, "recipe_items", recipes)
end

-- The tab on screen, read as its items arrive. The client holds a tab only once the window asks for it,
-- and asking for the others would be a server request the player did not make.
local GUILD_BANK_SLOTS = 98 -- MAX_GUILDBANK_SLOTS_PER_TAB, a local in Blizzard_GuildBankUI.lua
local function ReadGuildBank()
	local tab = GetCurrentGuildBankTab()
	local items, recipes = 0, 0
	for slot = 1, tab and tab > 0 and GUILD_BANK_SLOTS or 0 do
		local link = GetGuildBankItemLink(tab, slot)
		local itemID = link and Readable(link) and C_Item.GetItemInfoInstant(link)
		if itemID then
			items = items + 1
			if ns.IsRecipeItem(itemID) then recipes = recipes + 1 end
			NoteSeenItem(itemID)
		end
	end
	ns.toolkit:Trace(ns.module, "guild bank read", "tab", tab, "items", items, "recipe_items", recipes)
end

-- Every item a search lists counts as seen.
local function ReadBrowseResults(results)
	for _, result in ipairs(results or {}) do
		local itemID = result.itemKey and result.itemKey.itemID
		if itemID then NoteSeenItem(itemID) end
	end
end

-- Only reads the item ID; never touches the tooltip.
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(_, data)
	local itemID = ns.db and data and data.id
	if itemID and Readable(itemID) then
		NoteSeenItem(itemID)
	end
end)

local handlers = {
	ITEM_DATA_LOAD_RESULT = function(itemID, loaded)
		local window = deferred[itemID]
		-- An item the scan gave up on (no window open, nothing deferred) can still answer its last request.
		local gaveUp = not window and (itemAttempts[itemID] or 0) >= ns.MAX_ITEM_ATTEMPTS and not itemsDone[itemID]
		if loaded and late[itemID] and not window then
			-- How long past its window's line the item answered: the measure for DEFERRED_WAIT.
			ns.toolkit:Trace(ns.module, "item late", "id", itemID, "after_s", GetTime() - late[itemID])
			late[itemID] = nil
			NoteSeenItem(itemID, true, true)
		elseif loaded and (window or gaveUp) then
			if gaveUp then ns.toolkit:Trace(ns.module, "item late", "id", itemID, "reread", "true") end
			NoteSeenItem(itemID, true)
		elseif window then
			deferred[itemID] = nil -- never answers
		end
		if window and closing[window] and Unanswered(window) == 0 then
			EndClosing(window)
		end
	end,
	NEW_RECIPE_LEARNED = function(recipeID)
		if type(recipeID) == "number" and ns.NoteKnown(recipeID) then
			ns.toolkit:Trace(ns.module, "recipe learned", "id", recipeID)
		end
	end,
	BAG_UPDATE_DELAYED = function() ReadBags() end,
	-- Items a window spoke without that never answered this
	-- session; with "item late", the measure for DEFERRED_WAIT.
	PLAYER_LOGOUT = function()
		local count, longest = 0, 0
		for _, since in pairs(late) do
			count, longest = count + 1, math.max(longest, GetTime() - since)
		end
		if count > 0 then ns.toolkit:Trace(ns.module, "items never answered", "count", count, "longest_wait_s", longest) end
	end,
	PLAYER_ENTERING_WORLD = function()
		HookBagFrames()
		ReadBags()
		SayHeard() -- into or out of a dungeon, or through a loading screen
	end,
	AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = function() ReadBrowseResults(C_AuctionHouse.GetBrowseResults()) end,
	AUCTION_HOUSE_BROWSE_RESULTS_ADDED = function(results) ReadBrowseResults(results) end,
	PLAYERBANKSLOTS_CHANGED = function()
		if openWindows.bank then ReadBank() end
	end,
	GUILDBANKBAGSLOTS_CHANGED = function()
		if openWindows.guildbank then ReadGuildBank() end
	end,
	BAG_CLOSED = function() QueueBagSync() end,
	TRADE_SKILL_SHOW = function()
		shownPending, shownStalls, shownLastMissing = true, 0, nil
		shownRun = shownRun + 1
		ReadShownProfession()
	end,
	TRADE_SKILL_DATA_SOURCE_CHANGED = function()
		shownPending, shownStalls, shownLastMissing = true, 0, nil
		shownRun = shownRun + 1
		ReadShownProfession()
	end,
	TRADE_SKILL_LIST_UPDATE = function() ReadShownProfession() end,
}
for _, event in ipairs(CHAT_EVENTS) do
	handlers[event] = function(message) OnChat(message, CHAT_KIND[event]) end
end
-- A group can last for hours, so its own changes are transitions too.
for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "GROUP_JOINED", "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "TRADE_SKILL_CLOSE" }) do
	handlers[event] = SayHeard
end
for event, window in pairs(WINDOW_OPENED) do
	handlers[event] = function()
		OpenWindow(window)
		if event == "BANKFRAME_OPENED" then ReadBank() end
		if event == "GUILDBANKFRAME_OPENED" then ReadGuildBank() end
	end
end
for event, window in pairs(WINDOW_CLOSED) do
	handlers[event] = function()
		CloseWindow(window)
		QueueBagSync() -- closing the window may have closed the bags with it
	end
end
-- Nothing is read before the saved data has loaded.
for event, handler in pairs(handlers) do
	handlers[event] = function(...)
		if ns.db then handler(...) end
	end
end
--@debug@
-- Each event's own cost by name, so a slow frame is traced to the event that ran in it.
for event, handler in pairs(handlers) do
	handlers[event] = function(...)
		local started = debugprofilestop()
		handler(...)
		ns.Perf("heard " .. event, started)
	end
end
--@end-debug@
ns.toolkit:EventFrame(ns.module, handlers)
