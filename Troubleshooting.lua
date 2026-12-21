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
	return "enabled", ns.db.enabled ~= false, "plates", ns.db.markPlates ~= false, "target", ns.db.markTarget ~= false,
		"party", ns.db.markFriends ~= false, "source_level", ns.db.sourceLevel, "gamepad_ui", toolkit.IsGamepadUI()
end
-- The lines docs/data.md "Known gaps" names as the evidence a tester's log brings. IDs and counts only.
ns.module.testerKeep = { ["target mark"] = true, ["drop unsure"] = true, ["forbidden plate"] = true }
ns.module.testerWatch = { FORBIDDEN_NAME_PLATE_UNIT_ADDED = true }
ns.module.testerFacts = { place = true }

-- The feature files' own traces.
-- question item named: does the client's own name for an item find it in a quest the seed does not know?
-- question item text: is a new quest's objective its item's name and a count, or words of its own that no name fits?
-- question drop learned: which mobs does play teach for an item, and how often does each drop it?
-- question want learned: which item does play match to an objective, and does a later match disagree?
-- question drop unsure: when a quest item's count rises, why did the loot teach nothing?
-- question hand in: does the window name a quest's items by ID, and do they differ from the seed or a match by count?
-- question vendor cull: which quest items does a vendor sell that the seed's sold list lacks, and did play learn drops for any?
-- question target mark: why does a targeted mob have a mark, or none?

function ns.Perf(name, started)
	toolkit:Time(ns.module, name, started)
end

function ns.PerfMs(name, ms)
	toolkit:TimeMs(ns.module, name, ms)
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

-- What the client's tooltip says of each quest on a unit: quest ID to true while an objective there is open. hidden is
-- true when a field of it can't be read.
local function GameQuests(data)
	local quests, hidden, questID = {}, false, nil
	for _, line in ipairs(data.lines) do
		if not toolkit.Readable(line.type) then
			hidden = true
		elseif line.type == LINE.QuestTitle then
			questID = toolkit.Readable(line.id) and line.id or nil
			hidden = hidden or not questID
			if questID then quests[questID] = quests[questID] or false end
		elseif line.type == LINE.QuestObjective and questID then
			if not toolkit.Readable(line.completed) then hidden = true
			elseif not line.completed then quests[questID] = true end
		end
	end
	return quests, hidden
end

-- Quest ID to its place in the log. The log leaves out a quest under a folded header, so the listed ones are asked for by ID.
-- Kept until a quest event, since every plate reads it.
local questIDs
local function QuestIDs()
	if questIDs then return questIDs end
	local quests = {}
	for id in ns.QUEST_DROPS.quests:gmatch("\n(%d+)=") do
		local questID = tonumber(id)
		if C_QuestLog.IsOnQuest(questID) then quests[questID] = C_QuestLog.GetLogIndexForQuestID(questID) or 0 end
	end
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader and info.questID then quests[info.questID] = index end
	end
	questIDs = quests
	return quests
end

-- Every item a quest is known to want, with the creatures that drop it and which of the three places said so.
local function Listed(questID)
	local rows = {}
	local function Add(from, item, creatures)
		for creature in pairs(creatures) do table.insert(rows, { from = from, item = item, creature = creature }) end
	end
	for item in pairs(ns.SeedWants(questID)) do Add("shipped", item, ns.SeedCreatures(item)) end
	for item in pairs(ns.db.learned.quests[questID] or {}) do Add("learned", item, ns.db.learned.items[item] or {}) end
	for item, want in pairs(ns.db.shared[questID] or {}) do Add("friends", item, want.creatures or {}) end
	return rows
end

-- Creature ID to its listed rows, so a plate looks up its own mob and does not build every quest's rows again. Kept with the quest IDs.
local rowsFor
local function RowsFor(creature)
	if not rowsFor then
		rowsFor = {}
		for questID in pairs(QuestIDs()) do
			for _, row in ipairs(Listed(questID)) do
				row.quest = questID
				rowsFor[row.creature] = rowsFor[row.creature] or {}
				table.insert(rowsFor[row.creature], row)
			end
		end
	end
	return rowsFor[creature] or {}
end

-- question list check: for each mob a list names for an active quest, does the client's own tooltip name that quest too, so the
-- list row is not needed? One line each time an answer changes.
local listAnswers = {}
local gameNamed = {} -- creature ID to true, once the client's tooltip named a quest on it
local function ListCheck(unit)
	local _, creature = toolkit.GUID(UnitGUID(unit))
	local data = creature and C_TooltipInfo.GetUnit(unit)
	if not data or not toolkit.Readable(data.lines) then return end
	local quests, hidden = GameQuests(data)
	if next(quests) then gameNamed[creature] = true end
	for _, row in ipairs(RowsFor(creature)) do
		local questID = row.quest
		local game = hidden and "hidden" or quests[questID] == nil and "silent" or quests[questID] and "open" or "done"
		local key = questID .. ":" .. row.item .. ":" .. creature .. ":" .. row.from
		if listAnswers[key] ~= game then
			listAnswers[key] = game
			toolkit:Trace(ns.module, "list check", "quest", questID, "item", row.item, "creature", creature, "from", row.from,
				"game", game, "related", toolkit.Describe(C_QuestLog.UnitIsRelatedToActiveQuest(unit)),
				"in_area", toolkit.Describe(C_Minimap.IsInsideQuestBlob(questID)), "bags", C_Item.GetItemCount(row.item),
				"dead", (toolkit.Describe(UnitIsDead(unit))))
		end
	end
end

-- question ask ahead: does the client's tooltip for a mob that is not here, asked by creature ID, name the quests it is for? A
-- mob whose own tooltip named one is asked the same way, so a no means something. Two GUIDs are tried, one made up and one
-- with the server's numbers from a mob seen.
local ASK_SECONDS, ASK_AGAIN_SECONDS = 0.1, 5
local askQueue, askedAhead, askAt = {}, {}, 0
local template
local function AskAhead(ask)
	for _, form in ipairs({ "made_up", "seen" }) do
		local guid = form == "made_up" and ("Creature-0-0-0-0-%d-0000000000"):format(ask.creature)
			or template and template:gsub("^(%a+%-%d+%-%d+%-%d+%-%d+%-)%d+", "%1" .. ask.creature, 1)
		local data = guid and C_TooltipInfo.GetHyperlink("unit:" .. guid)
		local lines = data and toolkit.Readable(data.lines) and data.lines
		local titles = {}
		if lines then
			for questID, open in pairs((GameQuests(data))) do table.insert(titles, questID .. ":" .. (open and "open" or "done")) end
		end
		toolkit:Trace(ns.module, "ask ahead", "quest", ask.quest, "item", ask.item, "creature", ask.creature, "why", ask.why,
			"form", form, "try", ask.try, "lines", lines and #lines or "none",
			"name", lines and lines[1] and toolkit.Describe(lines[1].leftText) or "-",
			"quests", #titles > 0 and table.concat(titles, ",") or "-")
	end
end

local function AskNext()
	askAt = askAt + 1
	local ask = askQueue[askAt]
	if not ask then
		askQueue, askAt = {}, 0
		return
	end
	local started = debugprofilestop()
	AskAhead(ask)
	ns.Perf("log ask ahead", started)
	C_Timer.After(ASK_SECONDS, AskNext)
end

local function QueueAsk(creature, why, questID, item)
	local key = creature .. ":" .. why .. ":" .. (questID or 0)
	if askedAhead[key] then return end
	askedAhead[key] = true
	for try = 1, 2 do
		-- The client may have to ask the server for a mob it has not met, so a first no is asked again.
		C_Timer.After(try == 1 and 0 or ASK_AGAIN_SECONDS, function()
			table.insert(askQueue, { creature = creature, why = why, quest = questID, item = item, try = try })
			if #askQueue == 1 then AskNext() end
		end)
	end
end

local function AskListed()
	for questID in pairs(QuestIDs()) do
		for _, row in ipairs(Listed(questID)) do QueueAsk(row.creature, row.from, questID, row.item) end
	end
end

local function AskNamed(unit)
	local guid = UnitGUID(unit)
	local kind, creature = toolkit.GUID(guid)
	if not creature or kind ~= "Creature" then return end
	-- The asks before the first mob was seen had only the made-up form.
	if not template then
		wipe(askedAhead)
		C_Timer.After(0, AskListed)
	end
	template = guid
	if gameNamed[creature] then QueueAsk(creature, "game_named") end
end

-- question sweep: which listed quests and mobs does this client still have? Each is asked for once by ID, with no need to have the
-- quest or be near the mob. The client saves the answers in its own cache when the game closes, and that says which
-- mobs it names itself (docs/dev.md).
-- How the server takes this many asks is not known, so the first press asks a few, and the next the rest once most answered.
local SWEEP_SECONDS, SWEEP_TRIES, SWEEP_FIRST, SWEEP_ENOUGH = 0.2, 2, 60, 0.9
local sweep
local sweepTested = false
local function SweepLine(when)
	local failed = {}
	for _, ask in ipairs(sweep.asks) do
		if not sweep.answers[ask.kind .. ask.id] then table.insert(failed, ask.kind .. ":" .. ask.id) end
	end
	toolkit:Trace(ns.module, "sweep", "when", when, "asks", #sweep.asks, "silent", #failed, "first", (table.concat(failed, ",", 1, math.min(#failed, 40))))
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
			math.ceil(((#run.asks - run.at) * SWEEP_SECONDS + ASK_AGAIN_SECONDS * 2) / 60)))
	end
	if not ask then
		run.try, run.at = run.try + 1, 0
		if run.try == SWEEP_TRIES and not run.small then toolkit:Debug("sweep asked them all, now asking again for the ones with no answer") end
		-- The last answers are still on their way.
		if run.try > SWEEP_TRIES then return C_Timer.After(ASK_AGAIN_SECONDS, function()
			run.ended = true
			SweepDone(run)
		end) end
		return C_Timer.After(ASK_AGAIN_SECONDS, function() SweepStep(run) end)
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
	toolkit:Debug(("sweep started: %d to ask, about %d minutes"):format(#asks, math.ceil((#asks * SWEEP_SECONDS + ASK_AGAIN_SECONDS * 2) / 60)))
	SweepStep(sweep)
end

-- No troubleshooting mark: the kit gives those no button, and the Deck has no keyboard. So testers are kept from it here.
if not toolkit.IsTester(ns.module) then
	table.insert(ns.commands, { action = "sweep", label = "All Quest Drops", button = "Read", run = Sweep,
		description = "Ask the game about every quest and mob on the drop list" })
end

-- Test Icon shows one icon on every mob and NPC that can be marked, quest or not, so a size or spot can be checked
-- anywhere. Party is the faded sword of a party member's need.
local lastTestIcon
local function TestIcon(value)
	if value == lastTestIcon then return end
	lastTestIcon = value
	ns.RefreshMarks()
	toolkit:Trace(ns.module, "test icon", "kind", value)
end
if not toolkit.IsTester(ns.module) then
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
end

-- question item facts: does anything the client says about an item tell one a vendor sells from a drop, so the sold list
-- could go? Vendor lines are the known sold, loot lines the rest, each item once a session. Does an unlimited stock read below 0?
local factsSeen = {}
local function ItemFacts(item, from, stock)
	if factsSeen[item] then return end
	local _, _, quality, level, minLevel, _, _, stack, equip, _, sell, class, subclass, bind, expansion, set, reagent =
		C_Item.GetItemInfo(item)
	if quality == nil then return end
	factsSeen[item] = true
	local tooltip, lines = C_TooltipInfo.GetItemByID(item), {}
	for _, line in ipairs(tooltip and tooltip.lines or {}) do table.insert(lines, line.type) end
	toolkit:Trace(ns.module, "item facts", "item", item, "from", from, "sold", ns.Sold(item) and true or false,
		"listed", ns.QUEST_DROPS.sold[item] == true, "stock", toolkit.Describe(stock), "quality", quality, "level", level, "min_level", minLevel, "class", class,
		"subclass", subclass, "stack", stack, "equip", equip, "sell", sell, "bind", bind, "expansion", expansion,
		"set", toolkit.Describe(set), "reagent", toolkit.Describe(reagent), "spell", C_Item.GetItemSpell(item) ~= nil,
		"unique", toolkit.Describe((C_Item.GetItemUniquenessByID(item))), "lines", (table.concat(lines, ",")))
end

local function LootFacts()
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		local item = toolkit.Readable(link) and C_Item.GetItemInfoInstant(link)
		if item then ItemFacts(item, "loot") end
	end
end

local function VendorFacts()
	for index = 1, GetMerchantNumItems() do
		local item = GetMerchantItemID(index)
		local info = C_MerchantFrame.GetItemInfo(index)
		if item and info then ItemFacts(item, "vendor", info.numAvailable) end
	end
end

-- One pass after each quest change, not one for each event of it.
local lookAgain = toolkit:Coalesce(ns.module, AskListed, nil, "quest sources log")

-- question unit read: for each plate and target, what do the tooltip and the game's yes or no say, and does the plate's UnitFrame exist yet?
local function UnitRead(unit, why)
	local started = debugprofilestop()
	local _, attackable = ns.Creature(unit)
	local need, source, kind = ns.ReadNeed(unit, attackable)
	local ms = debugprofilestop() - started
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	toolkit:Trace(ns.module, "unit read", "why", why, "unit", unit, "npc", NPC(unit), "need", toolkit.Describe(need),
		"kind", kind or "-", "source", source, "related", toolkit.Describe(C_QuestLog.UnitIsRelatedToActiveQuest(unit)),
		"dead", toolkit.Describe(UnitIsDead(unit)), "tapped", toolkit.Describe(UnitIsTapDenied(unit)),
		"attackable", toolkit.Describe(UnitCanAttack("player", unit)), "combat", toolkit.Describe(InCombatLockdown()),
		"unit_frame", toolkit.Describe(plate and plate.UnitFrame ~= nil), "plate_scale", toolkit.Describe(plate and plate:GetEffectiveScale()),
		"ms", ms)
	QuestLines(unit, why)
	ListCheck(unit)
	AskNamed(unit)
end

local function NameChecks()
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader and info.questID then
			for number, objective in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do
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
	questIDs, rowsFor = nil, nil
	NameChecks()
	lookAgain()
end

handlers.LOOT_READY = LootFacts
handlers.LOOT_OPENED = LootFacts
handlers.MERCHANT_SHOW = VendorFacts

function handlers.NAME_PLATE_UNIT_ADDED(unit)
	if toolkit.Readable(UnitIsPlayer(unit)) and UnitIsPlayer(unit) then return end
	UnitRead(unit, "plate")
end

-- question forbidden plate: are plates forbidden to addons in dungeons and battlegrounds on this client?
local forbiddenSeen = false -- the question is a yes or no, so one line a session
function handlers.FORBIDDEN_NAME_PLATE_UNIT_ADDED(unit)
	if forbiddenSeen then return end
	forbiddenSeen = true
	toolkit:Trace(ns.module, "forbidden plate", "unit", unit)
end

-- question item use: does the client ever say a quest item in the bags can be used on the target, before it is used?
-- Only a yes is logged: 2,836 reads gave none, and no read is known to have been the item's own mob.
local function ItemUse(unit)
	local answers = {}
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemQuestInfo(bag, slot)
			if info and info.isQuestItem then
				local can = C_QuestItemUse.CanUseQuestItemOnObject(ItemLocation:CreateFromBagAndSlot(bag, slot), unit, false)
				if can then table.insert(answers, toolkit.Describe(C_Container.GetContainerItemID(bag, slot))) end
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
	questIDs, rowsFor = nil, nil
	toolkit:Trace(ns.module, "quest changed", "event", event, "id", (toolkit.Describe((...))))
end

function handlers.QUEST_ACCEPTED(questID)
	QuestChanged("accepted", questID)
	NameChecks()
	lookAgain()
end
function handlers.QUEST_REMOVED(questID) QuestChanged("removed", questID) end
function handlers.QUEST_TURNED_IN(questID) QuestChanged("turned in", questID) end
function handlers.QUEST_WATCH_UPDATE(questID)
	QuestChanged("watch", questID)
	lookAgain()
end
function handlers.UNIT_QUEST_LOG_CHANGED(unit)
	QuestChanged("unit log", unit)
	if unit ~= "player" and not unit:find("^party%d") then return end
	Shown("event")
	nextFrame()
end
function handlers.QUEST_DATA_LOAD_RESULT(questID, success)
	if sweep and success then sweep.answers["quest" .. questID] = true end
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

-- Core calls this once the saved data and the options are ready.
function ns.StartWorkingLog()
	toolkit:StartLog(ns.module, ns.db, handlers)
end
--@end-debug@
