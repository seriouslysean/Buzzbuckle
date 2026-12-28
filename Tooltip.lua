local _, ns = ...
local toolkit = ns.toolkit
local LINE = Enum.TooltipDataLineType

-- The game's tooltip names the quest on most mobs a quest needs, and on some that drop an ordinary item it does not. This adds
-- the lines it leaves out. The game's own function draws them, so the icon, font and spacing are its own
-- (Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua, ProcessLineData).

local logged = {} -- creature ID to true, so a working build says each once a session

-- A unit the player cannot attack has no loot to take, as in Marks.lua.
local function Friendly(guid)
	local unit = UnitTokenFromGUID(guid)
	if not toolkit.Readable(unit) then return false end
	local attackable = UnitCanAttack("player", unit)
	return toolkit.Readable(attackable) and not attackable
end

local function AddQuestLines(tooltip, data)
	-- In a group the game names each member over their count (docs/design.md).
	if tooltip ~= GameTooltip or not ns.options or ns.options.enabled == false or IsInGroup() then return end
	local kind, creature = toolkit.GUID(data.guid)
	if not creature or (kind ~= "Creature" and kind ~= "Vehicle") or not toolkit.Readable(data.lines) then return end
	local quests = ns.DropObjectives(creature)
	if #quests == 0 or Friendly(data.guid) then return end
	local named = {}
	for _, line in ipairs(data.lines) do
		if not toolkit.Readable(line.type) then return end
		if line.type == LINE.QuestTitle and toolkit.Readable(line.id) then named[line.id] = true end
	end
	for _, quest in ipairs(quests) do
		local title = not named[quest.id] and C_QuestLog.GetTitleForQuestID(quest.id)
		if title then
			tooltip:ProcessLineData({ type = LINE.QuestTitle, id = quest.id, leftText = title, leftColor = NORMAL_FONT_COLOR })
			for _, objective in ipairs(quest) do
				tooltip:ProcessLineData({ type = LINE.QuestObjective, leftText = objective.text, leftColor = HIGHLIGHT_FONT_COLOR,
					wrapText = true, completed = objective.finished, numFulfilled = objective.numFulfilled, numRequired = objective.numRequired })
			end
			if ns.module.log.WORKING and not logged[creature] then
				logged[creature] = true
				ns.module.log.working("quest tooltip", "by", "ours", "creature", creature, "quest", quest.id)
			end
		end
	end
end
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, toolkit:Timed(ns.module, "tooltip lines", AddQuestLines))
