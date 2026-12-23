-- Sharing finds with party, raid, guild and friends who run the same module (docs/sharing.md): ns.toolkit:NewShare. Only a
-- module that shares lists this file in its TOC, after Work.lua and ChatThrottleLib; the rest never load it.
local _, ns = ...
local work = ns.toolkit
local ChatThrottleLib = ChatThrottleLib

local MESSAGES = "h" -- the messages' own version, last in the prefix: copies with another letter never hear each other
local MOST_BYTES = 255 -- the client's limit for one addon message
local MAX_PREFIX, MAX_ID = 16, 12
local HOLD = 3 -- seconds a group, a guild or a run of finds must be quiet before it is spoken to
local HOLD_MOST = 15 -- a raid's roster may never be quiet
local ANSWER_WAIT, TRIES = 15, 3
local SAME_PAGE = 2 -- seconds in which whoever asks for a page just sent to their channel is about to hear it
local MOST_PAGES = 4 -- more new finds than this are asked for, not told
local TURN = 16 -- replies taken from one player before the next waiting is asked
local AHEAD = 3600 -- seconds a number may be ahead of the server's clock: a trainer's whole list is found in one second
local MAX_TEXT, MAX_PLAYERS = 65536, 50 -- saved for one player; players saved
local MAX_IDS = 3 -- taken from one character a session: a crash before the first save gives a player a new one
local FORGET_AFTER = 180 * 86400
local LIST_KEPT = 120 -- seconds this player's own list is kept once someone asked for it
local READ_A_FRAME = 20 -- saved messages read each frame after login

-- Whole numbers go as base 36. One above what the client's own calls take, or no number, reads as nil.
local DIGITS, MAX_NUMBER = "0123456789abcdefghijklmnopqrstuvwxyz", 2 ^ 31 - 1
function work.Base36(number)
	local text = ""
	repeat
		local digit = number % 36
		text, number = DIGITS:sub(digit + 1, digit + 1) .. text, (number - digit) / 36
	until number == 0
	return text
end
function work.FromBase36(text)
	local number = text and tonumber(text, 36)
	return number and number <= MAX_NUMBER and number or nil
end
local Base36, Number = work.Base36, work.FromBase36

-- "v0.1.0-beta.8" as one number that compares in order, a full release after its betas; nil for a working build's stamp.
local function ReleaseNumber(version)
	local major, minor, patch, rest = (version or ""):match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
	local beta = rest == "" and 999 or rest and rest:match("^%-beta%.(%d+)$")
	return beta and ((major * 100 + minor) * 100 + patch) * 1000 + beta
end

-- The player's own party or raid, which leaves out those met in a battleground.
local function GroupChannel() return IsInRaid(LE_PARTY_CATEGORY_HOME) and "RAID" or "PARTY" end
local function InGroup(name)
	if UnitInParty(name, LE_PARTY_CATEGORY_HOME) then return true end
	local index = UnitInRaid(name, LE_PARTY_CATEGORY_HOME)
	return not issecretvalue(index) and index ~= nil
end
local function InGuild(name) return IsInGuild() and C_GuildInfo.MemberExistsByName(name) end

local Share = {}

-- spec, what a module supplies:
--   format: a number, raised when the meaning of what it writes changes.
--   write(entry, context) -> source, find: two texts of letters, digits, "." and "-"; nil for an entry that is not shared.
--   read(source, finds, saved) -> whether anything changed, how many finds are new, and how many of those the module counts
--     apart: finds is a list of texts; saved is true for what an earlier session took, which is no news.
--   changed(), optional: friends' finds came in.
function work:NewShare(module, spec)
	local share = setmetatable({ module = module, spec = spec, prefix = module.addon .. spec.format .. MESSAGES,
		release = ReleaseNumber(C_AddOns.GetAddOnMetadata(module.addon, "Version")),
		channels = {}, due = {}, said = {}, -- by channel: joined, which hello it is owed, when one was said
		friends = {}, greeted = {}, met = {}, -- by player name
		fresh = {}, waiting = {}, flying = {}, failures = {}, again = {}, battleNet = "", new = 0, apart = 0, turn = 0,
		counts = { asked = 0, replies = 0, told = 0, finds = 0, refused = 0, gave_up = 0, send_failed = 0 },
	}, { __index = Share })
	assert(#share.prefix <= MAX_PREFIX, "NewShare: the prefix is over " .. MAX_PREFIX .. " characters")
	share.HelloSoon = self:Coalesce(module, function() share:SayHello() end, HOLD, "share hello", HOLD_MOST)
	share.TellSoon = self:Coalesce(module, function() share:Tell() end, HOLD, "share tell", HOLD_MOST)
	share.RefreshSoon = self:Coalesce(module, function() share:Refresh() end, 0.5, "share refresh")
	share.ReadSoon = self:Coalesce(module, function() share:ReadSaved() end, nil, "share read saved")
	local function Refresh() share:Refresh() end
	local function BattleNetChanged()
		share.battleNetDirty = true
		share.RefreshSoon()
	end
	self:EventFrame(module, {
		PLAYER_ENTERING_WORLD = Refresh, CHAT_DISABLED_CHANGED = Refresh,
		GROUP_ROSTER_UPDATE = share.RefreshSoon, PLAYER_GUILD_UPDATE = share.RefreshSoon, GUILD_ROSTER_UPDATE = share.RefreshSoon,
		GROUP_JOINED = function()
			share.channels = { GUILD = share.channels.GUILD } -- another group may have the same channel
			share.RefreshSoon()
		end,
		CHAT_SERVER_RECONNECTED = function() share:Again() end,
		-- Messages may not arrive in a chat lockdown, so its end is a fresh start. The event fires for fights too.
		ADDON_RESTRICTION_STATE_CHANGED = function(kind, state)
			if kind == Enum.AddOnRestrictionType.Chat and state == Enum.AddOnRestrictionState.Inactive then share:Again(true) end
		end,
		FRIENDLIST_UPDATE = function()
			share.friendsDirty = true
			share.RefreshSoon()
		end,
		BN_FRIEND_INFO_CHANGED = BattleNetChanged, BN_FRIEND_LIST_SIZE_CHANGED = BattleNetChanged,
		-- The sender comes with a realm, which the friend list and the group leave off.
		CHAT_MSG_ADDON = function(prefix, text, channel, sender)
			if prefix ~= share.prefix then return end
			local started = debugprofilestop()
			share:Hear(text, channel, Ambiguate(sender, "none"))
			work:Time(module, "share heard", started)
		end,
		-- The game answers a whisper to someone who left with this line in the player's chat, so they are not asked again.
		CHAT_MSG_SYSTEM = function(text)
			local asking = share.asking
			if asking and not issecretvalue(text) and text == ERR_CHAT_PLAYER_NOT_FOUND_S:format(asking.name) then share:GiveUp("gone") end
		end,
		PLAYER_LOGOUT = function() share:LogSession() end,
	})
	return share
end

-- Counts a failure for the session line. Returns whether it is the first of its kind, which is a line of its own.
function Share:Failed(count, key)
	self.counts[count] = self.counts[count] + 1
	if self.failures[key] then return false end
	self.failures[key] = true
	return true
end

-- db.exchange: this player's ID and last number, and for each other player their last number, when they were heard, and
-- their finds as they came. each(add) calls add(entry, context) for every find of this player's own; it is called again
-- when someone asks for them.
function Share:Load(db, each)
	local format, now = self.spec.format .. MESSAGES, GetServerTime()
	if type(db.exchange) ~= "table" or db.exchange.format ~= format then
		-- In the order they were found, so those of one source stay together in a message.
		local list = {}
		each(function(entry) list[#list + 1] = entry end)
		table.sort(list, function(a, b) return (a.rev or 0) < (b.rev or 0) end)
		for index, entry in ipairs(list) do entry.rev = index end
		-- The time beside the random part, so two clients whose random numbers start alike still differ.
		db.exchange = { format = format, id = Base36(now) .. Base36(math.random(36 ^ 3, 36 ^ 4 - 1)), last = #list, players = {} }
	end
	self.saved, self.each, self.started, self.told = db.exchange, each, now, db.exchange.last
	local unread, ids, players = { at = 0 }, {}, db.exchange.players
	for id, player in pairs(players) do
		if now - player.heard > FORGET_AFTER then players[id] = nil else ids[#ids + 1] = id end
	end
	-- The one heard from last has the last word again.
	table.sort(ids, function(a, b) return players[a].heard < players[b].heard end)
	for _, id in ipairs(ids) do
		for _, text in ipairs(players[id]) do unread[#unread + 1] = text end
	end
	if #unread > 0 then
		self.unread = unread
		self.ReadSoon()
	end
end

-- Friends' finds of earlier sessions, a few messages a frame, so a long list is never one long frame. Sharing starts after.
function Share:ReadSaved()
	local unread = self.unread
	for index = unread.at + 1, math.min(unread.at + READ_A_FRAME, #unread) do self:Read(unread[index], true) end
	unread.at = unread.at + READ_A_FRAME
	if unread.at < #unread then return self.ReadSoon() end
	self.unread = nil
	if self.spec.changed then self.spec.changed() end
	self:Refresh()
end

-- An entry of this player's that is new or says something else now. Numbers follow the server's clock: the ones a crash lost
-- are never given again, and no one can use up the numbers to come (Take). context is handed to spec.write.
function Share:Mark(entry, context)
	local saved = self.saved
	saved.last = math.max(saved.last + 1, GetServerTime())
	entry.rev, self.fresh[entry], self.list = saved.last, context or true, nil
	self.TellSoon()
end

-- Entries, given with their contexts, in the order of their numbers.
local function Ordered(contexts)
	local list = {}
	for entry in pairs(contexts) do list[#list + 1] = entry end
	table.sort(list, function(a, b) return a.rev < b.rev end)
	list.context = contexts
	return list
end

-- All of this player's finds, built when someone first asks and let go when it is no longer likely that anyone will.
function Share:List()
	if not self.list then
		local contexts = {}
		self.each(function(entry, context)
			if entry.rev then contexts[entry] = context or true end
		end)
		self.list = Ordered(contexts)
		C_Timer.After(LIST_KEPT, function() self.list = nil end)
	end
	return self.list
end

-- One message of the finds numbered after a number: as many as fit, those of one source together. Returns it and the
-- number it reaches, which is the last when nothing is left.
function Share:Page(after, list)
	local saved = self.saved
	local first, last = 1, #list
	while first <= last do
		local middle = math.floor((first + last) / 2)
		if list[middle].rev <= after then first = middle + 1 else last = middle - 1 end
	end
	local head = "D" .. saved.id .. " " .. Base36(after) .. " "
	local room = MOST_BYTES - #head - #Base36(saved.last) - 1
	local sources, finds, reached = {}, {}, saved.last
	for index = first, #list do
		local entry = list[index]
		local source, find = self.spec.write(entry, list.context[entry])
		if source then
			local held = finds[source]
			local size = #find + 1 + (held and 0 or #source + 1)
			if size > room then
				assert(#sources > 0, "NewShare: a find is too long for one message")
				reached = list[index - 1].rev
				break
			end
			room = room - size
			if held then
				held[#held + 1] = find
			else
				sources[#sources + 1], finds[source] = source, { find }
			end
		end
	end
	for index, source in ipairs(sources) do sources[index] = source .. ":" .. table.concat(finds[source], ",") end
	return head .. Base36(reached) .. " " .. table.concat(sources, ";"), reached
end

function Share:Read(text, saved)
	for source, finds in text:gmatch("([%w%.%-]+):([%w%.%-,]+)") do
		local list = {}
		for find in finds:gmatch("[^,]+") do list[#list + 1] = find end
		local changed, new, apart = self.spec.read(source, list, saved)
		if not saved then
			self.changed = self.changed or changed
			self.counts.finds = self.counts.finds + #list
			self.new, self.apart = self.new + (new or 0), self.apart + (apart or 0)
		end
	end
end

-- For the module's chat lines: the finds new since the last call, those the module counts apart, and, once a session, whether
-- someone runs a newer release.
function Share:News()
	local new, apart, newer = self.new, self.apart, self.newer
	self.new, self.apart = 0, 0
	if newer then self.newer = false end
	return new, apart, newer or false
end

function Share:Trusts(name)
	return self.friends[name] or InGroup(name) or InGuild(name)
end

function Share:Ready()
	return self.open and not C_ChatInfo.InChatMessagingLockdown()
end

function Share:Send(text, channel, target, done)
	ChatThrottleLib:SendAddonMessage("BULK", self.prefix, text, channel, target, nil, function(_, sent, result)
		if not sent and self:Failed("send_failed", channel .. tostring(result)) then
			self.module.log.release("share send failed", "kind", text:sub(1, 1), "channel", channel, "result", result)
		end
		if done then done() end
	end)
end

-- "H" asks who holds what and says what this player holds; "A" only says it: the ID, the last number and the release.
function Share:Holding(kind)
	return ("%s%s %s %s"):format(kind, self.saved.id, Base36(self.saved.last), self.release and Base36(self.release) or "")
end

function Share:SayHello()
	if not self:Ready() then return end
	for channel, kind in pairs(self.due) do
		if self.channels[channel] then
			self.said[channel] = GetTime()
			self:Send(self:Holding(kind), channel)
		end
	end
	wipe(self.due)
end

-- New finds go out once, to everyone who may have them; who missed one asks when the next message shows the gap. A channel is
-- told even with no one met there, since a hello can be lost.
function Share:Tell()
	if not self:Ready() or not next(self.fresh) then return end
	if next(self.channels) or next(self.met) then
		local pages, after, list = {}, self.told, Ordered(self.fresh)
		repeat
			pages[#pages + 1], after = self:Page(after, list)
		until after >= self.saved.last or #pages > MOST_PAGES
		if #pages > MOST_PAGES then pages = { self:Holding("A") } end
		for _, page in ipairs(pages) do
			for channel in pairs(self.channels) do self:Send(page, channel) end
			for name in pairs(self.friends) do
				if self.met[name] and not InGroup(name) and not InGuild(name) then self:Send(page, "WHISPER", name) end
			end
		end
		self.counts.told = self.counts.told + #pages
	end
	self.told, self.fresh = self.saved.last, {}
end

function Share:Refuse(name, channel, reason)
	if self:Failed("refused", reason) then
		self.module.log.beta("share batch rejected", "name", name, "channel", channel, "reason", reason)
	end
end

function Share:Hear(text, channel, sender)
	if not self:Ready() then return end
	local kind, id, rest = text:match("^([HAGD])(%w+) (.*)$")
	-- A player's own messages come back to them, and "G" names the one who is asked.
	if (id == self.saved.id) ~= (kind == "G") then return end
	if not self:Trusts(sender) then
		-- Before the guild's roster has come its members look like strangers; their next message is taken. A friend who comes
		-- back can say hello before the friend list shows them, so they are greeted again once it does. Only for a hello, or
		-- each find refused while the list was short would have the two start over.
		if channel == "WHISPER" then
			if kind == "H" then self.greeted[sender] = nil end
			self:Refuse(sender, channel, "stranger")
		end
		return
	end
	if not kind or #id > MAX_ID then return self:Refuse(sender, channel, "unreadable") end
	if kind == "G" then return self:Reply(sender, Number(rest)) end
	local met = self.met[sender] or { ids = {}, count = 0 }
	self.met[sender] = met
	if not met.ids[id] then
		-- More is someone filling the saved finds.
		if met.count >= MAX_IDS then return self:Refuse(sender, channel, "too_many_ids") end
		met.ids[id], met.count = true, met.count + 1
	end
	local after, last, finds, release
	if kind == "D" then
		after, last, finds = rest:match("^(%w+) (%w+) ([%w%.%-,:;]*)$")
		after = Number(after)
	else
		last, release = rest:match("^(%w+) ?(%w*)$")
	end
	last = Number(last)
	if not last or kind == "D" and not after then return self:Refuse(sender, channel, "unreadable") end
	-- Such a number is not that player's: taken, it would hide their real finds until the clock reached it.
	if last > GetServerTime() + AHEAD then return self:Refuse(sender, channel, "ahead_of_the_clock") end
	if kind == "D" then return self:Take(sender, id, after, last, finds) end
	if self.newer == nil and self.release and (Number(release) or 0) > self.release then self.newer = true end
	if kind == "H" then
		-- They were listening for the length of the hold before they said this, so a hello of this player's in it was heard.
		local now = GetTime()
		if now - math.max(met.answered or -HOLD, self.said[channel] or -HOLD) >= HOLD then
			met.answered = now
			self:Send(self:Holding("A"), "WHISPER", sender)
		end
	end
	local player = self.saved.players[id]
	if player then
		player.heard = GetServerTime()
		-- A crash took back numbers that ran ahead of the clock, and the next finds are numbered below them.
		if last < player.last and player.last > player.heard then player.last = last end
	end
	self:Want(sender, id, last)
end

-- To the whole group or guild of the one who asks: whoever else is behind takes the same message.
function Share:Reply(name, after)
	if not after or after >= self.saved.last then return end
	local channel, target = "WHISPER", name
	if InGroup(name) then
		channel, target = GroupChannel(), nil
	elseif InGuild(name) then
		channel, target = "GUILD", nil
	end
	local flying, page = self.flying, channel .. (target or after)
	if flying[name] or flying[page] then return end
	flying[name], flying[page] = true, true
	self.counts.replies = self.counts.replies + 1
	self:Send(self:Page(after, self:List()), channel, target, function()
		flying[name] = nil
		if target then
			flying[page] = nil
		else
			C_Timer.After(SAME_PAGE, function() flying[page] = nil end)
		end
	end)
end

function Share:Reached(id)
	local player = self.saved.players[id]
	return player and player.last or 0
end

function Share:Want(name, id, last)
	local asking = self.asking
	if asking and asking.name == name and asking.id == id then
		asking.last = math.max(asking.last, last)
	else
		self:Wait({ name = name, id = id, last = last, since = GetTime(), replies = 0, finds = 0 })
	end
end

function Share:Wait(peer)
	self.turn = self.turn + 1
	self.waiting[peer.name], peer.turn = peer, self.turn
	self:Next()
end

-- One player is asked at a time, the longest waiting first.
function Share:Next()
	if self.asking or not self:Ready() then return end
	local first
	for _, wait in pairs(self.waiting) do
		if not first or wait.turn < first.turn then first = wait end
	end
	if not first then return end
	self.waiting[first.name] = nil
	if first.last <= self:Reached(first.id) or not self:Trusts(first.name) or not self:Room(first.id) then return self:Next() end
	self.asking, first.tries, first.left = first, 0, TURN
	self:Ask()
end

function Share:Ask()
	local asking, try = self.asking, {}
	asking.try, asking.tries = try, asking.tries + 1
	self.counts.asked = self.counts.asked + 1
	self:Send(("G%s %s"):format(asking.id, Base36(self:Reached(asking.id))), "WHISPER", asking.name, function()
		C_Timer.After(ANSWER_WAIT, function()
			if self.asking ~= asking or asking.try ~= try then return end
			if not self:Ready() then -- no answer comes in a chat lockdown, so its end asks anew
				self.asking = nil
				return self:Wait(asking)
			end
			if asking.tries < TRIES then return self:Ask() end
			self:GiveUp("no_answer")
		end)
	end)
end

function Share:GiveUp(reason)
	local asking = self.asking
	if self:Failed("gave_up", asking.name .. reason) then
		self.module.log.release("share gave up", "name", asking.name, "collection", asking.id, "reason", reason,
			"held", self:Reached(asking.id), "last", asking.last)
	end
	self:Finish()
end

function Share:Finish()
	self.asking = nil
	if self.changed then
		self.changed = nil
		if self.spec.changed then self.spec.changed() end
	end
	self:Next()
end

-- Finds that carry on from what is held are kept as they came. Any that leave a gap are asked for from where this player is.
function Share:Take(name, id, after, reached, finds)
	local held, count = self:Reached(id), self.counts.finds
	if reached <= held then return end
	if after > held then return self:Want(name, id, reached) end
	local room, oldest = self:Room(id)
	if not room then return end
	-- Read before it is saved: a text the module fails on must not come back at every login.
	self:Read(finds)
	local players, asking = self.saved.players, self.asking
	if oldest then players[oldest] = nil end
	local player = players[id] or { size = 0 }
	players[id], player.last, player.heard = player, reached, GetServerTime()
	if finds ~= "" then
		player[#player + 1], player.size = finds, player.size + #finds
		if player.size > MAX_TEXT and not self.again[id] then
			-- Much of it is finds that changed since. All of them as they are now take less, so they are asked for once more.
			self.again[id], players[id] = true, nil
			if not asking or asking.id ~= id then return self:Want(name, id, reached) end
		end
		while player.size > MAX_TEXT do player.size = player.size - #table.remove(player, 1) end
	end
	if not asking then return self:Finish() end
	if asking.id ~= id then return end
	asking.replies, asking.finds, asking.left = asking.replies + 1, asking.finds + self.counts.finds - count, asking.left - 1
	if self:Reached(id) >= asking.last then
		self.module.log.working("share synced", "name", asking.name, "collection", id, "replies", asking.replies,
			"finds", asking.finds, "seconds", GetTime() - asking.since)
		self:Finish()
	elseif asking.left > 0 then
		asking.tries = 0
		self:Ask()
	else
		self.asking = nil
		self:Wait(asking)
	end
end

-- Whether this player's finds may be saved, and whose make room for them: the one heard from longest ago, unless that too was
-- this session. Then each would be asked for again as the other came back.
function Share:Room(id)
	local players = self.saved.players
	if players[id] then return true end
	local count, oldest = 0, nil
	for other, player in pairs(players) do
		count = count + 1
		if not oldest or player.heard < players[oldest].heard then oldest = other end
	end
	if count < MAX_PLAYERS then return true end
	return players[oldest].heard < self.started, oldest
end

-- The characters of a Battle.net friend a whisper reaches: in this game, on this realm by the game's own word, as its friends
-- tooltip asks it (Blizzard_FriendsFrame/Camelot/FriendsFrame.lua:2063), and of this faction.
local function BattleNetCharacters(index)
	local names = ""
	for account = 1, C_BattleNet.GetFriendNumGameAccounts(index) do
		local game = C_BattleNet.GetFriendGameAccountInfo(index, account)
		if game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID
			and game.characterName and game.factionName == UnitFactionGroup("player") then
			local answered, same = pcall(C_BattleNet.IsGameAccountOnSameRealm, game.gameAccountID)
			if answered and not issecretvalue(same) and same then names = names .. "\n" .. Ambiguate(game.characterName, "none") end
		end
	end
	return names
end

-- All are read when one changes, since a friend's place in the list moves as others come and go. Most changes are a zone or a
-- status, and end here.
function Share:ReadBattleNet()
	self.battleNetDirty = nil
	local names = ""
	for friend = 1, BNGetNumFriends() do names = names .. BattleNetCharacters(friend) end
	if names ~= self.battleNet then self.battleNet, self.friendsDirty = names, true end
end

-- Each friend outside the group and guild gets a hello when first seen online. One who comes back greets this player. A name
-- that leaves the list stays greeted: the list can come back short for a moment, and nobody is greeted anew for that.
function Share:RefreshFriends()
	self.friendsDirty = nil
	local online, greeted = {}, self.greeted
	for index = 1, C_FriendList.GetNumFriends() or 0 do -- nothing while the list is not there
		local info = C_FriendList.GetFriendInfoByIndex(index)
		if info and info.connected then online[Ambiguate(info.name, "none")] = true end
	end
	for name in self.battleNet:gmatch("[^\n]+") do online[name] = true end
	self.friends = online
	for name in pairs(online) do
		if not greeted[name] then
			greeted[name] = true
			if not InGroup(name) and not InGuild(name) then self:Send(self:Holding("H"), "WHISPER", name) end
		end
	end
end

-- The channels the player is in, each new one owed a hello, and whether the player can chat at all.
function Share:Refresh()
	if not self.saved or self.unread then return end
	local open = work.ChatBlock() == nil and not self.module.savedHeld
	if not open then
		self.open, self.channels, self.greeted = false, {}, {}
		return
	end
	if not self.open then
		self.open = true
		C_ChatInfo.RegisterAddonMessagePrefix(self.prefix)
		C_FriendList.ShowFriends()
		self.friendsDirty, self.battleNetDirty = true, true
	end
	if self.battleNetDirty then self:ReadBattleNet() end
	local channels = {}
	if IsInGroup(LE_PARTY_CATEGORY_HOME) then channels[GroupChannel()] = true end
	if IsInGuild() then
		-- Whether a player is in the guild is not known until its roster has come.
		if GetNumGuildMembers() > 0 then
			channels.GUILD = true
		elseif not self.rosterAsked then
			self.rosterAsked = true
			C_GuildInfo.GuildRoster()
		end
	end
	for channel in pairs(channels) do
		if not self.channels[channel] then self.due[channel] = "H" end
	end
	self.channels = channels
	if next(self.due) then self.HelloSoon() end
	if self.friendsDirty and self:Ready() then self:RefreshFriends() end
	self:Next()
end

-- Hellos as at login. A lockdown can end many times a session, so after one only the group and the friends who were heard from
-- get theirs. The guild is told what this player holds, which draws no answers, and whoever is behind asks.
function Share:Again(met)
	self.channels = { GUILD = met and self.channels.GUILD }
	if self.channels.GUILD then self.due.GUILD = self.due.GUILD or "A" end
	for name in pairs(met and self.met or self.greeted) do self.greeted[name] = nil end
	self.friendsDirty = true
	self.RefreshSoon()
	self.TellSoon()
end

function Share:LogSession()
	local counts, met, players = self.counts, 0, 0
	for _ in pairs(self.met) do met = met + 1 end
	for _ in pairs(self.saved.players) do players = players + 1 end
	self.module.log.release("share session", "open", self.open or false, "met", met, "players", players, "asked", counts.asked,
		"replies", counts.replies, "told", counts.told, "finds", counts.finds, "refused", counts.refused, "gave_up", counts.gave_up,
		"send_failed", counts.send_failed)
end
