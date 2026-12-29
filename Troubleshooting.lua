-- What only a working build loads (docs/dev.md): the log's questions, their probes and the test icon.
local _, ns = ...

local toolkit = ns.toolkit

-- The feature files' own traces.
-- question drop learned: does a looted item's name fit a new quest's text, and which mobs does it teach?
-- question target mark: why does a targeted mob have a mark, or none?

-- question sweep: which listed quests and mobs does this client still have? Each is asked for once by ID, with no need to have the
-- quest or be near the mob. The client saves the answers in its own cache when the game closes, and that says which
-- mobs it names itself (docs/dev.md).
-- How the server takes this many asks is not known, so the first press asks a few, and the next the rest once most answered.
local SWEEP_SECONDS, SWEEP_AGAIN_SECONDS, SWEEP_TRIES, SWEEP_FIRST, SWEEP_ENOUGH = 0.2, 5, 2, 60, 0.9
local sweep
local sweepTested = false
local function SweepLine(when)
	local failed = {}
	for _, ask in ipairs(sweep.asks) do
		if not sweep.answers[ask.kind .. ask.id] then table.insert(failed, ask.kind .. ":" .. ask.id) end
	end
	ns.module.log.working("sweep", "when", when, "asks", #sweep.asks, "silent", #failed, "first", (table.concat(failed, ",", 1, math.min(#failed, 40))))
	toolkit:Debug(("sweep %s: %d of %d answered"):format(when, #sweep.asks - #failed, #sweep.asks))
	return (#sweep.asks - #failed) / #sweep.asks
end

local function SweepDone(run)
	if sweep ~= run then return end
	local answered = SweepLine(run.small and "test done" or "done")
	if not run.small then return toolkit:Debug("SWEEP FINISHED. Close the game now to save the answers.") end
	sweepTested = answered >= SWEEP_ENOUGH
	toolkit:Debug(sweepTested and "press Read again for the rest" or "too few answered, so stop here and report it")
end

local function SweepStep(run)
	if sweep ~= run then return end
	run.at = run.at + 1
	local ask = run.asks[run.at]
	local quarter = math.floor(run.at * 4 / #run.asks)
	if run.try == 1 and not run.small and quarter > run.quarter and quarter < 4 then
		run.quarter = quarter
		toolkit:Debug(("sweep %d%% through, about %d minutes left"):format(quarter * 25,
			math.ceil(((#run.asks - run.at) * SWEEP_SECONDS + SWEEP_AGAIN_SECONDS * 2) / 60)))
	end
	if not ask then
		run.try, run.at = run.try + 1, 0
		if run.try == SWEEP_TRIES and not run.small then toolkit:Debug("sweep asked them all, now asking again for the ones with no answer") end
		-- The last answers are still on their way.
		if run.try > SWEEP_TRIES then return C_Timer.After(SWEEP_AGAIN_SECONDS, function()
			run.ended = true
			SweepDone(run)
		end) end
		return C_Timer.After(SWEEP_AGAIN_SECONDS, function() SweepStep(run) end)
	end
	local key = ask.kind .. ask.id
	if run.answers[key] then return SweepStep(run) end
	if ask.kind == "quest" then
		C_QuestLog.RequestLoadQuestByID(ask.id)
	else
		local data = C_TooltipInfo.GetHyperlink(("unit:Creature-0-0-0-0-%d-0000000000"):format(ask.id))
		local line = data and toolkit.Readable(data.lines) and data.lines[1]
		run.answers[key] = line and toolkit.Readable(line.leftText) and line.leftText ~= "" or nil
	end
	C_Timer.After(SWEEP_SECONDS, function() SweepStep(run) end)
end

-- A second press while it runs says how far it is.
local function Sweep()
	if sweep and not sweep.ended then return SweepLine("running") end
	local asks, seen = {}, {}
	for id in ns.QUEST_DROPS.quests:gmatch("\n(%d+)=") do table.insert(asks, { kind = "quest", id = tonumber(id) }) end
	for item in ns.QUEST_DROPS.items:gmatch("\n(%d+)=") do
		for creature in pairs(ns.SeedCreatures(tonumber(item))) do
			if not seen[creature] then
				seen[creature] = true
				table.insert(asks, { kind = "mob", id = creature })
			end
		end
	end
	local small = not sweepTested and #asks > SWEEP_FIRST
	if small then
		-- Spread over the whole list, so both quests and mobs are in it.
		local few, every = {}, #asks / SWEEP_FIRST
		for index = 1, SWEEP_FIRST do few[index] = asks[math.ceil(index * every)] end
		asks = few
	end
	sweep = { asks = asks, small = small, answers = {}, at = 0, try = 1, quarter = 0 }
	toolkit:Debug(("sweep started: %d to ask, about %d minutes"):format(#asks, math.ceil((#asks * SWEEP_SECONDS + SWEEP_AGAIN_SECONDS * 2) / 60)))
	SweepStep(sweep)
end

-- No troubleshooting mark: the kit gives those no button, and the Deck has no keyboard.
table.insert(ns.commands, { action = "sweep", label = "All Quest Drops", button = "Read", run = Sweep,
	description = "Ask the game about every quest and mob on the drop list" })

-- Test Icon shows one icon on every mob and NPC that can be marked, quest or not, so a size or spot can be checked
-- anywhere. Party is the faded sword of a party member's need.
local lastTestIcon
local function TestIcon(value)
	if value == lastTestIcon then return end
	lastTestIcon = value
	ns.RefreshMarks()
	ns.module.log.working("test icon", "kind", value)
end
ns.testIconSection = { heading = "Working Build", place = "working", rows = {
	{ kind = "choice", key = "testIcon", label = "Test Icon", default = "off", onChange = TestIcon,
		tooltip = "Show one icon on every mob and NPC, quest or not.", values = {
			{ value = "off", label = "Off" },
			{ value = "kill", label = "Sword" },
			{ value = "loot", label = "Pouch" },
			{ value = "use", label = "Gear" },
			{ value = "unsure", label = "Exclamation" },
			{ value = "party", label = "Party" },
		} },
} }

-- question objective text: is a new quest's item text the item's own name, as a learned drop needs, and does any other kind of
-- objective hide an item to collect first? Each is said once a session.
local toldTexts = {}
local function ObjectiveTexts()
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader and info.questID and info.questID > ns.QUEST_DROPS.last then
			for number, objective in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do
				local key = info.questID .. ":" .. number
				if not toldTexts[key] and toolkit.Readable(objective.text) and objective.text ~= "" then
					toldTexts[key] = true
					ns.module.log.working("objective text", "quest", info.questID, "index", number, "type", toolkit.Describe(objective.type),
						"text", (toolkit.Describe(objective.text)))
				end
			end
		end
	end
end

-- question failed quest: what does a mob's tooltip still list for a quest the player failed, and does the game still tie the
-- mob to a quest?
local LINE = Enum.TooltipDataLineType
local lastFailed = "" -- the last answer in the log, so the same one is logged once
local function TargetLines()
	local data, listed = C_TooltipInfo.GetUnit("target"), {}
	for _, line in ipairs(data and toolkit.Readable(data.lines) and data.lines or {}) do
		if not toolkit.Readable(line.type) then
			table.insert(listed, "hidden")
		elseif line.type == LINE.QuestTitle then
			table.insert(listed, "title:" .. toolkit.Describe(line.id))
		elseif line.type == LINE.QuestPlayer then
			table.insert(listed, "own:" .. tostring(toolkit.Readable(line.guid) and line.guid == UnitGUID("player")))
		elseif line.type == LINE.QuestObjective then
			table.insert(listed, "objective:" .. toolkit.Describe(line.numRequired) .. ":" .. toolkit.Describe(line.completed))
		end
	end
	return table.concat(listed, ",")
end

local function FailedQuests()
	local failed = {}
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local questID = C_QuestLog.GetQuestIDForLogIndex(index)
		if questID and questID > 0 and C_QuestLog.IsFailed(questID) then table.insert(failed, questID) end
	end
	local quests, creature, related, listed = table.concat(failed, ","), nil, nil, nil
	local exists = UnitExists("target")
	if quests ~= "" and toolkit.Readable(exists) and exists then
		creature = select(2, toolkit.GUID(UnitGUID("target")))
		related, listed = toolkit.Describe(C_QuestLog.UnitIsRelatedToActiveQuest("target")), TargetLines()
	end
	local answer = quests ~= "" and table.concat({ quests, creature or "-", related or "-", listed or "-" }, " ") or ""
	if answer == lastFailed then return end
	lastFailed = answer
	ns.module.log.working("failed quest", "quests", quests, "creature", creature, "related", related, "listed", listed)
end

-- question quest tooltip: do the quest lines Tooltip.lua adds look like the game's own? It says each line's type, color and
-- finished state on a mob the game names a quest for, what follows them, and the same for the game's party progress lines.
local function LineLook(lines)
	local looks = {}
	for _, line in ipairs(toolkit.Readable(lines) and lines or {}) do
		local color = line.leftColor
		if toolkit.Readable(line.type) then
			table.insert(looks, ("%d:%s:%s"):format(line.type, toolkit.Readable(color) and color:GenerateHexColor() or "-",
				toolkit.Describe(line.completed)))
		end
	end
	return table.concat(looks, ",")
end

local tooltipLooks = {} -- each look, so one is logged once a session
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
	if tooltip ~= GameTooltip or not toolkit.Readable(data.lines) then return end
	for _, line in ipairs(data.lines) do
		if toolkit.Readable(line.type) and line.type == LINE.QuestTitle and toolkit.Readable(line.id) then
			local progress = C_TooltipInfo.GetQuestPartyProgress(line.id)
			local look, party = LineLook(data.lines), LineLook(progress and progress.lines)
			if tooltipLooks[look .. " " .. party] then return end
			tooltipLooks[look .. " " .. party] = true
			return ns.module.log.working("quest tooltip", "by", "game", "creature", select(2, toolkit.GUID(data.guid)), "quest", line.id,
				"group", IsInGroup(), "lines", look, "party", party)
		end
	end
end)
toolkit:PictureWhen(ns.module, { { "tooltip game", "quest tooltip", by = "game" }, { "tooltip ours", "quest tooltip", by = "ours" },
	{ "tooltip ours done", "quest tooltip", by = "ours", done = true }, { "mark missed", "mark missed" } })

-- question mark missed: which mobs drop something a quest wants without a mark? Said once a session for each mob and item, with
-- a picture. "unread" is a mob no mark was asked about, such as one whose plate never showed.
-- question known drop: how many did the bags hold when a mob Buzzbuckle knows had no mark? Enough of them takes the mark off.
local lastNeed, missed = {}, {} -- each mob's last answer while alive, by its own GUID, and what is said already
local Need = ns.Need
function ns.Need(unit, id, attackable)
	local need, source, kind, friend = Need(unit, id, attackable)
	local guid = UnitGUID(unit)
	if guid and toolkit.Readable(guid) then lastNeed[guid] = need == true and friend ~= true end
	return need, source, kind, friend
end

-- The unfinished objectives in the log, as quest:index:type, and the letters each item objective asks for.
local function OpenObjectives()
	local open, texts = {}, {}
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local questID = C_QuestLog.GetQuestIDForLogIndex(index)
		for number, objective in ipairs(questID and questID > 0 and C_QuestLog.GetQuestObjectives(questID) or {}) do
			if not objective.finished then
				table.insert(open, ("%d:%d:%s"):format(questID, number, toolkit.Describe(objective.type)))
				if objective.type == "item" then texts[ns.Letters(objective.text)] = true end
			end
		end
	end
	return table.concat(open, ","), texts
end

local function MissedMarks()
	if ns.options.enabled == false then return end
	local open, texts -- read once a window, and only for a mob with no mark
	for slot = 1, GetNumLootItems() do
		local _, name, _, _, _, _, questItem, slotQuest, active = GetLootSlotInfo(slot)
		local link = GetLootSlotLink(slot)
		local item = link and toolkit.Readable(link) and toolkit.Readable(name) and toolkit.Readable(questItem) and C_Item.GetItemInfoInstant(link)
		-- The addon leaves out what a vendor sells or most mobs drop.
		local left = item and not questItem and (ns.QUEST_DROPS.common[item] or ns.QUEST_DROPS.sold[item])
		local sources = item and not left and { GetLootSourceInfo(slot) } or {}
		for index = 1, #sources, 2 do
			local guid = sources[index]
			local kind, creature = toolkit.GUID(guid)
			local key = ("%s:%s"):format(tostring(creature), tostring(item))
			if creature and (kind == "Creature" or kind == "Vehicle") and not lastNeed[guid] and not missed[key] then
				if not open then open, texts = OpenObjectives() end
				local named = texts[ns.Letters(name)] == true
				if (questItem or named) and ns.DropObjectives(creature)[1] then
					ns.module.log.working("known drop", "creature", creature, "item", item, "held", (C_Item.GetItemCount(item)))
				elseif questItem or named then
					missed[key] = true
					ns.module.log.working("mark missed", "creature", creature, "item", item, "mark", lastNeed[guid] == nil and "unread" or "none",
						"quest_item", questItem == true, "named", named, "slot_quest", toolkit.Describe(slotQuest), "active", toolkit.Describe(active), "open", open)
				end
			end
		end
	end
end

-- Core.lua starts the log with these.
ns.workingEvents = {
	PLAYER_ENTERING_WORLD = ObjectiveTexts,
	QUEST_ACCEPTED = ObjectiveTexts,
	QUEST_LOG_UPDATE = FailedQuests,
	PLAYER_TARGET_CHANGED = FailedQuests,
	LOOT_READY = MissedMarks,
	QUEST_DATA_LOAD_RESULT = function(questID, success)
		if sweep and success then sweep.answers["quest" .. questID] = true end
	end,
}
