-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

-- A new character's first choice of whose finds its list shows, in the panel in place of the list (docs/data.md, "First choice").
-- Until it is made, the character is on Self Found: finds are recorded and sent, and other players' are not taken in.
local LEVEL = ns.LEVEL
local INSET, TOP, BUTTON_WIDTH, BUTTON_HEIGHT, TEXT_GAP, CARD_GAP = 24, 84, 220, 26, 6, 22

function ns.ChoiceWaits()
	return ns.options ~= nil and ns.options.levelPicked == false
end

-- The options page counts as choosing, so the panel never asks after it.
function ns.ChoiceMade()
	if ns.options.levelPicked == false then
		ns.options.levelPicked = true
		ns.toolkit:Trace(ns.module, "level chosen", "level", ns.options.sourceLevel)
	end
end

local CHOICES = {
	{ level = LEVEL.FRIENDS, label = FRIENDS, text = L["What you and your friends find. Recommended."], lit = true },
	{ level = LEVEL.SELF, label = L["Self Found"], text = L["What your own characters find."] },
	{ level = ns.LEVEL_SOLO, label = L["Solo Self Found"], text = L["What this character finds."] },
}

local function Text(parent, font, width)
	local text = parent:CreateFontString(nil, "ARTWORK", font)
	text:SetWidth(width)
	text:SetJustifyH("CENTER")
	return text
end

-- Our own Buttons throughout: a Blizzard menu would taint the Gamepad UI (docs/client-notes.md, "Gamepad").
function ns.MakeChoice(parent, picked)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetPoint("TOPLEFT", INSET, -TOP)
	frame:SetPoint("BOTTOMRIGHT", -INSET, INSET)
	local width = parent:GetWidth() - 2 * INSET
	local title = Text(frame, "GameFontNormal", width)
	title:SetPoint("TOP")
	title:SetText(L["Whose recipes should show?"])
	frame.buttons = {}
	local above = title
	for index, choice in ipairs(CHOICES) do
		local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
		button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
		button:SetText(choice.label)
		button:SetPoint("TOP", above, "BOTTOM", 0, -CARD_GAP)
		if choice.lit then button:LockHighlight() end
		button:SetScript("OnClick", function() picked(choice.level) end)
		local text = Text(frame, "GameFontHighlightSmall", width)
		text:SetPoint("TOP", button, "BOTTOM", 0, -TEXT_GAP)
		text:SetText(choice.text)
		frame.buttons[index] = button
		above = text
	end
	local note = Text(frame, "GameFontDisableSmall", width)
	note:SetPoint("TOP", above, "BOTTOM", 0, -CARD_GAP)
	note:SetText(L["Your finds go to friends, guild and group. Share My Finds in Options turns that off."])
	-- A released build keeps its log with no switch, so it says so where the player first chooses (kit docs/standards.md, "Tester build").
	if ns.toolkit.IsTester and ns.toolkit.IsTester(ns.module) then
		local log = Text(frame, "GameFontDisableSmall", width)
		log:SetPoint("TOP", note, "BOTTOM", 0, -TEXT_GAP)
		log:SetText(L["Recipe Vacuum logs data while you play that can be sent with any bug reports to help fix any issues."])
	end
	return frame
end
