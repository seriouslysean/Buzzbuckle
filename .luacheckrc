-- Lint for the client's Lua 5.1; embedded libraries are linted by their own authors.
-- `globals` lists the only globals the addon sets; add each game global it reads to `read_globals`.
std = "lua51"
exclude_files = { "Libs/JigBoltgripToolkit", "Libs/AceLocale-3.0", "Libs/LibStub" }
globals = { "BuzzbuckleDB", "SlashCmdList", "SLASH_BOLTGRIP1", "BINDING_HEADER_JIGBOLTGRIPTOOLKIT" }
max_line_length = false
ignore = { "21./self", "212" }
read_globals = {
	"EventUtil", "GENERAL", "LibStub", "Enum", "CreateFrame", "CreateFramePool", "C_NamePlate", "C_QuestLog", "C_Texture", "UISpecialFrames",
	"C_TooltipInfo", "C_Timer", "TargetFrame", "UnitExists", "UnitGUID", "UnitIsPlayer", "UnitIsGameObject", "UnitIsDead",
	"UnitIsTapDenied", "UnitCanAttack", "InCombatLockdown", "debugprofilestop", "UIParent",
}
files["tests"] = { std = "+busted" }
