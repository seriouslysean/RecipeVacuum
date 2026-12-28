-- A check on the recipes this character knows, in a vendor's list. The list, its pages and its buttons stay the game's.
local _, ns = ...
local toolkit, log = ns.toolkit, ns.module.log

local CHECK, SIZE, OVERHANG = "transmog-icon-tick-small", 14, 2 -- every item mark's art, size and corner (toolkit decision 0151)

-- What the game said of each item since the window opened or a recipe was learned. Blizzard redraws the window on each bag
-- change, and reading an item takes 0.4 to 1.3 ms (Deck, build 71619).
local known = {}
local marks = setmetatable({}, { __mode = "k" }) -- [Blizzard's button] = its mark

local function SaysKnown(tooltip)
	for _, line in ipairs(tooltip.lines) do
		if line.type == Enum.TooltipDataLineType.UsageRequirement
			and line.requirementType == Enum.TooltipDataUsageRequirementType.NotAlreadyKnown then
			return true
		end
	end
	return false
end

-- Nil while the game loads the item. Blizzard's window asks for it and goes over the page again as it arrives.
local function IsKnown(itemID, index)
	if known[itemID] == nil and C_Item.IsItemDataCachedByID(itemID) then
		local tooltip = C_TooltipInfo.GetMerchantItem(index)
		if tooltip then known[itemID] = SaysKnown(tooltip) end
	end
	return known[itemID]
end

local function SetCheck(button, shown)
	local mark = marks[button]
	if not mark then
		if not shown then return end
		mark = toolkit.NewMark(button)
		mark:SetAtlas(CHECK)
		mark.Icon:SetSize(SIZE, SIZE)
		mark.Icon:SetPoint("TOPRIGHT", button, "TOPRIGHT", OVERHANG, OVERHANG)
		marks[button] = mark
	end
	mark:SetShown(shown)
end

-- One line for each page with a recipe, written again only when it differs, as Blizzard redraws a page again and again.
local lastLine
local function LogPage(recipes)
	local lists = { checked = {}, not_known = {}, loading = {} }
	for _, itemID in ipairs(recipes) do
		local list = lists[known[itemID] and "checked" or known[itemID] == false and "not_known" or "loading"]
		list[#list + 1] = itemID
	end
	local checked, unknown, loading = table.concat(lists.checked, ","), table.concat(lists.not_known, ","), table.concat(lists.loading, ",")
	local line = strjoin(" ", checked, unknown, loading)
	if #recipes == 0 or line == lastLine then return end
	lastLine = line
	log.beta("known recipes", "page", MerchantFrame.page, "checked", checked, "not_known", unknown, "loading", loading)
end

local function MarkPage()
	if not MerchantFrame:IsVisible() then return end
	local on = ns.options.markKnown and MerchantFrame.selectedTab == 1 -- the other tab is Buyback
	local before, recipes = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE, {}
	for place = 1, MERCHANT_ITEMS_PER_PAGE do
		-- Nil for a currency and past the end of the list.
		local itemID = on and GetMerchantItemID(before + place)
		itemID = itemID and ns.IsRecipeItem(itemID)
		if itemID then recipes[#recipes + 1] = itemID end
		SetCheck(_G["MerchantItem" .. place .. "ItemButton"], itemID and IsKnown(itemID, before + place) or false)
	end
	if on and log.BETA then LogPage(recipes) end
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

-- A recipe learned with the window open: Blizzard may have redrawn it before the game's answer changed.
local ReadAgain = toolkit:Coalesce(ns.module, function()
	wipe(known)
	MarkPage()
end, nil, "known recipes again")
toolkit:EventFrame(ns.module, { NEW_RECIPE_LEARNED = function()
	if MerchantFrame:IsVisible() then ReadAgain() end
end })
