-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- AceLocale-3.0: the key is the English text, and `true` means "the key as written". Only player text is
-- here (docs/development.md, "Translations").
local addonName = ...
local L = LibStub("AceLocale-3.0"):NewLocale(addonName, "enUS", true)

-- The voiced line (Voice.lua): noise, then the report.
L["whirs and rattles"] = true
L["Extraction complete! %d new recipe siphoned from %s!"] = true
L["Extraction complete! %d new recipe siphoned from %s! %d unknown origin pinpointed!"] = true
L["Extraction complete! %d new recipes siphoned from %s! %d unknown origin pinpointed!"] = true
L["Extraction complete! %d new recipes siphoned from %s! %d unknown origins pinpointed!"] = true
L["Extraction complete! %d new recipes siphoned from %s!"] = true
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
L["%d recipe seen in a linked profession!"] = true
L["%d recipes seen in a linked profession!"] = true
L["%d recipe heard in public chat!"] = true
L["%d recipes heard in public chat!"] = true
L["%d recipe heard from your group!"] = true
L["%d recipes heard from your group!"] = true
L["%d recipe heard from your guild!"] = true
L["%d recipes heard from your guild!"] = true
L["%d recipe heard in whispers!"] = true
L["%d recipes heard in whispers!"] = true
L["%d recipe heard nearby!"] = true
L["%d recipes heard nearby!"] = true
L["Coordinates locked! %s triangulated in %s! %s deployed!"] = true
L["Coordinates locked! %s triangulated! %s deployed!"] = true
L["Hostiles detected! Refusing to triangulate under fire!"] = true

-- Panel (Panel.lua)
L["Skill %d to %d"] = true
L["[%d]"] = true
L["%d / %d discovered"] = true
L["%d discovered"] = true
L["No recipes discovered yet"] = true
L["Visit a trainer or vendor to discover recipes."] = true
L["Recipes you have found and can still learn in this profession."] = true
L["Recipes you have found, out of those Recipe Vacuum knows you can still learn."] = true
L["Reagents"] = true
L["Press to mark this place on your map."] = true
L["dev"] = true

-- Options (Settings.lua)
L["Recipe Sources"] = true
L["Track Recipes From"] = true
L["Solo Self Found"] = true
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
L["Recipe Vacuum logs data while you play that can be sent with any bug reports to help fix any issues."] = true
L["Tracks only recipes you see for yourself."] = true
L["Share My Finds"] = true
L["Sends what you find to party, guild and friends who use Recipe Vacuum."] = true
L["Others can tell your characters are one player, and see where you found drops and fish."] = true
L["Personal Finds"] = true
L["Track Personal Finds"] = true
L["Remembers the trainers, vendors, quests and loot this character sees, for all your characters."] = true
L["Show Chat Alerts"] = true

-- Commands (Settings.lua)
L["Copy the recipe sources you found"] = true
L["Export Recipe Sources"] = true
L["Export"] = true
L["Opens a window of every recipe source you found, ready to copy."] = true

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

-- The rank mark's tooltip (Ranks.lua)
L["Click to pin the first of %d places."] = true

-- Chat (Core.lua)
