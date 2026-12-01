-- GPL-3.0 with additional terms under section 7: README.md, "License".

local addonName, ns = ...
local L = ns.L


-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the Commands rows.
ns.commands = ns.commands or {}
table.insert(ns.commands, 1, { action = "export", label = L["Export Recipe Sources"], button = L["Export"],
	description = L["Copy the recipe sources you found"],
	note = L["Opens a window of every recipe source you found, ready to copy."], run = function()
	ns.ExportFinds()
end })

-- The kit's two source rows; Recipe Vacuum names what it tracks (the toolkit's docs/standards.md, "Options"). Public is not
-- among them while no data ships, so the kit loads a saved Public as Friends (docs/data.md, "Levels").
function ns.LevelRows()
	return ns.toolkit:SourceRows(ns.module, ns.options, { label = L["Track Recipes From"],
		self = L["Tracks only recipes you see for yourself."], friends = true,
		shareTooltip = L["Sends what you find to party, guild and friends who use Recipe Vacuum."],
		shareNote = L["Others can tell your characters are one player, and see where you found drops and fish."],
		onChange = function()
			ns.ChoiceMade()
			ns.SourcesChanged()
		end })
end

-- Called once saved variables load. Sections follow Blizzard's pages; labels are capitalized as Blizzard's are.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	local level, shareFinds = ns.LevelRows()
	toolkit:BuildOptions(module, ns.options, {
		{ heading = L["Recipe Sources"], place = "sources", rows = { level, shareFinds } },
		{ heading = L["Personal Finds"], place = "features", rows = {
			{ kind = "checkbox", key = "selfFound", label = L["Track Personal Finds"], default = true,
				tooltip = L["Remembers the trainers, vendors, quests and loot this character sees, for all your characters."] },
			{ kind = "checkbox", key = "announceNewFinds", label = L["Show Chat Alerts"], default = true, under = "selfFound",
				tooltip = L["Prints a message in chat for new recipes and map pins."] },
			{ kind = "choice", key = "alertLevel", label = L["Alert Me About"], default = ns.ALERT.SOURCES, under = "announceNewFinds",
				tooltip = L["Choose which recipes get a message in chat."],
				values = {
					{ value = ns.ALERT.SOURCES, label = L["Sources"], description = L["Recipes with a new source."] },
					{ value = ns.ALERT.SIGHTINGS, label = L["Sightings"],
						description = L["Also recipes seen in bags, banks, mail, trades and the auction house."] },
					{ value = ns.ALERT.ALL, label = L["Everything"], description = L["Also recipes linked in chat."] },
				} },
			{ kind = "checkbox", key = "openMap", label = L["Open Map With Pin"], default = true,
				tooltip = L["Opens the map when Map Pin marks a place."], onChange = function() ns.RedrawDetail() end },
		} },
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end

-- The game's addon menu calls these three global names, read from the TOC (Blizzard_Minimap/Mainline/AddonCompartment.lua,
-- RegisterAddons), with the addon's name first; docs/client-notes.md, "Addon menu". It runs our code insecurely by design
-- (`forceinsecure`), so a press only opens our own options page by the kit's path and never selects Blizzard's frames.
function RecipeVacuum_OnAddonCompartmentClick()
	if InCombatLockdown() then return end
	ns.toolkit:OpenOptions(ns.module)
end

function RecipeVacuum_OnAddonCompartmentEnter(_, button)
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ns.module.title)
	GameTooltip:Show()
end

function RecipeVacuum_OnAddonCompartmentLeave()
	GameTooltip_Hide()
end
