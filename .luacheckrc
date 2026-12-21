-- Lint for the client's Lua 5.1; embedded libraries are linted by their own authors.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/AceComm-3.0", "Libs/CallbackHandler-1.0", "Libs/LibStub" }
globals = { "BuzzbuckleDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = {
	"EventUtil", "LibStub", "Enum", "CreateFrame", "CreateUnsecuredFramePool", "C_NamePlate", "NamePlateSetupOptions", "NamePlateConstants", "C_QuestLog", "C_Item", "wipe", "GetNumLootItems", "GetLootSlotLink", "GetLootSourceInfo", "GetQuestID", "GetNumQuestItems", "GetQuestItemLink", "GetQuestItemInfo", "GetQuestItemInfoLootType", "GetMerchantNumItems", "GetMerchantItemID", "C_MerchantFrame",
	"C_TooltipInfo", "IsInGroup", "C_Timer", "TargetFrame", "UnitExists", "UnitGUID", "UnitName", "UnitIsPlayer", "UnitIsGameObject", "UnitIsDead",
	"UnitIsTapDenied", "UnitCanAttack", "UnitClassification", "C_Container", "C_Minimap", "C_QuestItemUse", "ItemLocation", "NUM_BAG_SLOTS", "InCombatLockdown", "debugprofilestop", "GetTime", "Item", "OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION", "UIParent",
}
files["tests"] = { std = "+busted", ignore = { "111", "112", "113", "121", "122", "142", "143", "211" } }
-- undocumented: GetLootSourceInfo, the creature a looted item came from is read from it in play (Drops.lua)
