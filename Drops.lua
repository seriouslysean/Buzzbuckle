local _, ns = ...
local toolkit = ns.toolkit

-- The client names no quest on some mobs that drop an ordinary item, such as turtle meat. A small seed (Data/QuestDrops.lua) knows
-- those for every quest up to its last. The player's own loot teaches the newer quests (docs/data.md).

local seed = ns.QUEST_DROPS
-- Quest-bound items a quest needs for an objective that never names them, so the client names no quest on their mobs and a
-- loot window has no text to fit. By quest, with the objective each one is used up on (docs/data.md, "Quest drops").
local steps = {
	[94829] = { { item = 266148, objective = 1, mobs = { [256952] = true } } }, -- Farmers' Mementos to bury, from Twilight Raiders
}
local active = {} -- quest ID to true, for the quests in the log
local needed, neededBefore = {}, {} -- creature ID to true, for the items still short, now and at the read before
local states = {} -- quest ID to what the marks read of it, as last read
local listedLines, listedQuests -- the quest log's length when it was last listed
local seedWants, seedCreatures = {}, {} -- the seed's rows for the active quests, unpacked

-- A seed row, "ID=value,value" on a line of its own with its values in base 36. The text opens with a line end.
-- Found as plain text. A pattern tries every byte of the 20 KB, and a quest turned in reads dozens of rows.
local function Row(text, id)
	local _, start = text:find("\n" .. id .. "=", 1, true)
	return start and text:match("^[^\n]*", start + 1) or ""
end

-- Item ID to how many, for what the seed says a quest asks for.
local function SeedWants(questID)
	local wants = seedWants[questID]
	if not wants then
		wants = {}
		for item, count in Row(seed.quests, questID):gmatch("(%w+):(%w+)") do wants[tonumber(item, 36)] = tonumber(count, 36) end
		seedWants[questID] = wants
	end
	return wants
end

-- The client's own words around an objective that is optional, before or after it by language.
local OPTIONAL_BEFORE, OPTIONAL_AFTER = OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION:match("^(.-)%%s(.*)$")

-- A text without its count, spaces and marks. An objective's text is its item's name and a count, in an order and with
-- marks that differ by language (QUEST_ITEMS_NEEDED), so the two are the same once those are gone. A name keeps its own
-- numbers, which tell one page of a book from the next. Chinese can write a wide colon, and French a wide space before its own.
local function Letters(text)
	if not toolkit.Readable(text) then return "" end
	if OPTIONAL_BEFORE and text:sub(1, #OPTIONAL_BEFORE) == OPTIONAL_BEFORE and text:sub(#text - #OPTIONAL_AFTER + 1) == OPTIONAL_AFTER then
		text = text:sub(#OPTIONAL_BEFORE + 1, #text - #OPTIONAL_AFTER)
	end
	return (text:gsub("%d+/%d+", "", 1):gsub("\239\188\154", ""):gsub("\194\160", ""):gsub("[%s%p]", ""))
end

ns.Letters = Letters -- the test build's own look at the loot (Troubleshooting.lua)

-- Creature ID to true, for what the seed says drops an item.
function ns.SeedCreatures(item)
	local creatures = seedCreatures[item]
	if not creatures then
		creatures = {}
		for creature in Row(seed.items, item):gmatch("%w+") do creatures[tonumber(creature, 36)] = true end
		seedCreatures[item] = creatures
	end
	return creatures
end

-- Marks what drops each item the bags still hold too few of. Two items of one quest can need the same count, so the bags say
-- which is short, not the objective.
local function NeedDrops(item, need, mobs)
	if C_Item.GetItemCount(item) >= need then return end
	for creature in pairs(ns.SeedCreatures(item)) do needed[creature] = true end
	for creature in pairs(mobs or {}) do needed[creature] = true end
end

-- What the marks read of a quest, as one number. How many objectives it lists, which are finished, and whether it failed.
local function State(objectives, failed)
	local state = #objectives
	for _, objective in ipairs(objectives) do state = state * 2 + (objective.finished and 1 or 0) end
	return state * 2 + (failed and 1 or 0)
end

local function SameKeys(a, b)
	for key in pairs(a) do if not b[key] then return false end end
	for key in pairs(b) do if not a[key] then return false end end
	return true
end

-- The bags can catch up after the count that finished an item, and no quest event need follow. The marks
-- listen to no bag event, so a finished objective is read once more. Another one that finishes meanwhile starts the wait again.
local BAGS_SECONDS, BAGS_LONGEST = 1, 5
local ReadAgain = toolkit:Coalesce(ns.module, function() ns.RefreshLater() end, BAGS_SECONDS, "bags read", BAGS_LONGEST)

-- The log lists no quest under a collapsed header, so the quests with known drops are asked for by ID, and the events
-- name the rest.
local function FindKnown()
	for id in seed.quests:gmatch("\n(%d+)=") do
		local questID = tonumber(id)
		if C_QuestLog.IsOnQuest(questID) then active[questID] = true end
	end
	for _, known in ipairs({ ns.db.drops, steps }) do
		for questID in pairs(known) do
			if C_QuestLog.IsOnQuest(questID) then active[questID] = true end
		end
	end
end
FindKnown = toolkit:Timed(ns.module, "find known", FindKnown)

-- Whether anything the marks read of the player's own quests changed since the last read.
function ns.ReadDrops()
	if ns.options.enabled == false then return false end
	local changed = false
	needed, neededBefore = neededBefore, needed
	wipe(needed)
	-- The log is listed again only once its length changes. A quest swapped for another names itself (QUEST_ACCEPTED).
	local lines, quests = C_QuestLog.GetNumQuestLogEntries()
	if lines ~= listedLines or quests ~= listedQuests then
		changed = quests ~= listedQuests
		listedLines, listedQuests = lines, quests
		local listed = 0
		for index = 1, lines do
			local questID = C_QuestLog.GetQuestIDForLogIndex(index)
			if questID and questID > 0 then active[questID], listed = true, listed + 1 end -- a header has 0
		end
		-- Asked here, not at the loading screen. A first login's quests may not be there yet (docs/design.md).
		if listed < quests then FindKnown() end
	end
	local watched = 0
	for questID in pairs(active) do
		if not C_QuestLog.IsOnQuest(questID) then
			changed = changed or states[questID] ~= nil
			active[questID], seedWants[questID], states[questID] = nil, nil, nil
			wipe(seedCreatures)
		else
			watched = watched + 1
			local objectives, short = C_QuestLog.GetQuestObjectives(questID) or {}, false
			for _, objective in ipairs(objectives) do short = short or objective.type == "item" and not objective.finished end
			-- Nothing counts for a failed quest until it is taken again. Blizzard's tracker shows "Failed" in place of its
			-- objectives (Blizzard_ObjectiveTracker/Blizzard_QuestObjectiveTracker.lua, UpdateSingle).
			local failed = C_QuestLog.IsFailed(questID)
			short = short and not failed
			if short then
				for item, need in pairs(SeedWants(questID)) do NeedDrops(item, need) end
				for item, drop in pairs(ns.db.drops[questID] or {}) do NeedDrops(item, drop.need, drop.mobs) end
			end
			for _, step in ipairs(not failed and steps[questID] or {}) do
				local use = objectives[step.objective]
				if use and not use.finished then NeedDrops(step.item, use.numRequired - use.numFulfilled, step.mobs) end
			end
			local before, state = states[questID], State(objectives, failed)
			if before ~= state then
				states[questID], changed = state, true
				if before and short then ReadAgain() end
			end
		end
	end
	-- The log counts a quest under a header collapsed since login and does not list it, so nothing here sees it change.
	return changed or watched < quests or not SameKeys(needed, neededBefore)
end
ns.ReadDrops = toolkit:Timed(ns.module, "drops read", ns.ReadDrops)

local function Remember(questID)
	if toolkit.Readable(questID) then active[questID] = true end
end

function ns.DropNeeded(id)
	return id and needed[id] or false
end

-- The quests in the log that ask for something this creature drops, by ID, each with those objectives. A finished one counts,
-- as in the game's own tooltip. An objective names its item in the client's words only, so a quest waits until the client
-- has loaded every name: with one missing it would show without that objective.
function ns.DropObjectives(creature)
	local quests = {}
	for questID in pairs(active) do
		local names, loaded = {}, true
		local function Name(item, mobs)
			if not (mobs and mobs[creature] or ns.SeedCreatures(item)[creature]) then return end
			local name = Letters(C_Item.GetItemNameByID(item))
			if name ~= "" then names[name] = true return end
			loaded = false
			C_Item.RequestLoadItemDataByID(item)
		end
		for item in pairs(SeedWants(questID)) do Name(item) end
		for item, drop in pairs(ns.db.drops[questID] or {}) do Name(item, drop.mobs) end
		local used = {} -- the objectives a step's item goes to
		for _, step in ipairs(steps[questID] or {}) do used[step.objective] = step.mobs[creature] end
		if loaded and (next(names) or next(used)) and C_QuestLog.IsOnQuest(questID) and not C_QuestLog.IsFailed(questID) then
			local quest = { id = questID }
			for index, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
				if used[index] or objective.type == "item" and names[Letters(objective.text)] then table.insert(quest, objective) end
			end
			if quest[1] then table.insert(quests, quest) end
		end
	end
	table.sort(quests, function(a, b) return a.id < b.id end)
	return quests
end

-- The looted body's own GUID asks for its name, in the client's language. The client hides it inside a dungeon.
local function Announce(item, guid)
	if ns.options.chatAlerts == false then return end
	local data = C_TooltipInfo.GetHyperlink("unit:" .. guid)
	local line = data and toolkit.Readable(data.lines) and data.lines[1]
	local name = line and toolkit.Readable(line.leftText) and line.leftText or ""
	if name == "" then return toolkit:Say(ns.module, ns.voice.dropFoundUnnamed, toolkit.ItemText(item)) end
	toolkit:Say(ns.module, ns.voice.dropFound, toolkit.ItemText(item), name)
end

-- An item name's letters to the new quests that still ask for it. Nil while no quest is newer than the seed's last. The seed
-- was made from every quest up to that one, so an older quest has nothing to learn.
local function OpenWants()
	local open
	for questID in pairs(active) do
		if questID > seed.last then
			for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
				local letters = objective.type == "item" and not objective.finished and Letters(objective.text) or ""
				if letters ~= "" and toolkit.Readable(objective.numRequired) then
					open = open or {}
					open[letters] = open[letters] or {}
					table.insert(open[letters], { quest = questID, need = objective.numRequired })
				end
			end
		end
	end
	return open
end

-- Saves a mob as one that drops an item its quest wants. The item alone is saved for a mob the seed holds, so the quest marks
-- the seed's mobs too.
local function Learn(want, item, creature, guid)
	local listed = ns.SeedCreatures(item)[creature]
	local quest = ns.db.drops[want.quest] or {}
	local drop = quest[item]
	if drop and (listed or drop.mobs[creature]) then return end
	drop = drop or { need = want.need, mobs = {} }
	ns.db.drops[want.quest], quest[item] = quest, drop
	if not listed then
		drop.mobs[creature] = true
		Announce(item, guid)
	end
	ns.module.log.beta("drop learned", "quest", want.quest, "item", item, "creature", creature, "listed", listed == true)
	ns.RefreshLater()
end

-- No quest event follows a step's item into the bags, so a loot window that held one asks for a read once it closes.
local stepLoot = false
local function FindStepLoot()
	for questID in pairs(active) do
		for _, step in ipairs(steps[questID] or {}) do
			for slot = 1, GetNumLootItems() do
				local link = GetLootSlotLink(slot)
				if link and toolkit.Readable(link) and C_Item.GetItemInfoInstant(link) == step.item then stepLoot = true return end
			end
		end
	end
end

-- The loot window names an item, its ID and the bodies it came from, and a new quest's text names the item. Both names are the
-- client's own, so every language works. The client links a quest-bound item to its mobs itself. A second read of one window
-- changes nothing.
local function ReadLoot()
	if ns.options.enabled == false then return end
	FindStepLoot()
	local open = OpenWants()
	if not open then return end
	for slot = 1, GetNumLootItems() do
		local _, name, _, _, _, _, questItem = GetLootSlotInfo(slot)
		local wants = not questItem and open[Letters(name)]
		local link = wants and GetLootSlotLink(slot)
		local item = link and toolkit.Readable(link) and C_Item.GetItemInfoInstant(link)
		if item and not seed.common[item] and not seed.sold[item] then
			-- Each source GUID is followed by its count.
			local sources = { GetLootSourceInfo(slot) }
			for index = 1, #sources, 2 do
				local kind, creature = toolkit.GUID(sources[index])
				if creature and (kind == "Creature" or kind == "Vehicle") then
					for _, want in ipairs(wants) do Learn(want, item, creature, sources[index]) end
				end
			end
		end
	end
end

toolkit:EventFrame(ns.module, {
	-- Auto loot can raise it and no LOOT_OPENED. It comes before the item reaches the bags.
	LOOT_READY = ReadLoot,
	LOOT_CLOSED = function()
		if stepLoot then ReadAgain() end
		stepLoot = false
	end,
	QUEST_ACCEPTED = Remember,
	QUEST_WATCH_UPDATE = Remember,
})

-- What a newer seed covers leaves the saved data.
function ns.PruneDrops()
	for questID in pairs(ns.db.drops) do
		if questID <= seed.last then ns.db.drops[questID] = nil end
	end
end
