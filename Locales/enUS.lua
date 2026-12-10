-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- AceLocale-3.0: the key is the English text, and `true` means "the key as written". Only player text is here.
local addonName = ...
local L = LibStub("AceLocale-3.0"):NewLocale(addonName, "enUS", true)

-- The voiced line (Voice.lua): noise, then the report.
L["whirs and rattles"] = true
L["Extraction complete! %d source siphoned from %s!"] = true
L["Extraction complete! %d source siphoned from %s! %d entry traced!"] = true
L["Extraction complete! %d sources siphoned from %s! %d entry traced!"] = true
L["Extraction complete! %d sources siphoned from %s! %d entries traced!"] = true
L["Extraction complete! %d sources siphoned from %s!"] = true
L["Extraction complete! %d source siphoned in %s!"] = true
L["Extraction complete! %d source siphoned in %s! %d entry traced!"] = true
L["Extraction complete! %d sources siphoned in %s! %d entry traced!"] = true
L["Extraction complete! %d sources siphoned in %s! %d entries traced!"] = true
L["Extraction complete! %d sources siphoned in %s!"] = true
L["Signal received! %d source siphoned from friends!"] = true
L["Signal received! %d source siphoned from friends! %d entry traced!"] = true
L["Signal received! %d sources siphoned from friends! %d entry traced!"] = true
L["Signal received! %d sources siphoned from friends! %d entries traced!"] = true
L["Signal received! %d sources siphoned from friends!"] = true
L["Analysis complete! %d source identified in %s!"] = true
L["Analysis complete! %d sources identified in %s!"] = true
L["%d recipe seen in your bags!"] = true
L["%d recipes seen in your bags!"] = true
L["%d recipe seen at the bank!"] = true
L["%d recipes seen at the bank!"] = true
L["%d recipe seen at the guild bank!"] = true
L["%d recipes seen at the guild bank!"] = true
L["%d recipe seen at the auction house!"] = true
L["%d recipes seen at the auction house!"] = true
L["%d recipe seen in a trade!"] = true
L["%d recipes seen in a trade!"] = true
L["%d recipe seen in the mail!"] = true
L["%d recipes seen in the mail!"] = true
L["%d recipe read from another crafter!"] = true
L["%d recipes read from another crafter!"] = true
L["%d recipe heard in public chat!"] = true
L["%d recipes heard in public chat!"] = true
L["%d recipe heard from your group!"] = true
L["%d recipes heard from your group!"] = true
L["%d recipe heard from your guild!"] = true
L["%d recipes heard from your guild!"] = true
L["%d recipe whispered to you!"] = true
L["%d recipes whispered to you!"] = true
L["%d recipe heard nearby!"] = true
L["%d recipes heard nearby!"] = true
L["Coordinates locked! %s triangulated in %s! %s deployed!"] = true
L["Coordinates locked! %s triangulated! %s deployed!"] = true
L["Hostiles detected! Refusing to triangulate under fire!"] = true
L["sputters and grinds"] = true
L["clicks rapidly"] = true
L["Malfunction detected! Saved entries unreadable! Backed up and starting over!"] = true
L["Mismatch detected! Saved entries are calibrated for the latest Recipe Vacuum! Upgrade required!"] = true

-- Panel (Panel.lua, List.lua, Details.lua)
L["Skill %d to %d"] = true
L["[%d]"] = true
L["%d %s"] = true
L["No recipes discovered yet"] = true
L["Visit a trainer or vendor to discover recipes."] = true
L["Recipes you have found and can still learn in this profession."] = true
L["Press to mark this place on your map."] = true
L["dev"] = true

-- Options (Settings.lua)
L["Recipe Sources"] = true
L["Track Recipes From"] = true
L["Alert Me About"] = true
L["Choose which recipes get a message in chat."] = true
L["Sources"] = true
L["Sightings"] = true
L["Everything"] = true
L["Recipes with a new source."] = true
L["Also recipes seen in bags, banks, mail, trades and the auction house."] = true
L["Also recipes linked in chat."] = true
L["Open Map With Pin"] = true
L["Opens the map when Map Pin marks a place."] = true
L["Prints a message in chat for new recipes and map pins."] = true
L["Self Found"] = true
L["Track recipes from"] = true
L["You and your friends"] = true
L["Your characters"] = true
L["Recommended"] = true
L["Tracks only recipes you see for yourself."] = true
L["Sends what you find to party, guild and friends who use Recipe Vacuum."] = true
L["Others can tell your characters are one player, and see where you found drops and fish."] = true
L["Personal Finds"] = true
L["Track Personal Finds"] = true
L["Remembers the trainers, vendors, quests and loot this character sees, for all your characters."] = true
L["Show Chat Alerts"] = true

-- Commands (Settings.lua)
L["Copy the recipe sources you found"] = true
L["Copy Recipe Sources"] = true
L["Opens a window of every recipe source you found, ready to copy."] = true
L["Show the recipe panel"] = true
L["Show Recipe Panel"] = true

-- Tooltips (Sources.lua)
L["Trainer"] = true
L["Zone Drop"] = true
L["Seen %d time"] = true
L["Seen %d times"] = true
L["from %d creature"] = true
L["from %d creatures"] = true
L["in %d zone"] = true
L["in %d zones"] = true
L["and %d more"] = true

-- Chat (Core.lua)
