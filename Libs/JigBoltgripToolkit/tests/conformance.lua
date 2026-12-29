-- Conformance: the rules every toolkit addon follows, checked against the addon's own files, so the addons
-- cannot drift apart. It travels with the library; each addon's checks run it:
--   lua Libs/JigBoltgripToolkit/tests/conformance.lua <addon folder>
-- Style is checked here, at commit time; the library itself refuses only what would break the page or
-- the line at runtime (docs/rules.md, "Conformance").
-- Also: lua conformance.lua --comments <file.lua>..., the comment rule alone, and --client, the client check alone (the
-- kit's own checks use both); --commands <file.lua>, the command text rules alone (the kit's specs use it).

-- Lua's own library, read before anything here sets a global.
local LUA_NAMES = {}
for name in pairs(_G) do LUA_NAMES[name] = true end

-- Comments carry no history (docs/rules.md, "Comments").
local HISTORY = { "20%d%d%-%d%d%-%d%d", "%f[%a][Rr]eview%f[%A]", "%f[%a]Astra%f[%A]" }
local function CommentProblems(text)
	local problems, number = {}, 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		number = number + 1
		local comment = line:match("%-%-(.*)$")
		for _, pattern in ipairs(comment and HISTORY or {}) do
			if comment:find(pattern) then
				problems[#problems + 1] = ("line %d: a comment carries history; it belongs in docs"):format(number)
				break
			end
		end
	end
	return problems
end

-- The part of a line people read: all of a doc line, a Lua comment, or a shell comment ("#" opening the line or
-- after a space, so "$#" and "${#x}" never count).
local function Prose(path, line)
	if path:find("%.md$") then return line end
	if path:find("%.lua$") or path:find("%.luacheckrc$") then return line:match("%-%-(.*)$") end
	return line:match("^%s*#(.*)$") or line:match("%s#%s(.*)$")
end

-- Docs and comments are written in one imperative voice, with no attribution of who decided (docs/rules.md,
-- Ethos 9). The patterns match a person named as a source, never an API or log key.
local ATTRIBUTION = { "%f[%a][Oo]wner,%s*%d%d%d%d%-", "%f[%a][Oo]wner:%s*\"", "%(owner[,;%s%)]",
	"%f[%a][Tt]he assistant%f[%A]", "^## Owner's words" }
-- One problem for each line `find` returns something for; `message` takes the path, the line number and what was found.
local function LineProblems(path, text, find, message)
	local problems, number = {}, 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		number = number + 1
		local found = find(line)
		if found then problems[#problems + 1] = message:format(path, number, found) end
	end
	return problems
end
local function VoiceProblems(path, text)
	return LineProblems(path, text, function(line)
		local prose = Prose(path, line)
		prose = prose and prose:gsub("`[^`]*`", "") -- a code span names an API, never who decided
		for _, pattern in ipairs(ATTRIBUTION) do
			if prose and prose:find(pattern) then return true end
		end
	end, "%s line %d: an attribution; write the rule and its reason instead")
end

-- Docs and comments name no person: rules are imperative and agnostic (docs/rules.md, Ethos 9). Code spans, quoted
-- text, links and setting labels ("Share My Finds") are left out, so a quoted line or the log key `owner=` passes. The
-- README's story is Jig's, in the first person (decision 0112); it is the blockquote.
local PERSON_WORDS = { "[Ww]e", "[Oo]urs?", "[Oo]urselves", "[Uu]s", "[Mm]e", "[Mm]y", "[Oo]wners?'?s?" }
-- A module may say "our frame" against Blizzard's, and "its owner" for the frame a tooltip hangs on.
local MODULE_PERSON_WORDS = { "[Ww]e", "[Uu]s", "[Mm]e", "[Mm]y", "[Tt]he%s+[Oo]wner'?s?" }
local function PersonProblems(path, text, words)
	return LineProblems(path, text, function(line)
		if (path:find("README%.md$") or path:find("readme%-template%.md$")) and line:find("^>") then return nil end
		local prose = Prose(path, line)
		if not prose then return nil end
		prose = prose:gsub("`[^`]*`", ""):gsub('"[^"]*"', ""):gsub("%b[]%b()", ""):gsub("%u%l+ M[ey] %u%l+", "")
		for _, word in ipairs(words or PERSON_WORDS) do
			local found = prose:match("%f[%w']" .. word .. "%f[^%w%-]")
			if found then return found end
		end
		if prose:find("%f[%w]I[ ']%a") then return "I" end
	end, "%s line %d: %q is a person word; write the rule in the imperative, naming the player, module or game")
end

-- No other addon is cited as a source, model or comparison: an unreleased suite's sources read as copying
-- (docs/decisions/0086). The list holds citing phrases only, since a list of names would itself name them.
-- Docs and comments only; a library's own files, licenses and game strings are exempt.
local SOURCE_PHRASES = { "as another addon", "as other addons", "like another addon", "like other addons",
	"another addon's pattern", "other addons' pattern", "another addon shape", "another addon-style", "another addon style",
	"wording of another addon", "another addon `", "(another addon", "established addon",
	"pattern addons use" }
local SOURCE_EXEMPT = { "^Libs/", "/Libs/", "LICENSE", "THIRD%-PARTY%-NOTICES%.md$", "tests/globalstrings%.lua$" }
local SOURCE_MESSAGE = "; cite Blizzard's file, game data or our own test"
local function Exempt(path)
	for _, pattern in ipairs(SOURCE_EXEMPT) do
		if path:find(pattern) then return true end
	end
end

-- SHA-256 on plain Lua 5.1 numbers (FIPS 180-4), for the name list below; the client's Lua has no bit library.
local AND = {}
local function Band(a, b)
	if not AND[0] then
		for x = 0, 255 do
			AND[x] = {}
			for y = 0, 255 do
				local value, bit = 0, 1
				for _ = 1, 8 do
					if x % (bit * 2) >= bit and y % (bit * 2) >= bit then value = value + bit end
					bit = bit * 2
				end
				AND[x][y] = value
			end
		end
	end
	-- A byte at a time, written out: this is most of a run's work.
	local a0, b0 = a % 256, b % 256
	a, b = (a - a0) / 256, (b - b0) / 256
	local a1, b1 = a % 256, b % 256
	a, b = (a - a1) / 256, (b - b1) / 256
	local a2, b2 = a % 256, b % 256
	return AND[a0][b0] + AND[a1][b1] * 256 + AND[a2][b2] * 65536 + AND[(a - a2) / 256][(b - b2) / 256] * 16777216
end
local function Bxor(a, b) return a + b - 2 * Band(a, b) end
local function Rotate(x, n) return math.floor(x / 2 ^ n) + (x % 2 ^ n) * 2 ^ (32 - n) end
local ROUND = {}
do
	-- The round constants are the cube roots of the first 64 primes; the start values, the square roots of the first 8.
	local primes, candidate = {}, 2
	while #primes < 64 do
		local prime = true
		for _, p in ipairs(primes) do
			if candidate % p == 0 then prime = false break end
		end
		if prime then primes[#primes + 1] = candidate end
		candidate = candidate + 1
	end
	for index, prime in ipairs(primes) do
		local root = prime ^ (1 / 3)
		ROUND[index] = math.floor((root - math.floor(root)) * 2 ^ 32)
		if index <= 8 then
			root = prime ^ (1 / 2)
			ROUND[-index] = math.floor((root - math.floor(root)) * 2 ^ 32)
		end
	end
end
local function SHA256(text)
	local length = #text
	text = text .. "\128" .. ("\0"):rep((55 - length) % 64) .. ("\0"):rep(4)
		.. string.char(math.floor(length * 8 / 2 ^ 24) % 256, math.floor(length * 8 / 2 ^ 16) % 256, math.floor(length * 8 / 256) % 256, length * 8 % 256)
	local h = { ROUND[-1], ROUND[-2], ROUND[-3], ROUND[-4], ROUND[-5], ROUND[-6], ROUND[-7], ROUND[-8] }
	for block = 1, #text, 64 do
		local w = {}
		for index = 1, 16 do
			local a, b, c, d = text:byte(block + index * 4 - 4, block + index * 4 - 1)
			w[index] = ((a * 256 + b) * 256 + c) * 256 + d
		end
		for index = 17, 64 do
			local x, y = w[index - 15], w[index - 2]
			local s0 = Bxor(Bxor(Rotate(x, 7), Rotate(x, 18)), math.floor(x / 8))
			local s1 = Bxor(Bxor(Rotate(y, 17), Rotate(y, 19)), math.floor(y / 1024))
			w[index] = (w[index - 16] + s0 + w[index - 7] + s1) % 2 ^ 32
		end
		local a, b, c, d, e, f, g, hh = unpack(h)
		for index = 1, 64 do
			local s1 = Bxor(Bxor(Rotate(e, 6), Rotate(e, 11)), Rotate(e, 25))
			local choose = Bxor(Band(e, f), Band(2 ^ 32 - 1 - e, g))
			local first = (hh + s1 + choose + ROUND[index] + w[index]) % 2 ^ 32
			local s0 = Bxor(Bxor(Rotate(a, 2), Rotate(a, 13)), Rotate(a, 22))
			local majority = Bxor(Bxor(Band(a, b), Band(a, c)), Band(b, c))
			hh, g, f, e, d, c, b, a = g, f, e, (d + first) % 2 ^ 32, c, b, a, (first + s0 + majority) % 2 ^ 32
		end
		for index, value in ipairs({ a, b, c, d, e, f, g, hh }) do h[index] = (h[index] + value) % 2 ^ 32 end
	end
	return ("%08x%08x%08x%08x%08x%08x%08x%08x"):format(unpack(h))
end

-- Other addons' names, each as the SHA-256 of the lowercase name with its words joined by one space, so this file
-- names none (docs/decisions/0086). The hashes keep the names out of reading and search; they are not secret.
local NAME_HASHES = {}
for hash in ([[
	049d97909268f7e2791242a35234e8ac978c789ffbc7dcf4505557e6a6e68ac5 06f31ec2dd41c2dfbbf22cd72d19883a288f222c9970e47e4b2a73b057af1e34
	09ee19809ff5b78cc300bbf71c98ca36e48b50750aa25e72b925b6f51ee257eb 1115d079a6dde13be951092ccca1b0cd6cd17bd9435312dbfe44e317154cff49
	204cfa3e56b8a4eb85ef47cbc25cd1a08be320f42d32f496f2c7a616b17ece46 233d9819a36132394a53cbf7341d202e9031eaadc86f33555b74f1fafbe057d2
	27d5b0f312c6bd61d1f4c0da64e27e93e8c9c88856d1796063d188a45563f0aa 2985f231cb9628e11537923f478f945702fd87c8dab6b08bf944a764040ef683
	2a2a3143b07d2833b4c83724ef3d9bfcd6b28269b5ceeb7e84291ce4fbeacf46 2ef56b7bda45db9bfdbb1b12b5316ec584bc6bd1852be7bcfe11344a08c75760
	361e66486b092363bd7e938605a03ad4c78b4942a1754fdfeb27463826e51feb 3cd5681435850a486636e990b1ee055cab044e9ec44efad933e6748882270a8f
	5134273daa5917e79d0b83b85c08419adf83ef549d0dde74b7229ef7d0674b3b 5711b87131f6d33b17d09e56a87ee01455347e5663986e2f806880945e5e7bef
	57b1a687a006f1ebc7596f9209216fde970904952bed289547c2eaef91ec47b6 63dd78e5fe326e058bd03fceb8a8c32f4cfdc44a274a78a2bf543157d921709a
	71b11255f77aa2252ed4c082e63835408db471c65f76767edfb45a1ee36a13da 7831b655a06632832168f81c3106864d203abd6bb358a6dfd7a3491c0ff4b252
	7b820097d038d763d73baaaee657075378ee77d6e04514f113a877d811888084 7f76ae074cd7048d5b09be15cb67b289099924469b69a2419f6baecc19741f75
	815ab6b955cb8e2a6d3be682aa381fe41854390f7d964908e384187dce22dd26 852fd12a233f1cfb7e4dfa4d0e97eb182d1da3f19ec9fb8e96538444c0596e3e
	87f0367f59299d08b54be800a702cd5f7c04af735d084a207561e530c7d48b02 87fc761c97b883d787e1eb9b58983b26c3e23992f3fd130e9d6ac492842f95fa
	883f4e60b533b8f78ee746de6c52a8a2b97bbc6a3896554c8633ddf0db2354c6 91b9524da43ebb23a31f82c2da0874827594544b1394a399419ae86f9a80b0f7
	9f59a2fda44c86d95b540cbf700da5097fa652a98cddcbb20ea2df09f5c82be5 a16ff270fe6c62b3d77f297649c504821a422ecdb8579a812d1f3bb954941f03
	a39ce47df9cd732004d09d9bec2c64b40bb545979aa9751770bbfae873bdce24 a75c0838e8467bc03dcdc6f75c12de9c1f825ffc14c859404e1b13fcf5f27b98
	a81da606ebdac8b2a8dafbf3ebba5938e84841a42285204ecef879f1effa1790 ad2ae59ee4bc7a7a5fcbf88c9b271f75d173298595ad3e386d9318aee85ac4b9
	ade81d9f26fbbdcdae48d8ffa5910f262c89249de272109054641f4ab2cb5547 b021433442a145e1208652e6cb5ddd5a97dd8007b6bf885796a787d9418f4798
	b31bce4721f8db6cac88922f6a339b83e90bfc82f89e0e7503bf70ff7ba6b26c b45abfc4e72ad2e71db0acafba9e67d8a8565dcac2c39471d14cff1950b87a7f
	b758a31c17f7aef3ae9a92a51b53337f796ea11d1b7897e729390d39ff8a2111 c2cb46f8b213d3a1ec17b82b0cecf7f20981b64b1d20400092d5c53754d2cd8a
	c753ef152b5485215d504a7958da9a23cf2f45b6e0c3a2fb8fc77cddc38b1e65 d17486c31fed1b6f07318a671cc4e1f7054e22e8cce0a58e8b576e2ca0c8de83
	d4e519d4a15f96be63cafecc25220c4cd46325ce49be42c85bfa1f3ddbf4bc11 d8bb80e1864cc166c6a7dd2306eda3d71cad874d55d0c82b19c4ce4a252db6d4
	db954643ef2cb8a12c8f5ef1dedcc0a15974be533deda2256f8f567a3e5fdd1d ddb926370d2abc09faa9446108d591008cd0faabba81038c550b89f49396813e
	e6d4b03eed903b1dc2330527606783f463f06fd581dcc02df2fa4e84b5c04e90 e942cbbcdfc6aa5333838c54a0b786553016498c469aabef406c288460f48fdb
	eb291818bbbed4240ebd1f340a2144fcc05b5eea75df123bdb3982a1600faffe eb752349c9f1bd0beccff462ea21a5a0db86a25046994afff026fd10ec45cd55
	ee46c2202b0052a1464e4f8afa104f8ecb52baebb05a86f3379748aad3386d53 f02b372d7499fe41a706a2dda0b5e6bdac04e8f575628d26dff7d8827615dfdd
	fbca8ddfbb47024e4a7638aa5ba0945798787e8314c6ae5c6c048797dd21ccc0 ff92c77e1960727fabc99371621b70a923706d83f002ade254a256e0cb861466
]]):gmatch("%x+") do NAME_HASHES[hash] = true end
-- Each name's length and byte sum: only a word or phrase that matches one is hashed, which keeps a run fast.
local NAME_KEYS = {}
for _, key in ipairs({
	3056, 4188, 5021, 5025, 5047, 6118, 6127, 6140, 6170, 7006, 7008, 7015, 7224, 7234, 7246, 8099,
	8106, 9190, 9202, 9211, 9212, 9214, 9217, 9233, 10010, 10032, 10039, 10047, 10054, 10055, 10070, 10092,
	11067, 11104, 11189, 12024, 13057, 13112, 13123, 13133, 14005, 14096, 14167, 14171, 14172, 14193, 15031, 15116,
	16059, 17157, 18072, 19068,
}) do NAME_KEYS[key] = true end
local NAME_WORDS = 3 -- the longest name, in words
local tried = {}
local function IsName(phrase)
	if tried[phrase] == nil then
		local sum = 0
		for index = 1, #phrase do sum = sum + phrase:byte(index) end
		tried[phrase] = NAME_KEYS[#phrase * 1000 + sum % 251] == true and NAME_HASHES[SHA256(phrase)] == true
	end
	return tried[phrase]
end
-- Whole lines, code included: a name is banned everywhere. Words are runs of letters and digits; a phrase joins up to
-- three that only spaces or hyphens part.
local function NameProblems(path, text)
	if Exempt(path) then return {} end
	return LineProblems(path, text, function(line)
		line = line:gsub("BigWigs packager", "")
		local found
		-- Code joins a name's words with capitals or underscores, so the line is also read with those parted.
		for _, form in ipairs({ line, (line:gsub("(%l)(%u)", "%1 %2"):gsub("_", " ")) }) do
			local words = {}
			for start, word, stop in form:gmatch("()(%w+)()") do
				words[#words + 1] = { word:lower(), start, stop }
			end
			for first = 1, #words do
				local phrase = words[first][1]
				for last = first, math.min(first + NAME_WORDS - 1, #words) do
					if last > first then
						if not form:sub(words[last - 1][3], words[last][2] - 1):find("^[ %-]+$") then break end
						phrase = phrase .. " " .. words[last][1]
					end
					if IsName(phrase) then found = phrase end
				end
			end
		end
		return found
	end, "%s line %d: %q is another addon's name" .. SOURCE_MESSAGE)
end
local function SourceProblems(path, text)
	if Exempt(path) then return {} end
	return LineProblems(path, text, function(line)
		local prose = Prose(path, line)
		prose = prose and prose:gsub("BigWigs packager", "") -- the build tool, named in the release docs
		for _, phrase in ipairs(prose and SOURCE_PHRASES or {}) do
			if prose:lower():find(phrase, 1, true) then return phrase end
		end
	end, "%s line %d: %q cites another addon as a source" .. SOURCE_MESSAGE)
end

-- Calls the client lacks (docs/rules.md, "Conformance"). A call is read from the compiler's listing (tests/listing.lua)
-- only when its function's origin is certain. A call to a global, or to a field of a global C_ table read with a constant
-- key (C_Item.GetItemCount), passes when tests/clientapi.lua lists it, a file of the addon or its libraries sets it, Lua's
-- own library has it, or the same file tests that exact name's value anywhere (`if C_X.Y then`, `C_X.Y and C_X.Y()`,
-- `X ~= nil`), which is how code guards a call some clients lack. Anything else is declared in .luacheckrc on its own line, `-- undocumented: <name>, <reason>`:
-- the client has natives its docs and Blizzard's own code never name, and only the game shows one.
local compiled = dofile((arg[0]:match("^(.*)/[^/]*$") or ".") .. "/listing.lua")
-- checked: the files whose calls are read; others: files whose globals count as the addon's own (its libraries). Both are
-- paths under root.
local function ClientProblems(api, root, checked, others, luacheckrc, deprecated)
	local luac = compiled.Compiler(arg[-1])
	local own, found, problems = {}, {}, {}
	for _, path in ipairs(checked) do
		found[path] = compiled.Read(luac, root .. "/" .. path)
		for name in pairs(found[path].sets) do own[name] = true end
	end
	for _, path in ipairs(others) do
		for name in pairs(compiled.Read(luac, root .. "/" .. path).sets) do own[name] = true end
	end
	local declared, needed = {}, {}
	for line in ((luacheckrc or "") .. "\n"):gmatch("(.-)\n") do
		local name, reason = line:match("^%s*%-%-%s*undocumented:%s*([%w_.]+)[,%s]*(.-)%s*$")
		if name and reason == "" then problems[#problems + 1] = ".luacheckrc declares " .. name .. " without a reason" end
		if name then declared[name] = true end
	end
	local function Known(name)
		if api.documented[name] or api.used[name] or own[name] or LUA_NAMES[name] or deprecated[name] then return true end
		if declared[name] then needed[name] = true return true end
	end
	for _, path in ipairs(checked) do
		for _, call in ipairs(found[path].calls) do
			local shaped = call.name:find("^[%a_][%w_]*$") or call.name:find("^C_[%w_]+%.")
			if shaped and not found[path].tests[call.name] and not Known(call.name) then
				problems[#problems + 1] = ("%s:%d calls %s"):format(path, call.line, call.name)
			end
		end
	end
	for name in pairs(declared) do
		if not needed[name] then problems[#problems + 1] = ".luacheckrc declares " .. name .. ", which no call needs" end
	end
	table.sort(problems)
	return problems
end

-- Style rules, as rules.md words them ("Plain text", "Options"): WoW-style plain language, simple
-- sentences, no colons in settings text, and short notes.
local SMALL_WORDS = { a = true, an = true, ["and"] = true, as = true, at = true, by = true, ["for"] = true, from = true,
	["in"] = true, of = true, on = true, ["or"] = true, the = true, to = true }
local NOT_GAME_WORDS = { "addon", "addons", "data", "database", "community", "server", "upload", "sync",
	"author", "export", "record", "recorded", "records" }
local DESCRIPTION_LIMIT = 78 -- 9 in 10 of Blizzard's own chat help lines fit (HELP_TEXT_LINE and its kin, 1.60.1.71542)
local NOTE_LIMIT = 120 -- a note is a line or two under its row
local SENTENCE_WORDS = 16 -- a simple sentence
local TOOLTIP_WORDS = 20 -- 94 in 100 of the tooltips on Blizzard's options pages fit (1.60.1.71542)

local RULES = {}
function RULES.titleCase(text)
	-- A game slash command (an EMOTEnn_CMD1 string such as "/thank") is the game's own text, lowercase by design.
	if text:find("^/[%l%d_]+$") then return end
	local first = true
	-- A hyphenated name is one word, so a gnomish "-o-" name (Alarm-o-Bot, the game's own) passes on its first letter.
	for word in text:gmatch("[%a'%-]+") do
		if not (word:find("^%u") or (not first and SMALL_WORDS[word])) then return "is not in Title Case" end
		first = false
	end
end
-- Where one sentence ends and the next begins: an end mark, a space and the next one's first character.
local SENTENCE_BREAK = "[.?!][\")]*%s+[%u%d(%%\"]"
function RULES.oneSentence(text)
	if text:find(SENTENCE_BREAK) then return "is more than one sentence" end
end
function RULES.gameTerms(text)
	local lower = text:lower()
	for _, word in ipairs(NOT_GAME_WORDS) do
		if lower:find("%f[%a]" .. word .. "%f[%A]") then return ("says %q, not a game term"):format(word) end
	end
end
local function Plain(limit)
	return function(text)
		if text:find("[:;]") then return "uses a colon or semicolon" end
		for sentence in text:gmatch("[^%.!?]+") do
			local words = select(2, sentence:gsub("%S+", ""))
			if words > limit then return ("has a sentence of %d words"):format(words) end
		end
	end
end
RULES.plain, RULES.plainTooltip = Plain(SENTENCE_WORDS), Plain(TOOLTIP_WORDS)
-- A choice's description in the shape every module's source choices share, so they read alike across modules. The Self
-- Found verb may be the one the module's finds really come from ("chests you open yourself").
local CHOICE_SHAPES = { "^Only track .+ you %l+ yourself%.$", "^Track .+ you, your party, your guild and your friends find%.$" }
function RULES.choice(text)
	for _, shape in ipairs(CHOICE_SHAPES) do
		if text:find(shape) then return end
	end
	return "is not in the source choices' sentence shape"
end
function RULES.note(text)
	if #text > NOTE_LIMIT then return ("is %d characters, over %d"):format(#text, NOTE_LIMIT) end
end
function RULES.description(text)
	if #text > DESCRIPTION_LIMIT then return ("is %d characters, over %d"):format(#text, DESCRIPTION_LIMIT) end
	if text:find("[<%[]") then return "puts arguments in the description, not in usage" end
	if text:find("%.$") then return "ends in a period, which the kit adds to the button's tooltip" end
end

-- The problems the named rules find in one text, joined, or nil.
local function TextProblems(text, rules)
	local problems = {}
	for _, rule in ipairs(rules) do
		local found = RULES[rule](text)
		if found then problems[#problems + 1] = found end
	end
	return #problems > 0 and table.concat(problems, "; ") or nil
end

-- A command's player text: chat help shows its usage, description and note, its options row its label, button and
-- description. A troubleshooting entry is the working build's and is held to the description rule alone.
local COMMAND_TEXT = {
	{ "description", { "description", "gameTerms", "plain" } },
	{ "note", { "gameTerms", "plain", "note" } },
	{ "label", { "titleCase", "gameTerms" } },
	{ "button", { "titleCase", "gameTerms" } },
	{ "usage", { "gameTerms" } },
}
local TROUBLESHOOTING_TEXT = { { "description", { "description" } } }
-- The fields of one command entry to check, each with its rules.
local function CommandText(entry)
	return entry.troubleshooting and TROUBLESHOOTING_TEXT or COMMAND_TEXT
end

local CLIENT_CHECK = "every call the listing resolves is to a function the client has (tests/clientapi.lua)"
local CLIENT_FIX = "; check the name, or declare a native seen in game in .luacheckrc: `-- undocumented: <name>, <reason>`"

if arg[1] == "--voice" then
	local problems = {}
	for i = 2, #arg do
		local text = assert(io.open(arg[i])):read("*a")
		for _, list in ipairs({ VoiceProblems(arg[i], text), PersonProblems(arg[i], text), SourceProblems(arg[i], text), NameProblems(arg[i], text) }) do
			for _, problem in ipairs(list) do problems[#problems + 1] = problem end
		end
	end
	for _, problem in ipairs(problems) do print("FAIL " .. problem) end
	print(#problems == 0 and "VOICE PASS" or (#problems .. " VOICE PROBLEMS"))
	os.exit(#problems == 0 and 0 or 1)
end

-- lua conformance.lua --client <file.lua>... [--libraries <file.lua>...]: the client check alone, with this folder's
-- clientapi.lua and deprecated.lua and the current folder's .luacheckrc (the kit's own checks use it).
if arg[1] == "--client" then
	local here = arg[0]:match("^(.*)/[^/]*$") or "."
	local paths, libraries = {}, {}
	local into = paths
	for index = 2, #arg do
		if arg[index] == "--libraries" then into = libraries else into[#into + 1] = arg[index] end
	end
	assert(paths[1], "usage: lua conformance.lua --client <file.lua>... [--libraries <file.lua>...]")
	local lint = io.open(".luacheckrc")
	local problems = ClientProblems(dofile(here .. "/clientapi.lua"), ".", paths, libraries, lint and lint:read("*a"),
		dofile(here .. "/deprecated.lua"))
	for _, problem in ipairs(problems) do print("FAIL " .. problem) end
	print(#problems == 0 and "CLIENT PASS" or (#problems .. " CLIENT PROBLEMS"))
	os.exit(#problems == 0 and 0 or 1)
end

if arg[1] == "--comments" then
	local count = 0
	for index = 2, #arg do
		for _, problem in ipairs(CommentProblems(assert(io.open(arg[index])):read("*a"))) do
			print("FAIL " .. arg[index] .. ": " .. problem)
			count = count + 1
		end
	end
	assert(arg[2], "usage: lua conformance.lua --comments <file.lua>...")
	print(count == 0 and "COMMENTS PASS" or (count .. " COMMENT PROBLEMS"))
	os.exit(count == 0 and 0 or 1)
end

-- A player page's list lines are fragments: a Features or Settings bullet in the README and every CHANGELOG bullet end
-- with no period, and a Settings bullet names its option in bold with no colon after it (rules.md, "README", "Changelog").
local function ListProblems(text, changelog)
	local problems, section, fenced = {}, nil, false
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		line = line:gsub("\r$", "")
		if line:find("^%s*```") then fenced = not fenced end
		section = not fenced and line:match("^## (.+)$") or section
		local bullet = not fenced and line:match("^%s*[-*] (.*)$")
		if bullet and (changelog or section == "Features" or section == "Settings") then
			if bullet:find("%.%s*$") then problems[#problems + 1] = "ends with a period: " .. bullet end
			if bullet:find("^%*%*[^*]+%*%*:") then problems[#problems + 1] = "a colon after the option: " .. bullet end
		end
	end
	return problems
end

-- lua conformance.lua --lists <README.md> <CHANGELOG.md>: the list rules alone (the kit's specs use it).
if arg[1] == "--lists" then
	local count = 0
	for index, changelog in ipairs({ false, true }) do
		local file = arg[index + 1] and io.open(arg[index + 1])
		if file then
			for _, problem in ipairs(ListProblems(file:read("*a"), changelog)) do
				print(("FAIL %s %s"):format(arg[index + 1], problem))
				count = count + 1
			end
			file:close()
		end
	end
	print(count == 0 and "LISTS PASS" or (count .. " LIST PROBLEMS"))
	os.exit(count == 0 and 0 or 1)
end

-- lua conformance.lua --commands <file.lua>: the command text rules alone, on the entries the file returns (the kit's
-- specs use it).
if arg[1] == "--commands" then
	local count = 0
	for _, entry in ipairs(dofile(assert(arg[2], "usage: lua conformance.lua --commands <file.lua>"))) do
		for _, field in ipairs(CommandText(entry)) do
			local text = entry[field[1]]
			local problems = type(text) == "string" and TextProblems(text, field[2])
			if problems then
				print(("FAIL command %s %s %q: %s"):format(tostring(entry.action), field[1], text, problems))
				count = count + 1
			end
		end
	end
	print(count == 0 and "COMMANDS PASS" or (count .. " COMMAND PROBLEMS"))
	os.exit(count == 0 and 0 or 1)
end

local addonDir = assert(arg[1], "usage: lua conformance.lua <addon folder>")
local kitDir = addonDir .. "/Libs/JigBoltgripToolkit"

local failures = 0
local function check(name, ok, detail)
	print((ok and "PASS " or "FAIL ") .. name .. (not ok and detail and (": " .. detail) or ""))
	if not ok then failures = failures + 1 end
end

local function Read(path)
	local file = io.open(path)
	if not file then return nil end
	local text = file:read("*a")
	file:close()
	return text
end

-- JBT_BUILD=beta or release: the addon as the packager ships that tag, its version the tag's and the TOC's debug block gone.
local BUILD = os.getenv("JBT_BUILD")
assert(BUILD == nil or BUILD == "beta" or BUILD == "release", "JBT_BUILD is beta or release")
-- The addon's source, its docs and the embedded kit are the same files whichever class or build a run stands for, so the plain
-- run alone scans them (module-check.sh runs it first).
local PLAIN = not BUILD and not os.getenv("JBT_CLASS")

-- The addon's own files, in load order, from its TOC (the library and other embedded libraries excluded). debugFiles are
-- those between "#@debug@" and "#@end-debug@", a working build's only: every build's checks read them, and only it loads them.
local tocPath = assert(io.popen('ls "' .. addonDir .. '"/*.toc')):read("*l")
local addonName = tocPath:match("([^/]+)%.toc$")
local files, libraries, debugFiles, tocMarkers, inDebug = {}, {}, {}, {}, false
for line in assert(Read(tocPath), "no TOC"):gmatch("[^\r\n]+") do
	local marker = line:match("^#@([%a%-]+)@%s*$")
	if marker then
		if marker ~= (inDebug and "end-debug" or "debug") then tocMarkers[#tocMarkers + 1] = marker end
		inDebug = marker == "debug"
	end
	local file = line:gsub("\\", "/"):match("^%s*([^#%s][^%s]*)%s*$")
	if file then
		debugFiles[file] = inDebug or nil
		table.insert(file:find("^Libs/") and libraries or files, file)
	end
end
if inDebug then tocMarkers[#tocMarkers + 1] = "an open debug block" end
check("the TOC's debug blocks are closed, in pairs", #tocMarkers == 0, table.concat(tocMarkers, ", "))
check("Troubleshooting.lua is in the TOC's debug block, so no player's build loads it",
	Read(addonDir .. "/Troubleshooting.lua") == nil or debugFiles["Troubleshooting.lua"] == true,
	"list it between #@debug@ and #@end-debug@")

-- 1. What the addon's own files may not do: the kit owns chat, options rows and the working-build setup, and no Lua file
-- holds a packager marker, which would cut code out of the build players get after every check ran.
local FORBIDDEN = {
	{ "DEFAULT_CHAT_FRAME", "chat goes through the kit (Say, Print)" },
	{ "%f[%w_]print%s*%(", "chat goes through the kit (Say, Print)" },
	{ "Settings%.Create", "options rows are built by the kit (BuildOptions)" },
	{ "CreateSettingsListSectionHeaderInitializer", "options headings are built by the kit (BuildOptions)" },
	{ "SetCVar%(%s*\"scriptErrors\"", "working builds start with the kit's EnableWorkingBuild" },
}
-- Addon code that adds to Blizzard's lists, menus or panels is tainted, and the Gamepad UI then refuses
-- to navigate them (docs/rules.md, "Gamepad UI"). Only the kit builds options, from Blizzard's own rows.
for _, name in ipairs({ "Settings%.CreateDropdown", "Settings%.CreateElementInitializer", "Menu%.ModifyMenu",
	"MenuUtil%.CreateContextMenu", "SetupMenu", "ShowUIPanel", "HideUIPanel", "OpenWorldMap", "ToggleWorldMap",
	"Settings%.OpenToCategory" }) do
	table.insert(FORBIDDEN, { "%f[%w_]" .. name .. "%f[^%w_]", "taints the Gamepad UI (docs/rules.md, \"Gamepad UI\")" })
end
-- Script text in a macro runs tainted even from a secure button (decision 0068): a macro names a Blizzard slash command.
for _, command in ipairs({ "run", "script", "dump" }) do
	table.insert(FORBIDDEN, { "[\"']/" .. command .. "%f[%A]",
		"a script line in a macro runs tainted; name a Blizzard slash command (docs/game.md, clean paths)" })
end
-- No tutorial tips: a pad never shows them, so first-use guidance is a once-only chat line (lib:SayOnce) on every device
-- (decision 0074). HelpTip:Show also writes onto Blizzard's shared pool and taints the action bar in combat.
table.insert(FORBIDDEN, { "%f[%w_]HelpTip", "a tutorial tip; first-use guidance is a once-only chat line (docs/rules.md, \"Voice\")" })
-- A popup shown from addon code activates the Gamepad UI's popup bindings tainted (StaticPopupGamepad.lua, through
-- InputBindingManager), the path that blocks the gamepad interact target. Tell the player in chat instead.
table.insert(FORBIDDEN, { "%f[%w_]StaticPopup_Show%f[^%w_]", "activates the Gamepad UI's popup bindings tainted (docs/rules.md, \"Gamepad UI\")" })
-- The rest of docs/options.md, "Banned controls": each is measured on the Steam Deck or has no module that needs it.
for _, name in ipairs({ "AddShownPredicate", "Settings%.RegisterInitializer", "Settings%.RegisterCanvasLayoutCategory",
	"Settings%.RegisterCanvasLayoutSubcategory", "CreateSettingsCheckboxSliderInitializer",
	"CreateSettingsCheckboxDropdownInitializer", "CreateSettingsExpandableSectionInitializer",
	"CreateSettingsButtonInitializer", "CreateKeybindingEntryInitializer", "SetParentInitializer" }) do
	table.insert(FORBIDDEN, { "%f[%w_]" .. name .. "%f[^%w_]", "a banned control (docs/options.md, \"Banned controls\")" })
end
-- A call to a function only Blizzard's deprecated addons define is nil on a player's client (tests/deprecated.lua).
for name in pairs(assert(dofile(kitDir .. "/tests/deprecated.lua"), "no deprecated list")) do
	table.insert(FORBIDDEN, { "%f[%w_.]" .. name:gsub("%.", "%%.") .. "%f[^%w_]%s*%(",
		"a call to a deprecated shim the client does not load by default (tests/deprecated.lua)" })
end
-- Library names and the addon's own name are written once: Core.lua looks the libraries up and keeps
-- them on the namespace, and the locale files take the addon's name from the TOC.
table.insert(FORBIDDEN, { "[GN][ew][tw]Locale%(%s*\"", "a locale table is named by the addon's name from the TOC, not a string" })

-- Player text goes through the addon's locale table, so it can be translated; a working build's own file writes in place.
local LITERAL_TEXT = {}
for _, field in ipairs({ "label", "tooltip", "note", "description", "heading", "text" }) do
	table.insert(LITERAL_TEXT, "%f[%w_]" .. field .. "%s*=%s*[\"']%a")
end
-- A voiced line's words may start with a quoted setting's name, so any first character counts.
for _, field in ipairs({ "noise", "report", "notice" }) do
	table.insert(LITERAL_TEXT, "%f[%w_]" .. field .. "%s*=%s*\"[^\"]")
	table.insert(LITERAL_TEXT, "%f[%w_]" .. field .. "%s*=%s*'[^']")
end
for _, file in ipairs(PLAIN and files or {}) do
	if file:find("%.xml$") then
		check(file .. ": no XML of the addon's own", false, "build frames in Lua on Blizzard's templates")
	else
		local text = Read(addonDir .. "/" .. file) or ""
		local problems, number = {}, 0
		for line in (text .. "\n"):gmatch("(.-)\n") do
			number = number + 1
			local code = line:gsub("%-%-.*$", "")
			for _, rule in ipairs(FORBIDDEN) do
				if code:find(rule[1]) then
					problems[#problems + 1] = ("line %d: %s"):format(number, rule[2])
				end
			end
			for _, pattern in ipairs(debugFiles[file] and {} or LITERAL_TEXT) do
				if code:find(pattern) then
					problems[#problems + 1] = ("line %d: player text is written in place, not looked up in the locale table"):format(number)
					break
				end
			end
			if line:find("%-%-@[%a%-]+@") then
				problems[#problems + 1] = ("line %d: a packager marker; gate the code on module.log.WORKING, or put it in Troubleshooting.lua"):format(number)
			end
		end
		check(file .. ": uses the kit for chat, options and working builds", #problems == 0, table.concat(problems, "; "))
		local comments = CommentProblems(text)
		check(file .. ": comments carry no history", #comments == 0, table.concat(comments, "; "))
	end
end
-- The kit's files: the core, which exists once per game session, the work file each addon loads into its own namespace, and
-- sharing, which only a module that shares loads after it.
local KIT_FILES = { "JigBoltgripToolkit.lua", "Work.lua", "Share.lua" }

-- A file-level constant read above its own `local NAME =` line reads the global of that name instead: nil, and the
-- lint cannot see it because reading globals is allowed (113). Found in the kit, 2026-11-27 (MEMORY_SETTLE_SECONDS).
local function ConstantOrder(text)
	local declared, problems, number = {}, {}, 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		number = number + 1
		local name = line:match("^local%s+([%u][%u%d_]+)%s*=")
		if name and not declared[name] then declared[name] = number end
	end
	number = 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		number = number + 1
		local code = line:gsub("%-%-.*$", ""):gsub('"[^"]*"', '""')
		for name, at in pairs(declared) do
			if number < at and code:find("%f[%w_]" .. name .. "%f[^%w_]") then
				problems[#problems + 1] = ("line %d reads %s, declared at line %d"):format(number, name, at)
				declared[name] = nil
			end
		end
	end
	return problems
end
-- One line per Lua file of the addon for a rule that reads the file's text and returns its problems.
local function EachFile(what, rule)
	for _, file in ipairs(PLAIN and files or {}) do
		if file:find("%.lua$") then
			local problems = rule(Read(addonDir .. "/" .. file) or "")
			check(file .. ": " .. what, #problems == 0, table.concat(problems, "; "))
		end
	end
end
EachFile("constants are declared before they are read", ConstantOrder)
for _, file in ipairs(PLAIN and KIT_FILES or {}) do
	local problems = ConstantOrder(Read(kitDir .. "/" .. file) or "")
	check(file .. ": constants are declared before they are read", #problems == 0, table.concat(problems, "; "))
end

-- Every log line is built by the kit (docs/rules.md, "Working build"): log.release, log.beta, log.working or LogLine names
-- its event as a literal of one to three lowercase words, then passes its facts as pairs, each a string-literal key the
-- logger's own pattern accepts and exactly one value, so the logger never meets a key it refuses. Limits: a call as the last
-- value may expand to several, so it fails unless parenthesized; a call or `...` as the last argument where a key belongs
-- (`unpack(list)`, `:Place(module)`, a helper returning pairs) is a list of pairs this cannot read, and only the logger
-- checks it when it runs. Debug takes a finished string, so its keys are not read.
local LOG_LEVELS = { release = true, beta = true, working = true }

-- The logger's own key rule, read from its source so the two never differ.
local KEY_PATTERN = (Read(kitDir .. "/JigBoltgripToolkit.lua") or ""):match("function lib%.LogLine.-key:match%(\"([^\"]+)\"%)")
check("the logger's key rule is readable", KEY_PATTERN ~= nil, "lib.LogLine in JigBoltgripToolkit.lua no longer checks `key:match(\"...\")`")

-- The text with comments blanked and each string's inside made inert, same length; \2 and \3 stand on a string's ends so a
-- lone literal can be told from `"a" .. "b"`.
local function Masked(text)
	local out, index, size = {}, 1, #text
	local function put(piece) out[#out + 1] = piece end
	local function blank(piece) put((piece:gsub("[^\n]", " "))) end
	while index <= size do
		local char = text:sub(index, index)
		local long = text:match("^%[(=*)%[", index)
		if char == "-" and text:sub(index + 1, index + 1) == "-" then
			local open = text:match("^%-%-%[(=*)%[", index)
			local stop = open and select(2, text:find("]" .. open .. "]", index, true)) or (text:find("\n", index, true) or size + 1) - 1
			blank(text:sub(index, stop))
			index = stop + 1
		elseif char == '"' or char == "'" then
			local stop = index + 1
			while stop <= size and text:sub(stop, stop) ~= char do stop = stop + (text:sub(stop, stop) == "\\" and 2 or 1) end
			put("\2" .. text:sub(index + 1, stop - 1):gsub("[^\n]", "_") .. "\3")
			index = stop + 1
		elseif long then
			local stop = select(2, text:find("]" .. long .. "]", index, true)) or size
			put("\2" .. text:sub(index + 1, stop - 1):gsub("[^\n]", "_") .. "\3")
			index = stop + 1
		else
			put(char)
			index = index + 1
		end
	end
	return table.concat(out)
end

-- The call's arguments as { from, to } offsets, split at top-level commas, and where its closing parenthesis is.
local function ArgumentSpans(masked, open)
	local spans, depth, from = {}, 0, open + 1
	for index = open + 1, #masked do
		local char = masked:sub(index, index)
		if char == "(" or char == "{" or char == "[" then
			depth = depth + 1
		elseif char == ")" or char == "}" or char == "]" then
			if depth == 0 then
				spans[#spans + 1] = { from, index - 1 }
				return spans
			end
			depth = depth - 1
		elseif char == "," and depth == 0 then
			spans[#spans + 1] = { from, index - 1 }
			from = index + 1
		end
	end
	return spans
end

-- A bare call, or `...`, in the last position: Lua expands it to every value it returns.
local function MayExpand(argument)
	local shape = argument:gsub("%b()", "()"):gsub("%b[]", "[]"):gsub("%b{}", "{}")
	shape = shape:match("^%s*(.-)%s*$")
	return shape == "..." or (shape ~= "()" and shape:find("^[%w_%.:%(%)%[%]{}\2\3]+$") ~= nil and shape:find("%(%)$") ~= nil)
end

local function LogCallProblems(text)
	local problems, masked = {}, Masked(text)
	for call, level in masked:gmatch("%f[%w_]log:((%l+))%s*%(") do
		if LOG_LEVELS[level] then problems[#problems + 1] = ("log:%s is written log.%s, with a dot"):format(call, level) end
	end
	for position, method in masked:gmatch("()[:.](%a+)%s*%(") do
		local skip = (method == "LogLine" or LOG_LEVELS[method] and masked:sub(1, position - 1):find("%f[%w_]log$")) and 1
		local line = select(2, masked:sub(1, position):gsub("\n", "")) + 1
		if skip and not masked:sub(1, position):find("function%s+[%w_.:]*$") then
			local spans = ArgumentSpans(masked, masked:find("(", position, true))
			local function Arg(number) return spans[number] and masked:sub(spans[number][1], spans[number][2]) or "" end
			local event = Arg(skip):match("^%s*\2([^\3]*)\3%s*$")
			event = event and text:sub(spans[skip][1], spans[skip][2]):match("^%s*[\"'](.-)[\"']%s*$")
			local words = 0
			for word in (event or ""):gmatch("%S+") do words = words + (word:match("^[a-z][a-z0-9]*$") and 1 or 99) end
			local problem, spread
			if not event or words < 1 or words > 3 then
				problem = ("%s needs a literal event of 1 to 3 lowercase words, then key, value pairs"):format(method)
			end
			-- Per pair: a literal key the logger accepts, then one value.
			for number = skip + 1, #spans do
				local pair, isKey = math.floor((number - skip + 1) / 2), (number - skip) % 2 == 1
				local source = text:sub(spans[number][1], spans[number][2]):gsub("%-%-[^\n]*", ""):match("^%s*(.-)%s*$")
				local shown = ("%s %q, pair %d"):format(method, event or "?", pair)
				if source == "" then
					problem = problem or ("%s: an empty argument"):format(shown)
				elseif isKey then
					local literal = Arg(number):match("^%s*\2[^\2\3]*\3%s*$") and source:match("^[\"'](.*)[\"']$")
					if literal and not (KEY_PATTERN and literal:match(KEY_PATTERN)) then
						problem = problem or ("%s: key %q is not snake_case"):format(shown, literal)
					elseif not literal then
						if number == #spans and MayExpand(Arg(number)) then
							spread = true
						else
							problem = problem or ("%s: the key `%s` is not a string literal; a value written without its key shifts every pair after it"):format(shown, source:sub(1, 40))
						end
					end
				elseif number == #spans and MayExpand(Arg(number)) then
					problem = problem or ("%s: the last value `%s` may return several; wrap it in parentheses"):format(shown, source:sub(1, 40))
				end
				if problem then break end
			end
			if not problem and (#spans - skip) % 2 == 1 and not spread then
				problem = ("%s %q ends on a key with no value"):format(method, event or "?")
			end
			if problem then problems[#problems + 1] = ("line %d: %s"):format(line, problem) end
		end
	end
	return problems
end
EachFile("log lines go through the kit's event and pairs", LogCallProblems)
if PLAIN then
	local checked, others = {}, {}
	for _, file in ipairs(files) do
		if file:find("%.lua$") then checked[#checked + 1] = file end
	end
	for _, file in ipairs(libraries) do
		if file:find("%.lua$") then others[#others + 1] = file end
	end
	local problems = ClientProblems(assert(dofile(kitDir .. "/tests/clientapi.lua"), "no client list"), addonDir, checked, others,
		Read(addonDir .. "/.luacheckrc"), assert(dofile(kitDir .. "/tests/deprecated.lua"), "no deprecated list"))
	check(CLIENT_CHECK, #problems == 0, table.concat(problems, "; ") .. CLIENT_FIX)
end

-- What the kit's work and sharing files put on ns.toolkit. A module calls nothing else: a name gone or misspelled would be
-- nil, and an error only once a player reaches the line.
do
	local offered = {}
	for _, file in ipairs({ "Work.lua", "Share.lua" }) do
		local text = "\n" .. (Read(kitDir .. "/" .. file) or "")
		for name in text:gmatch("\nfunction work[:.]([%w_]+)") do offered[name] = true end
		for name in text:gmatch("\n%s*work%.([%w_]+)%s*=") do offered[name] = true end
		for list in text:gmatch("\n(work%.[%w_., ]+)=") do
			for name in list:gmatch("work%.([%w_]+)") do offered[name] = true end
		end
	end
	EachFile("calls only what the kit has", function(text)
		local problems, number = {}, 0
		for line in (text .. "\n"):gmatch("(.-)\n") do
			number = number + 1
			for name in line:gsub("%-%-.*$", ""):gmatch("%f[%w_]toolkit[:.]([%a_][%w_]*)") do
				if not offered[name] then problems[#problems + 1] = ("line %d: toolkit has no %s"):format(number, name) end
			end
		end
		return problems
	end)
end

-- The work file sets ns.toolkit when the TOC loads it, so no module file looks the kit up.
local kitLookups = {}
for _, file in ipairs(files) do
	if (Read(addonDir .. "/" .. file) or ""):find('LibStub%(%s*"JigBoltgripToolkit') then kitLookups[#kitLookups + 1] = file end
end
check("no module file looks the kit up: the work file sets ns.toolkit", #kitLookups == 0, table.concat(kitLookups, ", "))

-- Frames that listen for events come from lib:EventFrame, which sets the one OnEvent and counts events for
-- the working-build log inside it (docs/rules.md, "Working build helpers"). A module's own
-- SetScript("OnEvent") on such a frame would drop the count, and WatchEvents is the hook that drop defeats.
local ownDispatch = {}
for _, file in ipairs(files) do
	local text = (Read(addonDir .. "/" .. file) or ""):gsub("%-%-[^\n]*", "")
	if file:find("%.lua$") and (text:find('SetScript%(%s*"OnEvent"') or text:find("WatchEvents%(")) then
		ownDispatch[#ownDispatch + 1] = file
	end
end
check("events are listened for through lib:EventFrame, never SetScript(\"OnEvent\") or WatchEvents", #ownDispatch == 0,
	table.concat(ownDispatch, ", "))

-- The addon's own name comes from the TOC (`local addonName = ...`), never a string, except in a named
-- constant that is a contract (a message prefix, an export format); its saved variables are read in the one
-- file that keeps them on the namespace.
local tocText = Read(tocPath)
-- Every saved variable the TOC names, on its SavedVariables and its SavedVariablesPerCharacter line alike.
local function SavedNames(toc)
	local names = {}
	for scope, list in (toc or ""):gmatch("## (SavedVariables%w*):%s*([^\r\n]+)") do
		for name in list:gmatch("[%w_]+") do names[#names + 1], names[name] = name, scope end
	end
	return names
end
local savedNames = SavedNames(tocText)
local nameProblems, savedReaders = {}, {}
for _, file in ipairs(files) do
	if file:find("%.lua$") and not file:find("^Locales/") then
		local number = 0
		for line in ((Read(addonDir .. "/" .. file) or "") .. "\n"):gmatch("(.-)\n") do
			number = number + 1
			local code = line:gsub("%-%-.*$", "")
			if code:find('"' .. addonName, 1, true) and not code:find("^%s*local [%u_]+%s*=") then
				nameProblems[#nameProblems + 1] = ("%s:%d"):format(file, number)
			end
			for _, name in ipairs(savedNames) do
				if code:find("%f[%w_]" .. name .. "%f[^%w_]") then savedReaders[name .. " " .. file] = true end
			end
		end
	end
end
check("the addon's name is taken from the TOC, not written as a string", #nameProblems == 0, table.concat(nameProblems, ", "))
for _, name in ipairs(savedNames) do
	local readers = {}
	for key in pairs(savedReaders) do
		local saved, file = key:match("^(%S+) (.+)$")
		if saved == name then readers[#readers + 1] = file end
	end
	check(("%s is read in one file and kept on the namespace"):format(name), #readers <= 1, table.concat(readers, ", "))
end

-- Translations: every key a language file sets is one the English file has, with the same format
-- arguments, so a translated line can neither go unused nor break a :format call. A file not yet in the
-- TOC is checked the same way (docs/assets.md).
local function Specifiers(text)
	local found = {}
	for spec in text:gmatch("%%%d*%$?[%-%d%.]*([%a%%])") do
		if spec ~= "%" then found[#found + 1] = spec end
	end
	table.sort(found)
	return table.concat(found)
end
local localeDir = addonDir .. "/Locales"
local english = {}
for key in (Read(localeDir .. "/enUS.lua") or ""):gmatch('\nL%["(.-)"%]%s*=%s*true') do english[key] = true end
for path in assert(io.popen('ls "' .. localeDir .. '"/*.lua 2>/dev/null')):lines() do
	local locale = path:match("([^/]+)%.lua$")
	if locale ~= "enUS" then
		local unknown, mismatched = {}, {}
		for line in assert(Read(path)):gmatch("[^\n]+") do
			local key, value = line:match('^L%["(.-)"%]%s*=%s*"(.*)"%s*$')
			if key and not english[key] then
				unknown[#unknown + 1] = key
			elseif key and Specifiers(key) ~= Specifiers(value) then
				mismatched[#mismatched + 1] = key
			end
		end
		check(locale .. ": every key is an English key", #unknown == 0, table.concat(unknown, " | "))
		check(locale .. ": each line keeps its format arguments", #mismatched == 0, table.concat(mismatched, " | "))
	end
end

-- Dead code luacheck cannot see: it follows locals, not fields of the shared namespace, locale keys or the lint file's own
-- list. Plain text scans of the addon's TOC files, `tests/` and `tools/`; where a name cannot be proved unused it counts as used.
if PLAIN then
	local ESCAPES = { n = "\n", t = "\t", r = "\r", a = "\a", b = "\b", f = "\f", v = "\v" }
	local function Unescape(text)
		return (text:gsub("\\(%d?%d?%d?)(.?)", function(digits, after)
			if digits ~= "" then return string.char(tonumber(digits) % 256) .. after end
			return ESCAPES[after] or after
		end))
	end
	-- A Lua file without its comments and with every string emptied to "". `strings` holds each string's decoded text and
	-- `indexed` the ones written as L["..."].
	local function Scan(text)
		local bare, strings, indexed, at = {}, {}, {}, 1
		local function put(piece) bare[#bare + 1] = piece end
		while at <= #text do
			local comment = text:find("^%-%-", at)
			local long = text:match("^%-%-%[(=*)%[", at)
			local quote = text:match("^[\"']", at)
			local level = text:match("^%[(=*)%[", at)
			if comment and long then
				local stop = select(2, text:find("]" .. long .. "]", at, true)) or #text
				put((text:sub(at, stop):gsub("[^\n]", "")))
				at = stop + 1
			elseif comment then
				at = text:find("\n", at, true) or #text + 1
			elseif quote then
				local stop, pieces = at + 1, {}
				while stop <= #text and text:sub(stop, stop) ~= quote and text:sub(stop, stop) ~= "\n" do
					local width = text:sub(stop, stop) == "\\" and 2 or 1
					pieces[#pieces + 1] = text:sub(stop, stop + width - 1)
					stop = stop + width
				end
				local value = Unescape(table.concat(pieces))
				strings[value] = true
				if table.concat(bare, "", math.max(1, #bare - 3)):sub(-24):find("%f[%w_]L%s*%[%s*$") then indexed[value] = true end
				put('""')
				at = stop + 1
			elseif level then
				local first, stop = text:find("]" .. level .. "]", at, true)
				first, stop = first or #text, stop or #text
				strings[text:sub(at + #level + 2, first - 1)] = true
				put('""' .. text:sub(at, stop):gsub("[^\n]", ""))
				at = stop + 1
			else
				local run = text:match("^[^%-\"'%[]+", at) or text:sub(at, at)
				put(run)
				at = at + #run
			end
		end
		return table.concat(bare), strings, indexed
	end
	local function Alias(text) return ("\n" .. text):match("\nlocal%s+[%w_]+%s*,%s*([%w_]+)%s*=%s*%.%.%.%s*\n") end

	local sources = {}
	local function Add(path, own)
		local text = Read(addonDir .. "/" .. path)
		if not text then return end
		local bare, strings, indexed = Scan(text)
		sources[#sources + 1] = { path = path, own = own, bare = bare, strings = strings, indexed = indexed, alias = Alias(text),
			generated = text:sub(1, 400):find("-- Generated by ", 1, true) ~= nil, locale = path:find("^Locales/") ~= nil }
	end
	for _, file in ipairs(files) do
		if file:find("%.lua$") then Add(file, true) end
	end
	for path in assert(io.popen('cd "' .. addonDir .. '" && find tests tools -name "*.lua" 2>/dev/null | sort')):lines() do
		Add(path, false)
	end

	-- The fields a file sets on the namespace (by its own first line's name for it), the names it reads, and the lines that
	-- reach the namespace by a computed key. A set is `ns.Name =`, `ns.A, ns.B =`, `function ns.Name(` or `function ns:Name(`;
	-- `ns.Name = ns.Name or ...` and `ns.Name = ns.Name + 1` read nothing.
	local function Fields(source)
		local defined, read, computed, line = {}, {}, {}, 0
		local alias = source.alias
		if not alias then return defined, read, computed end
		for text in (source.bare .. "\n"):gmatch("(.-)\n") do
			line = line + 1
			local head, targets, skip = text:match("^%s*([%w_%.:,%s]-)%s*=%f[^=]"), {}, {}
			for name in (head and head:find(",") and head or ""):gmatch("%f[%w_]" .. alias .. "%.([%a_][%w_]*)") do targets[name] = true end
			for start, name, after in text:gmatch("()%f[%w_]" .. alias .. "[.:]([%a_][%w_]*)()") do
				local rest = text:sub(after)
				if text:sub(start - 1, start - 1) ~= "." and not skip[start] then
					if text:sub(1, start - 1):find("function%s+$") or rest:find("^%s*=%f[^=]") or targets[name] then
						defined[name] = defined[name] or ("%s:%d"):format(source.path, line)
						local own = alias .. "[.:]" .. name .. "%f[^%w_]"
						if rest:find("^%s*=%s*" .. own .. "%s*or%f[%A]") or rest:find("^%s*=%s*" .. own .. "%s*[%+%-]") then
							skip[text:find(own, after)] = true
						end
					else
						read[name] = true
					end
				end
			end
			if text:find("%f[%w_]" .. alias .. "%s*%[%s*[^%s\"%]]") or text:find("pairs%(%s*" .. alias .. "%s*%)") then
				computed[#computed + 1] = line
			end
		end
		return defined, read, computed
	end

	-- The keys of a table kept on the namespace, one level down: `ns.Table = { key = ... }` and `ns.Table.key = ...`. A table the
	-- code passes whole, walks or indexes by a variable (f(ns.Table), pairs(ns.Table), ns.Table[key]) is skipped: its keys may
	-- be read anywhere.
	local function Members(source)
		local members, whole, alias = {}, {}, source.alias
		if not alias then return members, whole end
		local text = source.bare
		for name, after in text:gmatch("%f[%w_]" .. alias .. "%.([%a_][%w_]*)%s*=%s*{()") do
			local depth, flat, at = 1, {}, after
			while depth > 0 and at <= #text do
				local char = text:sub(at, at)
				if char == "{" or char == "(" then depth = depth + 1 elseif char == "}" or char == ")" then depth = depth - 1 end
				if depth == 1 then flat[#flat + 1] = char end
				at = at + 1
			end
			for key in ("," .. table.concat(flat)):gmatch("[,{;]%s*([%a_][%w_]*)%s*=%f[^=]") do
				local keyAt = text:find("%f[%w_]" .. key .. "%s*=%f[^=]", after) or after
				members[name .. "." .. key] = ("%s:%d"):format(source.path, select(2, text:sub(1, keyAt):gsub("\n", "")) + 1)
			end
		end
		local line = 0
		for row in (text .. "\n"):gmatch("(.-)\n") do
			line = line + 1
			for name, key in row:gmatch("%f[%w_]" .. alias .. "%.([%a_][%w_]*)%.([%a_][%w_]*)%s*=%f[^=]") do
				members[name .. "." .. key] = members[name .. "." .. key] or ("%s:%d"):format(source.path, line)
			end
			for name, after in row:gmatch("%f[%w_]" .. alias .. "%.([%a_][%w_]*)()") do
				local rest = row:sub(after)
				local kept = row:find("^%s*local%s+[%w_]+%s*=%s*" .. alias .. "%.[%a_][%w_]*%s*$")
				if not (kept or rest:find("^[%.:]") or rest:find("^%s*=%f[^=]") or rest:find("^%s*%[%s*[\"%]]")) then whole[name] = true end
			end
		end
		return members, whole
	end

	-- 1. Every field set on the namespace is read somewhere else: in the addon's files as `ns.Name`, in `tests/` and `tools/` as
	-- any `.Name` or `:Name`, or anywhere as the string "Name" (a field reached as ns[key] cannot be proved unread). The
	-- fields the kit's work file sets (ns.toolkit) are the kit's, and the kit calls the module's own record, never the namespace.
	local kitText = Read(kitDir .. "/Work.lua") or ""
	local kitOwned = Fields({ path = "Work.lua", bare = Scan(kitText), alias = Alias(kitText) })
	local defined, order, readAnywhere = {}, {}, {}
	local members, whole, memberRead, kitReads = {}, {}, {}, {}
	for _, file in ipairs({ kitText, Read(kitDir .. "/Share.lua") or "", Read(kitDir .. "/JigBoltgripToolkit.lua") or "" }) do
		local bare, strings = Scan(file)
		for name in bare:gmatch("[.:]([%a_][%w_]*)") do kitReads[name] = true end
		for value in pairs(strings) do kitReads[value] = true end
	end
	for _, source in ipairs(sources) do
		local own, read, computed = Fields(source)
		local ownMembers, ownWhole = Members(source)
		if source.own and not source.generated then
			for name, at in pairs(ownMembers) do members[name] = members[name] or at end
		end
		for name in pairs(ownWhole) do whole[name] = true end
		for name, after in source.bare:gmatch("[.:]([%a_][%w_]*)()") do
			if not source.bare:find("^%s*=%f[^=]", after) then memberRead[name] = true end
		end
		if source.own and not source.generated then
			for name, at in pairs(own) do
				if not defined[name] then order[#order + 1] = name end
				defined[name] = defined[name] or at
			end
		end
		for name in pairs(read) do readAnywhere[name] = true end
		if #computed > 0 and source.own then
			print(("NOTE %s reaches the namespace by a computed key on line %s; a field counts as read when its name is a string anywhere")
				:format(source.path, table.concat(computed, ", ")))
		end
		if not source.own then
			for name in source.bare:gmatch("[.:]([%a_][%w_]*)") do readAnywhere[name] = true end
		end
		if not (source.generated or source.locale) then
			for value in pairs(source.strings) do readAnywhere[value] = true end
		end
	end
	table.sort(order)
	local unread = {}
	for _, name in ipairs(order) do
		if not readAnywhere[name] and not kitOwned[name] then unread[#unread + 1] = ("%s (%s)"):format(name, defined[name]) end
	end
	local memberNames = {}
	for name in pairs(members) do memberNames[#memberNames + 1] = name end
	table.sort(memberNames)
	for _, name in ipairs(memberNames) do
		local owner, key = name:match("^(.-)%.(.*)$")
		if not (whole[owner] or memberRead[key] or readAnywhere[key] or kitReads[key]) then
			unread[#unread + 1] = ("%s (%s)"):format(name, members[name])
		end
	end
	check("every field set on the namespace is read elsewhere", #unread == 0, table.concat(unread, "; ") .. ": remove it, or make it a local")

	-- 2. Every key in Locales/enUS.lua is written as L["key"] or L.key in the addon's code. A key built at run time is allowed by
	-- a `-- run time: <where it is built>` comment on its line.
	local indexedKeys, dotted = {}, {}
	for _, source in ipairs(sources) do
		if not source.locale then
			for key in pairs(source.indexed) do indexedKeys[key] = true end
			for name in source.bare:gmatch("%f[%w_]L%.([%a_][%w_]*)") do dotted[name] = true end
		end
	end
	local unusedKeys, englishKeys, line = {}, {}, 0
	for text in ((Read(localeDir .. "/enUS.lua") or "") .. "\n"):gmatch("(.-)\n") do
		line = line + 1
		local quoted, rest = text:match('^L%[(".-")%]%s*=%s*true(.*)$')
		if quoted then
			local key = Unescape(quoted:sub(2, -2))
			englishKeys[key] = true
			if not (indexedKeys[key] or dotted[key] or rest:find("%-%-%s*run time:%s*%S")) then
				unusedKeys[#unusedKeys + 1] = ("%q (enUS.lua:%d)"):format(key, line)
			end
		end
	end
	check("every key in enUS.lua is used by the code", #unusedKeys == 0,
		table.concat(unusedKeys, "; ") .. ": remove it, or mark a key built at run time with `-- run time: <where>`")
	-- AceLocale errors on a key enUS.lua lacks, when the line first runs in game (Sparklescope 6000, Mac, 2026-12-11).
	local missingKeys = {}
	for _, source in ipairs(sources) do
		if not source.locale then
			for key in pairs(source.indexed) do
				if not englishKeys[key] then missingKeys[#missingKeys + 1] = ("%q (%s)"):format(key, source.path) end
			end
		end
	end
	table.sort(missingKeys)
	check("every L[\"text\"] in the code is a key in enUS.lua", #missingKeys == 0, table.concat(missingKeys, "; "))

	-- 3. Every name in .luacheckrc's read_globals is an identifier in the addon's code, its tests or its tools.
	local used, unusedGlobals = {}, {}
	for _, source in ipairs(sources) do
		for name in source.bare:gmatch("[%a_][%w_]*") do used[name] = true end
	end
	local lint = (Read(addonDir .. "/.luacheckrc") or ""):gsub("%-%-[^\n]*", "")
	for name in (("\n" .. lint):match("\nread_globals%s*=%s*(%b{})") or ""):gmatch('"([^"]+)"') do
		if not used[name] then unusedGlobals[#unusedGlobals + 1] = name end
	end
	check("every read_globals name in .luacheckrc is used", #unusedGlobals == 0,
		table.concat(unusedGlobals, ", ") .. ": remove it from .luacheckrc")
end

-- 2. The embedded library: no XML, and the same file as the toolkit's at the commit the module's workflows pin, read from
-- the toolkit's checkout when one sits beside the addon. CI and the release use that commit, so the local check agrees.
local listing = assert(io.popen('find "' .. kitDir .. '" -name "*.xml"')):read("*a")
check("the embedded kit has no XML", listing == "")
-- Beside the main clone, which git names even from a worktree inside it (.claude/worktrees/<name>, decision 0131).
local function CloneRoot(dir)
	local pipe = io.popen(('git -C %q rev-parse --path-format=absolute --git-common-dir 2>/dev/null'):format(dir))
	local common = pipe and pipe:read("*l")
	if pipe then pipe:close() end
	return common and common:match("^(.*)/%.git$") or dir
end
local toolkitCheckout = CloneRoot(addonDir) .. "/../JigBoltgripToolkit"
-- The embedded tests folder holds these shared files only: a stray copy is checked by nothing and goes stale.
local SHARED = { "stubs.lua", "conformance.lua", "module-check.sh", "check-steps.sh", "deploy.sh", "deploy-deck.sh", "agents-opening.md",
	"deprecated.lua", "globalstrings.lua", "clientapi.lua", "listing.lua" }
local embedded, strays = { unpack(KIT_FILES) }, {}
for _, name in ipairs(SHARED) do
	SHARED[name] = true
	embedded[#embedded + 1] = "tests/" .. name
end
-- The kit commit tools/sync-modules.sh writes into every workflow of the module.
local pins = {}
for name in assert(io.popen('ls "' .. addonDir .. '/.github/workflows" 2>/dev/null')):lines() do
	local text = Read(addonDir .. "/.github/workflows/" .. name) or ""
	for sha in text:gmatch("JigBoltgripToolkit/%.github/workflows/module%-%a+%.yml@(%x+)") do
		if #sha == 40 and not pins[sha] then
			pins[sha] = true
			pins[#pins + 1] = sha
		end
	end
end
local pin = #pins == 1 and pins[1] or nil
local hasCheckout = Read(toolkitCheckout .. "/JigBoltgripToolkit.lua") ~= nil
-- A file of the toolkit at the pin, from git's objects, so the checkout's own branch and edits play no part.
local function Pinned(file)
	local pipe = assert(io.popen(("git -C %q show %q 2>/dev/null"):format(toolkitCheckout, pin .. ":" .. file)))
	local text = pipe:read("*a")
	pipe:close()
	return text ~= "" and text or nil -- git writes nothing for a file the commit lacks, and no kit file is empty
end
local compared = PLAIN and hasCheckout and pin
	and os.execute(("git -C %q cat-file -e %s^{commit} 2>/dev/null"):format(toolkitCheckout, pin)) == 0
if PLAIN and not hasCheckout then
	print("SKIP the embedded kit against the toolkit: no checkout beside the addon")
elseif PLAIN then
	check("the module's workflows pin one kit commit", pin ~= nil, #pins .. " pins")
	if pin then
		check("the toolkit's checkout has the pinned commit", compared, pin .. "; fetch the toolkit's checkout")
	end
end
local ahead = false
for _, file in ipairs(embedded) do
	if compared then
		local theirs = Pinned(file)
		check("the embedded " .. file .. " is the toolkit's", theirs ~= nil and Read(kitDir .. "/" .. file) == theirs)
		if Read(toolkitCheckout .. "/" .. file) ~= theirs then ahead = true end
	end
end
-- The Deck and Mac copies are the kit's for every module, so builds are copied and labeled one way: the scripts are the skeleton's.
for _, script in ipairs({ "scripts/deploy-deck", "scripts/deploy-mac" }) do
	local deploy = compared and Pinned("skeleton/" .. script)
	if deploy then
		check(script .. " is the toolkit skeleton's", Read(addonDir .. "/" .. script) == deploy)
		if Read(toolkitCheckout .. "/skeleton/" .. script) ~= deploy then ahead = true end
	end
end
-- A newer kit is no fault of the module: it takes it with the kit's tools/sync-modules.sh when it is ready.
if ahead then
	print("NOTE the toolkit's checkout differs from the pinned kit " .. pin:sub(1, 7) .. "; tools/sync-modules.sh takes it")
end

-- The repository's agent notes open with the toolkit's section, word for word, so every module's
-- agents meet the same rules first: the first "##" section of AGENTS.md is tests/agents-opening.md.
local opening = assert(Read(kitDir .. "/tests/agents-opening.md"), "no tests/agents-opening.md in the kit")
local agents = Read(addonDir .. "/AGENTS.md") or ""
local firstSection = agents:match("\n(## .-)\n## ") or agents:match("\n(## .*)$") or ""
check("AGENTS.md opens with the toolkit's section", firstSection:gsub("%s+$", "") == opening:gsub("%s+$", ""),
	"its first ## section must be the kit's tests/agents-opening.md")

-- The standard docs (docs/rules.md, "Repository"): game facts go in the kit's notes.
check("no docs/client-notes.md", not Read(addonDir .. "/docs/client-notes.md"),
	"what the game does goes in the kit's notes; what the addon decided, in docs/design.md")
for _, doc in ipairs({ "design", "data", "dev", "voice" }) do
	check("docs/" .. doc .. ".md exists", Read(addonDir .. "/docs/" .. doc .. ".md") ~= nil, "every module has the same set of docs")
end

-- One check over the tracked files of the given kinds, the embedded libraries left out.
local PROSE_FILES = '"*.md" "*.lua" "*.sh" "scripts/*"'
local function Tracked(what, kinds, rule)
	if not PLAIN then return end
	local problems = {}
	-- Libs is left out here, not by an exclude pathspec: git 2.54 lists nothing for "tools/*" ":!Libs".
	for path in assert(io.popen('git -C "' .. addonDir .. '" ls-files -- ' .. kinds .. ' 2>/dev/null')):lines() do
		if not path:find("^Libs/") then
			for _, problem in ipairs(rule(path, Read(addonDir .. "/" .. path) or "")) do problems[#problems + 1] = problem end
		end
	end
	check(what, #problems == 0, table.concat(problems, "; "))
end
Tracked("docs and comments carry no attributions", PROSE_FILES, VoiceProblems)
Tracked("docs and comments hold no person word", PROSE_FILES .. ' ".luacheckrc" "*.yml"', function(path, text) return PersonProblems(path, text, MODULE_PERSON_WORDS) end)
Tracked("docs and comments name no other addon as a source", PROSE_FILES .. ' ".luacheckrc"', SourceProblems)
local devDoc = Read(addonDir .. "/docs/dev.md") or ""
-- A tool is named by its whole path, in code or as a link: tools/a.lua.old does not document tools/a.lua.
local documented = {}
for path in devDoc:gmatch("`([^`]+)`") do documented[path] = true end
local function Destination(path)
	documented[(path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end):gsub("^%.%./", ""))] = true
end
-- A link's destination, bare or in angle brackets, then at most one quoted title, which may hold parentheses, then
-- what closes the link: ")" inline, the line's end for a reference link's definition. Anything else is not this path.
local function Link(rest, bare, close)
	local path, tail = rest:match("^%s*<([^>\n]*)>(.*)$")
	if not path then path, tail = rest:match("^%s*(" .. bare .. ")(.*)$") end
	if not path then return end
	for _, title in ipairs({ "", '%s+"[^"]*"', "%s+'[^']*'" }) do
		if tail:find("^" .. title .. "%s*" .. close) then return Destination(path) end
	end
end
local linkAt = 1
while true do
	-- Each link is read from its own start, so a second link on a line is not swallowed by the first.
	local _, stop = devDoc:find("](", linkAt, true)
	if not stop then break end
	Link(devDoc:match("^[^\n]*", stop + 1), "[^%s)]+", "%)")
	linkAt = stop + 1
end
for rest in ("\n" .. devDoc):gmatch("\n%s*%[[^%]\n]+%]:([^\n]*)") do Link(rest, "%S+", "$") end
Tracked("every tool has a line in docs/dev.md", '"tools/*"', function(path) return documented[path] and {} or { path } end)
Tracked("no tracked file holds another addon's name", PROSE_FILES .. ' ".luacheckrc" "*.toc" "*.xml" "*.yml" "*.py" ".pkgmeta"', NameProblems)

-- The repository: the same root files, license text and TOC fields in every module, so none drifts
-- (docs/rules.md, "Repository"). A module with no license file, icon or CI passed every other check.
local missing = {}
for _, file in ipairs({ "LICENSE", "README.md", "AGENTS.md", "CLAUDE.md", ".gitignore", ".editorconfig", ".pkgmeta", ".luacheckrc",
	".busted", ".github/workflows/ci.yml", "scripts/check", "scripts/deploy-deck",
	"scripts/deploy-mac" }) do
	if not Read(addonDir .. "/" .. file) then missing[#missing + 1] = file end
end
check("the repository has every root file", #missing == 0, table.concat(missing, ", "))
local license = Read(addonDir .. "/LICENSE") or ""
check("LICENSE is the GNU General Public License, version 3",
	license:find("GNU GENERAL PUBLIC LICENSE", 1, true) ~= nil and license:find("Version 3, 29 June 2007", 1, true) ~= nil)
local embedsAce = false
for _, file in ipairs(libraries) do embedsAce = embedsAce or file:find("^Libs/Ace") ~= nil or file:find("^Libs/CallbackHandler") ~= nil end
check("an embedded Ace3 library comes with Libs/Ace3-LICENSE.txt", not embedsAce or Read(addonDir .. "/Libs/Ace3-LICENSE.txt") ~= nil)
-- The folder, the TOC file and every name built from them are the title's letters and digits, so one name serves all
-- and stays a valid Lua name. Only the case may differ ("Grab-o-Matic" is GrabOMatic).
local title = tocText:match("## Title:%s*([^\r\n]*)") or ""
local titleLetters = title:gsub("[^%w]", "")
check(("the TOC file is named for its Title's letters and digits (%q)"):format(title),
	addonName:find("^%a%w*$") ~= nil and addonName:lower() == titleLetters:lower(),
	("%s.toc has the Title %q"):format(addonName, title))
local fields = {}
for _, field in ipairs({ { "Title", "." }, { "Notes", "." }, { "Author", "." }, { "Category", "^Jig Boltgrip's Toolkit$" },
	{ "Version", "^@project%-version@$" }, { "X-License", "^GPL%-3%.0$" },
	-- The game's addon menu lists the module through the core's one set of functions (tools/sync-modules.sh writes them).
	{ "AddonCompartmentFunc", "^JigBoltgripToolkit_OnAddonCompartmentClick$" },
	{ "AddonCompartmentFuncOnEnter", "^JigBoltgripToolkit_OnAddonCompartmentEnter$" },
	{ "AddonCompartmentFuncOnLeave", "^JigBoltgripToolkit_OnAddonCompartmentLeave$" } }) do
	local value = tocText:match("## " .. field[1]:gsub("%-", "%%-") .. ":%s*([^\r\n]*)")
	if not (value and value:find(field[2])) then fields[#fields + 1] = field[1] end
end
-- IconTexture is one of Blizzard's icons, or the module's own texture inside its folder: the file has to exist and ship,
-- so the packager's ignore list is read from .pkgmeta (rules.md, "Repository").
local ignored, inIgnore = {}, false
for line in ((Read(addonDir .. "/.pkgmeta") or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
	local entry = inIgnore and line:match("^%s+%-%s+(.-)%s*$")
	if entry then
		ignored[#ignored + 1], ignored[entry] = entry, true
	elseif line:find("^%S") and not line:find("^#") then
		inIgnore = line:find("^ignore:") ~= nil
	end
end
-- The .pkgmeta entry that keeps a file out of the zip, or nil.
local function LeftOut(path)
	for _, entry in ipairs(ignored) do
		if path == entry or path:find("^" .. entry:gsub("%p", "%%%0") .. "/") then return entry end
	end
end
local function IconProblem(icon)
	if icon:find("^Interface\\Icons\\.") then return nil end
	local inside = icon:match("^Interface\\AddOns\\" .. addonName:gsub("%p", "%%%0") .. "\\(.+)$")
	if not inside then return "is neither Blizzard's own icon nor a texture in " .. addonName .. "'s folder" end
	inside = inside:gsub("\\", "/"):gsub("%.[tbp][glnb][gap]$", "")
	local found
	for _, extension in ipairs({ ".tga", ".blp", ".png" }) do
		if Read(addonDir .. "/" .. inside .. extension) then found = inside .. extension break end
	end
	if not found then return "has no .tga, .blp or .png file at " .. inside end
	-- The module's own .tga is the logo tool's icon: 128 x 128, uncompressed, 32-bit, and clear at its corners, where
	-- the sheet's surround is. One opaque to its edge sits a pixel off beside the game's own (docs/assets.md, "In-game
	-- icon"; decision 0105).
	if found:find("%.tga$") then
		local data = Read(addonDir .. "/" .. found)
		if #data < 18 then return found .. " is not a TGA file" end
		local kind, depth = data:byte(3), data:byte(17)
		local width, height = data:byte(13) + data:byte(14) * 256, data:byte(15) + data:byte(16) * 256
		if not (kind == 2 and depth == 32 and width == 128 and height == 128) then
			return found .. " is not the logo tool's icon (128 x 128, uncompressed, 32-bit)"
		end
		local first = 18 + data:byte(1)
		for _, pixel in ipairs({ 0, width - 1, (height - 1) * width, height * width - 1 }) do
			if data:byte(first + pixel * 4 + 4) ~= 0 then
				return found .. " is opaque at a corner: build it with the toolkit's tools/logo/logo.py"
			end
		end
	end
	if LeftOut(found) then return found .. " is left out by .pkgmeta (" .. LeftOut(found) .. ")" end
end
local iconProblem = IconProblem(tocText:match("## IconTexture:%s*([^\r\n]*)") or "")
if iconProblem then fields[#fields + 1] = "IconTexture " .. iconProblem end
check("the TOC has the fields every module sets", #fields == 0, table.concat(fields, ", "))
local workflow = Read(addonDir .. "/.github/workflows/ci.yml") or ""
check("CI calls the toolkit's workflow at one pinned commit",
	workflow:find("uses: seriouslysean/JigBoltgripToolkit/%.github/workflows/module%-ci%.yml@" .. ("%x"):rep(40) .. "%s") ~= nil)
local unpackaged, listed = {}, {}
for _, file in ipairs(libraries) do listed[file] = true end
local repositoryOnly = { "AGENTS.md", "CLAUDE.md", "docs", "scripts", "tests", "tools", "Libs/JigBoltgripToolkit/tests" }
if Read(addonDir .. "/Troubleshooting.lua") then table.insert(repositoryOnly, "Troubleshooting.lua") end
-- Every module embeds the kit's sharing file, and only one that shares loads it.
if not listed["Libs/JigBoltgripToolkit/Share.lua"] then table.insert(repositoryOnly, "Libs/JigBoltgripToolkit/Share.lua") end
for _, entry in ipairs(repositoryOnly) do
	if not ignored[entry] then unpackaged[#unpackaged + 1] = entry end
end
check(".pkgmeta leaves out everything that is not the addon", #unpackaged == 0, table.concat(unpackaged, ", "))
-- LeftOut reads whole names, so a wildcard or a quoted name could drop a loaded file unseen.
check(".pkgmeta names each path in full", not table.concat(ignored, "\n"):find("[*?%[\"']"), "write no wildcard and no quotes under ignore")
-- A file the TOC loads and .pkgmeta leaves out is missing from the zip alone.
local lost = {}
for _, list in ipairs({ files, libraries }) do
	for _, file in ipairs(list) do
		if LeftOut(file) and not debugFiles[file] then lost[#lost + 1] = file end
	end
end
check("every file the TOC loads is in the zip", #lost == 0, table.concat(lost, ", ") .. " is left out by .pkgmeta")
-- The README's two fixed parts: an Install section and the line that links the toolkit.
local readme = Read(addonDir .. "/README.md") or ""
check("README.md has an Install section", readme:find("\n## Install\n", 1, true) ~= nil)
check("README.md links the toolkit",
	readme:find("[Pp]art of %[Jig Boltgrip's Toolkit%]%(https://github%.com/seriouslysean/JigBoltgripToolkit%)") ~= nil)
local listProblems = ListProblems(readme, false)
for _, problem in ipairs(ListProblems(Read(addonDir .. "/CHANGELOG.md") or "", true)) do listProblems[#listProblems + 1] = problem end
check("README and CHANGELOG list lines are fragments", #listProblems == 0, table.concat(listProblems, "; "))
for name in assert(io.popen('ls "' .. kitDir .. '/tests"')):lines() do
	if not SHARED[name] then strays[#strays + 1] = name end
end
check("the embedded tests folder holds only the toolkit's shared files", #strays == 0, table.concat(strays, ", "))

-- 3. Load the addon on the kit's stand-ins and read what it hands the kit.
local client = dofile(kitDir .. "/tests/stubs.lua")
local interface = tostring((select(4, GetBuildInfo())))
check("the TOC's Interface is the client's", tocText:match("## Interface:%s*(%S+)") == interface, "the client is " .. interface)
if BUILD then
	local version, real = BUILD == "beta" and "1.0.0-beta.1" or "1.0.0", C_AddOns.GetAddOnMetadata
	C_AddOns.GetAddOnMetadata = function(addon, field)
		if field == "Version" then return version end
		return real(addon, field)
	end
end
for _, name in ipairs(savedNames) do
	client.unset[name] = true
end
-- Globals the libraries and the addon set themselves stay nil until they do (a library checks for an
-- older copy of itself first).
for _, file in ipairs({ unpack(libraries) }) do
	for line in (Read(addonDir .. "/" .. file) or ""):gmatch("[^\n]+") do
		local name = line:match("^_G%.([%a_][%w_]*)%s*=") or line:match("^([%a_][%w_]*)%s*=[^=]")
		if name then client.unset[name] = true end
	end
end
-- The embedded libraries, in the TOC's order (LibStub, the kit's core, its work file, ChatThrottleLib and so on). The work file
-- is loaded as the client loads every TOC file, into the addon's namespace.
local ns = {}
local workAt, coreAt, shareAt, throttled
for index, file in ipairs(libraries) do
	if file == "Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua" then coreAt = index end
	if file == "Libs/JigBoltgripToolkit/Work.lua" then
		workAt = index
		local ok, problem = pcall(assert(loadfile(addonDir .. "/" .. file)), addonName, ns)
		check("the work file loads after the core", ok, tostring(problem))
	elseif file == "Libs/JigBoltgripToolkit/Share.lua" then
		shareAt = index
		-- It takes the library as it loads. A global nothing has set yet is still a stand-in here, so the file is what counts.
		check("ChatThrottleLib loads before the kit's sharing file", throttled, "list its file above Share.lua in the TOC")
		local ok, problem = pcall(assert(loadfile(addonDir .. "/" .. file)), addonName, ns)
		check("the sharing file loads after the work file", ok, tostring(problem))
	elseif file:find("%.lua$") then
		dofile(addonDir .. "/" .. file)
		throttled = throttled or file:find("ChatThrottleLib%.lua$") ~= nil
	end
end
local debugLibraries = {}
for _, file in ipairs(libraries) do debugLibraries[#debugLibraries + 1] = debugFiles[file] and file or nil end
check("the TOC's debug block holds no library", #debugLibraries == 0, table.concat(debugLibraries, ", ") .. " would be missing from a player's build")
check("the TOC loads the kit's core, then its work file", coreAt ~= nil and workAt ~= nil and coreAt < workAt,
	"list Libs\\JigBoltgripToolkit\\JigBoltgripToolkit.lua and then Libs\\JigBoltgripToolkit\\Work.lua")
local shares = false
for _, file in ipairs(files) do
	if file:find("%.lua$") and (Read(addonDir .. "/" .. file) or ""):gsub("%-%-[^\n]*", ""):find(":NewShare%f[%W]") then shares = true end
end
check("the TOC loads the kit's sharing file when the addon shares, and only then", shares == (shareAt ~= nil),
	shares and "list Libs\\JigBoltgripToolkit\\Share.lua after Work.lua" or "nothing calls NewShare: drop Libs\\JigBoltgripToolkit\\Share.lua")
local kit = ns.toolkit or {}
-- One page and one command table per module: a second call replaces the first, so nothing is checked twice.
local pages, commandTables, characterPages = {}, {}, {}
local buildOptions, registerCommands, loadSaved = kit.BuildOptions, kit.RegisterCommands, kit.LoadSaved
local savedAsked = {}
function kit:LoadSaved(module, name, spec)
	savedAsked[name] = "SavedVariables"
	if spec.character then savedAsked[spec.character] = "SavedVariablesPerCharacter" end
	return loadSaved(self, module, name, spec)
end
function kit:BuildOptions(module, db, sections)
	pages[module.addon] = sections
	characterPages[module.addon] = module.characterOptions ~= nil
	return buildOptions(self, module, db, sections)
end
function kit:RegisterCommands(module, name, entries)
	entries = type(name) == "table" and name or entries
	commandTables[module.addon] = entries
	return registerCommands(self, module, name, entries)
end
local loaded, problem = pcall(function()
	for _, file in ipairs(files) do
		if file:find("%.lua$") and not (BUILD and debugFiles[file]) then
			assert(loadfile(addonDir .. "/" .. file))(addonName, ns)
		end
	end
	client.Loaded(addonName)
end)
check("the addon loads on the kit's stand-ins", loaded, tostring(problem))
check("the addon's start-up events run without errors on the stand-ins", #client.errors == 0,
	table.concat(client.errors, "; "))
-- Without it a player's build keeps no error and no blocked action.
check("the addon's log starts in this build", LibStub("JigBoltgripToolkit-2.0").logs[addonName] ~= nil,
	"call ns.toolkit:StartLog from a file every build loads, such as Core.lua")
for _, limit in ipairs(client.standInLimits) do
	print("SKIP a start-up handler needs a number the stand-ins cannot give: " .. limit)
end

-- A saved variable the TOC does not name is lost at every logout, with no error.
do
	local wrong = {}
	for _, name in ipairs(savedNames) do
		if not savedAsked[name] then wrong[#wrong + 1] = name .. " is in the TOC and never loaded" end
	end
	for name, scope in pairs(savedAsked) do
		if not savedNames[name] then
			wrong[#wrong + 1] = name .. " is loaded and not in the TOC"
		elseif savedNames[name] ~= scope then
			-- On the other line each character would get its own options, or all of them one character's facts.
			wrong[#wrong + 1] = name .. " belongs on the TOC's " .. scope .. " line"
		end
	end
	table.sort(wrong)
	check("the TOC names the saved variables LoadSaved is given", #wrong == 0, table.concat(wrong, "; "))
end

-- Temporary lines (docs/rules.md, "Working build"): Troubleshooting.lua names each once, `-- question <event>:
-- <question>`. An entry no line answers any more is done and goes.
do
	local written = {}
	for _, file in ipairs(files) do
		for event in (Read(addonDir .. "/" .. file) or ""):gsub("%-%-[^\n]*", ""):gmatch("%f[%w_]log%.%a+%(%s*[\"']([^\"']+)[\"']") do
			written[event] = true
		end
	end
	for event in ("\n" .. (Read(addonDir .. "/Troubleshooting.lua") or "")):gmatch("\n%s*%-%- question ([a-z][a-z0-9 ]-): %S") do
		check(("temporary line %q is still written"):format(event), written[event] == true,
			"no log call writes it: its question is answered, so delete its entry")
	end
end

-- The text with each name C_Spell.GetSpellName gave, the game's own words, as two plain ones: in game a label may read
-- "Power Word: Fortitude".
local function OwnWords(text) return (text:gsub(client.SPELL_NAME, "Spell Name")) end
-- Text checked against the named rules. A Blizzard global string (an all-caps name the stand-ins do not
-- define) is Blizzard's own words and passes; anything else that is not a string fails, so no check can
-- loop on a stand-in.
local function Text(what, text, rules)
	if text == nil then return end
	if type(text) == "table" and type(text.stubName) == "string" and text.stubName:find("^[%u_]+$") then
		check(what .. " is Blizzard's own words (" .. text.stubName .. ")", true)
		return
	end
	if type(text) ~= "string" then
		check(what .. " is text", false, "got " .. type(text))
		return
	end
	local problems = TextProblems(OwnWords(text), rules)
	check(("%s %q"):format(what, text), problems == nil, problems)
end

local ROW_KINDS = { checkbox = true, choice = true, keybinding = true }
local pageCount, commandCount = 0, 0
for addon, sections in pairs(pages) do
	pageCount = pageCount + 1
	-- ns.db holds the account's value whatever the character chose (docs/rules.md, "Saved data"). A table passed on under
	-- another name, or a key put together as it runs, is not seen here.
	for _, section in ipairs(characterPages[addon] and sections or {}) do
		for _, row in ipairs(section.place ~= "working" and section.rows or {}) do
			for _, file in ipairs(row.key and files or {}) do
				if ((Read(addonDir .. "/" .. file) or ""):gsub("%-%-[^\n]*", "") .. " "):find("ns%.db%." .. row.key .. "[^%w_]") then
					check(("option %s is read from the table CharacterSettings returned"):format(row.key), false,
						("%s reads ns.db.%s, the account's value"):format(file, row.key))
				end
			end
		end
	end
	for _, section in ipairs(sections) do
		Text("heading", section.heading, { "titleCase", "gameTerms" })
		Text("heading tooltip", section.tooltip, { "gameTerms" })
		for _, row in ipairs(section.rows) do
			check(("row kind %q"):format(tostring(row.kind)), ROW_KINDS[row.kind] == true,
				"only checkbox, choice and keybinding rows: BuildOptions builds nothing else, and the kit adds the buttons (docs/options.md, \"Allowed controls\")")
			for _, choice in ipairs(row.kind == "choice" and row.values or {}) do
				Text("choice", choice.label, { "gameTerms" })
				if section.place == "sources" then
					Text("choice " .. tostring(choice.label), choice.description, { "gameTerms", "plainTooltip", "choice" })
				else
					Text("choice " .. tostring(choice.label), choice.description, { "gameTerms", "plainTooltip" })
				end
			end
			Text("label", row.label, { "titleCase", "gameTerms", "plain" })
			Text("tooltip", row.tooltip, { "gameTerms", "plainTooltip" })
			Text("note", row.note, { "gameTerms", "plain", "note" })
		end
	end
end
for _, entries in pairs(commandTables) do
	commandCount = commandCount + 1
	for _, entry in ipairs(entries) do
		for _, field in ipairs(CommandText(entry)) do
			Text(("%scommand %s %s"):format(entry.troubleshooting and "troubleshooting " or "", tostring(entry.action), field[1]),
				entry[field[1]], field[2])
		end
	end
end

-- docs/options.md, "Checks": one line per rule, naming the rule and each page row that breaks it.
local function Str(value) return type(value) == "string" and value or nil end
local function Words(text) return select(2, text:gsub("%S+", "")) end
local function Flag(list, row, why) list[#list + 1] = ("%q %s"):format(row, why) end
-- A section whose heading is neither in the locale file nor one of Blizzard's strings is a working-build test page, whose text
-- is written in place: the rules skip it in a working build, and a player's build must not have one.
-- One of Blizzard's counts only when the addon's code names its global: "Debug" is the value of one too.
local blizzardStrings, code = {}, {}
for _, file in ipairs(files) do code[#code + 1] = Read(addonDir .. "/" .. file) or "" end
code = table.concat(code, "\n")
for name, value in pairs(dofile(kitDir .. "/tests/globalstrings.lua")) do
	if code:find(name, 1, true) and code:find("heading = " .. name .. "%f[^%w_]") then blizzardStrings[value] = true end
end
local function Named(section)
	local heading = Str(section.heading)
	return not heading or english[heading] == true or blizzardStrings[heading] == true
end
local function Released(section) return BUILD ~= nil or Named(section) end
if BUILD then
	local found = {}
	for addon, sections in pairs(pages) do
		for _, section in ipairs(sections) do
			if not Named(section) then found[#found + 1] = ("%s %q"):format(addon, section.heading) end
		end
	end
	check("a player's build has no working-build section (gate it on module.log.WORKING)", #found == 0, table.concat(found, "; "))
end
-- Each test gets (row, section, index of the row, list of problems, row name) and adds to the list.
local OPTION_RULES = {
	{ "Labels 2: a label has five words or fewer", function(row, _, _, found, name)
		local label = Str(row.label)
		if label and Words(label) > 5 then Flag(found, name, "has " .. Words(label) .. " words") end
	end },
	{ "Labels 4: a label has no colon and no end punctuation", function(row, _, _, found, name)
		local label = Str(row.label) and OwnWords(row.label)
		if label and (label:find("[:;]") or label:find("[%.!?,]$")) then Flag(found, name, "has a colon or end punctuation") end
	end },
	{ "Labels 8: a label differs from its heading", function(row, section, _, found, name)
		if Str(row.label) and row.label == Str(section.heading) then Flag(found, name, "is its heading's name") end
	end },
	{ "Headings 1: a heading has three words or fewer", function(_, section, index, found)
		local heading = Str(section.heading)
		if index == 1 and heading and Words(heading) > 3 then Flag(found, heading, "has " .. Words(heading) .. " words") end
	end },
	{ "Labels 10: a stop name has four words or fewer, in Title Case", function(row, _, _, found, name)
		for _, stop in ipairs(row.kind == "choice" and row.values or {}) do
			local label = Str(stop.label)
			if label and (Words(label) > 4 or RULES.titleCase(label)) then Flag(found, name, ("stop %q is over 4 words or not Title Case"):format(label)) end
		end
	end },
	{ "Allowed controls: a choice has 2 to 5 stops", function(row, _, _, found, name)
		if row.kind == "choice" and (#row.values < 2 or #row.values > 5) then Flag(found, name, "has " .. #row.values .. " stops") end
	end },
	{ "Tooltips 11: on one choice every stop has a description or none does", function(row, _, _, found, name)
		local described = 0
		for _, stop in ipairs(row.kind == "choice" and row.values or {}) do
			if stop.description then described = described + 1 end
		end
		if described > 0 and described < #row.values then Flag(found, name, "describes only some stops") end
	end },
	{ "Tooltips 1: a checkbox has a tooltip; a choice has a tooltip or a description on every stop", function(row, _, _, found, name)
		if row.kind == "checkbox" and not row.tooltip then Flag(found, name, "has no tooltip") end
		if row.kind == "choice" and not row.tooltip then
			for _, stop in ipairs(row.values) do
				if not stop.description then Flag(found, name, "has no tooltip and a stop without a description") return end
			end
		end
	end },
	{ "Tooltips 5, 6, 7: a tooltip is three sentences and 180 characters at most, starts with a capital and ends with a period", function(row, _, _, found, name)
		local tooltip = Str(row.tooltip)
		if tooltip and (#tooltip > 180 or not tooltip:find("^%u") or not tooltip:find("%.$")) then
			Flag(found, name, "is over 180 characters, or does not start with a capital and end with a period")
		end
		if tooltip and select(2, tooltip:gsub(SENTENCE_BREAK, "")) > 2 then Flag(found, name, "has a tooltip of more than three sentences") end
	end },
	{ "Tooltips 10: a tooltip and a note never state the default", function(row, _, _, found, name)
		for _, text in ipairs({ Str(row.tooltip) or "", Str(row.note) or "" }) do
			if text:lower():find("%f[%a]default") then Flag(found, name, "says \"default\"") end
		end
	end },
	{ "Tooltips: a tooltip does not start with its own label", function(row, _, _, found, name)
		local label, tooltip = Str(row.label), Str(row.tooltip)
		if label and tooltip and tooltip:lower():find("^" .. label:lower():gsub("%p", "%%%0") .. "%f[%A]") then
			Flag(found, name, "starts with its label")
		end
	end },
	{ "Labels 6: no text says tick, ticked or untick", function(row, section, index, found, name)
		local texts = { row.label, row.tooltip, row.note, index == 1 and section.heading or nil }
		for _, stop in ipairs(row.kind == "choice" and row.values or {}) do
			texts[#texts + 1] = stop.label
			texts[#texts + 1] = stop.description
		end
		for _, text in pairs(texts) do
			if Str(text) and text:lower():find("%f[%a]un?tick") then Flag(found, name, "says \"tick\"; a box is checked") end
		end
	end },
	{ "Notes 4: a note is one sentence", function(row, _, _, found, name)
		if Str(row.note) and RULES.oneSentence(row.note) then Flag(found, name, "has a note of more than one sentence") end
	end },
	{ "Notes 6: a keybinding row has no note or tooltip", function(row, _, _, found, name)
		if row.kind == "keybinding" and (row.note or row.tooltip) then Flag(found, name, "has a note or tooltip the row never shows") end
	end },
	{ "Dependent settings 2: a row with under follows its parent or a sibling, or its whole section is that parent's", function(row, section, _, found, name, sections)
		if not row.under then return end
		-- A pick-several section: every row is a child of one switch in a section above (docs/options.md, "Headings" 6).
		local shared = true
		for _, other in ipairs(section.rows) do
			if other.key == row.under or other.under ~= row.under then shared = false end
		end
		if shared then
			for _, above in ipairs(sections) do
				if above == section then break end
				for _, other in ipairs(above.rows) do
					if other.key == row.under and other.kind == "checkbox" then
						if other.under and other.under ~= "enabled" then Flag(found, name, "is a child of a child") end
						return
					end
				end
			end
			Flag(found, name, "has no parent switch in a section above")
			return
		end
		local parent
		for position, other in ipairs(section.rows) do
			if other.key == row.under then parent = position end
			if other == row then
				if not parent then Flag(found, name, "has its parent in another section or below it") return end
				-- A key binding sits straight after its switch, above that switch's children (docs/options.md, "Order and grouping" 4).
				local first = parent + 1
				while first < position and section.rows[first].kind == "keybinding" do first = first + 1 end
				-- The Enable checkbox is no level, so a sibling under it may have its own key and children (docs/options.md).
				local level = section.rows[parent].under
				if level and level ~= "enabled" then Flag(found, name, "is a child of a child") return end
				local siblings, afterSwitch = {}, false
				for between = first, position - 1 do
					local above = section.rows[between]
					local key = above.kind == "keybinding" and afterSwitch
					if above.under == row.under then
						siblings[above.key or above] = true
					elseif row.under ~= "enabled" or not (siblings[above.under] or key) then
						Flag(found, name, "is separated from its parent")
						return
					end
					afterSwitch = key or above.kind == "checkbox"
				end
			end
		end
	end },
	{ "Defaults 1: a checkbox and a choice have a default", function(row, _, _, found, name)
		if (row.kind == "checkbox" or row.kind == "choice") and row.default == nil then Flag(found, name, "has no default") end
	end },
}
for _, rule in ipairs(OPTION_RULES) do
	local found = {}
	for addon, sections in pairs(pages) do
		for _, section in ipairs(sections) do
			for index, row in ipairs(Released(section) and section.rows or {}) do
				local before = #found
				rule[2](row, section, index, found, tostring(Str(row.label) or row.key or row.binding), sections)
				for at = before + 1, #found do found[at] = addon .. " " .. found[at] end
			end
		end
	end
	check(rule[1], #found == 0, table.concat(found, "; "))
end
do
	local found = {}
	for addon, sections in pairs(pages) do
		local seen = {}
		for _, section in ipairs(sections) do
			for _, row in ipairs(Released(section) and section.rows or {}) do
				local label = Str(row.label)
				if label and seen[label] then Flag(found, addon .. " " .. label, "is used twice on a page") end
				if label then seen[label] = true end
			end
		end
	end
	check("Labels 8: a label is used once on a page", #found == 0, table.concat(found, "; "))
end

-- Nothing to check is a failure, not a pass: the page and commands must have been reached.
check("the addon's options page was built", pageCount > 0, "BuildOptions never ran on the stand-ins")
check("the addon's commands were registered", commandCount > 0, "RegisterCommands never ran on the stand-ins")

-- Voiced lines: every { noise = , report = } table the addon keeps.
local function VoicedLines(t, seen, found)
	if seen[t] then return end
	seen[t] = true
	if type(t.noise) == "string" and type(t.report) == "string" then found[#found + 1] = t end
	for _, value in pairs(t) do
		if type(value) == "table" and getmetatable(value) == nil then VoicedLines(value, seen, found) end
	end
end
local voiced = {}
VoicedLines(ns, {}, voiced)
local speaks = false
for _, file in ipairs(files) do
	speaks = speaks or (Read(addonDir .. "/" .. file) or ""):find(":Say%(") ~= nil
end
check("the addon's voiced lines were found", not speaks or #voiced > 0,
	"it calls Say, but keeps no { noise = , report = } table in its namespace")
for _, line in ipairs(voiced) do
	Text("voiced line", line.noise .. ". " .. line.report, { "gameTerms" })
	Text("notice", line.notice, { "oneSentence" })
	if type(line.notice) == "string" then
		check(("notice %q: words that end in a period, with no parentheses of their own"):format(line.notice),
			line.notice:find("%a.*%.$") ~= nil and not line.notice:find("[()]"))
	end
	check(("voiced %q: noise without an end mark, report in beats ending \"!\""):format(line.noise),
		not line.noise:find("[%.!?]$") and line.report:find("!$") ~= nil)
end

print(failures == 0 and "ALL CONFORMANCE CHECKS PASSED" or (failures .. " FAILED"))
os.exit(failures == 0 and 0 or 1)
