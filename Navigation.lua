local _, ns = ...

-- Right from a row goes to the details and left from the details back to the row, through
-- Blizzard's jump overrides, which hold only out of combat (docs/design.md, "Gamepad").
ns.NavigationMixin = {}

function ns.NavigationMixin:Init(parent)
	self.panel = parent
	self.set = {} -- [frame] = { [direction] = target }
	self.mark = {} -- [frame] = { [direction] = the last collection that wanted it }
	self.run = 0 -- the collection under way or last done
	self.pending = false -- a change waited for the end of combat
	self.combat = InCombatLockdown()
	-- An item index, not a frame (it may be back in the pool); the way back leads to it or the nearest.
	self.lastFocused = false
	self.rowFocused = false -- the cursor was on a row of this profession's list, or its pick came back; until then the way in is a heading
	-- Entering the panel is the game's own nearest-button search, and nothing of
	-- ours moves the cursor after it lands. While the cursor is outside, the made
	-- item, the filter arrow and every list frame but the way in are marked ignored so the search lands only there.
	self.zone = "outside" -- outside, list, details, places (Map Pin's list) or filters (the filter arrow's)
	self.excluded = {} -- [frame] = true while marked ignored for being outside
	self.queued = {} -- frames made in combat, prepared once it ends
	self.marked, self.keep, self.ms = false, "none", 0 -- what the last ApplyIgnore did
	self.holding, self.stickAt = false, false -- the stick's scroll frame is ours; which of ours it points at
	self.hints = {} -- [list or details] = the right-stick hint on that scroll bar's thumb
	self.created = false -- frames were adopted since Blizzard's button list was read
	self.refreshedAt, self.refreshMs = false, 0
	self.toggleAdded = false
	self.at = false -- the stop the cursor is on, as it last entered one of ours
	self.arrowFrom = false -- the list stop the cursor left for the arrow: { frame, recipe, band }; a pooled frame may show another row
	self.RunSync = function() self:Sync() end
	self.RunEvaluate = function() self:Evaluate() end
end

-- Nothing navigation-related is set or cleared in combat; a change waits for PLAYER_REGEN_ENABLED.
function ns.NavigationMixin:Deferred()
	if not InCombatLockdown() then return false end
	self.pending = true
	return true
end

local function NavAvailable()
	return SMART_NAV_INPUT_DIRECTION and SmartNavigation_AddJumpNavigationOverride and SmartNavigation_ClearJumpNavigationOverridesInDirection
end

function ns.NavigationMixin:Clear()
	if not NavAvailable() or self:Deferred() then return end
	for frame, directions in pairs(self.set) do
		for direction in pairs(directions) do
			SmartNavigation_ClearJumpNavigationOverridesInDirection(frame, direction)
		end
	end
	wipe(self.set)
end

function ns.NavigationMixin:Set(frame, direction, target)
	local set, mark = self.set[frame], self.mark[frame]
	if not mark then
		mark = {}
		self.mark[frame] = mark
	end
	mark[direction] = self.run
	if not set then
		set = {}
		self.set[frame] = set
	end
	if set[direction] == target then return end
	SmartNavigation_AddJumpNavigationOverride(frame, direction, target)
	set[direction] = target
end

function ns.NavigationMixin:Chain(first, second)
	self:Set(first, SMART_NAV_INPUT_DIRECTION.DOWN, second)
	self:Set(second, SMART_NAV_INPUT_DIRECTION.UP, first)
end

-- Rows lead right to the details, and every control there back to the selected row (else the
-- first). Run whenever the selection, the rows or the details change.
function ns.NavigationMixin:DetailControls()
	local details = self.panel.Details
	local pins = details.Pins
	local controls = { details.Output }
	if pins.mapButton then controls[#controls + 1] = ns.PinNavFrame(pins.mapButton) end
	if pins.mapMore then controls[#controls + 1] = pins.mapMore end
	-- Map Pin's places are not here: an open list keeps the cursor (Details.lua, ns.MakeDropList).
	for _, button in ipairs(details.reagentRows) do controls[#controls + 1] = button end
	return controls
end

-- Left from any control and up from the made item lead back to this list frame; left to itself,
-- up lands on the nearest row above, scrolled out of view or not.
function ns.NavigationMixin:PointBack(back)
	local output = self.panel.Details.Output
	local count = 0
	for _, control in ipairs(self:DetailControls()) do
		if control:IsShown() then
			self:Set(control, SMART_NAV_INPUT_DIRECTION.LEFT, back)
			if control == output then self:Set(control, SMART_NAV_INPUT_DIRECTION.UP, back) end
			count = count + 1
		end
	end
	return count
end

function ns.NavigationMixin:BackFrame()
	local lastFocused = self.lastFocused
	local best, bestGap
	for index, frame in pairs(self.panel.List.frames) do
		if frame:IsShown() and (lastFocused or frame.recipe) then
			local gap = lastFocused and math.abs(index - lastFocused) or index
			if not bestGap or gap < bestGap then best, bestGap = frame, gap end
		end
	end
	return best
end

function ns.NavigationMixin:NoteListFocus(frame)
	self.lastFocused = frame.index
	if frame.recipe then self.rowFocused = true end
	if SmartNavigation and SmartNavigation.currentButton == frame then
		local list = self.panel.List
		ns.toolkit:Trace(ns.module, "cursor on item", "index", frame.index, "recipe", frame.recipe and frame.recipe.recipeID or 0,
			"band", frame.band or 0, "of", #list.items, "first", list.low, "last", list.high, "frames", list.made)
	end
	local back = self:BackFrame()
	if back and self.panel.Details:IsShown() and NavAvailable() and not InCombatLockdown() then self:PointBack(back) end
end

-- A new profession's list enters on a heading unless its recipe is the player's own pick, restored.
function ns.NavigationMixin:ForgetFocus(newProfession, picked)
	self.lastFocused = false
	if newProfession then self.rowFocused = picked and true or false end
end

-- Frames the list adopted are not in Blizzard's button list until Sync asks it to look again.
function ns.NavigationMixin:NoteFramesAdded()
	self.created = true
end

-- Whether Blizzard's button list is read now for the frames added. One read takes 4 to 11 ms (Deck, 71346), so the
-- panel's own frames wait until it shows and has made all it makes ahead, each ending with a Sync. The toggle waits for nothing.
function ns.NavigationMixin:ReadDue()
	if not self.created then return false end
	local panel = self.panel
	if not panel:IsShown() then return self.toggleAdded end
	return panel.choosing or not panel.Details.making and panel.List.warmed
end

-- The cursor is drawn at a wide row's left edge, as Blizzard's category list rows do.
-- The children given here are never focusable, so a row is one stop.
function ns.NavigationMixin:Prepare(frame, ...)
	if not (SmartNavigation and SmartNavigation_MarkFrameIgnored and SmartNavigation_SetCustomCursorAnchorPointForFrame and CreateAnchor) then return end
	if self:Deferred() then
		self.queued[#self.queued + 1] = { frame, ... }
		return
	end
	SmartNavigation_SetCustomCursorAnchorPointForFrame(frame, CreateAnchor("RIGHT", frame.cursorAt or frame, "LEFT", SmartNavigation.cursorOffsetX or 0, 0))
	for index = 1, select("#", ...) do SmartNavigation_MarkFrameIgnored((select(index, ...))) end
end

function ns.NavigationMixin:ApplyIgnore()
	local details = self.panel.Details
	if not (SmartNavigation_MarkFrameIgnored and SmartNavigation_ClearIgnoreStatus and details and details.Output) or self:Deferred() then return end
	for _, entry in ipairs(self.queued) do self:Prepare(unpack(entry)) end
	wipe(self.queued)
	local want, started = {}, debugprofilestop()
	local keep, anyRow, headings = nil, false, nil
	local arrow = self.panel.Filters and self.panel.Filters.arrow
	if self.zone == "outside" and not self.combat then
		want[details.Output] = true
		-- The arrow sits nearer the window than the list's top, and is reached from inside, as the close button.
		if arrow then want[arrow] = true end
		local frames = self.panel.List.frames
		for _, frame in pairs(frames) do
			if frame.isRow and frame:IsShown() then anyRow = true break end
		end
		headings = anyRow and not self.rowFocused and self:EntryHeadings()
		keep = not headings and self:ReturnFrame()
		for _, frame in pairs(frames) do
			-- Before the first row, only a heading in view is an entry. After it, with a row to return to,
			-- no other row is one. A heading is one only when no row is shown: every band closed would
			-- leave the panel with nothing to land on.
			local entry
			if headings then
				entry = headings[frame]
			elseif frame.isRow then
				entry = not keep or frame == keep
			else
				entry = not anyRow
			end
			if not entry then want[frame] = true end
		end
	end
	for frame in pairs(self.excluded) do
		if not want[frame] then
			SmartNavigation_ClearIgnoreStatus(frame)
			self.excluded[frame] = nil
		end
	end
	local marked = 0
	for frame in pairs(want) do
		if not self.excluded[frame] then
			SmartNavigation_MarkFrameIgnored(frame, frame ~= details.Output and frame ~= arrow) -- a list frame's children carry marks of their own
			self.excluded[frame] = true
			marked = marked + 1
		end
	end
	self.marked, self.keep, self.ms = marked, keep and keep.index or ((headings or not anyRow) and "heading" or "none"), debugprofilestop() - started
end

-- Blizzard's IsButtonValid counts a button in its scroll frame by its middle.
local function InView(frame, top, bottom)
	local frameTop, frameBottom = frame:GetTop(), frame:GetBottom()
	if not (frame:IsShown() and frameTop and frameBottom) then return false end
	local middle = (frameTop + frameBottom) / 2
	return middle < top and middle > bottom
end

-- The row last on, else the chosen recipe's, if in view; else none. That row was centred when the
-- cursor left it, so HandleScroll has nothing to scroll; any other row would be centred in turn,
-- and the list creeps (docs/design.md, "Entering the panel").
function ns.NavigationMixin:ReturnFrame()
	local scroll = self.panel.List.scroll
	local top, bottom = scroll:GetTop(), scroll:GetBottom()
	if not (top and bottom) then return end
	local frames = self.panel.List.frames
	local frame = self.lastFocused and frames[self.lastFocused]
	if frame and frame.recipe and InView(frame, top, bottom) then return frame end
	for _, candidate in pairs(frames) do
		if self.panel.selected and candidate.recipe and candidate.recipe.recipeID == self.panel.selected.recipeID and InView(candidate, top, bottom) then return candidate end
	end
end

-- The headings that may be entered before the cursor's first row: the heading last on if in view,
-- for the creep ReturnFrame names, else every heading in view; nil with none in view.
function ns.NavigationMixin:EntryHeadings()
	local scroll = self.panel.List.scroll
	local top, bottom = scroll:GetTop(), scroll:GetBottom()
	if not (top and bottom) then return end
	local frames = self.panel.List.frames
	local last = self.lastFocused and frames[self.lastFocused]
	if last and not last.isRow and InView(last, top, bottom) then return { [last] = true } end
	local set
	for _, frame in pairs(frames) do
		if not frame.isRow and InView(frame, top, bottom) then
			set = set or {}
			set[frame] = true
		end
	end
	return set
end

-- Our lists dropped from a control (Details.lua, ns.MakeDropList), by zone: Map Pin's places and the filter arrow's boxes.
function ns.NavigationMixin:DropLists()
	local details, filters = self.panel.Details, self.panel.Filters
	return { places = details and details.Pins and details.Pins.placeMenu or nil, filters = filters and filters.menu or nil }
end

-- Our scroll frames by zone.
function ns.NavigationMixin:ScrollFrames()
	local details, lists = self.panel.Details, self:DropLists()
	return { list = self.panel.List.scroll, details = details and details.scroll or nil, places = lists.places and lists.places.scroll or nil,
		filters = lists.filters and lists.filters.scroll or nil }
end

-- The right stick scrolls the window's current scroll frame, which Blizzard sets as focus changes.
-- While the cursor is on ours it points at ours; the value read first is put back on leaving.
function ns.NavigationMixin:StickFor(zone)
	local info = SmartNavigation and SmartNavigation.activeInfo
	local frames = self:ScrollFrames()
	if not (info and SmartNavigation.SetScrollFrameForFrame and frames.list and frames.details) or self:Deferred() then return end
	local lists = self:DropLists()
	local menu = lists[zone]
	if menu and not menu:IsShown() then zone = "details" end -- the list closed under the cursor
	local want = frames[zone]
	local current = info.currentScrollFrame
	-- An open list is a window of its own to Blizzard (Details.lua, ns.MakeDropList): its stick is set on it and goes with
	-- it; the window's, held or not, waits for the window's focus.
	local focused = ns.FocusedDropList()
	if focused then
		if lists[zone] ~= focused or current == want then return end
		local ok = pcall(SmartNavigation.SetScrollFrameForFrame, SmartNavigation, focused, want)
		ns.toolkit:Trace(ns.module, "stick scroll", "frame", zone, "ok", ok)
		self.stickAt = ok and zone or false
		self:Hints()
		return
	end
	local label
	if want then
		if current == want then
			if self.stickAt ~= zone then
				self.stickAt = zone
				self:Hints()
			end
			return
		end
		if not self.holding then self.saved, self.holding = current, true end
		label = zone
	else
		if not self.holding then return end
		self.holding = false
		local ours = false
		for _, frame in pairs(frames) do ours = ours or current == frame end
		if not ours then return end -- Blizzard moved it meanwhile; it is not ours to change
		want, label = self.saved, "restored"
	end
	local ok = pcall(SmartNavigation.SetScrollFrameForFrame, SmartNavigation, info.frame, want)
	ns.toolkit:Trace(ns.module, "stick scroll", "frame", label, "ok", ok)
	self.stickAt = ok and label ~= "restored" and label or false
	self:Hints()
end

function ns.NavigationMixin:Evaluate()
	local cursor = SmartNavigation and SmartNavigation.currentButton
	local frame, zone = cursor and (cursor.control or cursor), "outside"
	local lists = self:DropLists()
	while frame do
		if frame == self.panel.List then zone = "list" break end
		if frame == lists.places then zone = "places" break end
		if frame == lists.filters then zone = "filters" break end
		if frame == self.panel.Details or frame == self.panel then zone = "details" break end
		frame = frame:GetParent()
	end
	if zone == self.zone then return end
	self.zone = zone
	self:ApplyIgnore()
	self:StickFor(zone)
	if zone == "outside" and self.marked then
		ns.toolkit:Trace(ns.module, "panel left", "return", self.keep, "marked", self.marked, "ms", self.ms)
	end
end

function ns.NavigationMixin:Entered(frame)
	local left = self.at
	self.at = frame
	local filters = self.panel.Filters
	if filters and frame == filters.arrow then
		self.arrowFrom = left and left.list == self.panel.List and { frame = left, recipe = left.recipe, band = left.band } or false
		if not self:Deferred() and NavAvailable() then self:ArrowDown() end
	end
	local from, kind = self.zone, frame.navKind
	self.zone = (kind == "toggle" and "outside") or (kind == "place" and "places") or (kind == "filter" and "filters") or (kind and "details") or "list"
	self:ApplyIgnore()
	self:StickFor(self.zone)
	if from == "outside" and self.zone ~= "outside" then
		local at = kind or frame.index
		ns.toolkit:Trace(ns.module, "panel entered", "from", from, "to", at, "landed", at, "by", "search")
	end
end

function ns.NavigationMixin:Left()
	RunNextFrame(self.RunEvaluate)
end

-- Once holding is let go nothing puts the stick back, so it is put back first; combat keeps it
-- held until the Sync after combat.
function ns.NavigationMixin:CursorGone()
	self.zone = "outside"
	self:StickFor(self.zone)
end

-- The craft prompt has no button context (docs/design.md, "Focus glow").
function ns.NavigationMixin:CraftStarted()
	if self.zone ~= "outside" then ns.toolkit:Trace(ns.module, "craft started", "cursor", "panel", "zone", self.zone) end
end

function ns.NavigationMixin:CombatStarted()
	self:Clear()
	-- In combat the search has every row and control.
	self.combat = true
	self:ApplyIgnore()
	self.pending = true
end

function ns.NavigationMixin:CombatEnded()
	self.combat = false
	if self.pending then self:Sync() end
end

-- The title strip's stops above the list: the filter arrow, then the close button. Up from the list's first item is the
-- arrow and up again the close button, each a jump of ours as up to the close button was. The open list of filters keeps
-- the cursor and is walked by Blizzard's own search (Details.lua, ns.MakeDropList). The choice hides the arrow with the
-- bar. Returns the stop up from the list's first item.
function ns.NavigationMixin:FilterJumps()
	local filters, close = self.panel.Filters, self.panel.CloseButton
	if not filters.arrow:IsVisible() then return close end
	self:Set(filters.arrow, SMART_NAV_INPUT_DIRECTION.UP, close)
	return filters.arrow
end

-- Down from the closed filter arrow goes back into the list: to the list stop the cursor left for the arrow if it still
-- shows the same row (a rebuild or a scroll hands frames to other rows) in view, else the first stop in view, read when the cursor enters the arrow and again at each Sync
-- while it is there. Left to itself the search looks down from the panel's right edge, where the details' made item is
-- nearer than any row. Nothing lies right of the arrow (the panel is the rightmost window). With no list stop in view,
-- the search finds the details or the empty list's reason.
function ns.NavigationMixin:ArrowTarget()
	local list = self.panel.List
	local viewTop, viewBottom = list.scroll:GetTop(), list.scroll:GetBottom()
	if not (viewTop and viewBottom) then return end
	local from = self.arrowFrom
	if from and from.frame.recipe == from.recipe and from.frame.band == from.band and InView(from.frame, viewTop, viewBottom) then
		return from.frame
	end
	for index = list.low, list.high do
		local frame = list.frames[index]
		if frame and InView(frame, viewTop, viewBottom) then return frame end
	end
end

function ns.NavigationMixin:ArrowDown()
	local filters = self.panel.Filters
	local arrow = filters.arrow
	if not arrow:IsVisible() then return end
	self:Set(arrow, SMART_NAV_INPUT_DIRECTION.RIGHT, arrow)
	local target = self:ArrowTarget()
	if target then
		self:Set(arrow, SMART_NAV_INPUT_DIRECTION.DOWN, target)
	elseif self.set[arrow] and self.set[arrow][SMART_NAV_INPUT_DIRECTION.DOWN] then
		SmartNavigation_ClearJumpNavigationOverridesInDirection(arrow, SMART_NAV_INPUT_DIRECTION.DOWN)
		self.set[arrow][SMART_NAV_INPUT_DIRECTION.DOWN] = nil
	end
end

-- A rebuild clears every jump for the fill to set again across frames; the open filter list keeps its own meanwhile, so a
-- press in it never leaves it (Panel.lua, the box's OnClick rebuilds the list).
function ns.NavigationMixin:ClearForRebuild()
	self:Clear()
	if NavAvailable() and not self:Deferred() then self:FilterJumps() end
end

-- Returns the count of rows and of the controls that lead back.
function ns.NavigationMixin:Collect()
	local details = self.panel.Details
	-- Up from the top leads to the close button above it, so the d-pad reaches it from the list or the choice.
	local close = self.panel.CloseButton
	if self.panel.choice and self.panel.choice:IsShown() then
		local buttons = self.panel.choice.buttons
		for index, button in ipairs(buttons) do
			self:Set(button, SMART_NAV_INPUT_DIRECTION.UP, buttons[index - 1] or close)
			self:Set(button, SMART_NAV_INPUT_DIRECTION.DOWN, buttons[index + 1] or button)
		end
		return 0, 0
	end
	local top = self:FilterJumps()
	-- Up and down walk the frames in the list's own order. Left to itself the d-pad goes to the
	-- nearest button on screen, and a row scrolled out of view is farther than the details below, so
	-- down would leave the list. The window's ends stay put unless they are the list's own ends; the
	-- buffer keeps the cursor from reaching them in view (docs/design.md, "Window of frames").
	local list = self.panel.List
	local frames, low, high = list.frames, list.low, list.high
	local previous, previousIndex
	for index = low, high do
		local frame = frames[index]
		if frame and frame:IsShown() then
			if previous and previousIndex == index - 1 then
				self:Chain(previous, frame)
			elseif index > 1 then
				self:Set(frame, SMART_NAV_INPUT_DIRECTION.UP, frame)
			else
				self:Set(frame, SMART_NAV_INPUT_DIRECTION.UP, top)
			end
			previous, previousIndex = frame, index
		end
	end
	-- Down from the window's last frame stays in the list; right is the way to the details.
	if previous then self:Set(previous, SMART_NAV_INPUT_DIRECTION.DOWN, previous) end
	if top == self.panel.Filters.arrow then self:ArrowDown() end
	if not self.panel.selected then return 0, 0 end
	local into = details.Output
	local first, rowCount = nil, 0
	for index = low, high do
		local frame = frames[index]
		if frame and frame:IsShown() then
			self:Set(frame, SMART_NAV_INPUT_DIRECTION.RIGHT, into) -- a heading leads right too
			if frame.recipe then
				rowCount = rowCount + 1
				first = first or frame
			end
		end
	end
	-- The cursor's row may lie past the window (a wheel or
	-- stick moved the view away): it still leads right.
	local cursor = SmartNavigation and SmartNavigation.currentButton
	if cursor and cursor.recipe and frames[cursor.index] == cursor and (cursor.index < low or cursor.index > high) then
		self:Set(cursor, SMART_NAV_INPUT_DIRECTION.RIGHT, into)
	end
	local back = self:BackFrame() or first
	if not back then return rowCount, 0 end
	-- Reagents walk in order and end at Show Map: a reagent scrolled out of view is farther
	-- than something on screen, so left to itself the d-pad would leave the details.
	previous = details.Output
	local firstControl
	local pins = details.Pins
	for _, button in ipairs(details.reagentRows) do
		if button:IsShown() then
			firstControl = firstControl or button
			self:Chain(previous, button)
			previous = button
		end
	end
	local pin = (pins.mapMore and pins.mapMore:IsShown() and pins.mapMore)
		or (pins.mapButton and pins.mapButton:IsShown() and pins.mapButton:IsEnabled() and ns.PinNavFrame(pins.mapButton))
	firstControl = firstControl or pin
	if pin then
		self:Chain(previous, pin)
	else
		self:Set(previous, SMART_NAV_INPUT_DIRECTION.DOWN, previous)
	end
	local count = self:PointBack(back)
	-- Nothing lies right of the other controls (the panel is the rightmost window);
	-- left to itself, the d-pad would reach up and right into the list.
	self:Set(details.Output, SMART_NAV_INPUT_DIRECTION.RIGHT, firstControl or details.Output)
	for _, control in ipairs(self:DetailControls()) do
		if control:IsShown() and control ~= details.Output then self:Set(control, SMART_NAV_INPUT_DIRECTION.RIGHT, control) end
	end
	-- The places walk in order, secure button to secure button: Blizzard's search knows only the plain entries under them.
	-- The first leads nowhere up: the open list keeps the cursor.
	if pins.placeMenu and pins.placeMenu:IsShown() then
		previous = nil
		local secure = false
		for _, button in ipairs(pins.sourceButtons) do
			if button:IsShown() then
				local target = ns.PinNavFrame(button)
				secure = secure or target ~= button
				if previous then self:Chain(previous, target) end
				previous = target
			end
		end
		self:HoldOnScroll(pins.placeMenu.scroll, secure)
	end
	return rowCount, count
end

-- After a stick scroll Blizzard reselects among the scroll frame's own buttons, the places' plain entries, never their
-- secure buttons, which are UIParent's: the cursor would leave the button that opens the map. Blizzard's mark for a cursor
-- that is not in the scrolled content keeps it where it is (Blizzard_GamepadSmartNavigation/Utility.lua,
-- SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll); the list's own scroll moves it on once its place leaves
-- the view (Details.lua, FollowScroll). Without secure buttons the cursor follows the scroll, as in the recipe list.
function ns.NavigationMixin:HoldOnScroll(scroll, hold)
	if not (SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll and SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll
		and SmartNavigation_ResetData) then return end
	if (SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll(scroll) and true or false) == hold then return end
	if hold then
		SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll(scroll)
	else
		SmartNavigation_ResetData(scroll) -- the only way to clear the mark; nothing else of ours is set on this frame
	end
end

-- Only the jumps that changed are set or cleared: each is a
-- secure write, and a list of 64 rows needs about 200.
function ns.NavigationMixin:Sync()
	if not NavAvailable() or self:Deferred() then return end
	self.pending = false
	-- Blizzard keeps a window's buttons until asked to look again, and only newly made frames are
	-- missing. At most once a frame: it walks the whole window's frames. The panel's toggle is
	-- made while the panel may be closed, so this runs before the closed panel's return.
	if self:ReadDue() and SmartNavigation and SmartNavigation.RefreshButtonGroups then
		local now = GetTime()
		if self.refreshedAt == now then
			RunNextFrame(self.RunSync)
			return
		end
		self.refreshedAt, self.created, self.toggleAdded = now, false, false
		local refreshStart = debugprofilestop()
		SmartNavigation:RefreshButtonGroups()
		self.refreshMs = self.refreshMs + debugprofilestop() - refreshStart
		--@debug@
		ns.Perf("nav buttons read", refreshStart)
		--@end-debug@
	end
	if not self.panel:IsShown() then
		self:Clear()
		self:StickFor(self.zone)
		return
	end
	--@debug@
	local ignoreStarted = debugprofilestop()
	--@end-debug@
	self:ApplyIgnore()
	self:StickFor(self.zone) -- catches up after combat
	--@debug@
	ns.Perf("nav ignore", ignoreStarted)
	--@end-debug@
	--@debug@
	local navStarted = debugprofilestop()
	--@end-debug@
	self.run = self.run + 1
	local rowCount, backCount = self:Collect()
	for frame, directions in pairs(self.set) do
		local mark = self.mark[frame]
		for direction in pairs(directions) do
			if mark[direction] ~= self.run then
				SmartNavigation_ClearJumpNavigationOverridesInDirection(frame, direction)
				directions[direction] = nil
			end
		end
	end
	--@debug@
	ns.Perf("panel nav sync whole", navStarted)
	--@end-debug@
	if rowCount ~= self.navSetRows or backCount ~= self.navSetBack then
		self.navSetRows, self.navSetBack = rowCount, backCount
		ns.toolkit:Trace(ns.module, "nav set", "rows", rowCount, "controls_back", backCount)
	end
end

-- The panel's own FrameGlow, from PortraitFrameTemplate, shows while the Professions window's does,
-- so the two read as one window in focus. Blizzard's is only read, by hooks that replace nothing.
function ns.NavigationMixin:Glow(by)
	local ours, theirs = self.panel.FrameGlow, ProfessionsFrame and ProfessionsFrame.FrameGlow
	if type(ours) ~= "table" or type(theirs) ~= "table" then return end
	local shown = theirs:IsShown() and self.panel:IsShown()
	if ours:IsShown() == shown then return end
	ours:SetShown(shown)
	ns.toolkit:Trace(ns.module, "glow", "shown", shown, "by", by)
	self:Hints()
end

-- Blizzard's right-stick hint template on each scroll bar's thumb, as the Professions window places
-- its own, shown where the stick points while the glow is. The one global hint is never touched.
function ns.NavigationMixin:Hints()
	local glow = type(self.panel.FrameGlow) == "table" and self.panel.FrameGlow:IsShown()
	for kind, frame in pairs(self:ScrollFrames()) do
		local hint = self.hints[kind]
		local on = glow and self.stickAt == kind
		-- The game's own instance says the template is loaded.
		local thumb = on and not hint and GamepadScrollBarHint and frame.ScrollBar and frame.ScrollBar.Track and frame.ScrollBar.Track.Thumb
		if thumb then
			-- On UIParent as the game's own instance (ScrollBarHint.xml), and SetOwner moves it to the thumb:
			-- made under the window in combat, it would show the blocked-action message (docs/design.md, "Gamepad").
			hint = CreateFrame("Frame", nil, UIParent, "GamepadScrollBarHintTemplate")
			hint:SetOwner(thumb, "CENTER")
			self.hints[kind] = hint
		end
		if hint then hint:SetShown(on and true or false) end
	end
end

-- Its groups are read, never written.
function ns.NavigationMixin:Nearest(info, at)
	local best, bestDistance
	local function Look(buttons)
		for _, button in ipairs(buttons or {}) do
			local x, y = button:GetCenter()
			if x and button:IsVisible() then
				local scale = button:GetEffectiveScale()
				local distance = (x * scale - at.x) ^ 2 + (y * scale - at.y) ^ 2
				if not bestDistance or distance < bestDistance then best, bestDistance = button, distance end
			end
		end
	end
	for _, group in pairs(info.buttonGroups or {}) do
		Look(group.buttons)
		for _, scrolled in ipairs(group.scrollFrames or {}) do Look(scrolled.buttons) end
	end
	return best
end
--@debug@

-- Where the cursor goes when it leaves the made item. After a d-pad move the outgoing
-- callbacks name the direction; any other move is named "other" a frame after the made
-- item is deselected. A tester build registers nothing, so its gamepad path is the
-- release's. ns.tester is set after this file loads, so it is read at call time.
function ns.NavigationMixin:WatchMadeItem(output)
	if ns.tester then return end
	self.madeNoted = false
	if SmartNavigation_RegisterOutgoingDirNavCallback and SMART_NAV_INPUT_DIRECTION and not InCombatLockdown() then
		for name, direction in pairs(SMART_NAV_INPUT_DIRECTION) do
			SmartNavigation_RegisterOutgoingDirNavCallback(output, direction, function()
				self.madeNoted = true
				local to = SmartNavigation.currentButton
				ns.toolkit:Trace(ns.module, "made left", "dir", name, "to", to and (to.navKind or to.index) or "none")
			end)
		end
		output.OnSmartNavDeselect = function()
			self:Left()
			self.madeNoted = false
			RunNextFrame(function()
				if self.madeNoted then return end
				local to = SmartNavigation.currentButton
				ns.toolkit:Trace(ns.module, "made left", "dir", "other", "to", to and (to.navKind or to.index) or "none")
			end)
		end
	end
end
--@end-debug@

-- Called by SelectButton on a button of ours.
ns.NavStopMixin = {}
-- Scrolling into view is the cursor's alone. The engine also fires OnEnter when the wheel moves a row
-- under a resting pointer, and SelectButton never calls this for a hover.
-- A resting mouse runs OnEnter and never this, so it cannot move the row the gamepad returns to.
function ns.NavStopMixin:OnSmartNavSelect()
	if self.list then ns.panel.Nav:NoteListFocus(self) end
	if self.scrollFrame then ns.ScrollIntoView(self, self.scrollFrame) end
	ns.panel.Nav:Entered(self)
end
function ns.NavStopMixin:OnSmartNavDeselect() ns.panel.Nav:Left() end
