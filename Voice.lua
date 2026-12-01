-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

-- Every line the Vacuum says; read docs/voice.md before adding one.
ns.voice = {
	-- The library puts "Boltgrip's Recipe Vacuum" before the noise and the period after it.
	-- Report arguments: count, who or where.
	intake = { noise = L["whirs and rattles"], report = L["Extraction complete! %d sources siphoned from %s!"],
		reportOne = L["Extraction complete! %d source siphoned from %s!"] },
	-- When recipes only seen before have their first source.
	-- Arguments: count, who or where, how many of them.
	intakeLocated = { noise = L["whirs and rattles"],
		report = L["Extraction complete! %d sources siphoned from %s! %d entries traced!"],
		reportOne = L["Extraction complete! %d source siphoned from %s! %d entry traced!"] },
	-- The count picks the first word's number, so the second's needs a line of its own.
	intakeLocatedOne = { noise = L["whirs and rattles"],
		report = L["Extraction complete! %d sources siphoned from %s! %d entry traced!"] },
	-- Other players' finds brought sources the player did not hold; said at the next transition.
	-- Argument: count.
	shared = { noise = L["whirs and rattles"], report = L["Signal received! %d sources siphoned from friends!"],
		reportOne = L["Signal received! %d source siphoned from friends!"] },
	-- The same, when recipes only seen before have their first source. Arguments: count, how many of them.
	sharedLocated = { noise = L["whirs and rattles"],
		report = L["Signal received! %d sources siphoned from friends! %d entries traced!"],
		reportOne = L["Signal received! %d source siphoned from friends! %d entry traced!"] },
	sharedLocatedOne = { noise = L["whirs and rattles"],
		report = L["Signal received! %d sources siphoned from friends! %d entry traced!"] },
	-- When the last of the bags, auction house, bank, trade or mail closes on recipes first seen
	-- while it was open, for a profession the character has. Argument: count.
	seenBags = { noise = L["whirs and rattles"], report = L["%d recipes seen in your bags!"], reportOne = L["%d recipe seen in your bags!"] },
	seenBank = { noise = L["whirs and rattles"], report = L["%d recipes seen at the bank!"], reportOne = L["%d recipe seen at the bank!"] },
	seenGuildbank = { noise = L["whirs and rattles"], report = L["%d recipes seen at the guild bank!"],
		reportOne = L["%d recipe seen at the guild bank!"] },
	seenAuction = { noise = L["whirs and rattles"], report = L["%d recipes seen at the auction house!"],
		reportOne = L["%d recipe seen at the auction house!"] },
	seenTrade = { noise = L["whirs and rattles"], report = L["%d recipes seen in a trade!"], reportOne = L["%d recipe seen in a trade!"] },
	seenMail = { noise = L["whirs and rattles"], report = L["%d recipes seen in the mail!"], reportOne = L["%d recipe seen in the mail!"] },
	-- Another player's profession, linked or a guild member's;
	-- said when it closes or at the next transition.
	seenLinked = { noise = L["whirs and rattles"], report = L["%d recipes seen in a linked profession!"],
		reportOne = L["%d recipe seen in a linked profession!"] },
	-- Recipes linked in chat, by where they were heard; said at the player's next transition.
	heardChannel = { noise = L["whirs and rattles"], report = L["%d recipes heard in public chat!"],
		reportOne = L["%d recipe heard in public chat!"] },
	heardGroup = { noise = L["whirs and rattles"], report = L["%d recipes heard from your group!"],
		reportOne = L["%d recipe heard from your group!"] },
	heardGuild = { noise = L["whirs and rattles"], report = L["%d recipes heard from your guild!"],
		reportOne = L["%d recipe heard from your guild!"] },
	heardWhisper = { noise = L["whirs and rattles"], report = L["%d recipes heard in whispers!"], reportOne = L["%d recipe heard in whispers!"] },
	heardNearby = { noise = L["whirs and rattles"], report = L["%d recipes heard nearby!"], reportOne = L["%d recipe heard nearby!"] },
	-- Arguments: who, where, and the game's own pin link, which sets the pin again from chat.
	pinned = { noise = L["whirs and rattles"], report = L["Coordinates locked! %s triangulated in %s! %s deployed!"] },
	-- The same for a source with no name. Arguments: where, the link.
	pinnedPlace = { noise = L["whirs and rattles"], report = L["Coordinates locked! %s triangulated! %s deployed!"] },
	-- Once a session, when combat starts on a recipe whose Map Pin greys out.
	underFire = { noise = L["whirs and rattles"], report = L["Hostiles detected! Refusing to triangulate under fire!"] },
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
