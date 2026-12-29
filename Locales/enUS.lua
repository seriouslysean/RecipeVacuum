-- AceLocale-3.0: the key is the English text, and `true` means "the key as written". Only player text is here.
local addonName = ...
local L = LibStub("AceLocale-3.0"):NewLocale(addonName, "enUS", true)

-- The voiced line (Voice.lua): noise, then the report.
L["whirs and rattles"] = true
L["Extraction complete! %d source siphoned from %s!"] = true
L["Extraction complete! %d source siphoned from %s! %d recipe traced!"] = true
L["Extraction complete! %d sources siphoned from %s! %d recipe traced!"] = true
L["Extraction complete! %d sources siphoned from %s! %d recipes traced!"] = true
L["Extraction complete! %d sources siphoned from %s!"] = true
L["Extraction complete! %d source siphoned in %s!"] = true
L["Extraction complete! %d source siphoned in %s! %d recipe traced!"] = true
L["Extraction complete! %d sources siphoned in %s! %d recipe traced!"] = true
L["Extraction complete! %d sources siphoned in %s! %d recipes traced!"] = true
L["Extraction complete! %d sources siphoned in %s!"] = true
L["Signal received! %d source siphoned from friends!"] = true
L["Signal received! %d source siphoned from friends! %d recipe traced!"] = true
L["Signal received! %d sources siphoned from friends! %d recipe traced!"] = true
L["Signal received! %d sources siphoned from friends! %d recipes traced!"] = true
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
L["Hostile contact detected! Refusing to triangulate under fire!"] = true
L["sputters and grinds"] = true
L["clicks rapidly"] = true
L["Newer model detected! Upgrade available!"] = true
L["Malfunction detected! Memory banks unreadable! Your recipe finds have been reset!"] = true
L["Mismatch detected! Memory banks tuned to a newer model! Upgrade to resume storing finds!"] = true

-- Panel (Panel.lua, List.lua, Details.lua)
L["Skill %d to %d"] = true
L["[%d]"] = true
L["%d %s"] = true
L["No recipes found yet"] = true
L["Visit a trainer or vendor to find recipes."] = true
L["Recipes you have found and can still learn in this profession."] = true
L["Press to mark this place on your map."] = true

-- Options (Settings.lua)
L["Recipe Sources"] = true
L["Track Recipes From"] = true
L["Chat Alerts"] = true
L["Controls which recipes show a message in chat."] = true
L["Sources"] = true
L["Sightings"] = true
L["Everything"] = true
L["Do not show messages for any recipes."] = true
L["Only show messages for recipes with a new source."] = true
L["Show messages for new sources, and for recipes seen in bags, banks, mail, trades, auctions and linked professions."] = true
L["Show messages for all recipes, including those linked in chat."] = true
L["Open Map With Pin"] = true
L["Automatically open the World Map when Map Pin marks a place."] = true
L["Only track recipes you find yourself."] = true
L["Track recipes you, your party, your guild and your friends find."] = true
L["Your finds and their locations are shared with party, guild and friends."] = true
L["Personal Finds"] = true
L["Track Personal Finds"] = true
L["Remember the trainers, vendors, quests and loot you see across your account."] = true
L["Vendors"] = true
L["Mark Recipes at Vendors"] = true
L["Display a green check on recipes you know, and a yellow check on recipes in your bags or bank."] = true

-- Commands (Settings.lua)
L["Copy every recipe source you have found"] = true
L["Copy Recipe Sources"] = true

-- Tooltips (Sources.lua)
L["Trainer"] = true
L["Several"] = true
L["Many"] = true
L["Seen in %d areas"] = true
L["Seen in %d zones"] = true
L["Seen in %d zones on %d continents"] = true
L["and %d more"] = true
L["Limited stock"] = true
