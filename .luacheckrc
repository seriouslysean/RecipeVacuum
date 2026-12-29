-- Lint for the client's Lua 5.1; vendored libraries are excluded: their code is not ours to change.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { ".claude", "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/ChatThrottleLib", "Libs/LibStub" } -- the toolkit is linted in its own repository
globals = { "RecipeVacuumDB", "RecipeVacuumCharDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = { "Mixin", "CreateFromMixins", "CreateAndInitFromMixin", "CreateUnsecuredFramePool", "DisplayInterfaceActionBlockedMessage", "WorldMapFrame", "SLASH_MAPPIN1", "GameTooltip_AddErrorLine", "ERR_NOT_IN_COMBAT", "NONE",
	"C_PartyInfo", "GetLootThreshold", "NUM_BAG_SLOTS", "NUM_CONTAINER_FRAMES", "C_Container", "C_Bank", "C_AuctionHouse", "AuctionHouseFrame",
	"SetTextureWithAddressModeOptions",
	"RunNextFrame", "geterrorhandler", "WowStyle1FilterDropdownStateEnabled", "WowStyle1FilterDropdownStateOver", "WowStyle1FilterDropdownStateDown", "WowStyle1FilterDropdownStateDisabled", "WowStyle1FilterDropdownStateDownOver", "SMART_NAV_INPUT_DIRECTION", "SmartNavigation", "GamepadMode", "C_RestrictedActions", "SmartNavigation_AddJumpNavigationOverride", "SmartNavigation_MarkFrameIgnored", "SmartNavigation_SetCustomCursorAnchorPointForFrame", "SmartNavigation_RegisterOutgoingDirNavCallback", "CreateAnchor", "GamepadScrollBarHint", "SmartNavigation_ClearIgnoreStatus", "SmartNavigation_ClearJumpNavigationOverridesInDirection", "SmartNavigation_MarkScrollFrameMaintainPreviousButtonOnScroll", "SmartNavigation_ShouldScrollFrameMaintainPreviousButtonOnScroll", "SmartNavigation_ResetData", "TextureKitConstants", "PlaySound", "SOUNDKIT", "ITEM_MIN_SKILL", "ITEM_SPELL_KNOWN", "MAP_PIN", "PROFESSIONS_NO_JOURNAL_ENTRIES", "GetLootRollItemInfo", "UnitClassification", "GetLootSlotInfo", "SmartNavigation", "GameFontHighlight", "GameFontNormal", "TRADESKILL_REAGENT_COUNT", "PROFESSIONS_REAGENT_CONTAINER_LABEL", "RED_FONT_COLOR", "InCombatLockdown", "GetUIPanel", "DIFFICULT_DIFFICULTY_COLOR", "FAIR_DIFFICULTY_COLOR", "EASY_DIFFICULTY_COLOR", "TRIVIAL_DIFFICULTY_COLOR", "GameTooltip_AddBlankLineToTooltip",
	"CaseAccentInsensitiveParse", "Spell", "TRANSMOG_SOURCE_4", "WORLD", "GetRealZoneText", "CreateVector2D", "GetInstanceInfo", "C_MapExplorationInfo", "BATTLE_PET_SOURCE_1", "BATTLE_PET_SOURCE_2", "ITEM_REQ_SKILL", "GetCVarBool", "BATTLE_PET_SOURCE_3", "C_AddOns", "C_EncodingUtil", "C_GossipInfo",
	"C_Reputation", "GetText", "ITEM_REQ_REPUTATION", "REPUTATION", "UnitSex", "C_Item", "C_Map", "C_MerchantFrame", "C_PlayerInfo", "C_QuestLog", "C_Spell", "C_SuperTrack", "C_Texture",
	"C_Timer", "C_TooltipInfo", "HEADER_COLON", "TooltipDataProcessor", "C_TradeSkillUI", "ChatFrameUtil", "ChatTypeInfo", "CopyTable",
	"CreateAtlasMarkup", "CreateColor", "CreateFrame", "date", "debugprofilestop", "DISABLED_FONT_COLOR", "DEFAULT_CHAT_FRAME", "Enum",
	"EventRegistry", "EventUtil", "FACTION_LABELS_FROM_STRING", "GameTooltip", "ItemUtil",
	"GameTooltip_AddColoredDoubleLine", "GameTooltip_AddColoredLine", "GameTooltip_AddDisabledLine",
	"GameTooltip_AddNormalLine", "GameTooltip_Hide", "GameTooltip_SetTitle", "GetBuildInfo", "GetLocale",
	"GetLootRollItemLink", "GetLootSlotLink", "GetLootSlotType", "GetLootSourceInfo", "GetMerchantItemID", "GetMerchantItemCostInfo", "GetMerchantItemCostItem", "MerchantFrame", "MERCHANT_ITEMS_PER_PAGE",
	"C_LootHistory", "GetCurrentGuildBankTab", "GetGuildBankItemLink", "GetMerchantFilter", "GetMerchantNumItems", "GetNumLootItems",
	"GetNumQuestChoices", "GetNumQuestRewards", "GetNumTrainerServices", "GetQuestID",
	"GetQuestItemInfo", "GetServerTime", "GetTime", "GetTrainerServiceCost",
	"GetTrainerServiceInfo", "GetTrainerServiceSkillReq", "GetTrainerServiceStepIndex",
	"GetTrainerServiceTypeFilter", "GRAY_FONT_COLOR", "HIGHLIGHT_FONT_COLOR", "hooksecurefunc", "IsFishingLoot", "IsInInstance", "issecretvalue", "IsTradeskillTrainer", "Item", "LibStub", "PROFESSIONS_CATEGORY_UNLEARNED", "PROFESSION_RECIPE_COLOR", "AVAILABLE", "UNAVAILABLE", "USED", "SOURCES", "CONTEXT_ACTION_LABEL_RESET_FILTERS", "GREEN_FONT_COLOR", "NORMAL_FONT_COLOR",
	"Professions", "ProfessionsFrame", "QUEST", "RAID_CLASS_COLORS", "REQUIRES_LABEL", "TRAINER_REQ_LEVEL", "TRAINER_REQ_LEVEL_RED", "PLAYER_LIST_DELIMITER",
	"SetTrainerServiceTypeFilter", "GetTrainerSelectionIndex", "ClassTrainerFrame", "FRIENDS", "CALENDAR_COPY_EVENT", "GetProfessions", "GetProfessionInfo", "C_Container", "strcmputf8i", "strjoin", "strsplit",
	"tContains", "tDeleteItem", "tostringall", "UiMapPoint",
	"UIParent", "UnitFactionGroup", "FACTION_HORDE", "FACTION_ALLIANCE", "UnitGUID", "UnitLevel", "UnitName", "C_Calendar", "C_DateAndTime", "UnitIsMinion", "UnitOwnerGUID", "UnitPlayerControlled", "RETRIEVING_DATA", "RETRIEVING_ITEM_INFO", "UNKNOWN", "BUTTON_LAG_AUCTIONHOUSE", "CLUB_FINDER_ANY_FLAG", "FACTION_NEUTRAL", "UNKNOWNOBJECT", "wipe", "SHOW", "HIDE", "nop", "PARENS_TEMPLATE", "QUESTION_MARK_ICON", }

-- The offline tests stand in for the client, so they define its globals on purpose.
files["tests"] = { std = "+busted", ignore = { "111", "112", "113", "121", "122", "142", "143", "211" } }

-- Natives the client's documentation and Blizzard's own code do not name (toolkit rules, "Tests").
-- undocumented: C_TradeSkillUI.GetAllRecipeIDs, the unlearned list is read from it in play (docs/design.md, "GetAllRecipeIDs")
-- undocumented: GetLootSourceInfo, a looted recipe's source is read from it in play (Record.lua)
