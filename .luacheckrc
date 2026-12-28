-- Lint for the client's Lua 5.1; embedded libraries are linted by their own authors.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/LibStub" }
globals = { "BuzzbuckleDB", "BuzzbuckleCharDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = {
	"EventUtil", "LibStub", "Enum", "CreateFrame", "CreateUnsecuredFramePool", "C_NamePlate", "NamePlateSetupOptions", "NamePlateConstants", "C_QuestLog", "C_Item", "wipe", "GetNumLootItems", "GetLootSlotInfo", "GetLootSlotLink", "GetLootSourceInfo",
	"C_TooltipInfo", "IsInGroup", "C_Timer", "TargetFrame", "UnitExists", "UnitGUID", "UnitName", "UnitIsPlayer", "UnitIsGameObject", "UnitIsDead",
	"UnitIsTapDenied", "UnitCanAttack", "UnitTokenFromGUID", "OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION", "UIParent",
	"GameTooltip", "TooltipDataProcessor", "NORMAL_FONT_COLOR", "HIGHLIGHT_FONT_COLOR", "GRAY_FONT_COLOR",
}
files["tests"] = { std = "+busted", ignore = { "111", "112", "113", "121", "122", "142", "143", "211" } }
-- undocumented: GetLootSourceInfo, the creature a looted item came from is read from it in play (Drops.lua)
