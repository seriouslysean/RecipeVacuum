local addonName, ns = ...
local L = ns.L

-- Player commands. One table drives the chat help and the Commands rows.
ns.commands = ns.commands or {}
table.insert(ns.commands, 1, { action = "export", label = L["Copy Recipe Sources"], button = CALENDAR_COPY_EVENT,
	description = L["Copy every recipe source you have found"], run = function()
	ns.ExportFinds()
end })

-- The toolkit's source row.
function ns.LevelRow()
	return ns.toolkit:SourceRows(ns.module, ns.options, { label = L["Track Recipes From"],
		self = L["Only track recipes you find yourself."],
		friends = L["Track recipes you, your party, your guild and your friends find."],
		shareNote = L["Your finds and their locations are shared with party, guild and friends."],
		onChange = ns.SourcesChanged })
end

-- What a log's `state` line says: the choices that decide what is recorded, listed and announced.
function ns.module.state()
	local options, hidden = ns.options, {}
	for _, filter in ipairs(ns.LIST_FILTERS or {}) do
		if not ns.ListFilter(filter.key) then hidden[#hidden + 1] = filter.key end
	end
	return "level", options.sourceLevel, "alerts", options.alertLevel, "personal", options.selfFound, "open_map", options.openMap,
		"mark_known", options.markKnown,
		"filters_off", #hidden > 0 and table.concat(hidden, ",") or "none"
end

function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	toolkit:BuildOptions(module, ns.options, {
		{ heading = L["Recipe Sources"], place = "sources", rows = { ns.LevelRow() } },
		{ heading = L["Personal Finds"], place = "features", rows = {
			{ kind = "checkbox", key = "selfFound", label = L["Track Personal Finds"], default = true,
				tooltip = L["Remember the trainers, vendors, quests and loot you see across your account."] },
			{ kind = "choice", key = "alertLevel", label = L["Chat Alerts"], default = ns.ALERT.SOURCES,
				tooltip = L["Controls which recipes show a message in chat."],
				values = {
					{ value = ns.ALERT.OFF, label = NONE, description = L["Do not show messages for any recipes."] },
					{ value = ns.ALERT.SOURCES, label = L["Sources"], description = L["Only show messages for recipes with a new source."] },
					{ value = ns.ALERT.SIGHTINGS, label = L["Sightings"],
						description = L["Show messages for new sources, and for recipes seen in bags, banks, mail, trades, auctions and linked professions."] },
					{ value = ns.ALERT.ALL, label = L["Everything"], description = L["Show messages for all recipes, including those linked in chat."] },
				} },
			{ kind = "checkbox", key = "openMap", label = L["Open Map With Pin"], default = true,
				tooltip = L["Automatically open the World Map when Map Pin marks a place."], onChange = function() ns.RedrawDetail() end },
		} },
		{ heading = L["Vendors"], place = "features", rows = {
			{ kind = "checkbox", key = "markKnown", label = L["Mark Recipes at Vendors"], default = true,
				tooltip = L["Display a green check on recipes you know, and a yellow check on recipes in your bags or bank."], onChange = ns.MarkKnownRecipes },
		} },
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end
