-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...

-- Right from a row goes to the details and left from the details goes back to the row, through Blizzard's own jump overrides
-- (Blizzard_GamepadSmartNavigation/Utility.lua:414-500; docs/client-notes.md, "Gamepad"), honoured only out of combat. A plain
-- object made once with the panel, as Blizzard's loader and transaction objects are (ProfessionsRecipeLoader.lua:84).
ns.NavigationMixin = {}

function ns.NavigationMixin:Init(parent)
	self.panel = parent
	self.set = {} -- [frame] = { [direction] = target } the overrides set on it
	self.mark = {} -- [frame] = { [direction] = the last collection that wanted it }
	self.run = 0 -- the collection under way or last done
	self.pending = false -- a change waited for the end of combat
	self.combat = InCombatLockdown()
	-- The item index the cursor was last on, not its frame, which may have gone back to the pool; the way back leads to it or the nearest.
	self.lastFocused = false
	-- Entering the panel is the game's own nearest-button search, and nothing of ours moves the cursor after it lands. While the cursor is
	-- outside, the made item and the headings are marked ignored so the search does not enter there (docs/client-notes.md, "Entering the panel").
	self.zone = "outside" -- where the cursor is: outside, list or details
	self.excluded = {} -- [frame] = true while marked ignored for being outside
	self.queued = {} -- frames made in combat, prepared (Prepare) once it ends
	self.marked, self.keep, self.ms = false, "none", 0 -- what the last ApplyIgnore did
	self.holding, self.stickAt = false, false -- the stick's scroll frame is ours; which of ours it points at
	self.hints = {} -- [list or details] = the right-stick hint on that scroll bar's thumb
	self.created = false -- frames were adopted since Blizzard's button list was read
	self.refreshedAt, self.refreshMs = false, 0
	-- Handed to RunNextFrame, which calls with no self.
	self.RunSync = function() self:Sync() end
	self.RunEvaluate = function() self:Evaluate() end
end

-- Nothing navigation-related is set or cleared in combat (SmartNavigation.lua:1503-1520); a change waits for PLAYER_REGEN_ENABLED.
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

-- Up from the second leads to the first and down from the first to the second.
function ns.NavigationMixin:Chain(first, second)
	self:Set(first, SMART_NAV_INPUT_DIRECTION.DOWN, second)
	self:Set(second, SMART_NAV_INPUT_DIRECTION.UP, first)
end

-- The list walks in order; its rows lead right to the details, and every control there leads back to the selected row (the
-- first one when none is). Run whenever the selection, the rows or the details change.
function ns.NavigationMixin:DetailControls()
	local details = self.panel.Details
	local pins = details.Pins
	local controls = { details.Output }
	if pins.mapButton then controls[#controls + 1] = ns.PinNavFrame(pins.mapButton) end
	if pins.mapMore then controls[#controls + 1] = pins.mapMore end
	for _, list in ipairs({ details.reagentRows, pins.sourceButtons }) do
		for _, button in ipairs(list) do controls[#controls + 1] = ns.PinNavFrame(button) end
	end
	return controls
end

-- Left from any control in the details, and up from the made item at their top, lead back to this list frame: left to itself,
-- up lands on whichever row is nearest above, scrolled out of view or not.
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

-- The frame to go back to: the last one's, else the nearest shown row or heading that has one; with none noted, the first row.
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

-- A list row or heading the cursor reaches becomes the way back, so leaving the details returns to where the player was.
function ns.NavigationMixin:NoteListFocus(frame)
	self.lastFocused = frame.index
	if SmartNavigation and SmartNavigation.currentButton == frame then
		local list = self.panel.List
		ns.toolkit:Trace(ns.module, "cursor on item", "index", frame.index, "recipe", frame.recipe and frame.recipe.recipeID or 0,
			"band", frame.band or 0, "of", #list.items, "first", list.low, "last", list.high, "frames", list.made)
	end
	local back = self:BackFrame()
	if back and self.panel.Details:IsShown() and NavAvailable() and not InCombatLockdown() then self:PointBack(back) end
end

-- The list was rebuilt: the frames went back to the pools, and the item the cursor was on with them.
function ns.NavigationMixin:ForgetFocus()
	self.lastFocused = false
end

-- Frames the list adopted are not in Blizzard's button list until Sync asks it to look again.
function ns.NavigationMixin:NoteFramesAdded()
	self.created = true
end

-- A list frame is searched for, and the cursor drawn, at its left edge, as Blizzard's wide list rows do (Blizzard_CategoryList.lua:105-106);
-- its children given here are never focusable, so a row is one stop (docs/client-notes.md, "Entering the panel").
function ns.NavigationMixin:Prepare(frame, ...)
	if not (SmartNavigation and SmartNavigation_MarkFrameIgnored and SmartNavigation_SetCustomCursorAnchorPointForFrame and CreateAnchor) then return end
	if self:Deferred() then
		self.queued[#self.queued + 1] = { frame, ... }
		return
	end
	SmartNavigation_SetCustomCursorAnchorPointForFrame(frame, CreateAnchor("RIGHT", frame, "LEFT", SmartNavigation.cursorOffsetX or 0, 0))
	for index = 1, select("#", ...) do SmartNavigation_MarkFrameIgnored((select(index, ...))) end
end

function ns.NavigationMixin:ApplyIgnore()
	local details = self.panel.Details
	if not (SmartNavigation_MarkFrameIgnored and SmartNavigation_ClearIgnoreStatus and details and details.Output) or self:Deferred() then return end
	for _, entry in ipairs(self.queued) do self:Prepare(unpack(entry)) end
	wipe(self.queued)
	local want, started = {}, debugprofilestop()
	local keep
	if self.zone == "outside" and not self.combat then
		keep = self:ReturnFrame()
		want[details.Output] = true
		for _, frame in pairs(self.panel.List.frames) do
			-- Headings are never an entry; with a row to return to, no other row is.
			if not frame.isRow or (keep and frame ~= keep) then want[frame] = true end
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
			SmartNavigation_MarkFrameIgnored(frame, frame ~= details.Output) -- a list frame's children carry marks of their own
			self.excluded[frame] = true
			marked = marked + 1
		end
	end
	self.marked, self.keep, self.ms = marked, keep and keep.index or "none", debugprofilestop() - started
end

-- The row the cursor returns to: the one last on, else the chosen recipe's, if it has a frame with its middle in the view; else none, and
-- every row is open to the search. It was centred when the cursor left it, so the game's HandleScroll (SmartNavigation.lua:1087-1110) has
-- nothing to scroll; any other row it landed on was centred in turn, and the list crept (docs/client-notes.md, "Entering the panel").
function ns.NavigationMixin:ReturnFrame()
	local scroll = self.panel.List.scroll
	local top, bottom = scroll:GetTop(), scroll:GetBottom()
	if not (top and bottom) then return end
	local function Visible(frame)
		local frameTop, frameBottom = frame:GetTop(), frame:GetBottom()
		if not (frame.recipe and frame:IsShown() and frameTop and frameBottom) then return false end
		local middle = (frameTop + frameBottom) / 2
		return middle < top and middle > bottom
	end
	local frames = self.panel.List.frames
	local frame = self.lastFocused and frames[self.lastFocused]
	if frame and Visible(frame) then return frame end
	for _, candidate in pairs(frames) do
		if self.panel.selected and candidate.recipe and candidate.recipe.recipeID == self.panel.selected.recipeID and Visible(candidate) then return candidate end
	end
end

-- The right stick scrolls the panel's current scroll frame (SmartNavigation.lua:486), which Blizzard's code sets as its focus changes
-- (Blizzard_ProfessionsFrame.lua:704, Blizzard_WorldMap.lua:603 and :624) through the wrapped SetScrollFrameForFrame (:1017). While the
-- cursor is on our list or details it points at ours; the value read first is put back when the cursor leaves, if it is still ours.
function ns.NavigationMixin:StickFor(zone)
	local info = SmartNavigation and SmartNavigation.activeInfo
	local details = self.panel.Details
	local detailScroll = details and details.scroll
	local scroll = self.panel.List.scroll
	if not (info and SmartNavigation.SetScrollFrameForFrame and scroll and detailScroll) or self:Deferred() then return end
	local want = (zone == "list" and scroll) or (zone == "details" and detailScroll) or nil
	local current = info.currentScrollFrame
	local label
	if want then
		if current == want then return end
		if not self.holding then self.saved, self.holding = current, true end
		label = zone
	else
		if not self.holding then return end
		self.holding = false
		if current ~= scroll and current ~= detailScroll then return end -- Blizzard moved it meanwhile; it is not ours to change
		want, label = self.saved, "restored"
	end
	local ok = pcall(SmartNavigation.SetScrollFrameForFrame, SmartNavigation, info.frame, want)
	ns.toolkit:Trace(ns.module, "stick scroll", "frame", label, "ok", ok)
	self.stickAt = ok and label ~= "restored" and label or false
	self:Hints()
end

-- Where the cursor is now, read from what it is on: our frames, a Map Pin shield (its control is ours), or Blizzard's.
function ns.NavigationMixin:Evaluate()
	local cursor = SmartNavigation and SmartNavigation.currentButton
	local frame, zone = cursor and (cursor.control or cursor), "outside"
	while frame do
		if frame == self.panel.List then zone = "list" break end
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

-- A frame of ours was selected: a list frame has an index, a control of the details a kind.
function ns.NavigationMixin:Entered(frame)
	local from, kind = self.zone, frame.navKind
	self.zone = kind and "details" or "list"
	self:ApplyIgnore()
	self:StickFor(self.zone)
	if from == "outside" then
		local at = kind or frame.index
		ns.toolkit:Trace(ns.module, "panel entered", "from", from, "to", at, "landed", at, "by", "search")
	end
end

function ns.NavigationMixin:Left()
	RunNextFrame(self.RunEvaluate)
end

-- The window closed: the cursor is gone with it, and its panel record with it.
function ns.NavigationMixin:CursorGone()
	self.zone, self.holding, self.stickAt = "outside", false, false
end

-- The craft prompt has no button context (docs/client-notes.md, "Focus glow"): note a craft that starts with the cursor in our panel.
function ns.NavigationMixin:CraftStarted()
	if self.zone ~= "outside" then ns.toolkit:Trace(ns.module, "craft started", "cursor", "panel", "zone", self.zone) end
end

-- Our jumps are refused in combat and block the d-pad there; the start of combat comes just before the lockdown, while they can
-- still be cleared (SmartNavigation.lua, the override handling in Navigate). They are set again after combat.
function ns.NavigationMixin:CombatStarted()
	self:Clear()
	-- The marks are taken off while they still can be (the lockdown refuses it): in combat the search has every row and control.
	self.combat = true
	self:ApplyIgnore()
	self.pending = true
end

function ns.NavigationMixin:CombatEnded()
	self.combat = false
	if self.pending then self:Sync() end
end

-- Every jump the list and the details need, set through Set; the count of rows and of the controls that lead back.
function ns.NavigationMixin:Collect()
	local details = self.panel.Details
	if self.panel.choice and self.panel.choice:IsShown() then
		local buttons = self.panel.choice.buttons
		for index, button in ipairs(buttons) do
			self:Set(button, SMART_NAV_INPUT_DIRECTION.UP, buttons[index - 1] or button)
			self:Set(button, SMART_NAV_INPUT_DIRECTION.DOWN, buttons[index + 1] or button)
		end
		return 0, 0
	end
	-- Up and down walk the frames in the list's own order: left to itself, the d-pad goes to the nearest button on screen, and a row
	-- scrolled out of view is farther than the details below, so down would leave the list. The window's ends stay put unless they
	-- are the list's own ends; the buffer keeps the cursor from reaching them in view (docs/client-notes.md, "Window of frames").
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
			end
			previous, previousIndex = frame, index
		end
	end
	-- Down from the window's last frame stays in the list; right is the way to the details.
	if previous then self:Set(previous, SMART_NAV_INPUT_DIRECTION.DOWN, previous) end
	if not self.panel.selected then return 0, 0 end
	local into = details.Output -- right enters the details at their top, the made item
	local first, rowCount = nil, 0
	for index = low, high do
		local frame = frames[index]
		if frame and frame:IsShown() then
			self:Set(frame, SMART_NAV_INPUT_DIRECTION.RIGHT, into) -- a heading leads right too, as a row does
			if frame.recipe then
				rowCount = rowCount + 1
				first = first or frame
			end
		end
	end
	-- The row the cursor is on may lie past the window (a wheel or stick moved the view away): it still leads right.
	local cursor = SmartNavigation and SmartNavigation.currentButton
	if cursor and cursor.recipe and frames[cursor.index] == cursor and (cursor.index < low or cursor.index > high) then
		self:Set(cursor, SMART_NAV_INPUT_DIRECTION.RIGHT, into)
	end
	-- Back from the details is the list row last highlighted, else the first.
	local back = self:BackFrame() or first
	if not back then return rowCount, 0 end
	-- Reagents walk in order and end at Show Map: a reagent scrolled out of view is farther than something on screen, so left to
	-- itself the d-pad would leave the details.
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
	-- Right from the made item goes where down does, to the first reagent or Map Pin. Nothing lies right of the other controls (the panel
	-- is the rightmost window); left to itself, the d-pad would reach up and right into the list.
	self:Set(details.Output, SMART_NAV_INPUT_DIRECTION.RIGHT, firstControl or details.Output)
	for _, control in ipairs(self:DetailControls()) do
		if control:IsShown() and control ~= details.Output then self:Set(control, SMART_NAV_INPUT_DIRECTION.RIGHT, control) end
	end
	-- The open list is reached down from its button and walked with up and down; left from an entry goes back (above).
	if pins.placeMenu and pins.placeMenu:IsShown() then
		previous = pins.mapMore
		for _, button in ipairs(pins.sourceButtons) do
			if button:IsShown() then
				local target = ns.PinNavFrame(button)
				self:Chain(previous, target)
				previous = target
			end
		end
	end
	return rowCount, count
end

-- Only the jumps that changed are set or cleared: each is a secure write, and a list of 64 rows needs about 200 (docs/client-notes.md, "Gamepad navigation").
function ns.NavigationMixin:Sync()
	if not NavAvailable() or self:Deferred() then return end
	self.pending = false
	if not self.panel:IsShown() then
		self:Clear()
		return
	end
	self:ApplyIgnore()
	self:StickFor(self.zone) -- catches up after combat
	-- Blizzard keeps a panel's buttons until asked to look again (SmartNavigation.lua:1773, wrapped so any caller may ask out of
	-- combat); only frames newly made are missing from it, since the others are the same frames shown for other items.
	-- At most once a frame: it walks the whole window's frames, and a second ask in the frame waits for the next.
	if self.created and SmartNavigation and SmartNavigation.RefreshButtonGroups then
		local now = GetTime()
		if self.refreshedAt == now then
			RunNextFrame(self.RunSync)
			return
		end
		self.refreshedAt, self.created = now, false
		local refreshStart = debugprofilestop()
		SmartNavigation:RefreshButtonGroups()
		self.refreshMs = self.refreshMs + debugprofilestop() - refreshStart
	end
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
	ns.toolkit:Trace(ns.module, "nav set", "rows", rowCount, "controls_back", backCount)
end

-- The panel's own FrameGlow (a child PortraitFrameTemplate gives every frame made from it, Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.xml:599, with the atlas, colour and opacity Blizzard's windows use, FocusEffects.lua:8-91) shows while the
-- Professions window's does, so the two read as one window in focus. Blizzard's is only read, by hooks that replace nothing.
function ns.NavigationMixin:Glow(by)
	local ours, theirs = self.panel.FrameGlow, ProfessionsFrame and ProfessionsFrame.FrameGlow
	if type(ours) ~= "table" or type(theirs) ~= "table" then return end
	local shown = theirs:IsShown() and self.panel:IsShown()
	if ours:IsShown() == shown then return end
	ours:SetShown(shown)
	ns.toolkit:Trace(ns.module, "glow", "shown", shown, "by", by)
	self:Hints()
end

-- Blizzard's right-stick hint, an instance of its own template on each scroll bar's thumb as the professions window places its own
-- (Blizzard_ProfessionsFrame.lua:706, Blizzard_GamepadSharedUtility/InputPrompts/ScrollBarHint.xml): shown on the scroll frame the
-- stick points at while the glow is, so the one global is never touched.
function ns.NavigationMixin:Hints()
	local details = self.panel.Details
	local glow = type(self.panel.FrameGlow) == "table" and self.panel.FrameGlow:IsShown()
	for kind, frame in pairs({ list = self.panel.List.scroll, details = details and details.scroll or nil }) do
		local hint = self.hints[kind]
		local on = glow and self.stickAt == kind
		-- The game's own instance of the template being there says the template is loaded (ScrollBarHint.xml).
		local thumb = on and not hint and GamepadScrollBarHint and frame.ScrollBar and frame.ScrollBar.Track and frame.ScrollBar.Track.Thumb
		if thumb then
			hint = CreateFrame("Frame", nil, thumb, "GamepadScrollBarHintTemplate")
			hint:SetOwner(thumb, "CENTER")
			self.hints[kind] = hint
		end
		if hint then hint:SetShown(on and true or false) end
	end
end

-- The shown button of the gamepad's active window nearest a point on screen: its groups are read, never written.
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

-- Where the cursor goes when it leaves the made item: by a d-pad move the game made, the outgoing callbacks name the direction
-- (SmartNavigation.lua:1573-1575); any other move (the stick following its scroll, UpdateScrollSelection :62) is named "other" a
-- frame after the made item is deselected. A press that moves nothing writes nothing. A tester build registers and replaces nothing, so
-- its gamepad path is the release's (ns.tester is set by Troubleshooting.lua, after this file loads, so it is read here at call time).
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

-- Called by SelectButton on a button of ours (Blizzard_TrainerUI.lua:859 defines it as a method too).
ns.NavStopMixin = {}
-- Scrolling into view is the cursor's alone: SelectButton calls this and never for a pointer's hover, whose OnEnter the engine also
-- fires when the wheel moves a row under a resting pointer (docs/client-notes.md, "Focus scroll").
function ns.NavStopMixin:OnSmartNavSelect()
	if self.scrollFrame then ns.ScrollIntoView(self, self.scrollFrame) end
	ns.panel.Nav:Entered(self)
end
function ns.NavStopMixin:OnSmartNavDeselect() ns.panel.Nav:Left() end
