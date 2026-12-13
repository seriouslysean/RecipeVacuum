local _, ns = ...
local L = ns.L
local NOISE = L["whirs and rattles"]

-- Every line the Vacuum says; read docs/voice.md before adding one.
ns.voice = {
	-- The library puts "Boltgrip's Recipe Vacuum" before the noise and the period after it.
	-- Report arguments: count, who gave them.
	intake = { noise = NOISE, report = L["Extraction complete! %d sources siphoned from %s!"],
		reportOne = L["Extraction complete! %d source siphoned from %s!"] },
	-- When recipes only seen before have their first source.
	-- Arguments: count, who gave them, how many of them.
	intakeLocated = { noise = NOISE,
		report = L["Extraction complete! %d sources siphoned from %s! %d entries traced!"],
		reportOne = L["Extraction complete! %d source siphoned from %s! %d entry traced!"] },
	-- The count picks the first word's number, so the second's needs a line of its own.
	intakeLocatedOne = { noise = NOISE,
		report = L["Extraction complete! %d sources siphoned from %s! %d entry traced!"] },
	-- The same three, when the slot is a place and not a giver: "from" a giver, "in" a place, as Blizzard's own strings
	-- say (docs/voice.md, "In and from"). Arguments: count, where[, how many of them].
	intakeIn = { noise = NOISE, report = L["Extraction complete! %d sources siphoned in %s!"],
		reportOne = L["Extraction complete! %d source siphoned in %s!"] },
	intakeInLocated = { noise = NOISE,
		report = L["Extraction complete! %d sources siphoned in %s! %d entries traced!"],
		reportOne = L["Extraction complete! %d source siphoned in %s! %d entry traced!"] },
	intakeInLocatedOne = { noise = NOISE,
		report = L["Extraction complete! %d sources siphoned in %s! %d entry traced!"] },
	-- Other players' finds added sources to the shared layer; said at the next transition.
	-- Argument: count.
	shared = { noise = NOISE, report = L["Signal received! %d sources siphoned from friends!"],
		reportOne = L["Signal received! %d source siphoned from friends!"] },
	-- The same, when recipes only seen before have their first source. Arguments: count, how many of them.
	sharedLocated = { noise = NOISE,
		report = L["Signal received! %d sources siphoned from friends! %d entries traced!"],
		reportOne = L["Signal received! %d source siphoned from friends! %d entry traced!"] },
	sharedLocatedOne = { noise = NOISE,
		report = L["Signal received! %d sources siphoned from friends! %d entry traced!"] },
	-- A dungeon's creatures, hidden inside, named by their lookups outside: the sources its drop lines counted from them,
	-- said at the first transition once its lookups end. Arguments: count, the dungeon.
	identified = { noise = NOISE, report = L["Analysis complete! %d sources identified in %s!"],
		reportOne = L["Analysis complete! %d source identified in %s!"] },
	-- When the last of the bags, auction house, bank, trade or mail closes on recipes first seen
	-- while it was open, for a profession the character has. Argument: count.
	seenBags = { noise = NOISE, report = L["%d recipes seen in your bags!"], reportOne = L["%d recipe seen in your bags!"] },
	seenBank = { noise = NOISE, report = L["%d recipes seen at the bank!"], reportOne = L["%d recipe seen at the bank!"] },
	seenGuildbank = { noise = NOISE, report = L["%d recipes seen at the guild bank!"],
		reportOne = L["%d recipe seen at the guild bank!"] },
	seenAuction = { noise = NOISE, report = L["%d recipes seen at the auction house!"],
		reportOne = L["%d recipe seen at the auction house!"] },
	seenTrade = { noise = NOISE, report = L["%d recipes seen in a trade!"], reportOne = L["%d recipe seen in a trade!"] },
	seenMail = { noise = NOISE, report = L["%d recipes seen in the mail!"], reportOne = L["%d recipe seen in the mail!"] },
	-- Another player's profession, linked or a guild member's;
	-- said when it closes or at the next transition.
	seenLinked = { noise = NOISE, report = L["%d recipes read from another crafter!"],
		reportOne = L["%d recipe read from another crafter!"] },
	-- Recipes linked in chat, by where they were heard; said at the player's next transition.
	heardChannel = { noise = NOISE, report = L["%d recipes heard in public chat!"],
		reportOne = L["%d recipe heard in public chat!"] },
	heardGroup = { noise = NOISE, report = L["%d recipes heard from your group!"],
		reportOne = L["%d recipe heard from your group!"] },
	heardGuild = { noise = NOISE, report = L["%d recipes heard from your guild!"],
		reportOne = L["%d recipe heard from your guild!"] },
	heardWhisper = { noise = NOISE, report = L["%d recipes whispered to you!"], reportOne = L["%d recipe whispered to you!"] },
	heardNearby = { noise = NOISE, report = L["%d recipes heard nearby!"], reportOne = L["%d recipe heard nearby!"] },
	-- Arguments: who, where, and the game's own pin link, which sets the pin again from chat.
	pinned = { noise = NOISE, report = L["Coordinates locked! %s triangulated in %s! %s deployed!"] },
	-- The same for a source with no name. Arguments: where, the link.
	pinnedPlace = { noise = NOISE, report = L["Coordinates locked! %s triangulated! %s deployed!"] },
	-- A saved variable that was not a table, backed up and started again; said by the kit at the login that repairs it.
	savedRepaired = { noise = L["sputters and grinds"], report = L["Malfunction detected! Saved entries unreadable! Backed up and starting over!"] },
	-- A save from a newer version, left as it is; said by the kit at each login while it is there.
	savedNewer = { noise = L["clicks rapidly"], report = L["Mismatch detected! Saved entries are calibrated for the latest Recipe Vacuum! Upgrade required!"] },
	-- Once a session, when a shared find was recorded by a newer release; Chat Alerts does not turn it off.
	newerRelease = { noise = L["clicks rapidly"], report = L["Newer model detected! Upgrade available!"] },
	-- Once a session, when combat starts on a recipe whose Map Pin greys out.
	underFire = { noise = NOISE, report = L["Hostiles detected! Refusing to triangulate under fire!"] },
}

--@debug@
-- The development commands' lines (Troubleshooting.lua).
ns.voice.scanBusy = "Scan in progress! Stand clear!"
ns.voice.scanStart = "Scanners engaged! Sweeping %s schemata!" -- profession
ns.voice.scanDone = "Analysis complete! %d of %d unlearned %s recipes traced to their recipe items in %.1f s!"
ns.voice.scanNoWindow = "Scan aborted! No profession window detected!"
ns.voice.scanBadCount = "Scan aborted! Item count exceeds tolerances!"
ns.voice.scanFailed = "Scan aborted! Malfunction: %s!" -- the error
ns.voice.perfWindow = "Diagnostics complete! Profession window ready in %s!" -- time or "no sample"
ns.voice.perfScan = "Last scan logged! %s in %.1f s: item walk %.0f ms over %.1f s for %d IDs!"
ns.voice.perfRequests = "Item requests logged! %d sent, %d answered in %.1f s! Report built in %.1f ms!"
ns.voice.perfNoScan = "No scan on record!"
ns.voice.noSample = "no sample"
--@end-debug@
