-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- The working build records each view the addon names once per session, a frame after its condition first holds.
-- The whole file is a debug block, so a release build has none.
--@debug@
local _, ns = ...

local MAX_TRIES = 3 -- failed tries of one view before it is left alone for the session

-- `views`: { { name = "details", ready = function() ... end }, ... }, `ready` saying the view is fully drawn.
-- `take(name)` records one view and answers whether it did; `working()` is true in a working build, never a tester build;
-- `defer(fn)` runs fn a frame later, once anchors have resolved; `gaveUp(name, tries)` is told once per view given up on.
-- Returns the function the draw hooks call.
function ns.NewViewRecorder(views, take, working, defer, gaveUp)
	local done, pending, tries, finished = {}, {}, {}, 0
	local function Later(view)
		pending[view.name] = nil
		if done[view.name] or not view.ready() then return end
		-- A record that could not be taken (in combat, the window gone) is tried again at the next draw, up to MAX_TRIES,
		-- so a view that never records does not cost a try at every draw.
		local taken = take(view.name)
		tries[view.name] = (tries[view.name] or 0) + 1
		if taken or tries[view.name] >= MAX_TRIES then
			done[view.name] = true
			finished = finished + 1
			if not taken and gaveUp then gaveUp(view.name, tries[view.name]) end
		end
	end
	return function()
		if finished == #views or not working() then return end
		for _, view in ipairs(views) do
			if not (done[view.name] or pending[view.name]) and view.ready() then
				pending[view.name] = true
				defer(function() Later(view) end)
			end
		end
	end
end
--@end-debug@
