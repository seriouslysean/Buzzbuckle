-- The drops this account learned, shared through the toolkit (kit docs/sharing.md). The row shape is in docs/data.md, "Sharing".
local _, ns = ...
local toolkit = ns.toolkit
local wire = toolkit.wire

local MAX_CREATURES, MAX_NEED = 20, 200
local MATCHES = 2 -- separate loots before a match by count is sent
local newFinds = 0 -- drops new to this account since the last line about them

-- The creatures that gave the item, the most often seen first.
local function Creatures(item)
	local seen, list = ns.db.learned.items[item] or {}, {}
	for creature in pairs(seen) do table.insert(list, creature) end
	table.sort(list, function(a, b)
		if seen[a] ~= seen[b] then return seen[a] > seen[b] end
		return a < b
	end)
	for index = #list, MAX_CREATURES + 1, -1 do list[index] = nil end
	return list
end

-- Finds go out and come in while the addon is on, at every level.
local function Enabled()
	return ns.db.enabled ~= false
end

-- A hand-in names its item for certain. A match by count waits for a second loot, with no other item matched to its
-- objective and no item name found for it this session.
local function Ready(questID, quest, item)
	local want = quest[item]
	if not next(ns.db.learned.items[item] or {}) then return false end
	if want.sure then return true end
	if want.seen < MATCHES or ns.NameFound(questID, want.objective) then return false end
	for other, rival in pairs(quest) do
		if other ~= item and rival.objective == want.objective then return false end
	end
	return true
end

ns.share = toolkit:NewShare(ns.module, {
	protocol = 1,
	kinds = { drop = true },
	wire = function(want, context)
		return { k = "drop", q = context.quest, i = context.item, n = want.need, s = want.sure, c = Creatures(context.item) }
	end,
	validate = function(row)
		if not (wire.ID(row.q) and wire.ID(row.i)) then return false, "bad_id" end
		if not wire.ID(row.n) or row.n > MAX_NEED then return false, "bad_count" end
		if not wire.Optional(wire.Flag, row.s) then return false, "bad_flag" end
		if type(row.c) ~= "table" or #row.c == 0 or #row.c > MAX_CREATURES then return false, "bad_creatures" end
		local count = 0
		for index, creature in pairs(row.c) do
			count = count + 1
			if not wire.ID(index) or index > #row.c or not wire.ID(creature) then return false, "bad_creatures" end
		end
		if count ~= #row.c then return false, "bad_creatures" end
		return true
	end,
	merge = function(rows)
		local changed = false
		for _, row in ipairs(rows) do
			-- A vendor sells it, so a drop of it is no clue (Drops.lua, Ordinary).
			if not ns.Sold(row.i) then
				local quest = ns.db.shared[row.q] or {}
				local want = quest[row.i]
				if not want then
					want = { need = row.n, sure = row.s or nil, creatures = {} }
					ns.db.shared[row.q], quest[row.i] = quest, want
					changed = true
					if not (ns.db.learned.quests[row.q] or {})[row.i] then newFinds = newFinds + 1 end
				elseif row.s and not want.sure then
					want.need, want.sure, changed = row.n, true, true
				end
				local held = 0
				for _ in pairs(want.creatures) do held = held + 1 end
				for _, creature in ipairs(row.c) do
					if not want.creatures[creature] and held < MAX_CREATURES then
						want.creatures[creature], held, changed = true, held + 1, true
					end
				end
			end
		end
		return changed
	end,
	-- The level only says whether friends' finds show.
	sending = Enabled,
	receiving = Enabled,
	changed = function()
		if newFinds > 0 and ns.db.chatAlerts ~= false and toolkit.TakesFriends(ns.db) then toolkit:Say(ns.module, ns.voice.dropsHeard, newFinds) end
		newFinds = 0
		ns.FindShared()
		ns.RefreshLater()
	end,
})

function ns.InitFinds()
	ns.share:Load(ns.db, function(add)
		for questID, quest in pairs(ns.db.learned.quests) do
			for item, want in pairs(quest) do
				if Ready(questID, quest, item) then add(want, { quest = questID, item = item }) else want.rev = nil end
			end
		end
	end)
end

-- Sends what a quest's learned items now say. changed is the item that has news. One no longer sure enough is withdrawn.
function ns.OfferQuest(questID, changed)
	local quest = ns.db.learned.quests[questID] or {}
	for item, want in pairs(quest) do
		if not Ready(questID, quest, item) then
			if want.rev then ns.share:Forget(want) end
		elseif item == changed or not want.rev then
			ns.share:Mark(want, { quest = questID, item = item })
		end
	end
end

-- An item gained a creature, which every quest that wants it sends.
function ns.OfferItem(item)
	for questID, quest in pairs(ns.db.learned.quests) do
		if quest[item] then ns.OfferQuest(questID, item) end
	end
end
