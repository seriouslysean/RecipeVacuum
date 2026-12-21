-- Sharing between players who run the same module (docs/sharing.md): ns.toolkit:NewShare and ns.toolkit.wire. Only a
-- module that shares lists this file in its TOC, after Work.lua; the rest never load it.
local _, ns = ...
local work = ns.toolkit
local EXPANDED_LIMIT, CountList = work.EXPANDED_LIMIT, work.CountList

-- The library owns the transport, the batch checks and the log lines; a module supplies its row shape. Each share has its
-- own frame and its own AceComm object.
local MAX_WIRE_NUMBER = 2 ^ 32 -- IDs, revisions and times on the wire are unsigned 32 bit
local RECEIVE_LIMIT = 6000 -- larger replies are rejected before decoding
local MAX_ROWS = 64
local REQUEST_TIMEOUT = 30
local REQUEST_RETRIES = 2 -- re-asks after a timeout
local MAX_CHAIN_REPLIES = 64 -- replies taken for one request; then the peer waits its turn again (a probe, before MINOR 134)
local NO_COLLECTION_ID = "0-0" -- what a player who does not share sends in place of their collection's ID
local MAX_COLLECTION_ID_LENGTH = 32
local COLLECTION_ID_RANGE = 1000000000 -- a collection ID is its creation time and a random number below this
local MAX_CACHED_REPLIES = 4
local REPLY_DELAY = 3 -- seconds a channel's probes are collected before one answer goes out
-- Seconds the group or guild must stay unchanged before a hello goes out. A party forms in a burst of roster events, and
-- a hello sent before the other player is in it reaches no one. The number is common practice for this handshake, not
-- measured here.
local HELLO_HOLD_OFF = 3
-- The longest a hello waits for the changes to stop, so a roster that never settles (a raid) still gets one. Five times
-- the hold-off; a chosen number, not measured.
local HELLO_MAX_WAIT = 15
-- Which friends already known to be online a forced refresh greets: every one, or those heard from this session.
local FRIENDS_ALL, FRIENDS_ANSWERED = "all", "answered"
local WHISPER_ERROR_WINDOW = 10 -- seconds after a send in which the game's "no such player" line counts
local CLOCK_SKEW = 300 -- seconds a peer's clock may run ahead
local MAX_PREFIX_LENGTH = 16 -- the client's limit for an addon message prefix
-- Message kinds, the first letter of every message. The letters are the wire format.
local KIND = { HELLO = "H", ANSWER = "A", OFFER = "O", GET = "G", DATA = "D", VALIDATE = "V", RESULT = "R" }
local DISCOVERY_CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }
local SHARE_EVENTS = {
	"GROUP_ROSTER_UPDATE", "GROUP_JOINED", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
	"FRIENDLIST_UPDATE", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED",
	"BN_CONNECTED", "BN_DISCONNECTED", "CHAT_SERVER_RECONNECTED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_SYSTEM",
	"ADDON_RESTRICTION_STATE_CHANGED", -- the end of chat lockdown among them (RestrictedActionsDocumentation.lua)
}
-- Messages handed to ChatThrottleLib at once. It keeps what it is given and sends it whatever changes meanwhile, so the
-- rest wait here, where they can still be dropped. Two, so one is ready as the other leaves; a chosen number, not measured.
local SEND_WINDOW = 2
-- AceComm-3.0 (MINOR 14, SendCommMessage) sends a text of up to 255 bytes as one message and splits a longer one into
-- chunks of 254 bytes after a control byte: first, next or last, with no number. A lost middle chunk leaves a shorter
-- message glued around the gap, so a reply is sized to one message.
local ONE_MESSAGE = 255
local CHUNK_BYTES = ONE_MESSAGE - 1
local CHUNK_FIRST, CHUNK_NEXT, CHUNK_LAST = "\001", "\002", "\003"
-- Group delivery, beside whisper delivery so the two can be compared in play (docs/sharing.md, "Group delivery").
local GROUP_KIND = { WAY = "W", FOLLOW = "F", GET = "Q", DATA = "B" }
local GROUP_VERSION = 1
local WAY_WHISPER, WAY_GROUP = "whisper", "group"
-- A peer that follows on several channels is sent to on the first it shares: the smallest audience first.
local GROUP_CHANNELS = { "PARTY", "RAID", "INSTANCE_CHAT", "GUILD" }
-- Generations: each session numbers its rows under one of its own (docs/sharing.md, "Generations").
local BASE64URL = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_" -- RFC 4648, section 5
local GENERATION_LENGTH = 16 -- 12 bytes of base64url, unpadded
local GENERATION_FIELD = "^ (" .. ("[%w%-_]"):rep(GENERATION_LENGTH) .. ")(.*)$"
-- Time 0 in the first word: no session makes it.
local NO_GENERATION = ("A"):rep(GENERATION_LENGTH)
-- The transport's version, after the module's protocol in both prefixes. A letter, so no prefix of a released kit,
-- which ends in the protocol's digits, is one of these: the two never hear each other.
local TRANSPORT = "g"
local MAX_RANDOM = 2 ^ 31 - 1
-- A chosen bound, not a measured one: one entry for each session whose generation peers heard.
local MAX_LEDGER = 4096

local Share = {}

work.wire = {}
local wire = work.wire
wire.MAX = MAX_WIRE_NUMBER
wire.CLOCK_SKEW = CLOCK_SKEW

function wire.ID(value)
	return type(value) == "number" and value > 0 and value < MAX_WIRE_NUMBER and value == math.floor(value)
end

function wire.Number(value)
	return type(value) == "number" and value >= 0 and value < MAX_WIRE_NUMBER
end

function wire.Coordinate(value)
	return type(value) == "number" and value >= 0 and value <= 1
end

function wire.Flag(value)
	return type(value) == "boolean"
end

-- A time a peer reports: not further ahead than a skewed clock explains.
function wire.Time(value)
	return wire.ID(value) and value <= GetServerTime() + CLOCK_SKEW
end

function wire.Name(value, maxLength)
	return type(value) == "string" and #value <= maxLength and not value:find("[%c|]")
end

function wire.Optional(check, value, ...)
	return value == nil or check(value, ...)
end

-- What a player's log keeps of a sync; any other line is a working build's, since one sync's routine lines would fill it.
-- A release: the session's counts, what went wrong and why sharing did nothing. A beta too: each request answered, a send that
-- failed or took more than one message, and the lines written once a session.
local LINE_LEVEL = {}
for _, event in ipairs({ "session", "request dropped", "request capped", "no answer", "gave up", "send failed", "not sent",
	"batch rejected", "rows skipped", "reply missing", "wait dropped", "whisper paused", "lockdown", "disconnected", "connected",
	"chat", "restrictions", "prefixes", "validation", "validated", "request ignored", "validation ignored", "row rejected" }) do
	LINE_LEVEL[event] = "release"
end
for _, event in ipairs({ "request", "data sent", "loaded", "generation kept", "counter reset", "arrival shape", "own id",
	"arrival lookups" }) do
	LINE_LEVEL[event] = "beta"
end
local function Trace(share, event, ...)
	share.module.log[LINE_LEVEL[event] or "working"]("share " .. event, ...)
end

-- Counts for the one share session line at logout.
local function Count(share, key, amount)
	share.counts[key] = share.counts[key] + (amount or 1)
end

-- A message ignored or a row refused, counted by reason for the session line. A sender can repeat one at will, enough to fill a
-- tester build's 4,000 lines, so a tester build writes only the first of each reason a session, which a copy taken mid-session
-- or a crash still holds; a working build writes each.
-- A module's reason is meant to be a fixed literal (sharing.md, "The module's part"), but may be anything. Anything but a string
-- or number is NOT_TEXT; a control character, "|" or a separator of the session line's list is written ";" before counting, so
-- two reasons are never one name and none splits a line; it is cut to MAX_COLLECTION_ID_LENGTH bytes, the longest name the
-- wire takes for an ID, as the log does not bound a value. Past MAX_ROWS reasons for one event, the most one batch can give,
-- the rest count as OTHER_REASONS with no line in any build: literals never reach it, and reasons built from rows stop at one
-- batch's worth.
local NOT_TEXT, OTHER_REASONS = "not_text", "other"
local function Ignored(share, event, reason, ...)
	local kind = type(reason)
	reason = (kind == "string" or kind == "number") and tostring(reason):sub(1, MAX_COLLECTION_ID_LENGTH):gsub("[%c|,:]", ";")
		or NOT_TEXT
	local reasons = share.ignored[event]
	local first = reasons[reason] == nil
	if first then
		share.reasonCount[event] = (share.reasonCount[event] or 0) + 1
		if share.reasonCount[event] > MAX_ROWS then reason, first = OTHER_REASONS, false end
	end
	reasons[reason] = (reasons[reason] or 0) + 1
	if first or not share.module.tester and reason ~= OTHER_REASONS then Trace(share, event, "reason", reason, ...) end
end

-- A validation, on either side: a peer can bring one again as each answer lands, or by changing generation. A confirmation explains
-- nothing later, and a reset, the cause of a re-ask from 0, needs only its first from each sender: a tester build writes that and
-- counts the rest by outcome on the session line. One key per trusted sender reset, which the guild roster, the friends list and
-- the session's groups bound.
local function Resets(share, event, sender, reset, ...)
	if share.module.tester then
		local written = share.resetsWritten[event]
		if not reset or written[sender] then
			local counted, outcome = share.resetCounts[event], reset and "reset" or "kept"
			counted[outcome] = (counted[outcome] or 0) + 1
			return
		end
		written[sender] = true
	end
	Trace(share, event, ...)
end

-- The messages AceComm makes of a text (SendCommMessage).
local function Chunks(bytes)
	return bytes <= ONE_MESSAGE and 1 or math.ceil(bytes / CHUNK_BYTES)
end

local function NewCollectionID()
	return ("%d-%d"):format(GetServerTime(), math.random(COLLECTION_ID_RANGE))
end

-- The words go in one by one: three 32-bit words as one Lua number would lose the low bits to the double's 53. The time
-- only makes a generation unlikely to repeat; it orders nothing.
local function NewGeneration()
	local bytes = {}
	for _, word in ipairs({ GetServerTime(), math.random(MAX_RANDOM), math.random(MAX_RANDOM) }) do
		for shift = 3, 0, -1 do bytes[#bytes + 1] = math.floor(word / 256 ^ shift) % 256 end
	end
	local text = {}
	for index = 1, #bytes, 3 do
		local group = bytes[index] * 65536 + bytes[index + 1] * 256 + bytes[index + 2]
		for shift = 3, 0, -1 do
			local digit = math.floor(group / 64 ^ shift) % 64 + 1
			text[#text + 1] = BASE64URL:sub(digit, digit)
		end
	end
	return table.concat(text)
end

-- Made at file load, so a crash and relaunch, which roll the saved counter back, always give a new one.
local GENERATION = NewGeneration()

local function Encode(rows)
	local bytes = C_EncodingUtil.SerializeCBOR(rows)
	local compressed = bytes and C_EncodingUtil.CompressString(bytes, Enum.CompressionMethod.Deflate)
	return compressed and C_EncodingUtil.EncodeBase64(compressed)
end

local function Decode(text)
	if #text > RECEIVE_LIMIT then return nil end
	local compressed = C_EncodingUtil.DecodeBase64(text)
	local bytes = compressed and C_EncodingUtil.DecompressString(compressed, Enum.CompressionMethod.Deflate)
	if not bytes or #bytes > EXPANDED_LIMIT then return nil end
	return C_EncodingUtil.DeserializeCBOR(bytes)
end

-- The step a reply that did not decode to a table failed at, for the log. Apart from Decode, which must read as the
-- released kit's (tests/wire_spec.lua); each client call is guarded, as a peer's bytes can make one raise.
local function FailedStep(text)
	if #text > RECEIVE_LIMIT then return "too_big" end
	local ok, compressed = pcall(C_EncodingUtil.DecodeBase64, text)
	if not (ok and compressed) then return "base64" end
	local bytes
	ok, bytes = pcall(C_EncodingUtil.DecompressString, compressed, Enum.CompressionMethod.Deflate)
	if not (ok and bytes) then return "inflate" end
	if #bytes > EXPANDED_LIMIT then return "too_big" end
	local value
	ok, value = pcall(C_EncodingUtil.DeserializeCBOR, bytes)
	return (not ok or value == nil) and "cbor" or "not_table"
end

-- Every kind but the way and follow messages names a generation after the collection ID: the sender's own, or for a
-- request the one asked of. A validation request names the saved generation after it.
local function ParseHeader(message)
	local kind, id, rest = message:match("^(%u) (%d+%-%d+)(.*)$")
	if not kind or #id > MAX_COLLECTION_ID_LENGTH then return nil end
	local generation, saved
	if kind ~= GROUP_KIND.WAY and kind ~= GROUP_KIND.FOLLOW then
		generation, rest = rest:match(GENERATION_FIELD)
		if kind == KIND.VALIDATE and generation then saved, rest = rest:match(GENERATION_FIELD) end
		if not rest then return nil end
	end
	local number
	number, rest = rest:match("^ (%d+)(.*)$")
	number = tonumber(number)
	if not number or number >= MAX_WIRE_NUMBER then return nil end
	return kind, id, generation, number, rest, saved
end

-- A client call read for the log: "n/a" where this client lacks it or the value is secret.
local function Reading(fn, ...)
	if type(fn) ~= "function" then return "n/a" end
	local value = fn(...)
	if issecretvalue(value) then return "n/a" end
	return value
end

-- Whether a sender is this player, by Blizzard's rule (NameUtil.IsPlayerMe, Blizzard_FrameXMLUtil/Camelot/NameUtil.lua): the
-- unmodified name and the second part both equal. A chat sender holds them joined by a hyphen (NameUtil.SplitPlayerNameIntoParts).
-- A sender with no second part has nothing to compare the player's name with, so it is the player's when it equals the name's first part, as it was
-- before this client's second part was known. The one test for every sender the share compares with itself.
local NAME_SEPARATOR = "-"
local function SplitSender(sender)
	local head, tail = sender:match("^([^" .. NAME_SEPARATOR .. "]+)" .. NAME_SEPARATOR .. "(.*)$")
	return head or sender, tail
end
local function OwnParts()
	local name, second = (UnitNameUnmodified or UnitName)("player")
	if issecretvalue(name) or issecretvalue(second) or not name then return nil end
	-- UnitName may already hold the two parts joined.
	if not second or second == "" then
		local head, tail = SplitSender(name)
		return head, tail
	end
	return name, second
end
-- The two parts of a character's name are joined by the client's own separator (NameUtil.GetUnmodifiedUnitFullName); in this
-- client a chat sender holds them joined by a space, measured in game. The client's constant is read; a space is the fallback.
local function SurnameSeparator()
	local separators = Constants and Constants.CharacterNameSeparatorConsts
	return separators and separators.CHARACTERNAME_SURNAME_SEPARATOR or " "
end
-- This player's name as a whisper is addressed: both parts. The game finds nobody by the first part alone. A name the game
-- gives whole is used as it is.
local function OwnName()
	local name, second = (UnitNameUnmodified or UnitName)("player")
	if issecretvalue(name) or issecretvalue(second) or not name then return nil end
	return second and second ~= "" and name .. SurnameSeparator() .. second or name
end
local function IsOwnSender(sender)
	if issecretvalue(sender) then return false end
	local name, second = OwnParts()
	if not name then return false end
	if second and sender == name .. SurnameSeparator() .. second then return true end
	local head, tail = SplitSender(sender)
	return head == name and (tail == nil or tail == second)
end

local function IsGroupMember(name)
	if UnitInParty(name) then return true end
	local index = UnitInRaid(name)
	return not issecretvalue(index) and index ~= nil
end

local function IsGuildMemberByName(name)
	return IsInGuild() and C_GuildInfo.MemberExistsByName(name)
end

-- spec: protocol (a number in both prefixes), kinds (set of row kinds this version reads), wire(entry, context)
-- -> row, validate(row) -> ok[, reason], merge(rows) -> whether anything changed, sending(), receiving(), and
-- optionally changed() after a request's rows were merged and prefix, a shorter name when the addon's is too long.
function work:NewShare(module, spec)
	-- The kit's rules, for a module that gives none: own finds are always sent and friends' always taken in. What is shown is
	-- the module's part (TakesFriends).
	spec.sending = spec.sending or function() return true end
	spec.receiving = spec.receiving or function() return true end
	assert(type(spec.protocol) == "number" and type(spec.kinds) == "table" and type(spec.wire) == "function"
		and type(spec.validate) == "function" and type(spec.merge) == "function"
		and type(spec.sending) == "function" and type(spec.receiving) == "function",
		"NewShare: protocol, kinds, wire, validate and merge are required (docs/sharing.md)")
	-- A module loaded again in the same Lua state replaces its share; the old one stops listening.
	local existing = self.shares[module.addon]
	if existing then
		existing:Connect(false)
		existing.frame:UnregisterAllEvents()
	end
	assert(spec.prefix == nil or type(spec.prefix) == "string", "NewShare: prefix must be a string")
	local prefix = (spec.prefix or module.addon) .. spec.protocol .. TRANSPORT
	assert(#prefix + 1 <= MAX_PREFIX_LENGTH, ("NewShare: the prefix %sD is over %d characters"):format(prefix, MAX_PREFIX_LENGTH))
	local share = setmetatable({
		module = module, spec = spec, prefix = prefix, dataPrefix = prefix .. "D", testPrefix = prefix .. "T",
		revisions = {}, ledger = {}, friends = {}, waiting = {}, replied = {}, cachedReplies = {}, whispered = {}, unreachable = {},
		replyTimers = {}, replying = {}, bnetPresence = {}, changedFriends = {}, inWorld = IsLoggedIn() == true, peersSeen = {},
		chains = {}, chunks = {}, catchUp = {}, follows = {}, groupPeers = {}, offeredBy = {}, groupSends = {}, flights = {},
		outbox = {}, posted = 0, postEpoch = 0, window = SEND_WINDOW,
		validated = {}, helloDue = {}, announced = {}, announcing = {}, announceGeneration = {},
		counts = { hellos_sent = 0, hellos_heard = 0, offers_sent = 0, offers_heard = 0, requests_answered = 0,
			batches_received = 0, batches_changed = 0, rows_received = 0, rows_rejected = 0, gave_up = 0, dropped = 0,
			group_sent = 0, group_joined = 0, passive_received = 0, group_ignored = 0,
			data_arrived = 0, sends_refused = 0,
			probe_party = 0, probe_raid = 0, probe_instance = 0, probe_guild = 0, probe_whisper = 0,
			own_party = 0, own_raid = 0, own_instance = 0, own_guild = 0 },
		ignored = { ["probe ignored"] = {}, ["data ignored"] = {}, ["request ignored"] = {}, ["validation ignored"] = {},
			["row rejected"] = {}, ["batch rejected"] = {}, ["request dropped"] = {} },
		resetsWritten = { validation = {}, validated = {} }, resetCounts = { validation = {}, validated = {} }, reasonCount = {},
	}, { __index = Share })
	self.shares[module.addon] = share
	-- The connection events are registered while the share is connected (Share:UpdateEvents).
	local handlers, later = {
		PLAYER_ENTERING_WORLD = function(...) share:OnEvent("PLAYER_ENTERING_WORLD", ...) end,
		PLAYER_LOGOUT = function() share:LogSession() end,
		CHAT_MSG_ADDON = function(...) share:OnChunk(...) end,
		CHAT_DISABLED_CHANGED = function() share:OnChatChanged() end,
		CHAT_DISABLED_CHANGE_FAILED = function() share:OnChatChanged() end,
	}, { CHAT_MSG_ADDON = true }
	for _, event in ipairs(SHARE_EVENTS) do
		handlers[event] = function(...) share:OnEvent(event, ...) end
		later[event] = true
	end
	share.frame = self:EventFrame(module, handlers, { later = later })
	return share
end

function Share:UpdateEvents()
	for _, event in ipairs(SHARE_EVENTS) do
		if self.enabled then self.frame:RegisterEvent(event) else self.frame:UnregisterEvent(event) end
	end
	-- Every addon's messages reach it, so it listens only while the log is on, to count the ones on the share's prefixes. A
	-- release keeps a log too, and does not listen.
	if self.enabled and work:IsLogging(self.module) and not self.module.release then
		self.frame:RegisterEvent("CHAT_MSG_ADDON")
	else
		self.frame:UnregisterEvent("CHAT_MSG_ADDON")
	end
end

-- Loads the saved exchange (db.exchange: collection ID, revision counter, the revision received from each peer)
-- and the session's revision log. each(add) calls add(entry, context) for every entry of the module's own
-- found layer; an entry with no revision gets the next one.
function Share:Load(db, each)
	if not db.exchange then
		db.exchange = { id = NewCollectionID(), revision = 0, received = {} }
	end
	local exchange = db.exchange
	self.exchange = exchange
	-- A cursor saved without `reread` may sit past an unreadable reply that was never read; rows already held merge to nothing.
	if exchange.reread ~= 1 then
		exchange.received, exchange.reread = {}, 1
	end
	-- The generation each cursor in `received` was taken under.
	exchange.receivedGeneration = exchange.receivedGeneration or {}
	-- The save holds the generation of the last session that saved, at the tip it saved. A crashed session saved
	-- nothing, so its generation never enters the ledger and a receiver holding it starts again.
	if exchange.generation ~= GENERATION then
		if exchange.generation and exchange.exposed then
			exchange.ledger = exchange.ledger or {}
			table.insert(exchange.ledger, { exchange.generation, exchange.revision })
			if #exchange.ledger > MAX_LEDGER then table.remove(exchange.ledger, 1) end
			Trace(self, "generation kept", "generation", exchange.generation, "tip", exchange.revision, "ledger", #exchange.ledger)
		end
		exchange.generation, exchange.exposed = GENERATION, nil
	end
	wipe(self.ledger)
	for _, kept in ipairs(exchange.ledger or {}) do self.ledger[kept[1]] = kept[2] end
	wipe(self.revisions)
	local unrevised, added, held, shared = {}, {}, {}, 0
	each(function(entry, context)
		if added[entry] then return end
		added[entry] = true
		-- A row is one revision: a reply with more rows than revisions is refused by every receiver, which moves past it.
		-- Two saves merged by hand, each numbered from 1, hold one revision twice; the later entry is numbered again.
		if entry.rev and held[entry.rev] then
			entry.rev, shared = nil, shared + 1
		end
		if entry.rev then held[entry.rev] = true end
		local row = { rev = entry.rev, entry = entry, context = context }
		table.insert(entry.rev and self.revisions or unrevised, row)
	end)
	table.sort(self.revisions, function(a, b) return a.rev < b.rev end)
	local highest = self.revisions[#self.revisions] and self.revisions[#self.revisions].rev or 0
	-- Renumbered under a new ID, so every peer asks again from 0: a peer's cursor may sit past replies it refused.
	if highest > exchange.revision or shared > 0 then
		exchange.id, exchange.revision = NewCollectionID(), math.max(highest, exchange.revision)
		Trace(self, "counter reset", "collection", exchange.id, "revision", exchange.revision,
			"reason", shared > 0 and "shared_revisions" or "behind_revisions", "renumbered", shared)
	end
	for _, row in ipairs(unrevised) do
		exchange.revision = exchange.revision + 1
		row.entry.rev, row.rev = exchange.revision, exchange.revision
		table.insert(self.revisions, row)
	end
	Trace(self, "loaded", "collection", exchange.id, "revision", exchange.revision, "entries", #self.revisions, "newly_numbered", #unrevised)
end

function Share:Mark(entry, context)
	local exchange = self.exchange
	exchange.revision = exchange.revision + 1
	entry.rev = exchange.revision
	table.insert(self.revisions, { rev = entry.rev, entry = entry, context = context })
	wipe(self.cachedReplies)
	-- With sharing off the offer would carry nothing.
	if self.spec.sending() then self:ScheduleOffer() end
end

-- An entry the module dropped from its found layer: its row goes stale, so no reply holds it again.
function Share:Forget(entry)
	entry.rev = nil
	wipe(self.cachedReplies)
end

-- Rows after revision `after`, oldest first, up to `limit`; returns the rows and the revision they cover.
function Share:Since(after, limit)
	local rows, through = {}, after
	for _, row in ipairs(self.revisions) do
		-- Stale: the entry changed again and a newer row covers it.
		if row.rev > after and row.entry.rev == row.rev then
			if #rows >= limit then
				return rows, through
			end
			table.insert(rows, self.spec.wire(row.entry, row.context))
			through = row.rev
		end
	end
	return rows, self.exchange.revision
end

-- A refused batch. Group data no one asked for (passive) can come again at will, and may leave the position, so it is counted
-- by reason (Ignored), an unreadable one by its step; the reply to this player's own request is written each time, its tries
-- bounding it.
local function Rejected(share, passive, reason, step, ...)
	if passive then return Ignored(share, "batch rejected", step and (reason .. "_" .. step) or reason, ...) end
	Trace(share, "batch rejected", "reason", reason, ...)
end

-- Checks a received batch and hands the valid rows of known kinds to the module. Returns whether anything
-- changed and how many rows were dropped as invalid; nil for a batch that is not a list of rows (nothing written).
function Share:Merge(rows, maxRows, passive, reporter)
	local spec = self.spec
	if type(rows) ~= "table" then
		Rejected(self, passive, "not_a_list")
		return nil
	end
	if #rows > (maxRows or MAX_ROWS) then
		Rejected(self, passive, "too_many_rows", nil, "rows", #rows, "limit", maxRows or MAX_ROWS)
		return nil
	end
	local count, skipped, unknown = 0, 0, 0
	local known = {}
	for index, row in pairs(rows) do
		if not wire.ID(index) or index > #rows or type(row) ~= "table" then
			-- The key is the peer's: a number is written, anything else only by its type.
			Rejected(self, passive, "not_a_table", nil, "row", type(index) == "number" and index or type(index))
			return nil
		end
		-- One bad row is dropped, not the batch: the same batch would be refused every time it is asked for.
		if spec.kinds[row.k] then
			local ok, reason = spec.validate(row)
			if ok then
				known[#known + 1] = row
			else
				skipped = skipped + 1
				Ignored(self, "row rejected", reason or "failed_checks", "index", index, "kind", row.k)
			end
		else
			-- A kind a newer version added: skipped, not a reason to refuse the batch.
			unknown = unknown + 1
		end
		count = count + 1
	end
	if count ~= #rows then
		Rejected(self, passive, "gaps")
		return nil
	end
	if unknown > 0 then Trace(self, "rows skipped", "count", unknown, "reason", "unknown_kind") end
	local changed = spec.merge(known, reporter) and true or false
	Trace(self, "merged", "rows", #known, "of", #rows, "rejected", skipped, "changed", changed and true or false)
	return changed, skipped
end

-- The one gate: nothing connects while the player cannot chat, whatever the saved settings say. They are not touched, so
-- sharing resumes when chat is turned on (OnChatChanged).
function Share:Wanted()
	local open = work.ChatBlock() == nil
	if open ~= self.chatOpen then
		self.chatOpen = open
		Trace(self, "chat", "chat_available", open)
	end
	return open and not self.module.savedHeld and (self.spec.sending() or self.spec.receiving())
end

-- The game turned chat on or off (or failed to): read it again, connect or disconnect, and say what the client reports.
function Share:OnChatChanged()
	if not self.inWorld then return end
	self:TraceRestrictions(true)
	self:Update()
end

function Share:IsTrusted(name)
	return self.friends[name] or IsGuildMemberByName(name) or IsGroupMember(name)
end

function Share:Ready()
	if not self.enabled then return false end
	if C_ChatInfo.InChatMessagingLockdown() then
		self.deferred = true
		return false
	end
	return true
end

-- A whisper to someone the game cannot reach is answered with the system line ERR_CHAT_PLAYER_NOT_FOUND_S;
-- it is only read, so a failed name is not whispered again until it comes online or is heard from.
function Share:WhisperSent(target)
	self.whispered[target] = GetTime()
end

-- A watcher for one message's chunks: AceComm (MINOR 14) hands on ChatThrottleLib's didSend as a boolean and drops
-- the client's SendAddonMessageResult (ChatThrottleLib passes it as a third argument), so a chunk not sent is known but not why. One line per chunk not sent, found by
-- the bytes sent so far; returns whether this was the last chunk, whether every chunk was sent and how many there are.
function Share:SendWatch(text, channel, target)
	local chunks, notSent, failedChunk = Chunks(#text), 0, nil
	return function(sent, total, didSend)
		if didSend == false then
			local chunk = chunks == 1 and 1 or math.ceil(sent / CHUNK_BYTES)
			if chunk ~= failedChunk then
				failedChunk, notSent = chunk, notSent + 1
				Count(self, "sends_refused")
				Trace(self, "send failed", "kind", text:sub(1, 1), "channel", channel, "target", target, "chunk", chunk,
					"chunks", chunks, "sent_bytes", sent, "total_bytes", total)
			end
		end
		return sent >= total, notSent == 0, chunks
	end
end

-- A generation is in the ledger next session only if peers may have heard it, so the flag is saved before the first
-- message that carries it is queued, and a session that sent none adds nothing.
function Share:Expose(text)
	if not self.exchange.exposed and text:find(GENERATION, 1, true) then self.exchange.exposed = true end
end

-- Whether a message may still go: asked as it leaves, since sharing, the group or a friend can change while it waits.
function Share:MayLeave(message)
	if not self:Ready() then return false, "not_ready" end
	if message.channel ~= "WHISPER" then
		if not self:Joined(message.channel) then return false, "channel_left" end
	elseif not self:IsTrusted(message.target) then
		return false, "not_friend_guild_or_group"
	elseif self.unreachable[message.target] then
		return false, "unreachable"
	end
	-- Only a message about the player's own finds carries the player's collection ID.
	if not self.spec.sending() and message.text:find(" " .. self.exchange.id .. " ", 1, true) then return false, "sending_off" end
	return true
end

-- Every message goes through here. callback is AceComm's; dropped() runs instead when the message never leaves.
function Share:Post(prefix, text, channel, target, callback, dropped)
	table.insert(self.outbox, { prefix = prefix, text = text, channel = channel, target = target, callback = callback, dropped = dropped })
	self:Pump()
end

function Share:Pump()
	while self.posted < self.window and self.outbox[1] do
		local message = table.remove(self.outbox, 1)
		local may, reason = self:MayLeave(message)
		if may then
			local epoch = self.postEpoch
			self.posted = self.posted + 1
			local ok, problem = pcall(self.comm.SendCommMessage, self.comm, message.prefix, message.text, message.channel, message.target,
				"BULK", function(_, sent, total, didSend)
					local last = sent >= total
					if last and epoch == self.postEpoch then self.posted = self.posted - 1 end
					message.callback(sent, total, didSend)
					if last then self:Pump() end
				end)
			if not ok then
				-- A send that raised never reports back, and would hold its place in the window for the session.
				self.posted = self.posted - 1
				if message.dropped then message.dropped() end
				geterrorhandler()(problem)
			end
		else
			Trace(self, "not sent", "kind", message.text:sub(1, 1), "channel", message.channel, "target", message.target, "reason", reason)
			if message.dropped then message.dropped() end
		end
	end
end

-- done(allSent), if given, runs once the message's last chunk has gone, or it was dropped.
function Share:Send(text, channel, target, done)
	if channel == "WHISPER" and self.unreachable[target] then
		Trace(self, "not sent", "target", target, "reason", "unreachable")
		return
	end
	self:Expose(text)
	Trace(self, "sent", "message", text, "channel", channel, "target", target)
	if text:sub(1, 1) == KIND.HELLO then Count(self, "hellos_sent") end
	local watch = self:SendWatch(text, channel, target)
	self:Post(self.prefix, text, channel, target, function(sent, total, didSend)
		if target then self:WhisperSent(target) end
		local last, allSent = watch(sent, total, didSend)
		if last and done then done(allSent) end
	end, function()
		if done then done(false) end
	end)
end

-- One message on the data prefix, by whisper (target) or to a channel (no target). Its queued line and its sent line, once
-- the last chunk has gone (AceComm's callback: bytes sent, bytes in all), give each way's rate and loss from the two logs.
-- done(allSent) runs then.
function Share:Transmit(text, channel, target, done)
	local started, watch = GetTime(), self:SendWatch(text, channel, target)
	local way = channel == "WHISPER" and WAY_WHISPER or WAY_GROUP
	local logging = work:IsLogging(self.module)
	self:Expose(text)
	-- A tester build drops the queued line, so it reads the header only for a sent line it keeps.
	if logging and not self.module.tester then
		local id, generation, after, through = text:match("^%u (%S+) (%S+) (%d+) ?(%d*)")
		Trace(self, "data queued", "kind", text:sub(1, 1), "way", way, "channel", channel, "name", target, "collection", id,
			"generation", generation, "from", tonumber(after), "to", tonumber(through), "bytes", #text)
	end
	self:Post(self.dataPrefix, text, channel, target, function(sent, total, didSend)
		if target then self:WhisperSent(target) end
		local last, allSent, chunks = watch(sent, total, didSend)
		if not last then return end
		-- A tester build keeps only a send that failed or took more than one message: the rest are its routine.
		if logging and not (self.module.tester and allSent and chunks <= 1) then
			local id, generation, after, through = text:match("^%u (%S+) (%S+) (%d+) ?(%d*)")
			Trace(self, "data sent", "kind", text:sub(1, 1), "way", way, "channel", channel, "name", target, "collection", id,
				"generation", generation, "from", tonumber(after), "to", tonumber(through), "bytes", total, "chunks", chunks, "all_sent", allSent,
				"wait_ms", (GetTime() - started) * 1000)
		end
		done(allSent)
	end, function() done(false) end)
end

-- A reply is in flight for its sender until its last chunk has gone out. sentAll runs once every chunk was sent, settled
-- once the message has gone or never will.
function Share:SendData(text, target, isReply, sentAll, settled)
	if self.unreachable[target] then
		Trace(self, "not sent", "target", target, "reason", "unreachable")
		if settled then settled() end
		return
	end
	local flight = {}
	if isReply then self.replying[target], self.flights[target] = GetTime(), flight end
	self:Transmit(text, "WHISPER", target, function(allSent)
		-- Only its own send: a reply that outlasts REQUEST_TIMEOUT finishes after a newer one has started.
		if isReply then self:Land(target, flight) end
		if allSent and sentAll then sentAll() end
		if settled then settled() end
	end)
end

function Share:Land(name, flight)
	if self.flights[name] == flight then self.replying[name], self.flights[name] = nil, nil end
end

-- A group-eligible request answered on a channel: one send for each channel and range while it waits in the send queue,
-- which every request for that range joins. Each requester is in flight until it has gone, then gets its chain offer.
function Share:SendGroup(reply, channel, requester, after, chain)
	local key = ("%s %s %d"):format(channel, self.exchange.id, after)
	local flight = self.groupSends[key]
	self.replying[requester] = GetTime()
	if flight then
		flight.requesters[requester] = chain or false
		self.flights[requester] = flight
		flight.count = flight.count + 1
		Count(self, "group_joined")
		Trace(self, "group joined", "name", requester, "channel", channel, "from", after, "requesters", flight.count)
		return
	end
	flight = { requesters = { [requester] = chain or false }, count = 1 }
	self.groupSends[key], self.flights[requester] = flight, flight
	Count(self, "group_sent")
	self:Transmit(GROUP_KIND.DATA .. reply:sub(2), channel, nil, function(allSent)
		if self.groupSends[key] == flight then self.groupSends[key] = nil end
		for name, offer in pairs(flight.requesters) do
			self:Land(name, flight)
			if allSent and offer then offer() end
		end
		Trace(self, "group served", "channel", channel, "from", after, "requesters", flight.count, "all_sent", allSent)
	end)
end

function Share:OnSystem(message)
	if not next(self.whispered) or issecretvalue(message) then return end
	if not work.notFoundPattern then
		work.notFoundPattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$"
	end
	local now = GetTime()
	for target, sent in pairs(self.whispered) do
		if now - sent > WHISPER_ERROR_WINDOW then self.whispered[target] = nil end
	end
	local name = message:match(work.notFoundPattern)
	local sent = name and self.whispered[name]
	if sent then
		self.whispered[name] = nil
		self.unreachable[name] = true
		-- Whether the name came from a Battle.net friend, whose characterName is not yet seen to take a whisper here.
		local battleNet = false
		for _, names in pairs(self.bnetPresence) do
			if (names .. "\n"):find("\n" .. name .. "\n", 1, true) then battleNet = true end
		end
		Trace(self, "whisper paused", "name", name, "reason", "not_playing", "battle_net", battleNet)
		-- Asked again it would be sent nothing, while every player waiting stood behind its timeouts. It waits instead:
		-- the line can be late, for a whisper from before they came back, and the next message from them asks again.
		local peer = self.active
		if peer and peer.sender == name then
			self:FinishRequest()
			self:QueuePeer(name, peer.id, peer.generation, peer.tip)
		end
	end
end

-- A player who does not share offers revision 0, so no one asks for their finds, and no collection ID: the ID
-- is one per account, so it would tell a guild or group which characters are the same player.
function Share:Offer(kind)
	local exchange = self.exchange
	if not self.spec.sending() then return ("%s %s %s 0"):format(kind, NO_COLLECTION_ID, NO_GENERATION) end
	return ("%s %s %s %d"):format(kind, exchange.id, GENERATION, exchange.revision)
end

function Share:Broadcast(kind)
	local message = self:Offer(kind)
	local sent = 0
	if self.guild then self:Send(message, "GUILD") sent = sent + 1 end
	if self.home then self:Send(message, self.home) sent = sent + 1 end
	if self.instance then self:Send(message, "INSTANCE_CHAT") sent = sent + 1 end
	for name in pairs(self.friends) do
		if self.replied[name] and not IsGuildMemberByName(name) and not IsGroupMember(name) then
			self:Send(message, "WHISPER", name)
			sent = sent + 1
		end
	end
	Trace(self, "offer", "message", message, "targets", sent)
	Count(self, "offers_sent")
end

function Share:ScheduleOffer()
	wipe(self.cachedReplies)
	if not self.enabled then return end
	-- A trainer or merchant visit finds entries over many frames; one offer goes out once they stop, as answers do (REPLY_DELAY).
	if self.offerTimer then self.offerTimer:Cancel() end
	self.offerTimer = C_Timer.NewTimer(REPLY_DELAY, function()
		self.offerTimer = nil
		if self:Ready() then self:Broadcast(KIND.OFFER) end
	end)
end

-- The way this player sends: group only where a working build switched it (SetWay), never in a tagged build.
function Share:Way()
	if self.exchange and self.exchange.delivery == WAY_GROUP and self.module.log.WORKING then return WAY_GROUP end
	return WAY_WHISPER
end

-- Switches the way this player sends, for the account, and tells every channel joined. The working build's
-- `shareway` command calls it. Returns the way now used.
function Share:SetWay(way)
	assert(way == WAY_WHISPER or way == WAY_GROUP, "SetWay: the way is \"whisper\" or \"group\"")
	if not self.module.log.WORKING then return WAY_WHISPER end
	self.exchange.delivery = way == WAY_GROUP and WAY_GROUP or nil
	Trace(self, "way set", "way", way)
	if self:Ready() then
		for _, channel in ipairs(GROUP_CHANNELS) do
			if self:Joined(channel) then self:Announce(channel, way) end
		end
	end
	-- Not Ready: the hello that follows lockdown or connecting announces it, since the way last announced differs.
	return way
end

-- `announced[channel]` is the way of the last announce the client confirmed sent there, not queued: a refused send leaves
-- it owed. Sends on a channel finish in the order they were queued, so each success records its own way over an earlier
-- one, whatever is still waiting. A callback from before the channel was left or the share disconnected records nothing
-- (announceGeneration). `announcing` only stops the same way being queued twice in a row.
function Share:Announce(channel, way)
	if not self.spec.sending() then return end
	local last = self.announcing[channel]
	if last and last.way == way then return end
	local mine, generation = { way = way }, self.announceGeneration[channel] or 0
	self.announcing[channel] = mine
	self:Send(("%s %s %d %s"):format(GROUP_KIND.WAY, self.exchange.id, GROUP_VERSION, way), channel, nil, function(allSent)
		if self.announcing[channel] == mine then self.announcing[channel] = nil end
		if allSent and generation == (self.announceGeneration[channel] or 0) then self.announced[channel] = way end
	end)
end

-- Whether a hello to a channel carries the way: always for group, so a player who joined since hears it, and for whisper
-- when the last announce there said group. A channel never announced on reads as whisper, the way of every kit before.
-- Only a send changes what was announced, so nothing that drops a pending hello can lose the obligation.
function Share:AnnounceOwed(channel)
	local way = self:Way()
	return way == WAY_GROUP or way ~= (self.announced[channel] or WAY_WHISPER)
end

function Share:Joined(channel)
	if channel == "GUILD" then return self.guild and true or false end
	if channel == "INSTANCE_CHAT" then return self.instance and true or false end
	return channel == self.home
end

-- This player and name are both on the channel now.
function Share:Shares(channel, name)
	if not self:Joined(channel) then return false end
	if channel == "GUILD" then return IsGuildMemberByName(name) and true or false end
	return IsGroupMember(name)
end

-- What was agreed on a channel ends when this player leaves it.
function Share:Prune()
	for _, agreed in ipairs({ self.follows, self.groupPeers }) do
		for name, channels in pairs(agreed) do
			for channel in pairs(channels) do
				if not self:Joined(channel) then channels[channel] = nil end
			end
			if not next(channels) then agreed[name] = nil end
		end
	end
	-- What was announced on a channel ends when this player leaves it.
	for _, channel in ipairs(GROUP_CHANNELS) do
		if not self:Joined(channel) then
			self.announced[channel], self.announcing[channel] = nil, nil
			self.announceGeneration[channel] = (self.announceGeneration[channel] or 0) + 1
		end
	end
end

-- Whether this player follows sender's group sends on a channel they share now.
function Share:FollowsGroup(sender)
	local channels = self.follows[sender]
	if not channels then return false end
	for channel in pairs(channels) do
		if self:Shares(channel, sender) then return true end
	end
	return false
end

-- The channel a group send for name goes on: one it answered the announce on with group, and still shares.
function Share:GroupChannel(name)
	local channels = self:Way() == WAY_GROUP and self.groupPeers[name]
	if not channels then return nil end
	for _, channel in ipairs(GROUP_CHANNELS) do
		if channels[channel] and self:Shares(channel, name) then return channel end
	end
end

local function Agree(agreed, name, channel, value)
	agreed[name] = agreed[name] or {}
	agreed[name][channel] = value or nil
	if not next(agreed[name]) then agreed[name] = nil end
end

-- A sender's way on a channel (W), and a peer's whispered answer naming the way and version it follows there (F).
function Share:OnWay(kind, id, version, rest, channel, sender)
	local way, on = rest:match("^ (%l+) ?([%u_]*)$")
	if kind == GROUP_KIND.WAY then
		if channel == "WHISPER" or not way or on ~= "" then
			Ignored(self, "probe ignored", "bad_header", "name", sender)
			return
		end
		if id == self.exchange.id or IsOwnSender(sender) then return end
		local follows = way == WAY_GROUP and version == GROUP_VERSION and self.spec.receiving() and true or false
		Agree(self.follows, sender, channel, follows)
		local answer = follows and WAY_GROUP or WAY_WHISPER
		Trace(self, "way heard", "name", sender, "channel", channel, "way", way, "version", version, "follows", answer)
		self:Send(("%s %s %d %s %s"):format(GROUP_KIND.FOLLOW, id, GROUP_VERSION, answer, channel), "WHISPER", sender)
		return
	end
	if channel ~= "WHISPER" or not way or not DISCOVERY_CHANNELS[on] then
		Ignored(self, "probe ignored", "bad_header", "name", sender)
		return
	end
	local refused = id ~= self.exchange.id and "other_collection" or not self:Shares(on, sender) and "channel_not_shared"
	Trace(self, "way answer", "name", sender, "channel", on, "way", way, "version", version, "refused", refused or nil)
	if not refused then Agree(self.groupPeers, sender, on, way == WAY_GROUP and version == GROUP_VERSION) end
end

-- Builds the reply for one request: the most rows whose message fits ONE_MESSAGE, found by doubling the count from
-- one row, then halving the gap. A row too large for one message goes alone, split by AceComm. Cached per starting
-- revision, so a new entry clears it.
function Share:Reply(after)
	local cached = self.cachedReplies[after]
	if cached then return cached end
	local started = debugprofilestop()
	local message, through, fit, over, count = nil, nil, 0, MAX_ROWS + 1, 1
	while count > fit and count < over do
		local rows, covered = self:Since(after, count)
		local encoded = Encode(rows)
		if not encoded then return nil end
		local text = ("%s %s %s %d %d %s"):format(KIND.DATA, self.exchange.id, GENERATION, after, covered, encoded)
		if #text <= ONE_MESSAGE or count == 1 then
			message, through, fit = text, covered, count
			-- Every row left is in, or one row alone is over: no larger count fits.
			if #rows < count or #text > ONE_MESSAGE then break end
		else
			over = count
		end
		count = over > MAX_ROWS and math.min(count * 2, MAX_ROWS) or math.floor((fit + over) / 2)
	end
	if #message > ONE_MESSAGE then
		Trace(self, "reply split", "from", after, "to", through, "bytes", #message, "chunks", Chunks(#message))
	end
	-- A peer asking from every revision cannot grow the cache past a few replies.
	local held = 0
	for _ in pairs(self.cachedReplies) do held = held + 1 end
	if held >= MAX_CACHED_REPLIES then wipe(self.cachedReplies) end
	self.cachedReplies[after] = message
	work:Time(self.module, "share reply", started)
	return message
end

-- A receiver takes MAX_CHAIN_REPLIES replies for one request, then waits for a probe. One-message replies make a first
-- sync longer than that, so each requester's chain is counted and an offer whispered once the reply that ends one has
-- gone. A request from the same revision again is a retry and keeps the count.
function Share:ChainOffer(sender, after, through)
	local chain = self.chains[sender]
	if chain and after == chain.through then
		chain.count = chain.count + 1
	elseif not (chain and after == chain.after) then
		chain = { count = 1 }
		self.chains[sender] = chain
	end
	chain.after, chain.through = after, through
	if chain.count % MAX_CHAIN_REPLIES ~= 0 or through >= self.exchange.revision then return nil end
	return function() self:Send(self:Offer(KIND.OFFER), "WHISPER", sender) end
end

-- A receiver whose cursor was saved under an earlier generation asks whether it still holds. A ledger entry's revisions
-- up to its tip were saved, and every later session loaded them, so they still name the same rows. A generation not
-- in the ledger ended in a crash before it saved, or was evicted: its receiver starts again from 0.
function Share:AnswerValidation(sender, id, target, saved, cursor, rest)
	local exchange = self.exchange
	local inFlight = self.replying[sender]
	local refused = not self.spec.sending() and "sending_off" or rest ~= "" and "malformed"
		or id ~= exchange.id and "other_collection" or target ~= GENERATION and "other_generation"
		or inFlight and GetTime() - inFlight < REQUEST_TIMEOUT and "reply_in_flight"
	if refused then
		Ignored(self, "validation ignored", refused, "name", sender)
		return
	end
	local tip = self.ledger[saved]
	local accepted = tip and cursor <= tip and cursor or 0
	Resets(self, "validation", sender, accepted ~= cursor, "name", sender, "collection", id, "saved", saved, "cursor", cursor,
		"tip", tip, "accepted", accepted)
	self:SendData(("%s %s %s %d"):format(KIND.RESULT, id, GENERATION, accepted), sender, true)
end

-- The request out, if any, ends here, and what its rows changed is shown, however it ended.
function Share:EndRequest()
	if self.active and self.active.timer then self.active.timer:Cancel() end
	self.active = nil
	if self.changedDirty then
		self.changedDirty = nil
		if self.spec.changed then self.spec.changed() end
	end
end

function Share:FinishRequest()
	self:EndRequest()
	self:NextPeer()
end

function Share:Ask(peer)
	-- Group delivery is asked for on a range's first try only: a retry, a timeout or an unreadable reply asks by whisper.
	local group = peer.retries == REQUEST_RETRIES and not peer.repair and not peer.validate and self:FollowsGroup(peer.sender)
	Trace(self, "asked", "name", peer.sender, "collection", peer.id, "generation", peer.generation, "from", peer.after,
		"to", peer.tip, "tries_left", peer.retries, "way", group and WAY_GROUP or WAY_WHISPER, "validate", peer.validate)
	self:WatchChunks(true)
	if peer.timer then peer.timer:Cancel() end
	local exchange = self.exchange
	-- The wait for an answer starts once the request has gone: behind a full queue it would spend its tries unsent.
	local ask = {}
	peer.ask = ask
	local function Wait()
		if self.active ~= peer or peer.ask ~= ask then return end
		peer.timer = C_Timer.NewTimer(REQUEST_TIMEOUT, function()
			if self.active ~= peer then return end
			Trace(self, "no answer", "name", peer.sender)
			self:Retry(peer)
		end)
	end
	if peer.validate then
		self:SendData(("%s %s %s %s %d"):format(KIND.VALIDATE, peer.id, peer.generation, exchange.receivedGeneration[peer.id],
			exchange.received[peer.id]), peer.sender, nil, nil, Wait)
	else
		self:SendData(("%s %s %s %d"):format(group and GROUP_KIND.GET or KIND.GET, peer.id, peer.generation, peer.after), peer.sender, nil, nil, Wait)
	end
end

-- Asked again while tries remain; then given up, with the cursor where it was, until the peer's next probe.
function Share:Retry(peer)
	if peer.retries > 0 and self:Ready() and self:IsTrusted(peer.sender) then
		peer.retries = peer.retries - 1
		self:Ask(peer)
	else
		Trace(self, "gave up", "name", peer.sender)
		Count(self, "gave_up")
		self:FinishRequest()
	end
end

-- Where this player stands in a collection under a generation: the saved cursor when it was taken under that
-- generation, the cursor that generation's sender vouched for this session, or 0 for a collection with no cursor or one
-- saved before generations. Nil when the saved cursor must be validated first.
function Share:Position(id, generation)
	local exchange = self.exchange
	local cursor, under = exchange.received[id] or 0, exchange.receivedGeneration[id]
	if under == generation then return cursor end
	local validated = self.validated[id]
	if validated and validated.generation == generation then return validated.after end
	if cursor == 0 or not under then return 0 end
	return nil
end

-- A cursor and its generation are saved together, and only with the rows they cover.
function Share:Receive(id, generation, through)
	local exchange = self.exchange
	exchange.received[id], exchange.receivedGeneration[id] = through, generation
end

-- The sender's answer to a validation request: the saved cursor, or 0. Any other number is refused as 0, since one
-- past the cursor would skip rows.
function Share:Validated(peer, accepted)
	local cursor = self.exchange.received[peer.id] or 0
	local after = accepted == cursor and cursor or 0
	self.validated[peer.id] = { generation = peer.generation, after = after }
	Resets(self, "validated", peer.sender, after ~= cursor, "name", peer.sender, "collection", peer.id, "generation", peer.generation,
		"saved", self.exchange.receivedGeneration[peer.id], "cursor", cursor, "from", after)
	peer.validate, peer.after, peer.retries = nil, after, REQUEST_RETRIES
	if after < peer.tip then
		self:Ask(peer)
	else
		self:FinishRequest()
	end
end

-- One request at a time; the rest wait.
function Share:NextPeer()
	if self.active or not self:Ready() then return end
	-- The longest waiting first: a sender queued again at its cap goes behind every player already waiting, so two long
	-- syncs cannot keep a third out. A player the game says is not playing is passed over until heard from.
	while true do
		local sender, peer
		for name, waiting in pairs(self.waiting) do
			if not self.unreachable[name] and (not peer or waiting.order < peer.order) then sender, peer = name, waiting end
		end
		if not peer then return end
		self.waiting[sender] = nil
		local position = self:Position(peer.id, peer.generation)
		peer.after, peer.validate = position or 0, position == nil or nil
		if (peer.validate or peer.after < peer.tip) and self:IsTrusted(sender) then
			self.active = peer
			self:Ask(peer)
			return
		end
		Trace(self, "wait dropped", "name", sender, "reason", "nothing_to_ask_or_untrusted")
	end
end

function Share:QueuePeer(sender, id, generation, tip, repair)
	-- Revision 0 is a peer that does not share (Offer); it says nothing about the cursor kept for it.
	if tip == 0 then return end
	-- A catch-up set under the sender's earlier generation would ask under it.
	local catchUp = self.catchUp[sender]
	if catchUp and catchUp.generation ~= generation then
		catchUp.timer:Cancel()
		self.catchUp[sender] = nil
	end
	-- Group data is taken only from the first player heard offering a collection, while that player is still a friend,
	-- guild or group member, under the generation it offers now: another member offering the same ID cannot take it over.
	local bound = self.offeredBy[id]
	if not bound or not self:IsTrusted(bound.sender) then
		self.offeredBy[id] = { sender = sender, generation = generation }
	elseif bound.sender == sender then
		bound.generation = generation
	end
	-- A cursor under another generation is validated before any number is compared: after a crash the same revisions
	-- name other rows.
	local position = self:Position(id, generation)
	if position and position >= tip then return end
	local active = self.active
	local peer = active and active.sender == sender and active or self.waiting[sender]
	if peer and peer.id == id and peer.generation == generation then
		peer.tip = math.max(peer.tip, tip)
		return self:NextPeer()
	end
	self.queued = (self.queued or 0) + 1
	self.waiting[sender] = { sender = sender, id = id, generation = generation, tip = tip, retries = REQUEST_RETRIES, repair = repair,
		order = self.queued }
	Trace(self, "peer queued", "name", sender, "collection", id, "generation", generation, "tip", tip, "have", position,
		"behind_request", active and true or false)
	-- A request open under the sender's earlier generation can only be refused now.
	if peer and peer == active and peer.id == id then
		-- A peer can change generation at will: counted, the first written.
		Ignored(self, "request dropped", "new_generation", "name", sender)
		return self:FinishRequest()
	end
	self:NextPeer()
end

-- One answer per channel, REPLY_DELAY after the first probe, so probes that arrive together get one reply. A later probe
-- does not put it off: hellos that kept coming would leave every one of them unanswered.
function Share:ScheduleChannelReply(channel)
	if self.replyTimers[channel] then return end
	self.replyTimers[channel] = C_Timer.NewTimer(REPLY_DELAY, function()
		self.replyTimers[channel] = nil
		if self:Ready() then
			self:Send(self:Offer(KIND.ANSWER), channel)
			-- A player who joined since the channel's announce learns the way with the answer to its hello.
			if self:Way() == WAY_GROUP then self:Announce(channel, WAY_GROUP) end
		end
	end)
end

-- A message the client held back (chat lockdown) or hid (a secret sender) is dropped unread; only counted. A probe by
-- whisper is a friend's, so the lockdown's end greets every friend: which one it was may be secret.
function Share:Dropped(probeChannel)
	if not self.enabled then return end
	Count(self, "dropped")
	if probeChannel and not self:Ready() and (issecretvalue(probeChannel) or probeChannel == "WHISPER") then self.missedWhisper = true end
end

-- A message from a player shows they are playing, which ends a pause on whispers to them.
-- The pause is kept under the name as it was whispered, which is the sender as chat gave it or its short form.
function Share:Heard(sender, channel)
	local short = Ambiguate(sender, "none")
	if not (self.unreachable[sender] or self.unreachable[short]) then return end
	self.unreachable[sender], self.unreachable[short] = nil, nil
	-- Asked on at once only for a whisper. One heard on a channel may still be out of a whisper's reach, and each ask
	-- would raise the game's line again; their next offer asks.
	if channel == "WHISPER" then self:NextPeer() end
end

function Share:OnProbe(message, channel, sender)
	if issecretvalue(sender) or issecretvalue(message) then return self:Dropped(channel) end
	self:Heard(sender, channel)
	if not self:Ready() then return self:Dropped(self:IsTrusted(sender) and channel) end
	if channel == "WHISPER" then
		if not self:IsTrusted(sender) then
			Ignored(self, "probe ignored", "not_friend_guild_or_group", "name", sender)
			return
		end
	elseif not DISCOVERY_CHANNELS[channel] then
		Ignored(self, "probe ignored", "channel", "name", sender, "channel", channel)
		return
	end
	local kind, id, generation, revision, rest = ParseHeader(message)
	if kind == GROUP_KIND.WAY or kind == GROUP_KIND.FOLLOW then return self:OnWay(kind, id, revision, rest, channel, sender) end
	if not kind or rest ~= "" then
		Ignored(self, "probe ignored", "bad_header", "name", sender)
		return
	end
	-- The player's own probe comes back on a group or guild channel; with sharing off it carries no ID to know it by.
	if id == self.exchange.id then self:TraceOwnID(sender) end
	if id == self.exchange.id or (id == NO_COLLECTION_ID and IsOwnSender(sender)) then return end
	Trace(self, "heard", "kind", kind, "name", sender, "channel", channel, "collection", id, "generation", generation, "revision", revision,
		"have", self:Position(id, generation))
	self.peersSeen[sender] = true
	if kind == KIND.HELLO then Count(self, "hellos_heard") elseif kind == KIND.OFFER then Count(self, "offers_heard") end
	if kind == KIND.HELLO then
		if channel == "WHISPER" then
			-- Friends outside guild and group: answer the prober directly.
			local now = GetTime()
			if not self.replied[sender] or now - self.replied[sender] >= REPLY_DELAY then
				self.replied[sender] = now
				self:Send(self:Offer(KIND.ANSWER), "WHISPER", sender)
			else
				Trace(self, "reply missing", "name", sender, "within_s", REPLY_DELAY)
			end
		else
			self:ScheduleChannelReply(channel)
			-- They have the addon: a friend met in a group still gets offers once it ends. 0, so no whisper counts as answered.
			self.replied[sender] = self.replied[sender] or 0
		end
	elseif kind == KIND.ANSWER then
		self.replied[sender] = GetTime()
	elseif kind == KIND.OFFER then
		self.replied[sender] = self.replied[sender] or 0
	else
		Ignored(self, "probe ignored", "unknown_kind", "name", sender, "kind", kind)
		return
	end
	if self.spec.receiving() then
		self:QueuePeer(sender, id, generation, revision)
	else
		Trace(self, "entries refused", "name", sender, "reason", "receiving_off")
	end
end

function Share:OnData(message, channel, sender)
	if issecretvalue(sender) or issecretvalue(message) then return self:Dropped() end
	self:Heard(sender, channel)
	if not self:Ready() then return self:Dropped() end
	local started = debugprofilestop()
	self:HandleData(message, channel, sender)
	work:Time(self.module, "share data", started)
end

function Share:HandleData(message, channel, sender)
	if channel ~= "WHISPER" then
		if message:sub(1, 1) == GROUP_KIND.DATA and DISCOVERY_CHANNELS[channel] then
			return self:HandleGroupData(message, channel, sender)
		end
		Ignored(self, "data ignored", "not_whisper", "name", sender, "channel", channel)
		return
	end
	if not self:IsTrusted(sender) then
		Ignored(self, "data ignored", "not_friend_guild_or_group", "name", sender)
		return
	end
	local kind, id, generation, after, rest, saved = ParseHeader(message)
	local exchange = self.exchange
	if kind == KIND.VALIDATE then
		self:AnswerValidation(sender, id, generation, saved, after, rest)
	elseif kind == KIND.GET or kind == GROUP_KIND.GET then
		local refused = not self.spec.sending() and "sending_off" or rest ~= "" and "malformed"
			or id ~= exchange.id and "other_collection" or generation ~= GENERATION and "other_generation"
			or after >= exchange.revision and "nothing_newer"
		if refused then
			Ignored(self, "request ignored", refused, "name", sender, "after", after or -1)
			return
		end
		-- One reply in flight per sender: each costs a few encodes and a place in the send queue, so a peer that
		-- asks faster than replies leave is not answered. A reply that never reports back stops counting after REQUEST_TIMEOUT.
		local inFlight = self.replying[sender]
		if inFlight and GetTime() - inFlight < REQUEST_TIMEOUT then
			Ignored(self, "request ignored", "reply_in_flight", "name", sender, "after", after)
			return
		end
		local reply = self:Reply(after)
		local through = reply and tonumber(reply:match("^%u %S+ %S+ %d+ (%d+)"))
		-- A plain request is always answered by whisper; a group-eligible one only from a peer that answered the announce.
		local channelTo = kind == GROUP_KIND.GET and self:GroupChannel(sender) or nil
		-- A tester's log takes the first and last of a run: a whole collection is hundreds of requests.
		local ends = not self.module.tester or after == 0 or not through or through >= self.exchange.revision
		if ends then Trace(self, "request", "name", sender, "collection", id, "after", after, "to", through, "reply_bytes", reply and #reply or 0,
			"asked", kind == GROUP_KIND.GET and WAY_GROUP or WAY_WHISPER, "way", channelTo and WAY_GROUP or WAY_WHISPER) end
		if reply then
			Count(self, "requests_answered")
			local chain = self:ChainOffer(sender, after, through)
			if channelTo then
				self:SendGroup(reply, channelTo, sender, after, chain)
			else
				self:SendData(reply, sender, true, chain)
			end
		end
	elseif (kind == KIND.DATA or kind == KIND.RESULT) and self.spec.receiving() then
		-- Accept only the answer to this client's own request, under the generation asked of: an older one's rows may be others.
		local peer = self.active
		if not peer or peer.sender ~= sender or peer.id ~= id or peer.generation ~= generation
			or (kind == KIND.RESULT) ~= (peer.validate or false) or (kind == KIND.DATA and peer.after ~= after)
			or (kind == KIND.RESULT and rest ~= "") then
			Ignored(self, "data ignored", "not_our_request", "name", sender, "kind", kind, "generation", generation)
			return
		end
		if kind == KIND.RESULT then return self:Validated(peer, after) end
		self:TakeReply(peer, sender, WAY_WHISPER, channel, id, after, rest)
	else
		Ignored(self, "data ignored", self.spec.receiving() and "other_kind" or "receiving_off", "name", sender, "kind", kind,
			"receiving", self.spec.receiving() and true or false)
	end
end

-- Group data is taken only from the sender that offered the collection, on a channel this player follows it on, at this
-- player's position. Any other is logged and left: the normal timers ask by plain request, so a lost message cannot set
-- off a burst of whispers across a guild.
function Share:HandleGroupData(message, channel, sender)
	local kind, id, generation, after, rest = ParseHeader(message)
	-- The player's own group send comes back on the channel.
	if IsOwnSender(sender) or (kind and id == self.exchange.id) then return end
	local peer, bound = self.active, kind and self.offeredBy[id]
	local own = kind and peer and peer.sender == sender and peer.id == id and peer.generation == generation and not peer.validate
	local position = own and peer.after or kind and self:Position(id, generation)
	local refused = not kind and "bad_header" or not self.spec.receiving() and "receiving_off"
		or not (bound and bound.sender == sender) and "not_offering_sender"
		or bound.generation ~= generation and "other_generation"
		or not (self.follows[sender] and self.follows[sender][channel]) and "not_followed"
		or not self:IsTrusted(sender) and "not_friend_guild_or_group"
		or after ~= position and "other_position"
	if refused then
		Count(self, "group_ignored")
		Ignored(self, "data ignored", refused, "way", WAY_GROUP, "channel", channel, "name", sender,
			"collection", id, "from", after, "have", kind and position or nil)
		if refused == "other_position" and not own then self:CatchUp(sender, id, generation, tonumber(rest:match("^ (%d+)")) or 0) end
		return
	end
	if own then return self:TakeReply(peer, sender, WAY_GROUP, channel, id, after, rest) end
	self:TakePassive(sender, channel, id, generation, after, rest)
end

-- Reads one batch as every receiver does: the header, the size limits, the decode, rows against revisions, then the
-- module's checks and merge. Returns through, the step that failed to decode, and whether anything changed (nil: refused,
-- moved past); nothing for a bad header.
function Share:ReadBatch(sender, way, channel, id, after, rest, passive)
	local through, encoded = rest:match("^ (%d+) (%S+)$")
	through = tonumber(through)
	if not through or through <= after or through >= MAX_WIRE_NUMBER then
		Ignored(self, "data ignored", "bad_header", "name", sender, "way", way, "channel", channel)
		return nil
	end
	local ok, rows = pcall(Decode, encoded)
	local step = not (ok and type(rows) == "table") and FailedStep(encoded) or nil
	local count = not step and #rows or nil
	local changed, skipped
	-- A row is one revision, so a reply never holds more rows than the revisions it covers; one that does is refused.
	if step then
		-- A failure every build keeps; "received" below is the routine line.
		Rejected(self, passive, "unreadable", step, "step", step, "name", sender, "collection", id, "from", after, "to", through)
	elseif count > through - after then
		Rejected(self, passive, "more_rows_than_revisions", nil, "rows", count, "revisions", through - after)
	else
		-- Friend or not is read now: the friends list names only characters who are online.
		changed, skipped = self:Merge(rows, nil, passive,
			{ id = id, friend = self.friends[sender] == true, at = GetServerTime() })
	end
	Trace(self, "received", "bytes", #encoded, "name", sender, "collection", id, "from", after, "to", through,
		"result", step and "unreadable" or changed == nil and "rejected" or changed and "merged" or "nothing_new",
		"rows", count, "skipped", skipped, "step", step, "way", way, "channel", channel, "passive", passive)
	Count(self, "batches_received")
	Count(self, "rows_received", count or 0)
	Count(self, "rows_rejected", skipped or 0)
	if changed then Count(self, "batches_changed") end
	return through, step, changed
end

-- The answer to this player's own request, by whisper or on a followed channel.
function Share:TakeReply(peer, sender, way, channel, id, after, rest)
	local through, step, changed = self:ReadBatch(sender, way, channel, id, after, rest, false)
	if not through then return end
	if step then
		-- The cause is unknown on this side and may be the transport, so it is asked for again and never skipped.
		self:Retry(peer)
		return
	end
	if changed == nil then
		-- A peer's malformed batch: asked for again it would fail the same way, so the cursor moves past it.
		self:Receive(id, peer.generation, through)
		self:FinishRequest()
		return
	end
	-- The sender may have found more since its probe.
	peer.tip = math.max(peer.tip, through)
	self.changedDirty = self.changedDirty or changed
	self:Receive(id, peer.generation, through)
	peer.replies = (peer.replies or 0) + 1
	if through < peer.tip and peer.replies < MAX_CHAIN_REPLIES then
		peer.after, peer.retries, peer.repair = through, REQUEST_RETRIES, nil
		self:Ask(peer)
	else
		-- The tip is the peer's own claim, so it cannot be what ends a request.
		if through < peer.tip then
			Trace(self, "request capped", "name", sender, "replies", peer.replies, "at", through)
			-- The sender's chain offer counts requests, which miss the batches a follower took from others' requests, so a
			-- follower asks for a fresh offer: the sender answers a whispered hello with one.
			if self:FollowsGroup(sender) then
				self:Send(self:Offer(KIND.HELLO), "WHISPER", sender)
				self:FinishRequest()
				self:CatchUp(sender, id, peer.generation, peer.tip)
				return
			end
			-- The sender's next offer may never come: it counts its replies from before this client's reload, so the offer
			-- can arrive while this request is open, and a steady group sends no other. The peer waits its turn again
			-- behind anyone already waiting.
			self:FinishRequest()
			return self:QueuePeer(sender, id, peer.generation, peer.tip)
		end
		self:FinishRequest()
	end
end

-- A follower behind a sender with no request open to it asks again by plain request once a request would have timed
-- out, so a lost group batch or an unanswered hello never leaves it waiting. One timer for each sender; it asks nothing
-- when a request or a wait for that sender is already open, or the collection has caught up.
function Share:CatchUp(sender, id, generation, tip)
	local active = self.active
	if self.catchUp[sender] or self.waiting[sender] or (active and active.sender == sender) then return end
	local position = self:Position(id, generation)
	if position and position >= tip then return end
	local catchUp = { generation = generation }
	catchUp.timer = C_Timer.NewTimer(REQUEST_TIMEOUT, function()
		if self.catchUp[sender] ~= catchUp then return end
		self.catchUp[sender] = nil
		-- The sender has offered a newer generation since, whose request owns the collection now.
		local bound = self.offeredBy[id]
		if bound and bound.sender == sender and bound.generation ~= generation then return end
		if self:Ready() and self.spec.receiving() then self:QueuePeer(sender, id, generation, tip, true) end
	end)
	self.catchUp[sender] = catchUp
end

-- Group data this player did not ask for: the collection's position moves, and only this player's own pending request
-- for it is touched, never a request active with another sender. An unreadable one leaves the position for the timers.
function Share:TakePassive(sender, channel, id, generation, after, rest)
	local through, step, changed = self:ReadBatch(sender, WAY_GROUP, channel, id, after, rest, true)
	if step then self:CatchUp(sender, id, generation, through) end
	if not through or step then return end
	Count(self, "passive_received")
	self:Receive(id, generation, through)
	if changed then
		if self.active then
			self.changedDirty = true
		elseif self.spec.changed then
			self.spec.changed()
		end
	end
	local waiting = self.waiting[sender]
	if waiting and waiting.id == id and waiting.generation == generation then
		waiting.tip = math.max(waiting.tip, through)
		if through >= waiting.tip then
			self.waiting[sender] = nil
			Trace(self, "wait dropped", "name", sender, "reason", "caught_up")
		end
	end
end

-- While a request is out in a working build, the data prefix's chunks are read as they arrive, beside AceComm on the same
-- event, so the log can say how many came. The first event after the request ends stops it: the reply's last chunk may
-- reach AceComm first and end the request. A tester build reads none: any trusted player's split messages, a guild sync's
-- included, would give a line each.
function Share:OnChunk(prefix, message, channel, sender)
	self:CountArrival(prefix, channel, sender)
	if not self.readChunks then return end
	self:ReadChunk(prefix, message, channel, sender)
	if not self.active then self:WatchChunks(false) end
end

function Share:WatchChunks(on)
	self.readChunks = on and not self.module.tester and work:IsLogging(self.module) or nil
	if not self.readChunks then wipe(self.chunks) end
end

-- The session line's arrival counts, by the channel a message came on: other players' probe-prefix messages, then the
-- player's own coming back on a group or guild channel. Whisper has no echo.
local ARRIVAL_KEYS = {
	PARTY = { "probe_party", "own_party" }, RAID = { "probe_raid", "own_raid" },
	INSTANCE_CHAT = { "probe_instance", "own_instance" }, GUILD = { "probe_guild", "own_guild" }, WHISPER = { "probe_whisper" },
}

-- A message on one of the share's prefixes, counted as the client delivers it, before AceComm, any parse or any trust check. Probe
-- messages count by channel, since guild traffic must not stand for a silent party; data messages count together, and a
-- split one counts each chunk.
function Share:CountArrival(prefix, channel, sender)
	if issecretvalue(prefix) or (prefix ~= self.prefix and prefix ~= self.dataPrefix) or issecretvalue(channel) then return end
	local own = IsOwnSender(sender)
	if not self.shapeTraced and not issecretvalue(sender) then
		self.shapeTraced = true
		self:TraceSenderShape(sender, own)
	end
	if not own and not issecretvalue(sender) then self:TraceLookups(channel, sender) end
	local key
	if prefix == self.prefix then
		key = ARRIVAL_KEYS[channel] and ARRIVAL_KEYS[channel][own and 2 or 1]
	elseif not own then
		key = "data_arrived"
	end
	if key then Count(self, key) end
end

-- Once a session, the shape of the first sender seen, with no name in it: which parts a sender has and which of them match
-- the player's name, so a sender form the comparison misses can be told from one it reads.
function Share:TraceSenderShape(sender, own)
	local name, second = OwnParts()
	local head, tail = SplitSender(sender)
	local realm = Reading(GetNormalizedRealmName)
	local headIsName, tailIsSecond = "n/a", "n/a"
	if name then headIsName, tailIsSecond = head == name, tail ~= nil and tail == second end
	-- Which of the client's own forms of the player's name the sender equals, as booleans, "n/a" where the call is missing or secret.
	local function Is(value) return value == "n/a" and "n/a" or sender == value end
	local unmodified, unmodifiedSecond = "n/a", nil
	if UnitNameUnmodified then
		unmodified, unmodifiedSecond = UnitNameUnmodified("player")
		if issecretvalue(unmodified) or issecretvalue(unmodifiedSecond) then unmodified, unmodifiedSecond = "n/a", nil end
	end
	local joined = "n/a"
	if unmodified ~= "n/a" and unmodifiedSecond and unmodifiedSecond ~= "" then joined = unmodified .. " " .. unmodifiedSecond end
	Trace(self, "arrival shape", "has_separator", tail ~= nil, "head_is_name", headIsName, "tail_is_second_part", tailIsSecond,
		"tail_is_realm", realm == "n/a" and "n/a" or (tail ~= nil and tail == realm), "ambiguate_changed", Ambiguate(sender, "none") ~= sender,
		"has_space", sender:find(" ", 1, true) ~= nil, "is_unit_name", Is(Reading(UnitName, "player")), "is_unmodified", Is(unmodified),
		"is_first_space_second", Is(joined), "is_full_name", Is(Reading(UnitFullName, "player")), "own", own)
end

-- Once a session, when a probe carries the player's own collection ID: whether the sender test also took it for the
-- player's. Together they say if the test misses the form a sender takes when the message is certainly the player's.
function Share:TraceOwnID(sender)
	if self.ownIDTraced or not work:IsLogging(self.module) then return end
	self.ownIDTraced = true
	Trace(self, "own id", "own_id", true, "own_sender", IsOwnSender(sender))
end

-- Whether a lookup of the game's accepts a name, for the log.
local function Accepts(lookup, name)
	local value = lookup(name)
	if issecretvalue(value) then return "n/a" end
	return value ~= nil and value ~= false
end

-- Once a session for the group channels and once for the guild, the first sender that is another player: whether the party,
-- raid and guild lookups behind IsTrusted accept the sender as received, as Ambiguate gives it, and by its first part alone.
function Share:TraceLookups(channel, sender)
	local kind = channel == "GUILD" and "guild" or (channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT") and "group"
	if not kind or self.lookupsTraced and self.lookupsTraced[kind] then return end
	self.lookupsTraced = self.lookupsTraced or {}
	self.lookupsTraced[kind] = true
	local forms = { received = sender, plain = Ambiguate(sender, "none"), head = (SplitSender(sender)) }
	local fields = { "channel", channel }
	for _, form in ipairs({ "received", "plain", "head" }) do
		local name = forms[form]
		if kind == "guild" then
			fields[#fields + 1], fields[#fields + 2] = "guild_" .. form, Accepts(IsGuildMemberByName, name)
		else
			fields[#fields + 1], fields[#fields + 2] = "party_" .. form, Accepts(UnitInParty, name)
			fields[#fields + 1], fields[#fields + 2] = "raid_" .. form, "n/a"
			if IsInRaid() then fields[#fields] = Accepts(UnitInRaid, name) end
		end
	end
	Trace(self, "arrival lookups", unpack(fields))
end

-- One line per split message put together, one per message AceComm drops: a next or last chunk with no first, or a
-- first chunk that replaces an unfinished message. AceComm numbers no chunk, so a lost middle chunk shows only as
-- fewer chunks than the sender's line says. A single-chunk message is logged where it is read.
function Share:ReadChunk(prefix, message, channel, sender)
	if prefix ~= self.dataPrefix or issecretvalue(message) or issecretvalue(sender) then return end
	local control = message:sub(1, 1)
	if control ~= CHUNK_FIRST and control ~= CHUNK_NEXT and control ~= CHUNK_LAST then return end
	sender = Ambiguate(sender, "none")
	local key = channel .. "\t" .. sender
	local open = self.chunks[key]
	if control == CHUNK_FIRST then
		if open and self:IsTrusted(sender) then
			Trace(self, "chunks dropped", "name", sender, "reason", open.noFirst and "no_first" or "first_again",
				"chunks_seen", open.seen, "bytes", open.bytes)
		end
		self.chunks[key] = { seen = 1, bytes = #message - 1 }
		return
	end
	if not open then
		open = { seen = 0, bytes = 0, noFirst = true }
		self.chunks[key] = open
	end
	open.seen, open.bytes = open.seen + 1, open.bytes + #message - 1
	if control ~= CHUNK_LAST then return end
	self.chunks[key] = nil
	if not self:IsTrusted(sender) then return end
	if open.noFirst then
		Trace(self, "chunks dropped", "name", sender, "reason", "no_first", "chunks_seen", open.seen, "bytes", open.bytes)
	else
		Trace(self, "chunks heard", "name", sender, "chunks_seen", open.seen, "bytes", open.bytes)
	end
end

-- A hello goes out once the group or guild has stopped changing (HELLO_HOLD_OFF), never later than HELLO_MAX_WAIT after
-- the first change. Only events about the group or guild restart the wait; the channels and friends are read at once.
function Share:HoldHello()
	if not self.helloSoon then
		self.helloSoon, self.helloCancel = work:Coalesce(self.module, function() self:SendHellos() end, HELLO_HOLD_OFF,
			"share hello", HELLO_MAX_WAIT)
	end
	self.helloSoon()
end

-- The channels still joined that were marked for a hello, each with its way announce where one was asked for.
function Share:SendHellos()
	if not self:Ready() then return end
	local probe = self:Offer(KIND.HELLO)
	for _, channel in ipairs(GROUP_CHANNELS) do
		local due = self.helloDue[channel]
		self.helloDue[channel] = nil
		if due and self:Joined(channel) then
			self:Send(probe, channel)
			if self:AnnounceOwed(channel) then self:Announce(channel, self:Way()) end
		end
	end
end

-- Event driven: broadcast once on joining each channel, whisper only newly online friends who won't get the group or guild probe.
function Share:RefreshChannels(force)
	local group = IsInGroup(LE_PARTY_CATEGORY_HOME) and
		(IsInRaid(LE_PARTY_CATEGORY_HOME) and "RAID" or "PARTY")
	local instanced = IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
	local inGuild = IsInGuild()
	local guildReady = inGuild and GetNumGuildMembers() > 0
	if inGuild and not guildReady then
		if not self.rosterRequested then
			self.rosterRequested = true
			C_GuildInfo.GuildRoster()
		end
	else
		self.rosterRequested = nil
	end
	local joined = {}
	if guildReady and (not self.guild or force) then joined[#joined + 1] = "GUILD" end
	if group and (group ~= self.home or force) then joined[#joined + 1] = group end
	if instanced and (not self.instance or force) then joined[#joined + 1] = "INSTANCE_CHAT" end
	for _, channel in ipairs(joined) do self.helloDue[channel] = true end
	if #joined > 0 then self:HoldHello() end
	self.home, self.instance, self.guild = group, instanced, guildReady
	self:Prune()
end

-- BN_FRIEND_INFO_CHANGED also fires for zone or status changes, so reachable character names are compared before the roster is rebuilt.
-- This client gives realm 0 for the player, so realm IDs cannot be compared. Blizzard's friends tooltip asks the client
-- instead, for a character of this game (Blizzard_FriendsFrame/Camelot/FriendsFrame.lua:2062-2063). The call is not yet
-- seen from an addon, so an error or a secret answer counts as another realm and the refresh goes on. Returns whether
-- the character is on the player's realm, and whether the call failed.
local function SameRealm(game)
	local id = game.gameAccountID
	if type(C_BattleNet.IsGameAccountOnSameRealm) ~= "function" or issecretvalue(id) or type(id) ~= "number" then return false, true end
	local ok, same = pcall(C_BattleNet.IsGameAccountOnSameRealm, id)
	if not ok or issecretvalue(same) then return false, true end
	return same == true, false
end

-- `realms` counts the characters of this game, and how many give realm 0, the player's own, or the client's same-realm answer, for
-- the log.
local function BattleNetCharacters(index, online, realms)
	local names = ""
	local own = realms and GetRealmID()
	for j = 1, C_BattleNet.GetFriendNumGameAccounts(index) do
		local game = C_BattleNet.GetFriendGameAccountInfo(index, j)
		local same, failed = false, false
		if game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID then
			same, failed = SameRealm(game)
		end
		if realms and game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID
			and not issecretvalue(game.realmID) and not issecretvalue(own) then
			realms.accounts = realms.accounts + 1
			if game.realmID == 0 then realms.zero = realms.zero + 1 end
			if game.realmID == own then realms.equal = realms.equal + 1 end
			if same then realms.same = realms.same + 1 end
			if failed then realms.failed = realms.failed + 1 end
		end
		-- A whisper only goes to a character it can reach: online in this game, on this realm, same faction.
		if game and game.isOnline and game.isInCurrentRegion and game.clientProgram == BNET_CLIENT_WOW
			and game.wowProjectID == WOW_PROJECT_ID and game.characterName and game.characterName ~= ""
			and same and game.factionName == UnitFactionGroup("player") then
			local name = Ambiguate(game.characterName, "none")
			names = names .. "\n" .. name
			if online then online[name] = true end
		end
	end
	return names
end

-- Once a session, and once more when a Battle.net friend is first seen in this game: whether the client gives realm 0
-- for the player and for them, and for how many the client says same realm (game.md, "Names, loot and places"). The friends
-- test goes by the last. Counts only, no name.
function Share:TraceRealm(realms)
	local seen = realms.accounts > 0 and "accounts" or "none"
	if self.realmTraced == "accounts" or self.realmTraced == seen or not work:IsLogging(self.module) then return end
	self.realmTraced = seen
	local own = Reading(GetRealmID)
	Trace(self, "realm", "own_zero", own == "n/a" and own or own == 0, "accounts", realms.accounts,
		"account_zero", realms.zero, "account_equal", realms.equal, "account_same", realms.same,
		"same_failed", realms.failed)
end

function Share:RefreshFriends(force)
	local online = {}
	for i = 1, C_FriendList.GetNumFriends() do
		local info = C_FriendList.GetFriendInfoByIndex(i)
		if info and info.connected then online[Ambiguate(info.name, "none")] = true end
	end
	wipe(self.bnetPresence)
	local realms = { accounts = 0, zero = 0, equal = 0, same = 0, failed = 0 }
	for i = 1, BNGetNumFriends() do self.bnetPresence[i] = BattleNetCharacters(i, online, realms) end
	self:TraceRealm(realms)
	-- A friend the game could not reach is tried again when the list shows them come online. Anyone else, and a friend
	-- the list never showed offline, is tried again once they are heard from (Share:Heard).
	local back = false
	for name in pairs(self.unreachable) do
		if online[name] and not self.friends[name] then self.unreachable[name], self.whispered[name], back = nil, nil, true end
	end
	local probe = self:Offer(KIND.HELLO)
	local previous = self.friends
	self.friends = online
	for name in pairs(online) do
		if (not previous[name] or force == FRIENDS_ALL or force and self.replied[name]) and not IsGuildMemberByName(name) and not IsGroupMember(name) then
			self:Send(probe, "WHISPER", name)
		end
	end
	-- One who is also in the guild or group gets no hello here, and may be waiting to be asked.
	if back then self:NextPeer() end
end

function Share:Refresh()
	if not self:Ready() then return end
	if self.channelDirty then self:RefreshChannels(self.forceChannels) end
	if not self.friendDirty then
		for index in pairs(self.changedFriends) do
			if self.bnetPresence[index] ~= BattleNetCharacters(index) then
				self.friendDirty = true
				break
			end
		end
	end
	wipe(self.changedFriends)
	if self.friendDirty then self:RefreshFriends(self.forceFriends) end
	self.channelDirty, self.friendDirty, self.forceChannels, self.forceFriends = nil, nil, nil, nil
end

function Share:ScheduleRefresh()
	self.refreshSoon = self.refreshSoon or work:Coalesce(self.module, function() self:Refresh() end, nil, "share refresh")
	self.refreshSoon()
end

function Share:OnEvent(event, index, state)
	if event == "PLAYER_ENTERING_WORLD" and not self.inWorld then
		self.inWorld = true
		if self:Wanted() then self:Connect(true) end
		return
	end
	if not self.enabled then return end
	if event == "CHAT_MSG_SYSTEM" then
		self:OnSystem(index)
		return
	end
	-- It fires for a fight and an encounter too, and while it does the client says no restriction is active
	-- (RestrictedActionsDocumentation.lua, IsAddOnRestrictionActive), so only its own word for chat counts.
	if event == "ADDON_RESTRICTION_STATE_CHANGED"
		and not (index == Enum.AddOnRestrictionType.Chat and state == Enum.AddOnRestrictionState.Inactive) then return end
	local lifted = self.deferred and not C_ChatInfo.InChatMessagingLockdown()
	if event == "CHAT_SERVER_RECONNECTED" or lifted then
		if lifted then
			Trace(self, "lockdown", "dropped", self.counts.dropped - (self.droppedLogged or 0))
			self.droppedLogged = self.counts.dropped
		end
		local all = event == "CHAT_SERVER_RECONNECTED" or self.missedWhisper
		self.deferred, self.missedWhisper = nil, nil
		-- A player heard from during it may be waiting to be asked.
		self:NextPeer()
		return self:Hello(not all)
	elseif event == "GROUP_JOINED" then
		self.home, self.instance = nil, nil
		self:Prune()
		self.channelDirty = true
	elseif event == "GROUP_ROSTER_UPDATE" or event == "GUILD_ROSTER_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
		self.channelDirty = true
		-- The refresh starts the wait when a channel is joined; a later change restarts it only while a hello is due.
		if next(self.helloDue) then self:HoldHello() end
	elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
		return
	elseif event == "BN_FRIEND_INFO_CHANGED" and index then
		self.changedFriends[index] = true
	else
		self.friendDirty = true
	end
	self:ScheduleRefresh()
end

-- Every channel and friend is probed again: peers answer a hello with what they hold. A lockdown can lift many times a
-- session, so after one that dropped no friend's probe only the friends who have the addon are (`answered`), and any who
-- came online during it.
function Share:Hello(answered)
	self.channelDirty, self.friendDirty, self.forceChannels = true, true, true
	self.forceFriends = answered and (self.forceFriends or FRIENDS_ANSWERED) or FRIENDS_ALL
	self:ScheduleRefresh()
end

-- After a sharing setting changes: the connection follows whether either direction is wanted, a player who starts
-- sharing advertises, one who starts receiving says hello (an idle peer answers only that), and one who stops
-- receiving drops pending requests. The client calls a setting's changed callback on every set, the same value
-- included, so a call that changes nothing says no hello.
function Share:Update()
	local connected = self.enabled
	self:Connect(self:Wanted())
	if not self.enabled then return end
	if connected then self:TraceConnection() end
	local receiving = self.spec.receiving() and true or false
	if receiving then
		if not self.receiving then self:Hello() end
	else
		self:EndRequest()
		self:WatchChunks(false)
		wipe(self.waiting)
	end
	self.receiving = receiving
	self:ScheduleOffer()
end

function Share:TraceConnection()
	-- The switches are the module's own functions; asked only for a line that is kept.
	if not work:IsLogging(self.module) then return end
	local sending, receiving = self.spec.sending() and true or false, self.spec.receiving() and true or false
	if self.enabled then
		Trace(self, "connected", "prefix", self.prefix, "data_prefix", self.dataPrefix, "sending", sending, "receiving", receiving)
	else
		Trace(self, "disconnected", "prefix", self.prefix, "data_prefix", self.dataPrefix, "sending", sending, "receiving", receiving)
	end
end

function Share:LogSession()
	local counts, peers = self.counts, 0
	for _ in pairs(self.peersSeen) do peers = peers + 1 end
	-- A release does not listen for arrivals (UpdateEvents), so it gives no count rather than a 0.
	local function arrived(key)
		if not self.module.release then return counts[key] end
	end
	Trace(self, "session", "hellos_sent", counts.hellos_sent, "hellos_heard", counts.hellos_heard,
		"offers_sent", counts.offers_sent, "offers_heard", counts.offers_heard, "requests_answered", counts.requests_answered,
		"batches_received", counts.batches_received, "batches_changed", counts.batches_changed,
		"rows_received", counts.rows_received, "rows_rejected", counts.rows_rejected, "peers", peers,
		"gave_up", counts.gave_up, "dropped", counts.dropped, "way", self:Way(), "group_sent", counts.group_sent,
		"group_joined", counts.group_joined, "passive_received", counts.passive_received, "group_ignored", counts.group_ignored,
		"probe_party", arrived("probe_party"), "probe_raid", arrived("probe_raid"), "probe_instance", arrived("probe_instance"),
		"probe_guild", arrived("probe_guild"), "probe_whisper", arrived("probe_whisper"), "own_party", arrived("own_party"),
		"own_raid", arrived("own_raid"), "own_instance", arrived("own_instance"), "own_guild", arrived("own_guild"),
		"data_arrived", arrived("data_arrived"), "sends_refused", counts.sends_refused,
		"probe_ignored", CountList(self.ignored["probe ignored"]), "data_ignored", CountList(self.ignored["data ignored"]),
		"request_ignored", CountList(self.ignored["request ignored"]), "validation_ignored", CountList(self.ignored["validation ignored"]),
		"row_rejected", CountList(self.ignored["row rejected"]), "validations_counted", CountList(self.resetCounts.validation),
		"validated_counted", CountList(self.resetCounts.validated), "request_dropped", CountList(self.ignored["request dropped"]),
		"passive_rejected", CountList(self.ignored["batch rejected"]))
end

-- Once a session, and again each time chat changes, what the client says about restrictions that could stop a message.
function Share:TraceRestrictions(again)
	if (self.restrictionsTraced and not again) or not work:IsLogging(self.module) then return end
	self.restrictionsTraced = true
	local social = C_SocialRestrictions or {}
	Trace(self, "restrictions", "chat_disabled", Reading(social.IsChatDisabled), "can_send_chat", Reading(social.CanSendChat),
		"can_receive_chat", Reading(social.CanReceiveChat), "muted", Reading(social.IsMuted), "silenced", Reading(social.IsSilenced),
		"squelched", Reading(social.IsSquelched), "lockdown", Reading(C_ChatInfo.InChatMessagingLockdown),
		"trial", Reading(IsTrialAccount), "veteran_trial", Reading(IsVeteranTrialAccount),
		"restricted", Reading(IsRestrictedAccount), "level", Reading(UnitLevel, "player"))
end

-- Once a session: whether the client took each prefix. AceComm drops the result of registering one.
function Share:TracePrefixes()
	if self.prefixesTraced or not work:IsLogging(self.module) then return end
	self.prefixesTraced = true
	Trace(self, "prefixes", "prefix", self.prefix, "prefix_registered", C_ChatInfo.IsAddonMessagePrefixRegistered(self.prefix),
		"data_prefix", self.dataPrefix, "data_prefix_registered", C_ChatInfo.IsAddonMessagePrefixRegistered(self.dataPrefix))
end

function Share:Connect(value)
	if not self.inWorld then return end
	if (self.enabled or false) == value then
		-- A share that starts the session off says so, and why.
		if not value and self.enabled == nil then
			self.enabled = false
			self:TraceConnection()
			self:TraceRestrictions()
		end
		return
	end
	self.enabled = value
	self:TraceConnection()
	self:UpdateEvents()
	if value then
		if not self.comm then
			self.comm = {}
			LibStub("AceComm-3.0"):Embed(self.comm)
		end
		self.comm:RegisterComm(self.prefix, function(_, message, channel, sender) self:OnProbe(message, channel, sender) end)
		self.comm:RegisterComm(self.dataPrefix, function(_, message, channel, sender) self:OnData(message, channel, sender) end)
		self:TracePrefixes()
		self:TraceRestrictions()
		C_FriendList.ShowFriends()
		self.receiving = self.spec.receiving() and true or false
		self:Hello()
	else
		self.receiving = nil
		wipe(self.outbox)
		-- What was handed on may never report back; a reconnect starts with the whole window.
		self.posted, self.postEpoch = 0, self.postEpoch + 1
		self.comm:UnregisterComm(self.prefix)
		self.comm:UnregisterComm(self.dataPrefix)
		self:EndRequest()
		self:WatchChunks(false)
		wipe(self.waiting)
		wipe(self.chains)
		for channel, timer in pairs(self.replyTimers) do
			timer:Cancel()
			self.replyTimers[channel] = nil
		end
		wipe(self.friends)
		wipe(self.whispered)
		wipe(self.replied)
		wipe(self.bnetPresence)
		wipe(self.changedFriends)
		wipe(self.cachedReplies)
		wipe(self.replying)
		wipe(self.follows)
		wipe(self.groupPeers)
		wipe(self.offeredBy)
		wipe(self.groupSends)
		wipe(self.helloDue)
		wipe(self.announcing)
		for _, channel in ipairs(GROUP_CHANNELS) do self.announceGeneration[channel] = (self.announceGeneration[channel] or 0) + 1 end
		if self.helloCancel then self.helloCancel() end
		wipe(self.flights)
		for sender, catchUp in pairs(self.catchUp) do
			catchUp.timer:Cancel()
			self.catchUp[sender] = nil
		end
		self.missedWhisper = nil
		self.home, self.instance, self.guild, self.deferred, self.rosterRequested = nil, nil, nil, nil, nil
	end
end

-- One-account check: every reply is built by the real code, checked against the limits, decoded, handed to
-- merge(rows) (the module's, onto a scratch copy of its data). merge returns whether anything changed, how many rows it
-- refused and, if it knows, why. A sample of the replies is then whispered back over a test prefix: ChatThrottleLib sends
-- about 800 bytes a second, so all of a large collection would take minutes. summary() adds the module's own line.
-- Not covered: choosing who to share with, and the probe exchange.
local TEST_TIMEOUT = 60
local TEST_SAMPLE = 10

-- Up to TEST_SAMPLE of the replies, spread from the first to the last.
local function Sample(messages)
	if #messages <= TEST_SAMPLE then return messages end
	local sample = {}
	for index = 1, TEST_SAMPLE do
		sample[index] = messages[1 + math.floor((index - 1) * (#messages - 1) / (TEST_SAMPLE - 1))]
	end
	return sample
end

function Share:SelfTest(report, merge, summary)
	local exchange = self.exchange
	local messages, after, rowsSent, largest = {}, 0, 0, 0
	wipe(self.cachedReplies)
	while after < exchange.revision do
		local message = self:Reply(after)
		if not message then return report("FAIL: the reply after revision " .. after .. " could not be encoded") end
		local kind, id, generation, replyAfter, rest = ParseHeader(message)
		local through, encoded = (rest or ""):match("^ (%d+) (%S+)$")
		through = tonumber(through)
		if kind ~= KIND.DATA or id ~= exchange.id or generation ~= GENERATION or replyAfter ~= after or not through or through <= after then
			return report("FAIL: the reply after revision " .. after .. " has a header the receiver would reject")
		end
		if #message > ONE_MESSAGE then
			report(("WARN: a reply is %d bytes, over the %d of one message (one row too large; it goes in %d chunks)"):format(
				#message, ONE_MESSAGE, Chunks(#message)))
		end
		local ok, rows = pcall(Decode, encoded)
		if not (ok and rows) then return report("FAIL: the reply after revision " .. after .. " does not decode") end
		local merged, changed, skipped, why = pcall(merge, rows)
		if not merged or changed == nil or (skipped or 0) > 0 then
			-- An error in the module's merge comes back as the second value.
			if not merged then why = tostring(changed) end
			return report(("FAIL: the receiver refuses some or all of the reply after revision %d%s"):format(after, why and ": " .. tostring(why) or ""))
		end
		messages[#messages + 1], rowsSent, largest = message, rowsSent + #rows, math.max(largest, #message)
		after = through
	end
	wipe(self.cachedReplies)
	report(("Encode and decode: %d replies, %d rows, largest %d bytes%s"):format(#messages, rowsSent, largest,
		summary and ("; " .. summary()) or ""))
	report(("Generation %s, %s; %d earlier generations kept"):format(GENERATION,
		exchange.exposed and "heard by peers" or "not yet heard", #(exchange.ledger or {})))
	if #messages == 0 then return report("Nothing to send: nothing recorded yet") end
	local me = OwnName()
	if not me then return report("FAIL: the game did not give this player's name") end
	local sample = Sample(messages)
	if not self.comm then
		self.comm = {}
		LibStub("AceComm-3.0"):Embed(self.comm)
	end
	local comm, received, started = self.comm, 0, GetTime()
	self.testing = true
	local timeout
	local function Finish()
		timeout:Cancel()
		comm:UnregisterComm(self.testPrefix)
		self.testing = nil
	end
	timeout = C_Timer.NewTimer(TEST_TIMEOUT, function()
		Finish()
		report(("FAIL: %d of %d replies came back within %d s"):format(received, #sample, TEST_TIMEOUT))
	end)
	comm:RegisterComm(self.testPrefix, function(_, message, channel)
		received = received + 1
		if channel ~= "WHISPER" or message ~= sample[received] then
			Finish()
			return report("FAIL: reply " .. received .. " arrived changed")
		end
		if received == #sample then
			Finish()
			report(("Through the game and back: %d of %d replies arrived unchanged in %.1f s"):format(
				received, #sample, GetTime() - started))
		end
	end)
	for _, message in ipairs(sample) do
		comm:SendCommMessage(self.testPrefix, message, "WHISPER", me, "BULK")
	end
	report(("Whispering %d of %d replies to yourself; the result follows"):format(#sample, #messages))
end

-- SelfTest with the module's own checks and no merge: the decoded rows are counted and dropped, so neither the module's
-- data nor the session's counts are touched. How rows merge is the module's specs' to prove.
function Share:TestCommand()
	local function report(line)
		Trace(self, "self test", "result", line)
		work:Debug(line)
	end
	if not self.exchange then return report("FAIL: the saved finds are not loaded") end
	if self.testing then return report("A test is still running") end
	local own, passed = 0, 0
	for _, row in ipairs(self.revisions) do
		if row.entry.rev == row.rev then own = own + 1 end
	end
	-- Not Share:Merge, which would count and log the rows as a peer's.
	self:SelfTest(report, function(rows)
		local good, why = 0, nil
		for index, row in ipairs(rows) do
			local ok, reason = false, "unknown_kind"
			if self.spec.kinds[row.k] then ok, reason = self.spec.validate(row) end
			if ok then
				good = good + 1
			else
				why = why or ("row %d, kind %s, %s"):format(index, tostring(row.k), tostring(reason or "failed_checks"))
			end
		end
		passed = passed + good
		return good > 0, #rows - good, why
	end, function()
		return ("%d of this player's %d finds pass the receiver's checks%s"):format(passed, own, passed == own and "" or " (MISMATCH)")
	end)
end

-- The working build's commands for every module that shares. One the module lists itself stays the module's.
function Share:AddCommands(entries)
	local listed = {}
	for _, entry in ipairs(entries) do listed[entry.action] = true end
	for _, entry in ipairs({
		{ action = "sharetest", troubleshooting = true, description = "Test sharing without a second player",
			run = function() self:TestCommand() end },
		{ action = "shareway", usage = "[group | whisper]", troubleshooting = true,
			description = "Show or set the way this account sends shared finds", run = function(arguments)
				local way = arguments:lower()
				if way ~= "" and way ~= WAY_GROUP and way ~= WAY_WHISPER then
					return work:Debug("share way needs=group_or_whisper")
				end
				if not self.exchange then return work:Debug("share way needs=saved_finds") end
				work:Debug(("share way=%s"):format(way == "" and self:Way() or self:SetWay(way)))
			end },
	}) do
		if not listed[entry.action] then table.insert(entries, entry) end
	end
end
