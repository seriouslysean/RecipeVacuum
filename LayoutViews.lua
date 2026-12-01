-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- When the working build records the layout by itself (docs/development.md, "Working build"): each view the addon names is
-- recorded once per session, a frame after its condition first holds. The whole file is a debug block, so a release build has none.
--@debug@
local _, ns = ...

-- `views` is data: { { name = "details", ready = function() ... end }, ... }, `ready` saying the view is fully drawn.
-- `take(name)` records one view and answers whether it did; `working()` says this is a working build, never a tester build;
-- `defer(fn)` runs fn a frame later, once anchors have resolved. Returns the function the draw hooks call.
function ns.NewViewRecorder(views, take, working, defer)
	local done, pending, finished = {}, {}, 0
	local function Later(view)
		pending[view.name] = nil
		if done[view.name] or not view.ready() then return end
		-- A record that could not be taken (in combat, the window gone) is tried again at the next draw.
		if take(view.name) then
			done[view.name] = true
			finished = finished + 1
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
