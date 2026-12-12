local _, ns = ...
local toolkit = ns.toolkit

-- The client names no quest on a mob that drops an ordinary item, such as meat. A small seed (Data/QuestDrops.lua) knows
-- some of those, and the player's own loot teaches the rest (docs/data.md).

local seed = ns.QUEST_DROPS
local active = {} -- quest ID to true, for the quests in the log
local needed = {} -- creature ID to true, for the items still short
local progress = {} -- quest ID to each item objective's count, as last read
local looted = {} -- the last loot window: item ID to the creature IDs it came from
local lootedAt = 0
local LOOT_SECONDS = 10 -- past this, a count that rises came from somewhere else

local function Add(list, value)
	if tContains(list, value) then return false end
	table.insert(list, value)
	return true
end

-- An objective carries no item ID, so its item is the looted one the bags now hold exactly as many of. Two that match
-- teach nothing: a later drop tells them apart.
local function Learn(questID, objective)
	if GetTime() - lootedAt > LOOT_SECONDS then return end
	local item
	for candidate in pairs(looted) do
		if not seed.common[candidate] and C_Item.GetItemCount(candidate) == objective.numFulfilled then
			if item then return end
			item = candidate
		end
	end
	if not item or #looted[item] == 0 then return end
	local learned = ns.db.learned
	if not (seed.quests[questID] and seed.quests[questID][item]) then
		learned.quests[questID] = learned.quests[questID] or {}
		learned.quests[questID][item] = objective.numRequired
	end
	for _, creature in ipairs(looted[item]) do
		if not tContains(seed.items[item] or {}, creature) then
			learned.items[item] = learned.items[item] or {}
			local new = Add(learned.items[item], creature)
			toolkit:Trace(ns.module, "drop learned", "quest", questID, "item", item, "creature", creature, "new", new)
		end
	end
end

-- Whether the quest still lacks an item. A count that rose since the last read is a chance to learn.
local function ReadProgress(questID)
	local before, now, short = progress[questID] or {}, {}, false
	for index, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		if objective.type == "item" then
			now[index] = objective.numFulfilled
			if before[index] and before[index] < objective.numFulfilled then Learn(questID, objective) end
			short = short or not objective.finished
		end
	end
	progress[questID] = now
	return short
end

-- Two items of one quest can need the same count, so the bags say which is short, not the objective.
local function NeedItems(wants)
	for item, count in pairs(wants or {}) do
		if C_Item.GetItemCount(item) < count then
			for _, drops in ipairs({ seed.items, ns.db.learned.items }) do
				for _, creature in ipairs(drops[item] or {}) do needed[creature] = true end
			end
		end
	end
end

function ns.ReadDrops()
	wipe(needed)
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and not info.isHeader then active[info.questID] = true end
	end
	for questID in pairs(active) do
		if not C_QuestLog.IsOnQuest(questID) then
			active[questID], progress[questID] = nil, nil
		elseif ReadProgress(questID) then
			NeedItems(seed.quests[questID])
			NeedItems(ns.db.learned.quests[questID])
		end
	end
end

-- The log lists no quest under a collapsed header, so the quests with known drops are asked for by ID, and the events
-- name the rest.
local function FindKnown()
	for _, quests in ipairs({ seed.quests, ns.db.learned.quests }) do
		for questID in pairs(quests) do
			if C_QuestLog.IsOnQuest(questID) then active[questID] = true end
		end
	end
end

local function Remember(questID)
	if toolkit.Readable(questID) then active[questID] = true end
end

function ns.DropNeeded(unit)
	local _, id = toolkit.GUID(UnitGUID(unit))
	return id and needed[id] or false
end

-- Auto loot can raise LOOT_READY and no LOOT_OPENED, and a window that raises both is read once.
local open = false
local function ReadLoot()
	if open then return end
	open, lootedAt = true, GetTime()
	wipe(looted)
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		local item = toolkit.Readable(link) and C_Item.GetItemInfoInstant(link)
		if item then
			looted[item] = looted[item] or {}
			-- Each source GUID is followed by its count.
			local sources = { GetLootSourceInfo(slot) }
			for index = 1, #sources, 2 do
				local kind, id = toolkit.GUID(sources[index])
				if id and (kind == "Creature" or kind == "Vehicle") then Add(looted[item], id) end
			end
		end
	end
end

toolkit:EventFrame(ns.module, {
	LOOT_READY = ReadLoot,
	LOOT_OPENED = ReadLoot,
	LOOT_CLOSED = function() open = false end,
	PLAYER_ENTERING_WORLD = FindKnown,
	QUEST_ACCEPTED = Remember,
	QUEST_WATCH_UPDATE = Remember,
})

-- What a newer seed covers leaves the saved data.
function ns.PruneLearned()
	local learned = ns.db.learned
	for item, creatures in pairs(learned.items) do
		for index = #creatures, 1, -1 do
			if tContains(seed.items[item] or {}, creatures[index]) then table.remove(creatures, index) end
		end
		if #creatures == 0 then learned.items[item] = nil end
	end
	for questID, wants in pairs(learned.quests) do
		for item in pairs(seed.quests[questID] or {}) do wants[item] = nil end
		if not next(wants) then learned.quests[questID] = nil end
	end
end
