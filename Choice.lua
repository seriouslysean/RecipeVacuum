-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...
local L = ns.L

-- A new character's first choice of whose finds its list shows, in the panel in place of the list (docs/data.md, "First choice").
-- Until it is made, the character is on Self Found: finds are recorded and sent, and other players' are not taken in.
local LEVEL = ns.LEVEL
local INSET, TOP, CARD_GAP = 8, 84, 0
-- A choice is one of the game's own choice cards, as it asks for a gameplay ruleset or an experience preset at character select
-- (Blizzard_GlueXML/Mainline/ExperiencePreset.xml:20-70, SuperDistrict.xml:4-49): the card, the ringed round icon, the name over
-- it and the words under it, and the yellow glow on the cursor's card (docs/client-notes.md, "First choice").
local ART_WIDTH, ART_HEIGHT, ART_MARGIN = 520, 530, 44 -- the preset card's art, and the clear space the art keeps round the card
local ICON_SIZE, RING_SIZE = 44, 56 -- the game's are 64 in an 80 ring, on a card more than twice ours
local NAME_TOP, TEXT_GAP, TEXT_PAD, FOOT_BOTTOM, CHECK_SIZE, TITLE_ROOM = 16, 8, 14, 16, 24, 20
local ART = { card = "Preset-Selection-Card-Regular", picked = "Preset-Selection-Card-Regular-yellow-glow", ring = "Mode-Selection-Ring",
	mask = "CircleMask", star = "PetJournal-FavoritesIcon" }
local STAR_SIZE = 16
local CHECK_GAP, CHECK_SHIFT = 0, 9 -- the tick's frame has its own clear edge; half its visible box and gap
-- The light the game mode buttons put behind the picked mode (Blizzard_GameModeSelect/GameModeSelect.xml:21-30).
local LIGHT = { top = "glues-gameMode-glw-top", bottom = "glues-gameMode-glw-bottom" }
local LIGHT_TOP_HEIGHT, LIGHT_BOTTOM_HEIGHT, LIGHT_INSET, LIGHT_ALPHA = 60, 90, 5, 0.45
local REST_GLOW = 0.14 -- the recommended card's resting glow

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

-- Solo Self Found is Self Found narrowed to one character, so it is a tick on that card, not a card of its own.
local CHOICES = {
	{ level = LEVEL.FRIENDS, label = FRIENDS, text = L["You and your friends"], icon = "Interface\\Icons\\INV_Misc_GroupNeedMore",
		badge = L["Recommended"] },
	{ level = LEVEL.SELF, label = L["Self Found"], text = L["Your characters"], icon = "Interface\\Icons\\INV_Misc_GroupLooking",
		narrow = { level = ns.LEVEL_SOLO, text = L["This character only"] } },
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
	title:SetText(L["Track recipes from"])
	frame.buttons = {}
	-- The cards share the room under the title, in the art's own shape.
	local room = parent:GetHeight() - TOP - INSET - TITLE_ROOM
	local scale = math.min(width / ART_WIDTH, room > 0 and room / #CHOICES / ART_HEIGHT or 1)
	local cardWidth, cardHeight, margin = ART_WIDTH * scale, ART_HEIGHT * scale, ART_MARGIN * scale
	local above, gap = title, CARD_GAP
	for _, choice in ipairs(CHOICES) do
		local card = CreateFrame("Button", nil, frame)
		card:SetSize(cardWidth, cardHeight)
		card:SetPoint("TOP", above, "BOTTOM", 0, -gap)
		above, gap = card, CARD_GAP - margin -- the art's clear space overlaps, so the cards sit close
		local background = card:CreateTexture(nil, "BACKGROUND")
		background:SetAllPoints()
		background:SetAtlas(ART.card)
		-- The recommended card's faint glow is the card's own glow art, the one drawn to its shape, under the plain card: only
		-- what spills past the card's edge shows, and the card stays sharp.
		if choice.badge then
			local under = card:CreateTexture(nil, "BACKGROUND", nil, -1)
			under:SetAllPoints()
			under:SetAtlas(ART.picked)
			under:SetAlpha(REST_GLOW)
		end
		-- The cursor's card: its own thin line lit, still and sharp, by the card's art added over itself in the game's gold.
		local line = card:CreateTexture(nil, "HIGHLIGHT")
		line:SetAllPoints()
		line:SetAtlas(ART.card)
		line:SetBlendMode("ADD")
		line:SetVertexColor(NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
		-- A soft light spread over the card's face, from its top and foot, on the cursor's card with the glow round it.
		for _, layer in ipairs({ "HIGHLIGHT" }) do
			do
				local top, bottom = card:CreateTexture(nil, layer), card:CreateTexture(nil, layer)
				top:SetAtlas(LIGHT.top)
				top:SetPoint("TOPLEFT", margin + LIGHT_INSET, -(margin + LIGHT_INSET))
				top:SetPoint("TOPRIGHT", -(margin + LIGHT_INSET), -(margin + LIGHT_INSET))
				top:SetHeight(LIGHT_TOP_HEIGHT)
				bottom:SetAtlas(LIGHT.bottom)
				bottom:SetPoint("BOTTOMLEFT", margin + LIGHT_INSET, margin + LIGHT_INSET)
				bottom:SetPoint("BOTTOMRIGHT", -(margin + LIGHT_INSET), margin + LIGHT_INSET)
				bottom:SetHeight(LIGHT_BOTTOM_HEIGHT)
				for _, light in ipairs({ top, bottom }) do
					light:SetBlendMode("ADD")
					light:SetAlpha(LIGHT_ALPHA)
				end
			end
		end
		local inner = cardWidth - 2 * (margin + TEXT_PAD)
		local name = Text(card, "GameFontNormalLarge", inner)
		name:SetPoint("TOP", 0, -(margin + NAME_TOP))
		name:SetText(choice.label)
		local icon = card:CreateTexture(nil, "ARTWORK")
		icon:SetSize(ICON_SIZE, ICON_SIZE)
		icon:SetPoint("TOP", name, "BOTTOM", 0, -TEXT_GAP - (RING_SIZE - ICON_SIZE) / 2)
		icon:SetTexture(choice.icon)
		local mask = card:CreateMaskTexture()
		mask:SetAtlas(ART.mask)
		mask:SetAllPoints(icon)
		icon:AddMaskTexture(mask)
		local ring = card:CreateTexture(nil, "OVERLAY")
		ring:SetAtlas(ART.ring)
		ring:SetSize(RING_SIZE, RING_SIZE)
		ring:SetPoint("CENTER", icon)
		local text = Text(card, "GameFontHighlight", inner)
		text:SetPoint("TOP", ring, "BOTTOM", 0, -TEXT_GAP)
		text:SetText(choice.text)
		if choice.badge then
			local badge = card:CreateFontString(nil, "ARTWORK", "GameFontNormal")
			badge:SetText(choice.badge)
			badge:SetPoint("BOTTOM", (STAR_SIZE + 2) / 2, margin + FOOT_BOTTOM + 4)
			local star = card:CreateTexture(nil, "ARTWORK")
			star:SetAtlas(ART.star)
			star:SetSize(STAR_SIZE, STAR_SIZE)
			star:SetPoint("RIGHT", badge, "LEFT", -2, 0)
		end
		local check
		if choice.narrow then
			check = CreateFrame("CheckButton", nil, card, "UICheckButtonTemplate")
			check:SetSize(CHECK_SIZE, CHECK_SIZE)
			local label = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			label:SetText(choice.narrow.text)
			-- The tick and its words sit centred as one at the card's foot, on the line of the other card's "Recommended": the
			-- words are set off by half the tick's visible box and its gap, a whole number so the text stays sharp.
			label:SetPoint("BOTTOM", CHECK_SHIFT, margin + FOOT_BOTTOM + 4)
			check:SetPoint("RIGHT", label, "LEFT", -CHECK_GAP, 0)
		end
		card:SetScript("OnClick", function()
			picked(check and check:GetChecked() and choice.narrow.level or choice.level)
		end)
		frame.buttons[#frame.buttons + 1] = card
		if check then frame.buttons[#frame.buttons + 1] = check end
	end
	return frame
end
