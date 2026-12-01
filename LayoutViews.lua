-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- When the working build records the layout by itself (docs/development.md, "Working build"): each view the addon names is
-- recorded once per session, a frame after its condition first holds. The whole file is a debug block, so a release build has none.
--@debug@
local _, ns = ...

local MAX_TRIES = 3 -- failed tries of one view before it is left alone for the session

-- `views` is data: { { name = "details", ready = function() ... end }, ... }, `ready` saying the view is fully drawn.
-- `take(name)` records one view and answers whether it did; `working()` says this is a working build, never a tester build;
-- `defer(fn)` runs fn a frame later, once anchors have resolved. Returns the function the draw hooks call.
-- `gaveUp(name, tries)` is told once when a view is given up on.
function ns.NewViewRecorder(views, take, working, defer, gaveUp)
	local done, pending, tries, finished = {}, {}, {}, 0
	local function Later(view)
		pending[view.name] = nil
		if done[view.name] or not view.ready() then return end
		-- A record that could not be taken (in combat, the window gone) is tried again at the next draw, up to MAX_TRIES: a view
		-- that never records must not cost a try at every draw for the rest of the session.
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
