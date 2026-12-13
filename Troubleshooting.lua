-- The log (docs/dev.md). A tester build, which every beta and release is, keeps only the toolkit's lines
-- and what testerKeep lists.
local _, ns = ...

--@debug@
local toolkit = ns.toolkit

local LINE = Enum.TooltipDataLineType
local QUEST_LINES = { [LINE.QuestTitle] = "title", [LINE.QuestObjective] = "objective", [LINE.QuestPlayer] = "player" }
-- Every field a quest line carries, whatever its name, so the log shows what the client gives.
local FIELD_CAP = 24

-- What a report of a missing or wrong mark needs (toolkit docs/rules.md, "Tester build").
ns.module.stateCVars = { "nameplateShowEnemies", "nameplateShowFriendlyNpcs", "SoftTargetNameplateEnemy" }
function ns.module.state()
	return "enabled", ns.db.enabled ~= false, "gamepad_ui", toolkit.IsGamepadUI()
end
ns.module.testerFacts = { place = true }

function ns.Perf(name, started)
	toolkit:Time(ns.module, name, started)
end

local function NPC(unit)
	local kind, id = toolkit.GUID(UnitGUID(unit))
	return (kind or "?") .. ":" .. toolkit.Describe(id)
end

-- question friend quest: what does the client know of the objectives of a quest the player is not on, before and after it is
-- asked to load it?
local asked = {}
local function FriendQuest(questID, when)
	local kinds = {}
	for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		table.insert(kinds, toolkit.Describe(objective.type) .. ":" .. toolkit.Describe(objective.numRequired))
	end
	toolkit:Trace(ns.module, "friend quest", "quest", questID, "when", when, "objectives", #kinds, "kinds", (table.concat(kinds, ",")))
end

local function AskFriendQuest(questID)
	if not toolkit.Readable(questID) or not questID or asked[questID] or C_QuestLog.IsOnQuest(questID) then return end
	asked[questID] = true
	FriendQuest(questID, "seen")
	C_QuestLog.RequestLoadQuestByID(questID)
end

-- question quest line: which fields does each quest line of a unit's tooltip carry, and which are hidden in combat or an instance?
local function QuestLines(unit, why)
	local data = C_TooltipInfo.GetUnit(unit)
	if not data or not toolkit.Readable(data.lines) then
		return toolkit:Trace(ns.module, "quest line", "why", why, "unit", unit, "lines", "none")
	end
	for index, line in ipairs(data.lines) do
		local kind = toolkit.Readable(line.type) and QUEST_LINES[line.type]
		if kind or not toolkit.Readable(line.type) then
			local keys, fields = {}, {}
			for key in pairs(line) do
				if key ~= "leftText" and key ~= "rightText" and key ~= "type" then table.insert(keys, tostring(key)) end
			end
			table.sort(keys)
			for i = 1, math.min(#keys, FIELD_CAP) do
				table.insert(fields, keys[i] .. ":" .. toolkit.Describe(line[keys[i]]))
			end
			if kind == "title" then AskFriendQuest(line.id) end
			toolkit:Trace(ns.module, "quest line", "why", why, "unit", unit, "npc", NPC(unit), "index", index,
				"kind", kind or "hidden", "fields", (table.concat(fields, ",")))
		end
	end
end

-- question unit read: for each plate and target, what do the tooltip and the game's yes or no say, and does the plate's UnitFrame exist yet?
local function UnitRead(unit, why)
	local started = debugprofilestop()
	local need, source, kind = ns.Need(unit)
	local ms = debugprofilestop() - started
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	toolkit:Trace(ns.module, "unit read", "why", why, "unit", unit, "npc", NPC(unit), "need", toolkit.Describe(need),
		"kind", kind or "-", "source", source, "related", toolkit.Describe(C_QuestLog.UnitIsRelatedToActiveQuest(unit)),
		"dead", toolkit.Describe(UnitIsDead(unit)), "tapped", toolkit.Describe(UnitIsTapDenied(unit)),
		"attackable", toolkit.Describe(UnitCanAttack("player", unit)), "combat", toolkit.Describe(InCombatLockdown()),
		"unit_frame", toolkit.Describe(plate and plate.UnitFrame ~= nil), "plate_scale", toolkit.Describe(plate and plate:GetEffectiveScale()),
		"ms", ms)
	QuestLines(unit, why)
end

-- question objective: what kind does each objective of each quest in the log report (monster, item, object, event)?
local function Objectives(why)
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader and info.questID then
			for number, objective in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do
				toolkit:Trace(ns.module, "objective", "why", why, "quest", info.questID, "index", number,
					"type", toolkit.Describe(objective.type), "object_type", toolkit.Describe(objective.objectiveType),
					"finished", toolkit.Describe(objective.finished), "have", toolkit.Describe(objective.numFulfilled),
					"need", (toolkit.Describe(objective.numRequired)))
				-- question name check: where the seed knows a quest's item, does the client's own name for it fit the quest's text?
				if objective.type == "item" then
					for item in pairs(ns.SeedWants(info.questID)) do
						toolkit:Trace(ns.module, "name check", "quest", info.questID, "index", number, "item", item,
							"loaded", C_Item.GetItemNameByID(item) ~= nil, "fits", ns.NameFits(objective.text, item),
							"text", (toolkit.Describe(objective.text)))
					end
				end
			end
		end
	end
end

local function Shown(why)
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		local unit = plate.GetUnit and plate:GetUnit()
		if unit then UnitRead(unit, why) end
	end
end

-- Does a plate on screen gain or lose its lines on the next frame after a quest change?
local nextFrame = toolkit:Coalesce(ns.module, function() Shown("next frame") end, nil, "reread log")

local handlers = {}

function handlers.PLAYER_ENTERING_WORLD()
	Objectives("world")
end

function handlers.NAME_PLATE_UNIT_ADDED(unit)
	if toolkit.Readable(UnitIsPlayer(unit)) and UnitIsPlayer(unit) then return end
	UnitRead(unit, "plate")
end

-- question forbidden plate: are plates forbidden to addons in dungeons and battlegrounds on this client?
function handlers.FORBIDDEN_NAME_PLATE_UNIT_ADDED(unit)
	toolkit:Trace(ns.module, "forbidden plate", "unit", unit)
end

-- question item use: does the client say which mobs a quest item in the bags can be used on, before it is used?
local function ItemUse(unit)
	local answers = {}
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemQuestInfo(bag, slot)
			if info and info.isQuestItem then
				local can = C_QuestItemUse.CanUseQuestItemOnObject(ItemLocation:CreateFromBagAndSlot(bag, slot), unit, false)
				table.insert(answers, toolkit.Describe(C_Container.GetContainerItemID(bag, slot)) .. ":" .. toolkit.Describe(can))
			end
		end
	end
	if #answers > 0 then toolkit:Trace(ns.module, "item use", "npc", NPC(unit), "items", (table.concat(answers, ","))) end
end

function handlers.PLAYER_TARGET_CHANGED()
	if not UnitExists("target") then return end
	UnitRead("target", "target")
	if not UnitIsPlayer("target") then ItemUse("target") end
end

-- question quest changed: which quest events fire for kill credit, loot, abandon and turn-in, and in what order?
local function QuestChanged(event, ...)
	toolkit:Trace(ns.module, "quest changed", "event", event, "id", (toolkit.Describe((...))))
end

function handlers.QUEST_ACCEPTED(questID)
	QuestChanged("accepted", questID)
	Objectives("accepted")
end
function handlers.QUEST_REMOVED(questID) QuestChanged("removed", questID) end
function handlers.QUEST_TURNED_IN(questID) QuestChanged("turned in", questID) end
function handlers.QUEST_WATCH_UPDATE(questID) QuestChanged("watch", questID) end
function handlers.UNIT_QUEST_LOG_CHANGED(unit)
	QuestChanged("unit log", unit)
	if unit ~= "player" and not unit:find("^party%d") then return end
	Shown("event")
	nextFrame()
end
function handlers.QUEST_DATA_LOAD_RESULT(questID, success)
	if asked[questID] then FriendQuest(questID, success and "loaded" or "failed") end
end
function handlers.ADDON_RESTRICTION_STATE_CHANGED(...)
	QuestChanged("restriction", ...)
end

-- question unit changed: when a mob turns hostile or into another mob, which events fire, and does its creature ID change?
for _, event in ipairs({ "UNIT_FACTION", "UNIT_CLASSIFICATION_CHANGED", "UNIT_NAME_UPDATE" }) do
	handlers[event] = function(unit)
		if unit ~= "target" and not unit:find("^nameplate") then return end
		if toolkit.Readable(UnitIsPlayer(unit)) and UnitIsPlayer(unit) then return end
		toolkit:Trace(ns.module, "unit changed", "event", event, "unit", unit, "npc", NPC(unit),
			"rank", (toolkit.Describe(UnitClassification(unit))))
		UnitRead(unit, "changed")
	end
end

function handlers.PLAYER_REGEN_DISABLED()
	if UnitExists("target") then UnitRead("target", "combat") end
end

-- The kit does not time a log's own handlers, so a slow frame could be the log's work and not the marks'.
for event, handler in pairs(handlers) do
	handlers[event] = function(...)
		local started = debugprofilestop()
		handler(...)
		ns.Perf("log " .. event, started)
	end
end

-- Core calls this once the saved data and the options are ready.
function ns.StartWorkingLog()
	toolkit:StartLog(ns.module, ns.db, handlers)
end
--@end-debug@
