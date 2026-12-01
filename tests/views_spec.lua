-- The working build records the layout by itself once per view per session, and never outside the working build.
-- In the release build the debug block is gone, so the recorder is absent there (the first spec reads which build this is).
local repo = os.getenv("RV_REPO") or "."

describe("automatic layout recording", function()
	local ns, source = {}, io.open(repo .. "/LayoutViews.lua"):read("*a")
	local debugBuild = source:find("--@debug@", 1, true) ~= nil
	assert(loadfile(repo .. "/LayoutViews.lua"))("RecipeVacuum", ns)

	-- A recorder over two views, a clock that runs the deferred work on demand and a record log.
	local function Make(working)
		local state = { taken = {}, gaveUp = {}, queue = {}, drawn = { details = false, places = false }, takeResult = true }
		local views = {
			{ name = "details", ready = function() return state.drawn.details end },
			{ name = "places", ready = function() return state.drawn.places end },
		}
		local check = ns.NewViewRecorder(views, function(name)
			table.insert(state.taken, name)
			return state.takeResult
		end, function() return working end, function(fn) table.insert(state.queue, fn) end, function(name, tries)
			table.insert(state.gaveUp, name .. ":" .. tries)
		end)
		function state.frame()
			local run = state.queue
			state.queue = {}
			for _, fn in ipairs(run) do fn() end
		end
		state.check = check
		return state
	end

	it("is part of the working build only", function()
		assert((ns.NewViewRecorder ~= nil) == debugBuild, "the release build, which has no debug blocks, has no recorder")
	end)

	if not debugBuild then return end

	it("records a view once, the frame after it is drawn, and not when the same view is drawn again", function()
		local state = Make(true)
		state.drawn.details = true
		state.check()
		assert(#state.taken == 0, "nothing is taken in the frame the view draws")
		state.frame()
		state.check()
		state.frame()
		state.check()
		state.frame()
		assert(table.concat(state.taken, ",") == "details", "one record, taken once: " .. table.concat(state.taken, ","))
	end)

	it("records nothing in a build that is not the working build", function()
		local state = Make(false)
		state.drawn.details, state.drawn.places = true, true
		state.check()
		state.frame()
		assert(#state.taken == 0 and #state.queue == 0, "no record taken and none queued")
	end)

	it("tries again at the next draw when a record could not be taken", function()
		local state = Make(true)
		state.drawn.places, state.takeResult = true, false
		state.check()
		state.frame()
		state.takeResult = true
		state.check()
		state.frame()
		state.check()
		state.frame()
		assert(table.concat(state.taken, ",") == "places,places", "taken again once, then not again: " .. table.concat(state.taken, ","))
	end)

	it("halts after three failed tries of a view, and says so once", function()
		local state = Make(true)
		state.drawn.places, state.takeResult = true, false
		for _ = 1, 6 do
			state.check()
			state.frame()
		end
		assert(#state.taken == 3, "a record that keeps failing is tried three times, not at every draw: " .. #state.taken)
		assert(table.concat(state.gaveUp, ",") == "places:3", "the halt is reported once with its tries: " .. table.concat(state.gaveUp, ","))
	end)
end)
