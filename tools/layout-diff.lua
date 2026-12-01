-- Prints Blizzard's profession window against our panel from a `layout` record (docs/development.md, "Working build").
-- Every number is in pixels from its pane's own top-left; differences over 1 px are flagged. The working build records each view
-- by itself ("choice", "empty", "details", "places"; LayoutViews.lua), one per view, the newest session's; no argument prints the
-- newest record of every view under its own heading. Typed records ("Profession / Recipe @ time") count as the view "typed".
--   luajit tools/layout-diff.lua <SavedVariables/RecipeVacuum.lua> [--list | view | "Engineering / Reagent Bot" | full record name]
local path, wanted = arg[1], arg[2]
assert(path, "usage: luajit tools/layout-diff.lua <SavedVariables/RecipeVacuum.lua> [--list | view | name]")
local TOLERANCE = 1
dofile(path)
local layouts = assert(RecipeVacuumDB and RecipeVacuumDB.devLayout, "no devLayout in this file; open a profession in a working build, then /reload")
local names = {}
for key in pairs(layouts) do names[#names + 1] = key end
table.sort(names, function(a, b) return (layouts[a].when or a) < (layouts[b].when or b) end)
local function ViewOf(key) return layouts[key].view or "typed" end
if wanted == "--list" then
	for _, key in ipairs(names) do print(("%-8s %s  %s"):format(ViewOf(key), tostring(layouts[key].version), key)) end
	return
end
-- The records to print: a view's newest, an exact or prefixed record name, or with no argument every view's newest.
local chosen, seen = {}, {}
for index = #names, 1, -1 do
	local key = names[index]
	local view = ViewOf(key)
	if not wanted and not seen[view] then
		seen[view] = true
		table.insert(chosen, 1, key)
	elseif wanted and not seen.found and (view == wanted or key == wanted or key:sub(1, #wanted + 3) == wanted .. " @ ") then
		seen.found = true
		chosen = { key }
	end
end
assert(#chosen > 0, "no record for " .. tostring(wanted) .. "; --list shows them")

local function Show(name, record)
print(("%s | %s | %s | build %s | view %s | scales: window %.3f, panel %.3f"):format(name, tostring(record.when), tostring(record.version),
	tostring(record.build), tostring(record.view or "typed"), record.windowScale or 0, record.panelScale or 0))
local FIELDS = { "left", "top", "width", "height", "stringWidth", "stringHeight", "lines", "fontSize", "wrapWidth", "atlasWidth", "atlasHeight",
	"sliceLeft", "sliceTop", "sliceRight", "sliceBottom" }
local TEXT = { "fontObject", "fontFlags", "justifyH", "justifyV", "atlas", "texture", "wordWrap", "sliceMode" }

local function Format(value)
	if type(value) == "number" then return ("%.1f"):format(value) end
	return value == nil and "-" or tostring(value)
end

local rows, flagged = {}, 0
for _, pair in ipairs(record.pairs) do
	local blizzard, ours = pair.blizzard or {}, pair.ours or {}
	if blizzard.missing or ours.missing then
		rows[#rows + 1] = { pair.pane, pair.measure, "(" .. (blizzard.missing and "Blizzard" or "ours") .. " missing)", "", "", "", "" }
	else
		for _, field in ipairs(FIELDS) do
			local first, second = blizzard[field], ours[field]
			if first ~= nil or second ~= nil then
				local difference = type(first) == "number" and type(second) == "number" and second - first or nil
				local flag = (difference == nil and first ~= second) or (difference and math.abs(difference) > TOLERANCE)
				flagged = flagged + (flag and 1 or 0)
				rows[#rows + 1] = { pair.pane, pair.measure, field, Format(first), Format(second),
					difference and ("%+.1f"):format(difference) or "", flag and "<<" or "" }
			end
		end
		for _, field in ipairs(TEXT) do
			local first, second = blizzard[field], ours[field]
			if first ~= nil or second ~= nil then
				local flag = first ~= second
				flagged = flagged + (flag and 1 or 0)
				rows[#rows + 1] = { pair.pane, pair.measure, field, Format(first), Format(second), "", flag and "<<" or "" }
			end
		end
	end
end

-- The edge records: art, clip, border, button and scroll-bar rects, each from its own frame's top-left (Blizzard's window, our
-- panel), y growing downward, in that frame's own scale like the rows above, so the same table reads for both. A side with no
-- such frame is blank.
local EDGE_PAIRS = {
	{ "frame", "blizzard window", "ours panel" },
	{ "window bg", "blizzard window bg", "ours panel bg" },
	{ "window nine slice", "blizzard window nine slice", "ours panel nine slice" },
	{ "list pane", "blizzard recipe list", "ours list" },
	{ "list art", "blizzard list art", "ours list art" },
	{ "list inset", "blizzard list inset", nil },
	{ "list clip", "blizzard recipe list rows", "ours list rows" },
	{ "list bar up arrow", "blizzard list bar up arrow", "ours list bar up arrow" },
	{ "list bar down arrow", "blizzard list bar down arrow", "ours list bar down arrow" },
	{ "list bar track", "blizzard list bar track", "ours list bar track" },
	{ "recipe pane", "blizzard schematic", "ours details" },
	{ "pane border", "blizzard schematic border", "ours details border" },
	{ "pane art", "blizzard schematic art", "ours details art" },
	{ "pane nine slice", "blizzard schematic nine slice", nil },
	{ "made item ring", nil, "ours made item ring" },
	{ "action button", "blizzard create button", "ours map pin" },
	{ "more places", nil, "ours more places" },
	{ "create all", "blizzard create all button", nil },
}
local function EdgeNamed(edgeName)
	for _, edge in ipairs(record.edges or {}) do
		if edge.name == edgeName and type(edge.top) == "number" then return edge end
	end
end
local function EdgeBox(edge, frame, scale)
	if not edge then return end
	return { left = (edge.left - frame.left) / scale, right = (edge.right - frame.left) / scale, top = (frame.top - edge.top) / scale,
		bottom = (frame.top - edge.bottom) / scale, width = (edge.right - edge.left) / scale, height = (edge.top - edge.bottom) / scale }
end
local blizzardFrame, oursFrame = EdgeNamed("blizzard window"), EdgeNamed("ours panel")
if blizzardFrame and oursFrame then
	for _, pair in ipairs(EDGE_PAIRS) do
		local first = EdgeBox(EdgeNamed(pair[2] or ""), blizzardFrame, record.windowScale)
		local second = EdgeBox(EdgeNamed(pair[3] or ""), oursFrame, record.panelScale)
		if first or second then
			for _, field in ipairs({ "top", "bottom", "left", "right", "width", "height" }) do
				local one, two = first and first[field], second and second[field]
				local difference = one and two and two - one or nil
				local flag = difference and math.abs(difference) > TOLERANCE
				flagged = flagged + (flag and 1 or 0)
				rows[#rows + 1] = { "edge", pair[1], field, Format(one), Format(two), difference and ("%+.1f"):format(difference) or "",
					flag and "<<" or "" }
			end
		end
	end
end

-- The gold border's inner boundary on each side, from its NineSlice pieces: the top edge's bottom, the bottom edge's top, the left
-- edge's right and the right edge's left. Each region's gap is how far it stands inside that boundary (negative: under the gold).
local SIDES = { top = { "TopEdge", "bottom" }, bottom = { "BottomEdge", "top" }, left = { "LeftEdge", "right" }, right = { "RightEdge", "left" } }
local function Inner(prefix, frame, scale)
	local inner = {}
	for side, piece in pairs(SIDES) do
		local box = EdgeBox(EdgeNamed(prefix .. " " .. piece[1]), frame, scale)
		inner[side] = box and box[piece[2]]
	end
	return inner
end
local function Gap(inner, box, side)
	if not (inner and box and inner[side]) then return end
	if side == "top" then return box.top - inner.top end
	if side == "bottom" then return inner.bottom - box.bottom end
	if side == "left" then return box.left - inner.left end
	return inner.right - box.right
end
local INNER_REGIONS = {
	{ "list clip", "blizzard recipe list rows", "ours list rows" },
	{ "list art", "blizzard list art", "ours list art" },
	{ "pane border", "blizzard schematic border", "ours details border" },
	{ "pane art", "blizzard schematic art", "ours details art" },
	{ "action button", "blizzard create button", "ours map pin" },
	{ "list bar track", "blizzard list bar track", "ours list bar track" },
}
if blizzardFrame and oursFrame then
	local blizzardInner = Inner("blizzard window nine slice", blizzardFrame, record.windowScale)
	local oursInner = Inner("ours panel nine slice", oursFrame, record.panelScale)
	for _, side in ipairs({ "top", "bottom", "left", "right" }) do
		local one, two = blizzardInner[side], oursInner[side]
		if one or two then
			local difference = one and two and two - one or nil
			rows[#rows + 1] = { "inner", "gold border inner " .. side, "position", Format(one), Format(two),
				difference and ("%+.1f"):format(difference) or "", "" }
		end
	end
	for _, region in ipairs(INNER_REGIONS) do
		local first = EdgeBox(EdgeNamed(region[2]), blizzardFrame, record.windowScale)
		local second = EdgeBox(EdgeNamed(region[3]), oursFrame, record.panelScale)
		for _, side in ipairs({ "top", "bottom", "left", "right" }) do
			local one, two = Gap(blizzardInner, first, side), Gap(oursInner, second, side)
			if one or two then
				local difference = one and two and two - one or nil
				local flag = difference and math.abs(difference) > TOLERANCE
				flagged = flagged + (flag and 1 or 0)
				rows[#rows + 1] = { "inner", region[1] .. " to inner " .. side, "gap", Format(one), Format(two),
					difference and ("%+.1f"):format(difference) or "", flag and "<<" or "" }
			end
		end
	end
end

local widths = { 0, 0, 0, 0, 0, 0, 0 }
local header = { "pane", "measure", "field", "Blizzard", "ours", "diff px", "" }
table.insert(rows, 1, header)
for _, row in ipairs(rows) do
	for column, text in ipairs(row) do widths[column] = math.max(widths[column], #text) end
end
for _, row in ipairs(rows) do
	local cells = {}
	for column, text in ipairs(row) do cells[column] = text .. (" "):rep(widths[column] - #text) end
	print((table.concat(cells, "  "):gsub("%s+$", "")))
end
print(("%d flagged (difference over %d px, or text that differs)"):format(flagged, TOLERANCE))
end
for index, key in ipairs(chosen) do
	if index > 1 then print() end
	Show(key, layouts[key])
end
