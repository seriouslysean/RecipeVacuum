-- A check on the recipes this character knows, and on those it holds and has yet to learn, in a vendor's list. The list, its pages and its buttons stay the game's.
local _, ns = ...
local toolkit, log = ns.toolkit, ns.module.log

local SIZE, OVERHANG = 14, 2 -- every item mark's size and corner (toolkit decision 0151)
local ATLAS = { known = "transmog-icon-tick-small", held = "activities-icon-checkmark-small-yellow" }

-- What the game said of each item since the window opened or a recipe or a rank was learned. Blizzard redraws the window on
-- each bag change, and reading an item takes 0.4 to 1.3 ms (Deck, build 71619).
local known = {}
local bookReads = {} -- [rank book] = what its tooltip and its profession's cap said, in a working build alone
local marks = setmetatable({}, { __mode = "k" }) -- [Blizzard's button] = its mark

-- Nil while the client has not filled the tooltip.
local function SaysKnown(tooltip)
	local lines = ns.TooltipLines(tooltip)
	if not lines then return nil end
	for _, line in ipairs(lines) do
		if line.type == Enum.TooltipDataLineType.UsageRequirement
			and line.requirementType == Enum.TooltipDataUsageRequirementType.NotAlreadyKnown then
			return true
		end
	end
	return false
end

-- A rank takes the place of the one below it, and what the lower one's book says then is not known, so the profession's cap
-- answers for a rank book too (docs/design.md, "Known recipes at a vendor").
local function Learned(itemID, tooltip)
	local says, rank = SaysKnown(tooltip), ns.BookRank(itemID)
	if not rank then return says end
	local cap = ns.GetProfessionCaps()[rank.line] or 0
	if log.WORKING then bookReads[itemID] = ("%d tooltip=%s cap=%d"):format(itemID, tostring(says), cap) end
	if rank.band < ns.NextBand(cap) then return true end
	return says
end

-- Nil while the game loads the item. Blizzard's window asks for it and goes over the page again as it arrives.
local function IsKnown(itemID, index)
	if known[itemID] == nil and C_Item.IsItemDataCachedByID(itemID) then
		known[itemID] = Learned(itemID, C_TooltipInfo.GetMerchantItem(index))
	end
	return known[itemID]
end

-- "known", "held" for a copy in the bags or bank, or nil. The count is asked each time, as it changes with each buy.
local function StateOf(itemID, index)
	local isKnown = IsKnown(itemID, index)
	return isKnown and "known" or isKnown == false and C_Item.GetItemCount(itemID, true) > 0 and "held" or nil
end

local function SetCheck(button, state)
	local mark = marks[button]
	if not mark then
		if not state then return end
		mark = toolkit.NewMark(button)
		mark.Icon:SetSize(SIZE, SIZE)
		mark.Icon:SetPoint("TOPRIGHT", button, "TOPRIGHT", OVERHANG, OVERHANG)
		marks[button] = mark
	end
	if mark.state == state then return end
	mark.state = state
	if state then mark:SetAtlas(ATLAS[state]) end
	mark:SetShown(state ~= nil)
end

-- One line for each page with a recipe, written again only when it differs, as Blizzard redraws a page again and again.
local lastLine
local function LogPage(recipes, states)
	local lists = { known = {}, held = {}, neither = {}, loading = {}, books = {} }
	for _, itemID in ipairs(recipes) do
		local list = lists[known[itemID] == nil and "loading" or states[itemID] or "neither"]
		list[#list + 1] = itemID
		lists.books[#lists.books + 1] = bookReads[itemID]
	end
	for name, list in pairs(lists) do lists[name] = table.concat(list, ",") end
	local line = strjoin(" ", lists.known, lists.held, lists.neither, lists.loading, lists.books)
	if #recipes == 0 or line == lastLine then return end
	lastLine = line
	log.beta("known recipes", "page", MerchantFrame.page, "known", lists.known, "held", lists.held, "neither", lists.neither,
		"loading", lists.loading, unpack(lists.books ~= "" and { "rank_books", lists.books } or {}))
end

local function MarkPage()
	if not MerchantFrame:IsVisible() then return end
	local on = ns.options.markKnown and MerchantFrame.selectedTab == 1 -- the other tab is Buyback
	local before, recipes, states = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE, {}, {}
	for place = 1, MERCHANT_ITEMS_PER_PAGE do
		-- Nil for a currency and past the end of the list.
		local itemID = on and GetMerchantItemID(before + place)
		itemID = itemID and ns.IsRecipeItem(itemID)
		local state
		if itemID then
			state = StateOf(itemID, before + place)
			recipes[#recipes + 1], states[itemID] = itemID, state
		end
		SetCheck(_G["MerchantItem" .. place .. "ItemButton"], state)
	end
	if on and log.BETA then LogPage(recipes, states) end
end
MarkPage = toolkit:Timed(ns.module, "known recipes", MarkPage)
ns.MarkKnownRecipes = MarkPage

-- Each draw of a page and of Buyback, and each item that arrives late (Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua).
hooksecurefunc("MerchantFrame_UpdateMerchantInfo", MarkPage)
hooksecurefunc("MerchantFrame_UpdateBuybackInfo", MarkPage)
hooksecurefunc("MerchantFrame_UpdateItemQualityBorders", MarkPage)
MerchantFrame:HookScript("OnHide", function()
	wipe(known)
	lastLine = nil
end)

-- A recipe or a rank learned with the window open: Blizzard may have redrawn it before the game's answer changed.
local ReadAgain = toolkit:Coalesce(ns.module, function()
	wipe(known)
	MarkPage()
end, nil, "known recipes again")
local function OnLearned()
	if MerchantFrame:IsVisible() then ReadAgain() end
end
toolkit:EventFrame(ns.module, { NEW_RECIPE_LEARNED = OnLearned, SKILL_LINES_CHANGED = OnLearned })
