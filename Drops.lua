local _, ns = ...
local toolkit = ns.toolkit

-- The client names no quest on a mob that drops an ordinary item, such as meat. A small seed (Data/QuestDrops.lua) knows
-- some of those, and the player's own loot teaches the rest (docs/data.md).

local seed = ns.QUEST_DROPS
local active = {} -- quest ID to true, for the quests in the log
local needed = {} -- creature ID to true, for the items still short
local progress = {} -- quest ID to each item objective's count, as last read
local looted = {} -- item ID to when it was last looted and the creature IDs it came from
local LOOT_SECONDS = 3 -- the count rises within about a second of the loot
local SETTLE_SECONDS = 1 -- the quest's count can rise before the bags' does, and another looted item matches meanwhile

local function Add(list, value)
	if tContains(list, value) then return false end
	table.insert(list, value)
	return true
end

-- An objective carries no item ID, so its item is the looted one the bags now hold exactly as many of. Two that match
-- teach nothing: a later drop tells them apart.
local function Learn(questID, index, count)
	local objective = (C_QuestLog.GetQuestObjectives(questID) or {})[index]
	-- A count that rose again is read after its own wait.
	if not objective or objective.numFulfilled ~= count then return end
	local item
	local recent, matches = 0, 0
	for candidate, loot in pairs(looted) do
		if GetTime() - loot.at <= LOOT_SECONDS then
			recent = recent + 1
			if C_Item.GetItemCount(candidate) == objective.numFulfilled then
				matches, item = matches + 1, candidate
			end
		end
	end
	-- question drop unsure: when a quest item's count rises, why did the loot teach nothing?
	if matches ~= 1 or seed.common[item] or #looted[item].creatures == 0 then
		return toolkit:Trace(ns.module, "drop unsure", "quest", questID, "have", objective.numFulfilled, "recent", recent,
			"matches", matches, "item", item, "creatures", item and #looted[item].creatures)
	end
	local learned = ns.db.learned
	if not (seed.quests[questID] and seed.quests[questID][item]) then
		learned.quests[questID] = learned.quests[questID] or {}
		learned.quests[questID][item] = objective.numRequired
	end
	for _, creature in ipairs(looted[item].creatures) do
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
			if before[index] and before[index] < objective.numFulfilled then
				C_Timer.After(SETTLE_SECONDS, function()
					Learn(questID, index, objective.numFulfilled)
					ns.RefreshMarks()
				end)
			end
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
	open = true
	local now = GetTime()
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		local item = toolkit.Readable(link) and C_Item.GetItemInfoInstant(link)
		if item then
			-- Bodies looted in a row open the next window before the first one's count rises, so its items are kept.
			local loot = looted[item]
			if not loot or now - loot.at > LOOT_SECONDS then loot = { creatures = {} } end
			loot.at, looted[item] = now, loot
			-- Each source GUID is followed by its count.
			local sources = { GetLootSourceInfo(slot) }
			for index = 1, #sources, 2 do
				local kind, id = toolkit.GUID(sources[index])
				if id and (kind == "Creature" or kind == "Vehicle") then Add(loot.creatures, id) end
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
