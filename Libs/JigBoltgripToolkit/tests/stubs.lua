-- The kit's stand-ins for the client, for offline tests of any addon that embeds the kit. They travel
-- with the library (Libs/JigBoltgripToolkit/tests), so when the kit starts calling something new, every
-- addon's tests get the stand-in with the same copy.
--   local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")
-- Installs globals on _G and returns { chat = { lines printed }, Stub = function(name) }.
-- Any global the client has and the tests do not name resolves to a stub: callable, indexable, and
-- itself the result of both, so load-time code (frames, events, hooks) runs without the client.
local client = { chat = {} }

local stubMeta = {}
stubMeta.__index = function(stub) return stub end
stubMeta.__call = function(stub) return stub end
stubMeta.__concat = function(left, right)
	return (type(left) == "string" and left or "") .. (type(right) == "string" and right or "")
end
function client.Stub(name)
	return setmetatable({ stubName = name }, stubMeta)
end

-- Blizzard's enUS global strings (tests/globalstrings.lua, from tools/global-strings.lua), read once: an upper-case name the
-- client defines as text reads as that text, so text built from it is the real one.
function client.GlobalStrings()
	if not client.strings then
		local here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
		client.strings = dofile(here .. "/globalstrings.lua")
	end
	return client.strings
end

-- What the client has (tests/clientapi.lua, from tools/client-api.lua), read once.
function client.API()
	if not client.api then
		local here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
		client.api = dofile(here .. "/clientapi.lua")
	end
	return client.api
end

-- Unknown globals become stubs; a name read and never set still reads the same stub each time. Names in
-- client.unset stay nil: LibStub before it loads, and an addon's saved variables before the client reads them.
client.unset = { LibStub = true }
setmetatable(_G, { __index = function(globals, name)
	if client.unset[name] then return nil end
	-- The game's emote slash commands are plain strings (EMOTE98_CMD1 is "/thank"); modules label rows with them.
	local emote, command = name:match("^EMOTE(%d+)_CMD(%d+)$")
	if emote then
		local text = ("/emote%s%s"):format(emote, command == "1" and "" or "_" .. command)
		rawset(globals, name, text)
		return text
	end
	local text = client.GlobalStrings()[name]
	if text then
		rawset(globals, name, text)
		return text
	end
	local stub = client.Stub(name)
	rawset(globals, name, stub)
	return stub
end })

-- The client's own mixin functions, which addon code builds its frames with: a stub would drop every method they copy.
-- Blizzard_SharedXMLBase/Mixin.lua.
function Mixin(object, ...)
	for index = 1, select("#", ...) do
		for key, value in pairs((select(index, ...))) do object[key] = value end
	end
	return object
end
function CreateFromMixins(...) return Mixin({}, ...) end
function CreateAndInitFromMixin(mixin, ...)
	local object = CreateFromMixins(mixin)
	object:Init(...)
	return object
end

-- Plain Lua the client adds.
date = os.date
strtrim = function(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
strsplit = function(separator, text)
	local parts = {}
	for part in (text .. separator):gmatch("(.-)" .. separator:gsub("%p", "%%%0")) do parts[#parts + 1] = part end
	return unpack(parts)
end
strjoin = function(separator, ...) return table.concat({ ... }, separator) end
wipe = function(t) for key in pairs(t) do t[key] = nil end return t end
tContains = function(t, value) for _, item in ipairs(t) do if item == value then return true end end return false end
CopyTable = function(t) local copy = {} for key, value in pairs(t) do copy[key] = type(value) == "table" and CopyTable(value) or value end return copy end
issecretvalue = function() return false end
debugstack = function() return "" end
debugprofilestop = os.clock

-- What the kit reads and calls (JigBoltgripToolkit.lua and Work.lua).
GetBuildInfo = function() return "1.60.1", "71091", "", 16001 end
GetTime = os.clock
GetServerTime = os.time
GetFramerate = function() return 60 end
UnitName = function() return "Tester" end
UnitLevel = function() return 1 end
-- The player's class, a warrior unless JBT_CLASS names another: module-check.sh runs a module once as each class its code
-- names, or what it builds for one class is never checked. Class IDs: Blizzard's ChrClasses table.
local CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local class = os.getenv("JBT_CLASS") or "WARRIOR"
assert(CLASS_IDS[class], "JBT_CLASS names no class of this client: " .. class)
UnitClass = function() return class:sub(1, 1) .. class:sub(2):lower(), class, CLASS_IDS[class] end
UnitClassBase = function() return class, CLASS_IDS[class] end
UnitRace = function() return "Gnome", "Gnome", 7 end
-- A spell's name is text, with a colon as the game's own "Power Word: Fortitude" has one. conformance.lua knows the shape
-- (client.SPELL_NAME) and holds no name of the game's to the rules for an addon's words.
client.SPELL_NAME = "Word: Spell %d+"
C_Spell = setmetatable({ GetSpellName = function(id) return "Word: Spell " .. (tonumber(id) or 0) end },
	{ __index = function(spells, name)
		local stub = client.Stub("C_Spell." .. name)
		rawset(spells, name, stub)
		return stub
	end })
GetProfessions, GetProfessionInfo = function() end, function() end
UnitFactionGroup = function() return "Alliance", "Alliance" end
GetZoneText, GetSubZoneText, GetMinimapZoneText = function() return "Elwynn Forest" end, function() return "" end, function()
	return "Elwynn Forest"
end
-- Outside any instance, as the client answers it: both values, since Lua 5.1's format refuses a missing one.
IsInInstance = function() return false, "none" end
GetPhysicalScreenSize = function() return 1280, 800 end
GetLocale = function() return "enUS" end
-- A client with no gamepad and no add-on profiler: both answer numbers the stand-ins cannot.
InputUtil = { IsGamepadUIEnabled = function() return false end }
-- No key is bound, and a key's text is the key itself: a module's fallback wording is what gets checked.
GetBindingKey = function() return nil end
GetBindingText = function(key) return key end
C_GamePad = { IsEnabled = function() return false end }
C_AddOnProfiler = { IsEnabled = function() return false end }
SlashCmdList = {}
UISpecialFrames = {}
NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, text) return text end }
HIGHLIGHT_FONT_COLOR = NORMAL_FONT_COLOR
RED_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "|cffff2020" .. text .. "|r" end }
GRAY_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "|cff808080" .. text .. "|r" end }
GREEN_FONT_COLOR = { WrapTextInColorCode = function(_, text) return "|cff19ff19" .. text .. "|r" end }
LIGHTGRAY_FONT_COLOR = { r = 0.75, g = 0.75, b = 0.75, WrapTextInColorCode = function(_, text) return "|cffbfbfbf" .. text .. "|r" end }
-- Gamepad key names, which addon code builds binding keys from: a stub would drop out of a joined string.
-- Blizzard_SharedXML/Shared/GamepadConstants.lua.
GAMEPAD_MOD_LEFT = "SHIFT"
GAMEPAD_MOD_RIGHT = "CTRL"
GAMEPAD_MOD_LEFT_AND_RIGHT = "CTRL-SHIFT"
GAMEPAD_FACE_RIGHT = "PAD2"
GAMEPAD_FACE_BOTTOM = "PAD1"
GAMEPAD_FACE_LEFT = "PAD3"
GAMEPAD_FACE_TOP = "PAD4"
GAMEPAD_DPAD = "DIRPAD"
GAMEPAD_DPAD_HORIZONTAL = "DIRPADHORIZONTAL"
GAMEPAD_DPAD_VERTICAL = "DIRPADVERTICAL"
GAMEPAD_DPAD_RIGHT = "PADDRIGHT"
GAMEPAD_DPAD_BOTTOM = "PADDDOWN"
GAMEPAD_DPAD_LEFT = "PADDLEFT"
GAMEPAD_DPAD_TOP = "PADDUP"
GAMEPAD_SHOULDER_LEFT = "PADLSHOULDER"
GAMEPAD_SHOULDER_RIGHT = "PADRSHOULDER"
GAMEPAD_TRIGGER_LEFT = "PADLTRIGGER"
GAMEPAD_TRIGGER_RIGHT = "PADRTRIGGER"
GAMEPAD_STICK_LEFT = "PADLSTICKAXIS"
GAMEPAD_STICK_RIGHT = "PADRSTICKAXIS"
GAMEPAD_STICK_LEFT_PRESS = "PADLSTICK"
GAMEPAD_STICK_RIGHT_PRESS = "PADRSTICK"
GAMEPAD_STICK_RIGHT_VERTICAL = "<right-stick-vertical>"
GAMEPAD_STICK_RIGHT_HORIZONTAL = "<right-stick-horizontal>"
GAMEPAD_MENU_LEFT = "PADBACK"
GAMEPAD_MENU_RIGHT = "PADFORWARD"
GAMEPAD_MENU_CENTER = "CENTERBUTTON"
GAMEPAD_PROMPT_DIVIDER_SLASH = "SLASH"
GAMEPAD_PROMPT_DIVIDER_PLUS = "PLUS"
-- Class colors are color objects in the client, so addon code may call their methods.
-- Enum fields whose values code computes with (bit.band fails on a stub); every other field stays a stub. Values:
-- Blizzard_APIDocumentationGenerated/SoftTargetConstantsDocumentation.lua.
Enum = setmetatable({ SoftTargetEnableFlags = { None = 0, Gamepad = 1, Kbm = 2, Any = 3 } }, {
	__index = function(enum, name)
		local stub = client.Stub("Enum." .. name)
		rawset(enum, name, stub)
		return stub
	end })

RAID_CLASS_COLORS = setmetatable({}, { __index = function()
	return { r = 1, g = 1, b = 1, colorStr = "ffffffff", WrapTextInColorCode = function(_, text) return text end,
		GenerateHexColor = function() return "ffffffff" end, GetRGB = function() return 1, 1, 1 end }
end })
-- One chat window, showing System messages as the client's first window does: a printed line lands in client.chat.
ChatFrame1 = { AddMessage = function(_, text) client.chat[#client.chat + 1] = text end,
	ContainsMessageGroup = function(_, group) return group == "SYSTEM" end }
CHAT_FRAMES = { "ChatFrame1" }
DEFAULT_CHAT_FRAME = ChatFrame1
C_AddOns = { GetAddOnMetadata = function(addon, field) return field == "Title" and addon or nil end,
	IsAddOnLoaded = function() return false end } -- no other addon is installed beside the one checked
C_Map = { GetBestMapForUnit = function() return nil end, GetMapInfo = function() return nil end,
	GetPlayerMapPosition = function() return nil end }
EventRegistry = { RegisterCallback = function() end }
EventUtil = { ContinueOnAddOnLoaded = function(name, callback)
	client.loaded = client.loaded or {}
	table.insert(client.loaded, { name = name, callback = callback })
end, ContinueOnPlayerLogin = function(callback) callback() end }
hooksecurefunc = function() end

-- Frames record their event handlers, so a test can fire the client's events (client.Fire). Any other
-- frame method is a stub. A frame or region made without a template, of a type the client's API documentation has its own
-- system for (SimpleButtonAPI for a Button), answers only the documented widget methods and nil for any other name, as the
-- client does: a call to a method the client lacks then fails here too, as "attempt to call method 'Name' (a nil value)".
-- An unknown name reads as nil rather than raising, since an addon reads its own fields on a frame before it sets them
-- (`self.rows = self.rows or {}`) and tests a method before calling it. Neither the docs nor Blizzard's Lua say which
-- systems a type inherits, so any documented widget method passes on any such type. A template adds methods the docs never
-- list, so its frames answer any name.
client.frames = {}
-- Forgets every frame made so far, for a spec that loads the addon again per case.
function client.ClearFrames() client.frames = {} end
-- A model scene's actors have no scripts in Forever 1.60.1: actor:SetScript is nil there (measured on the Steam Deck,
-- 2026-11-27); Blizzard sets actor scripts in XML. Every other actor method is a stub.
local NO_ACTOR_METHODS = { SetScript = true, HookScript = true, GetScript = true }
local actorMeta = { __index = function(_, name)
	if NO_ACTOR_METHODS[name] then return nil end
	return client.Stub("actor." .. name)
end }
local frameMeta = { __index = function(_, name)
	if name == "CreateActor" then return function() return setmetatable({}, actorMeta) end end
	return client.Stub("frame." .. name)
end }
local strictTypes, widgetMethods
local function Strict(kind, template)
	if not strictTypes then
		strictTypes, widgetMethods = {}, {}
		for system, methods in pairs(client.API().widgets) do
			local own = system:match("^Simple(%a+)API$")
			if own then strictTypes[own] = true end
			for _, method in ipairs(methods) do widgetMethods[method] = true end
		end
	end
	return template == nil and strictTypes[kind] == true
end
local REGION_TYPES = { CreateTexture = "Texture", CreateFontString = "FontString", CreateLine = "Line", CreateMaskTexture = "MaskTexture" }
local strictMeta = {}
strictMeta.__index = function(_, name)
	if not widgetMethods[name] then return nil end
	if REGION_TYPES[name] then
		return function(_, _, _, template)
			if not Strict(REGION_TYPES[name], template) then return client.Stub("frame." .. name) end
			return setmetatable({}, strictMeta)
		end
	end
	return client.Stub("frame." .. name)
end
function CreateFrame(kind, _, _, template)
	local frame = setmetatable({ events = {}, scripts = {} }, Strict(kind, template) and strictMeta or frameMeta)
	function frame:RegisterEvent(event) self.events[event] = true end
	-- The unit filter is not modeled: a unit event reaches the frame for any unit, so a spec fires it with the unit it means.
	function frame:RegisterUnitEvent(event) self.events[event] = true end
	function frame:UnregisterEvent(event) self.events[event] = nil end
	function frame:UnregisterAllEvents() wipe(self.events) end
	function frame:SetScript(name, handler) self.scripts[name] = handler end
	-- A hook runs after the script already set, as in the client.
	function frame:HookScript(name, handler)
		local first = self.scripts[name]
		self.scripts[name] = first and function(...) first(...) handler(...) end or handler
	end
	function frame:GetScript(name) return self.scripts[name] end
	client.frames[#client.frames + 1] = frame
	return frame
end

-- Fires an event at every frame registered for it. Each handler error is kept with the event's name
-- (client.errors), so a test can fail on it rather than pass with the error hidden.
client.errors, client.standInLimits = {}, {}
function client.Fire(event, ...)
	for _, frame in ipairs(client.frames) do
		local handler = frame.events[event] and frame.scripts.OnEvent
		if handler then
			local ok, problem = pcall(handler, frame, event, ...)
			if not ok then
				problem = event .. ": " .. tostring(problem)
				-- A stand-in is a table where the client answers a number or a string; arithmetic, a comparison
				-- or Lua 5.1's string functions on it fail here and never in the game. Those are listed apart,
				-- not counted as errors, so no addon changes its code for the stand-ins.
				local limit = problem:find("compare %a+ with table") or problem:find("compare table with")
					or problem:find("arithmetic on .-table value") -- with or without a field name (LuaJIT)
					or problem:find("string expected, got table") or problem:find("number expected, got table")
				table.insert(limit and client.standInLimits or client.errors, problem)
			end
		end
	end
end

-- Settings: the add-on setting's inbound call refuses function values in any argument
-- (Blizzard_SettingsInbound.lua, ErrorIfFunctionArgs). The proxy setting's takes them, but ProxySettingMixin:Init calls a
-- function default or name unprotected (Blizzard_Setting.lua, ErrorIfInvalidSettingArguments), so one from addon code
-- taints the SettingsPanel.settings entry that an action button's click walks; the stand-in refuses it. A setting reads,
-- writes and resets as Blizzard's SettingMixin does: a write the derived setter ignores still announces the value.
-- client.settings holds each setting by its key (add-on) or variable (proxy).
client.settings = {}
client.PROXY_FUNCTION = "a proxy setting's default or name is a function: Blizzard calls it unprotected at creation "
	.. "(ProxySettingMixin:Init), tainting SettingsPanel.settings and with it every action button's click"
-- The setting a registration returns belongs to Blizzard: a field written on it is a write into its object, so the
-- stand-in hands back a view that refuses writes and runs each method on the real one.
local function ReadOnly(setting)
	return setmetatable({}, {
		__index = function(_, field)
			local value = setting[field]
			if type(value) == "function" then return function(_, ...) return value(setting, ...) end end
			return value
		end,
		__newindex = function(_, field) error("a field was written on a setting Blizzard owns: " .. tostring(field), 2) end,
	})
end
function client.NewSetting(kind, _, ...)
	local arguments, count = { ... }, select("#", ...)
	if kind == "addon" then
		for index = 1, count do
			assert(type(arguments[index]) ~= "function", "Function values are not allowed for settings APIs")
		end
	else
		assert(type(arguments[3]) ~= "function" and type(arguments[4]) ~= "function", client.PROXY_FUNCTION)
	end
	local setting
	if kind == "addon" then
		local variable, key, store, _, label, default = ...
		if store[key] == nil then store[key] = default end -- AddOnSettingMixin:Init writes the default where none is saved
		setting = { variable = variable, key = key, label = label }
		function setting:GetValueDerived() return store[key] end
		function setting:SetValueDerived(value) store[key] = value end
		function setting:GetDefaultValueDerived() return default end
	else
		-- Settings.RegisterProxySetting(category, variable, varType, name, default, getValue, setValue)
		local variable, _, label, default, getValue, setValue = ...
		setting = { variable = variable, key = variable, label = label }
		function setting:GetValueDerived() return getValue() end
		function setting:SetValueDerived(value) setValue(value) end
		function setting:GetDefaultValueDerived() return default end
	end
	function setting:GetValue() return self:GetValueDerived() end
	function setting:GetDefaultValue() return self:GetDefaultValueDerived() end
	function setting:SetValue(value)
		if self:GetValueDerived() ~= value then self:SetValueDerived(value) end
		if self.callback then self.callback(self, value) end
	end
	-- Ignores a modify predicate, and leaves a setting with no default alone (Blizzard_Setting.lua, SetValueToDefault).
	function setting:SetValueToDefault()
		if self:GetDefaultValueDerived() == nil then return false end
		self:SetValue(self:GetDefaultValueDerived())
		return true
	end
	function setting:NotifyUpdate() if self.callback then self.callback(self, self:GetValueDerived()) end end
	function setting:SetValueChangedCallback(callback) self.callback = callback end
	local view = ReadOnly(setting)
	client.settings[setting.key] = view
	return view
end

-- Settings: every row the kit adds is recorded in order.
client.rows = {}
local function Category()
	return { GetID = function() return 1 end, SetExpanded = function() end }, { AddInitializer = function(_, row) table.insert(client.rows, row) end,
		GetInitializers = function() return client.rows end }
end
Settings = setmetatable({
	RegisterVerticalLayoutCategory = Category,
	RegisterVerticalLayoutSubcategory = Category,
	RegisterAddOnSetting = function(...) return client.NewSetting("addon", ...) end,
	RegisterProxySetting = function(...) return client.NewSetting("proxy", ...) end,
	CreateCheckbox = function(_, setting, tooltip)
		local row = { checkbox = setting.label, tooltip = tooltip }
		function row:Indent() end
		function row:AddModifyPredicate() end
		function row:AddEvaluateStateCVar() end
		function row:AddEvaluateStateFrameEvent() end
		table.insert(client.rows, row)
		return row
	end,
	CreateSliderOptions = function(minimum, maximum, step)
		local options = { minimum = minimum, maximum = maximum, step = step }
		function options:SetLabelFormatter(side, formatter) self.side, self.formatter = side, formatter end
		return options
	end,
	CreateSlider = function(_, setting, options, tooltip)
		local row = { slider = setting.label, options = options, tooltip = tooltip }
		function row:Indent() end
		function row:AddModifyPredicate() end
		function row:AddEvaluateStateCVar() end
		function row:AddEvaluateStateFrameEvent() end
		table.insert(client.rows, row)
		return row
	end,
	VarType = { Boolean = "boolean", Number = "number", String = "string" },
}, { __index = function(settings, name) return client.Stub("Settings." .. name) end })
function CreateSettingsListSectionHeaderInitializer(title) return { header = title } end
function CreateSettingsButtonInitializer(title, _, _, tooltip) return { button = title, tooltip = tooltip } end
MinimalSliderWithSteppersMixin = { Label = { Left = 0, Right = 1, Top = 2, Min = 3, Max = 4 } }

-- Runs the ADDON_LOADED callbacks registered for addonName, as the client does once saved data is read.
-- Then the start-up events, in the client's order, for code that waits for login (key bindings are read then).
-- Newest registration first: the client promises no order, and an addon that depends on its files'
-- registration order breaks in the game.
function client.Loaded(addonName)
	local loaded = client.loaded or {}
	for index = #loaded, 1, -1 do
		if loaded[index].name == addonName then loaded[index].callback() end
	end
	client.Fire("ADDON_LOADED", addonName)
	client.Fire("PLAYER_LOGIN")
	client.Fire("PLAYER_ENTERING_WORLD", true, false)
end

return client
