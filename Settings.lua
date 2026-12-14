local addonName, ns = ...
local L = ns.L

-- Player commands. One table drives the chat help and the Commands rows.
ns.commands = ns.commands or {}
table.insert(ns.commands, 1, { action = "export", label = L["Copy Recipe Sources"], button = CALENDAR_COPY_EVENT,
	description = L["Copy the recipe sources you found"],
	note = L["Opens a window of every recipe source you found, ready to copy."], run = function()
	ns.ExportFinds()
end })

-- The kit's two source rows. Public is not among them while no
-- data ships, so the kit loads a saved Public as Friends.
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

-- What a log's `state` line says: the choices that decide what is recorded, listed and announced.
function ns.module.state()
	local options, hidden = ns.options, {}
	for _, filter in ipairs(ns.LIST_FILTERS or {}) do
		if not ns.ListFilter(filter.key) then hidden[#hidden + 1] = filter.key end
	end
	return "level", options.sourceLevel, "alerts", options.alertLevel, "personal", options.selfFound, "open_map", options.openMap,
		"filters_off", #hidden > 0 and table.concat(hidden, ",") or "none"
end

function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	local level, shareFinds = ns.LevelRows()
	toolkit:BuildOptions(module, ns.options, {
		{ heading = L["Recipe Sources"], place = "sources", rows = { level, shareFinds } },
		{ heading = L["Personal Finds"], place = "features", rows = {
			{ kind = "checkbox", key = "selfFound", label = L["Track Personal Finds"], default = true,
				tooltip = L["Remembers the trainers, vendors, quests and loot you see, for all your characters."] },
			{ kind = "choice", key = "alertLevel", label = L["Chat Alerts"], default = ns.ALERT.SOURCES,
				tooltip = L["Controls which recipes get a message in chat."],
				values = {
					{ value = ns.ALERT.OFF, label = NONE, description = L["Never show a message in chat."] },
					{ value = ns.ALERT.SOURCES, label = L["Sources"], description = L["Show recipes with a new source."] },
					{ value = ns.ALERT.SIGHTINGS, label = L["Sightings"],
						description = L["Also show recipes seen in bags, banks, mail, trades and the auction house."] },
					{ value = ns.ALERT.ALL, label = L["Everything"], description = L["Also show recipes linked in chat."] },
				} },
			{ kind = "checkbox", key = "openMap", label = L["Open Map With Pin"], default = true,
				tooltip = L["Opens the World Map when Map Pin marks a place."], onChange = function() ns.RedrawDetail() end },
		} },
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end

-- The game's addon menu calls these globals, named in the TOC, with the
-- addon's name first. It runs them insecurely by design, so a press only
-- opens our own options page and never selects Blizzard's frames.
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
