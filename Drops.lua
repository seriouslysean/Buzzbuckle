local _, ns = ...
local toolkit = ns.toolkit

-- The client names no quest on some mobs that drop an ordinary item, such as turtle meat. A small seed (Data/QuestDrops.lua) knows
-- some of those, and play teaches the rest (docs/data.md).

local seed = ns.QUEST_DROPS
local active = {} -- quest ID to true, for the quests in the log
local needed, neededBefore = {}, {} -- creature ID to true, for the items still short, now and at the read before
local states = {} -- quest ID to what the marks read of it, as last read
local listedLines, listedQuests -- the quest log's length when it was last listed
local known = {} -- item ID to true, for every item the active quests are known to want
local shortItems = {} -- item ID to true, for the known items the bags still hold too few of
local progress = {} -- quest ID to each item objective's count, as last read
local looted = {} -- item ID to when it was last looted and its bodies, as GUID to creature ID
local slotItems = {} -- the open loot window's slot to its item, so taking it by hand stamps the time again
local counted = {} -- body GUID and item ID to true: a window is read more than once
local matched = {} -- quest ID, item ID and body GUID to true: one loot is evidence for a quest once
local named = {} -- quest ID to each objective's items and how many, found by the client's own names for them
local asked = {} -- quest ID to each objective's letters, as compared with those names
local seedWants, seedCreatures = {}, {} -- the seed's rows for the active quests, unpacked
local LOOT_SECONDS = 3 -- the count rises within about a second of the loot
local SETTLE_SECONDS = 1 -- the quest's count can rise before the bags' does, and another looted item matches meanwhile

-- An item a vendor sells, from the seed or a vendor opened on this account.
local function Sold(item)
	return seed.sold[item] or ns.db.sold[item]
end
ns.Sold = Sold

-- A seed row, "ID=value,value" on a line of its own with its values in base 36. The text opens with a line end.
-- Found as plain text. A pattern tries every byte of the 20 KB, and a quest turned in reads dozens of rows.
local function Row(text, id)
	local _, start = text:find("\n" .. id .. "=", 1, true)
	return start and text:match("^[^\n]*", start + 1) or ""
end

-- Item ID to how many, for what the seed says a quest asks for.
function ns.SeedWants(questID)
	local wants = seedWants[questID]
	if not wants then
		wants = {}
		for item, count in Row(seed.quests, questID):gmatch("(%w+):(%w+)") do wants[tonumber(item, 36)] = tonumber(count, 36) end
		seedWants[questID] = wants
	end
	return wants
end

local SeedWants = ns.SeedWants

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

--@debug@
-- Whether a quest's text names this item. Both strings are the client's own, so every language works.
function ns.NameFits(text, item)
	local letters = Letters(text)
	return letters ~= "" and letters == Letters(C_Item.GetItemNameByID(item))
end
--@end-debug@

-- A quest the seed does not know may still want an item with known drops. One walk over those items' names serves every
-- new objective, a few items a step, so neither a frame nor the server gets them all at once (toolkit docs/rules.md,
-- "Performance"). An item that fails to load is not asked for again. One that loaded can leave the client's memory, so it is.
local NAMES_PER_STEP, STEP_SECONDS = 20, 0.1
local places = {} -- an objective's letters to the quests that want them, while the walk is on
local asking = {} -- item ID to true while the client loads it, false once that has failed
local waiting = 0
local queue, at, again
local nameFrame

-- Whether an item name fit this objective this session. It overrules a match by count.
local function NameFound(questID, objective)
	return named[questID] ~= nil and named[questID][objective] ~= nil
end

-- A fit replaces the matches by count of other items on its objective, here and with friends (docs/data.md).
local function DropMatches(questID, objective, item)
	local quest = ns.db.learned.quests[questID] or {}
	for other, want in pairs(quest) do
		if other ~= item and not want.sure and want.objective == objective then
			if want.rev then ns.share:Forget(want) end
			quest[other] = nil
		end
	end
end

local function Compare(item)
	for _, place in ipairs(places[Letters(C_Item.GetItemNameByID(item))] or {}) do
		if active[place.quest] then
			named[place.quest] = named[place.quest] or {}
			named[place.quest][place.index] = named[place.quest][place.index] or {}
			named[place.quest][place.index][item] = place.need
			-- Learn nothing while the addon is off (docs/data.md). The walk can end after it is turned off.
			if ns.db.enabled ~= false then DropMatches(place.quest, place.index, item) end
			--@debug@
			toolkit:Trace(ns.module, "item named", "quest", place.quest, "objective", place.index, "item", item)
			--@end-debug@
			ns.RefreshLater()
		end
	end
end

local function EndWalk()
	if queue or waiting > 0 then return end
	wipe(places)
	nameFrame:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
end

local Walk
local function WalkStep()
	local started = ns.Perf and debugprofilestop()
	for _ = 1, NAMES_PER_STEP do
		at = at + 1
		local item = queue[at]
		if not item then
			queue = nil
			break
		end
		if C_Item.IsItemDataCachedByID(item) then
			Compare(item)
		elseif asking[item] == nil and C_Item.DoesItemExistByID(item) then
			asking[item], waiting = true, waiting + 1
			nameFrame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
			C_Item.RequestLoadItemDataByID(item)
		end
	end
	if ns.Perf then ns.Perf("item names step", started) end
	if queue then return C_Timer.After(STEP_SECONDS, WalkStep) end
	-- An objective that came in mid-walk has missed the names before it.
	if again then return Walk() end
	EndWalk()
end

function Walk()
	if queue then
		again = again or at > 0
		return
	end
	local started = ns.Perf and debugprofilestop()
	queue, at, again = {}, 0, false
	for item in seed.items:gmatch("\n(%d+)=") do table.insert(queue, tonumber(item)) end
	for item in pairs(ns.db.learned.items) do table.insert(queue, item) end
	if ns.Perf then ns.Perf("names list", started) end
	C_Timer.After(STEP_SECONDS, WalkStep)
end

-- The client answers for every addon's items, so it is listened to only while one of these is on its way.
nameFrame = toolkit:EventFrame(ns.module, {
	ITEM_DATA_LOAD_RESULT = function(item, success)
		if not asking[item] then return end
		asking[item], waiting = nil, waiting - 1
		if success then Compare(item) else asking[item] = false end
		EndWalk()
	end,
}, { later = { ITEM_DATA_LOAD_RESULT = true } })

-- Puts an objective up for the walk the first time its text is seen. A count that rises leaves its letters the same.
local function Ask(questID, index, objective)
	local letters = Letters(objective.text)
	asked[questID] = asked[questID] or {}
	if letters == "" or asked[questID][index] == letters then return end
	asked[questID][index] = letters
	--@debug@
	toolkit:Trace(ns.module, "item text", "quest", questID, "objective", index, "text", (toolkit.Describe(objective.text)))
	--@end-debug@
	places[letters] = places[letters] or {}
	table.insert(places[letters], { quest = questID, index = index, need = objective.numRequired })
	Walk()
end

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

local SeedCreatures = ns.SeedCreatures

-- The client links a quest-bound item, and a few others, to their mobs itself, and cloth drops everywhere, so none is saved.
-- A vendor sells the rest of what a quest means to be bought, and those drop thinly from hundreds of kinds of mob.
-- An item the client has not loaded yet has no binding to read, so it waits for the next read.
local function Ordinary(item)
	local bind = select(14, C_Item.GetItemInfo(item))
	return bind ~= nil and bind ~= Enum.ItemBind.Quest and not seed.common[item] and not Sold(item)
end

-- The items to trust for a quest beyond the seed's. The hand-in window lists them for certain, and then they are the only
-- ones, the seed's included, which the second return says. Next come the ones found by name. The rest are matches by count, so an objective with several takes the one seen
-- most, and a tie takes none.
local function LearnedWants(questID)
	local best, tied, wants, sure = {}, {}, {}, {}
	for item, want in pairs(ns.db.learned.quests[questID] or {}) do
		if want.sure then
			sure[item] = want.need
		elseif not NameFound(questID, want.objective) then
			local other = best[want.objective]
			if not other or want.seen > other.want.seen then
				best[want.objective], tied[want.objective] = { item = item, want = want }, nil
			elseif want.seen == other.want.seen then
				tied[want.objective] = true
			end
		end
	end
	if next(sure) then return sure, true end
	for objective, pick in pairs(best) do
		if not tied[objective] then wants[pick.item] = pick.want.need end
	end
	for _, items in pairs(named[questID] or {}) do
		for item, need in pairs(items) do wants[item] = need end
	end
	return wants
end

-- The looted body's own GUID asks for its name, in the client's language. The client hides it inside a dungeon.
local function Announce(item, guid)
	if ns.db.chatAlerts == false then return end
	local data = C_TooltipInfo.GetHyperlink("unit:" .. guid)
	local line = data and toolkit.Readable(data.lines) and data.lines[1]
	local name = line and toolkit.Readable(line.leftText) and line.leftText or ""
	if name == "" then return toolkit:Say(ns.module, ns.voice.dropFoundUnnamed, toolkit.ItemText(item)) end
	toolkit:Say(ns.module, ns.voice.dropFound, toolkit.ItemText(item), name)
end

-- The loot window names the item and the body it came from, so this is a fact, whatever quest wants the item. wanted is
-- whether an active quest still needs more of it, so a finished objective never sends a line.
local function Credit(item, guid, creature, wanted)
	local key = guid .. ":" .. item
	if counted[key] or not Ordinary(item) or SeedCreatures(item)[creature] then return end
	counted[key] = true
	local creatures = ns.db.learned.items[item] or {}
	ns.db.learned.items[item] = creatures
	local new = not creatures[creature]
	if wanted and new then Announce(item, guid) end
	creatures[creature] = (creatures[creature] or 0) + 1
	if new then ns.OfferItem(item) end
	--@debug@
	toolkit:Trace(ns.module, "drop learned", "item", item, "creature", creature, "seen", creatures[creature], "wanted", wanted)
	--@end-debug@
end

-- An item new to the client has no binding to read until it loads, and its loot is seen once, so the read waits for it.
-- The addon can be turned off in that wait.
local function WhenLoaded(item, read)
	if C_Item.IsItemDataCachedByID(item) then return read() end
	Item:CreateFromItemID(item):ContinueOnItemLoad(function()
		if ns.db.enabled ~= false then read() end
	end)
end

-- Whether any of these bodies has not yet taught the quest about the item.
local function NewEvidence(questID, item, bodies)
	local new = false
	for guid in pairs(bodies) do
		local key = questID .. ":" .. item .. ":" .. guid
		if not matched[key] then matched[key], new = true, true end
	end
	return new
end

-- Keeps the one item that matched an objective, and the bodies it came from. A hand-in's answer is never changed by a match.
-- One loot that fits two objectives says nothing of which, so a match it alone made is dropped. A new loot that fits another
-- objective than before starts the count again.
local function Match(questID, index, item, need, bodies)
	if not Ordinary(item) then return end
	local quest = ns.db.learned.quests[questID] or {}
	local settled, sure = NameFound(questID, index), false
	local news = false -- whether the count sent before is wrong now
	for _, want in pairs(quest) do sure = sure or want.sure end
	local want = quest[item]
	local open = not sure and not SeedWants(questID)[item] and (want or not settled)
	local fresh = open and NewEvidence(questID, item, bodies)
	if open and not fresh then
		if want and want.objective ~= index and want.seen == 1 then
			if want.rev then ns.share:Forget(want) end
			quest[item] = nil
		end
	elseif open then
		ns.db.learned.quests[questID] = quest
		want = want or { seen = 0 }
		if want.objective ~= index then want.seen = 0 end
		news = want.need ~= need
		quest[item] = want
		want.objective, want.need, want.seen = index, need, want.seen + 1
		--@debug@
		toolkit:Trace(ns.module, "want learned", "quest", questID, "objective", index, "item", item, "seen", want.seen, "sure", want.sure)
		--@end-debug@
	end
	local wanted = LearnedWants(questID)[item] ~= nil
	ns.OfferQuest(questID, news and item)
	-- A refused match leaves an item no quest is known to want, and its bodies teach nothing.
	if wanted or SeedWants(questID)[item] then
		for guid, creature in pairs(bodies) do Credit(item, guid, creature, wanted) end
	end
	ns.RefreshLater()
end

-- An objective carries no item ID, so its item is the looted one the bags now hold exactly as many of. Two that match
-- teach nothing, and a later drop tells them apart.
local function Learn(questID, index, count)
	if ns.db.enabled == false then return end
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
	if matches ~= 1 or not next(looted[item].bodies) then
		--@debug@
		toolkit:Trace(ns.module, "drop unsure", "quest", questID, "have", objective.numFulfilled, "recent", recent,
			"matches", matches, "item", item)
		--@end-debug@
		return
	end
	local need, bodies = objective.numRequired, looted[item].bodies
	WhenLoaded(item, function() Match(questID, index, item, need, bodies) end)
end

-- Whether the quest still lacks an item. A count that rose since the last read is a chance to learn.
local function ReadProgress(questID, objectives)
	local before, now, short = progress[questID] or {}, {}, false
	for index, objective in ipairs(objectives) do
		if objective.type == "item" then
			now[index] = objective.numFulfilled
			-- The seed was made from every quest up to its last, so one of those without a row wants nothing the names could find.
			if not objective.finished and questID > seed.last then Ask(questID, index, objective) end
			if before[index] and before[index] < objective.numFulfilled then
				C_Timer.After(SETTLE_SECONDS, function()
					Learn(questID, index, objective.numFulfilled)
					ns.RefreshLater()
				end)
			end
			short = short or not objective.finished
		end
	end
	progress[questID] = now
	return short
end

-- What others say a quest wants, beyond what the seed and the player's own finds say. The client's objectives check it. An
-- item counts only while an unfinished objective asks for exactly that many and no item still short is known for it. A
-- hand-in's item beats a guess. More items than open objectives is a tie, and takes none.
local function HeardWants(questID, heard, own, objectives)
	local open, certain, fits, wants = {}, {}, {}, {}
	for _, objective in ipairs(objectives) do
		local need = objective.numRequired
		if objective.type == "item" and not objective.finished then open[need] = (open[need] or 0) + 1 end
	end
	local seeded = SeedWants(questID)
	for _, held in ipairs({ seeded, own }) do
		for item, need in pairs(held) do
			if C_Item.GetItemCount(item) < need then open[need] = (open[need] or 0) - 1 end
		end
	end
	for _, want in pairs(heard) do certain[want.need] = certain[want.need] or want.sure end
	for item, want in pairs(heard) do
		local need = want.need
		if (want.sure or not certain[need]) and not (seeded[item] or own[item]) and C_Item.GetItemCount(item) < need then
			wants[item], fits[need] = need, (fits[need] or 0) + 1
		end
	end
	for item, need in pairs(wants) do
		if fits[need] > (open[need] or 0) then wants[item] = nil end
	end
	return wants
end

-- Two items of one quest can need the same count, so the bags say which is short, not the objective.
local function NeedItems(wants, short, heard)
	for item, count in pairs(wants) do
		known[item] = true
		if short and not Sold(item) and C_Item.GetItemCount(item) < count then
			shortItems[item] = true
			for creature in pairs(SeedCreatures(item)) do needed[creature] = true end
			for creature in pairs(ns.db.learned.items[item] or {}) do needed[creature] = true end
			for creature in pairs(heard[item] and heard[item].creatures or {}) do needed[creature] = true end
		end
	end
end

-- What the marks read of a quest, as one number. How many objectives it lists, which are finished, and whether it failed.
local function State(questID, objectives)
	local state = #objectives
	for _, objective in ipairs(objectives) do state = state * 2 + (objective.finished and 1 or 0) end
	return state * 2 + (C_QuestLog.IsFailed(questID) and 1 or 0)
end

local function SameKeys(a, b)
	for key in pairs(a) do if not b[key] then return false end end
	for key in pairs(b) do if not a[key] then return false end end
	return true
end

-- Whether anything the marks read of the player's own quests changed since the last read.
function ns.ReadDrops()
	-- Counts from before it was off would make the first read after it look like new loot.
	if ns.db.enabled == false then
		wipe(progress)
		return false
	end
	local changed = false
	needed, neededBefore = neededBefore, needed
	wipe(needed)
	wipe(known)
	wipe(shortItems)
	local listening = toolkit.TakesFriends(ns.db)
	local progressMs, wantsMs = 0, 0
	-- The log is listed again only once its length changes. A quest swapped for another names itself (QUEST_ACCEPTED).
	local lines, quests = C_QuestLog.GetNumQuestLogEntries()
	if lines ~= listedLines or quests ~= listedQuests then
		changed = quests ~= listedQuests
		listedLines, listedQuests = lines, quests
		for index = 1, lines do
			local questID = C_QuestLog.GetQuestIDForLogIndex(index)
			if questID and questID > 0 then active[questID] = true end -- a header has 0
		end
	end
	local watched = 0
	for questID in pairs(active) do
		if not C_QuestLog.IsOnQuest(questID) then
			changed = changed or states[questID] ~= nil
			active[questID], progress[questID], seedWants[questID], states[questID] = nil, nil, nil, nil
			named[questID], asked[questID] = nil, nil
			wipe(seedCreatures)
		else
			watched = watched + 1
			local started = ns.Perf and debugprofilestop()
			local objectives = C_QuestLog.GetQuestObjectives(questID) or {}
			local short = ReadProgress(questID, objectives)
			local state = State(questID, objectives)
			if states[questID] ~= state then states[questID], changed = state, true end
			local read = ns.Perf and debugprofilestop()
			if read then progressMs = progressMs + read - started end
			local wants, sure = LearnedWants(questID)
			local heard = listening and ns.db.shared[questID] or {}
			if not sure then
				NeedItems(SeedWants(questID), short, heard)
				if next(heard) then NeedItems(HeardWants(questID, heard, wants, objectives), short, heard) end
			end
			NeedItems(wants, short, heard)
			if read then wantsMs = wantsMs + debugprofilestop() - read end
		end
	end
	if ns.PerfMs then
		ns.PerfMs("progress read", progressMs)
		ns.PerfMs("wants read", wantsMs)
	end
	-- The log counts a quest under a header collapsed since login and does not list it, so nothing here sees it change.
	return changed or watched < quests or not SameKeys(needed, neededBefore)
end

-- Quests known from what others sent, asked for again when more arrives.
function ns.FindShared()
	for questID in pairs(ns.db.shared) do
		if C_QuestLog.IsOnQuest(questID) then active[questID] = true end
	end
end

-- The log lists no quest under a collapsed header, so the quests with known drops are asked for by ID, and the events
-- name the rest.
local function FindKnown()
	local started = ns.Perf and debugprofilestop()
	-- A loading screen ends every loot window, so what was counted before it is never read again.
	wipe(counted)
	wipe(matched)
	ns.FindShared()
	for id in seed.quests:gmatch("\n(%d+)=") do
		local questID = tonumber(id)
		if C_QuestLog.IsOnQuest(questID) then active[questID] = true end
	end
	for questID in pairs(ns.db.learned.quests) do
		if C_QuestLog.IsOnQuest(questID) then active[questID] = true end
	end
	if ns.Perf then ns.Perf("find known", started) end
end

local function Remember(questID)
	if toolkit.Readable(questID) then active[questID] = true end
end

function ns.DropNeeded(unit)
	local _, id = toolkit.GUID(UnitGUID(unit))
	return id and needed[id] or false
end

-- Auto loot can raise LOOT_READY and no LOOT_OPENED, and the next body's window can open before the last one's closes.
-- Reading a window twice changes nothing.
local function ReadLoot()
	if ns.db.enabled == false then return end
	local now = GetTime()
	wipe(slotItems)
	for item, loot in pairs(looted) do
		if now - loot.at > LOOT_SECONDS then looted[item] = nil end
	end
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		local item = toolkit.Readable(link) and C_Item.GetItemInfoInstant(link)
		if item then
			slotItems[slot] = item
			-- Bodies looted in a row open the next window before the first one's count rises, so its items are kept.
			local loot = looted[item]
			if not loot then loot = { bodies = {} } end
			loot.at, looted[item] = now, loot
			-- Asked for now, so it is there when the count rises.
			if not C_Item.IsItemDataCachedByID(item) then C_Item.RequestLoadItemDataByID(item) end
			-- Each source GUID is followed by its count.
			local sources = { GetLootSourceInfo(slot) }
			for index = 1, #sources, 2 do
				local kind, id = toolkit.GUID(sources[index])
				if id and (kind == "Creature" or kind == "Vehicle") then
					loot.bodies[sources[index]] = id
					if known[item] then
						-- Read now, since the bag count can rise and close the objective before the item loads.
						local wanted = shortItems[item] == true
						WhenLoaded(item, function() Credit(item, sources[index], id, wanted) end)
					end
				end
			end
		end
	end
end

-- An item taken by hand leaves the window later than it opened, and its count rises only then.
local function TakeLoot(slot)
	local loot = looted[slotItems[slot]]
	if loot then loot.at = GetTime() end
end

-- The hand-in window lists a quest's items by ID, the one place the client does, so it settles every match by count. One
-- item that is not ready leaves the quest as it was until QUEST_ITEM_UPDATE says the client has it (Blizzard's QuestFrame.lua
-- waits the same way).
local function ReadHandIn()
	if ns.db.enabled == false then return end
	local questID = GetQuestID()
	if not toolkit.Readable(questID) or not C_QuestLog.IsOnQuest(questID) then return end
	local wants = {}
	for index = 1, GetNumQuestItems() do
		if GetQuestItemInfoLootType("required", index) == 0 then -- an item, not a currency
			local link, _, _, count = GetQuestItemLink("required", index), GetQuestItemInfo("required", index)
			local item = toolkit.Readable(link) and C_Item.GetItemInfoInstant(link)
			if not item or select(14, C_Item.GetItemInfo(item)) == nil then return end
			wants[item] = count
		end
	end
	if not next(wants) then return end
	--@debug@
	if toolkit:Keeps(ns.module, "hand in") then
		for item, count in pairs(wants) do
			toolkit:Trace(ns.module, "hand in", "quest", questID, "item", item, "need", count, "seed", SeedWants(questID)[item],
				"learned", (ns.db.learned.quests[questID] or {})[item] ~= nil)
		end
	end
	--@end-debug@
	-- Every item is kept, one no mark needs too. The row is what stops a later match by count on another character.
	local before, quest = ns.db.learned.quests[questID] or {}, {}
	ns.db.learned.quests[questID] = quest
	for item, count in pairs(wants) do
		local want = before[item] or { seen = 0 }
		local news = not want.sure or want.need ~= count
		want.need, want.sure = count, true
		quest[item] = want
		if news then ns.OfferQuest(questID, item) end
	end
	for item, want in pairs(before) do
		if not quest[item] and want.rev then ns.share:Forget(want) end
	end
	named[questID] = nil -- the window's answer beats a name's
	ns.RefreshLater()
end

-- Forgets every drop learned or heard for a sold item, and withdraws what this account sent of it. A hand-in's answer
-- stays, since it is what stops a later match by count from guessing another item for the objective.
local function ForgetSold()
	local learned = ns.db.learned
	for item in pairs(learned.items) do
		if Sold(item) then learned.items[item] = nil end
	end
	for questID, quest in pairs(learned.quests) do
		for item, want in pairs(quest) do
			if Sold(item) then
				if want.rev then ns.share:Forget(want) end
				if not want.sure then quest[item] = nil end
			end
		end
		if not next(quest) then learned.quests[questID] = nil end
	end
	for questID, quest in pairs(ns.db.shared) do
		for item in pairs(quest) do
			if Sold(item) then quest[item] = nil end
		end
		if not next(quest) then ns.db.shared[questID] = nil end
	end
end

-- The open vendor's goods, from the game. Each one new here is culled from what play and friends taught. A limited
-- supply runs out, so what it carries stays marked (docs/design.md). Blizzard's merchant window counts a stock above 0 and greys one of 0 as sold out, so unlimited reads below 0 (`MerchantFrame.lua`). It reads -1: 93 unlimited items at
-- a Mac vendor, beside 5 limited ones at 5, build 71542.
local function ReadVendor()
	if ns.db.enabled == false then return end
	local culled = false
	for index = 1, GetMerchantNumItems() do
		local item, info = GetMerchantItemID(index), C_MerchantFrame.GetItemInfo(index)
		if item and info and info.numAvailable < 0 and not Sold(item) then
			ns.db.sold[item], culled = true, true
			--@debug@
			if toolkit:Keeps(ns.module, "vendor cull") then
				toolkit:Trace(ns.module, "vendor cull", "item", item, "had_learned", ns.db.learned.items[item] ~= nil,
					"seeded", next(SeedCreatures(item)) ~= nil)
			end
			--@end-debug@
		end
	end
	if culled then
		ForgetSold()
		ns.RefreshLater()
	end
end

toolkit:EventFrame(ns.module, {
	MERCHANT_SHOW = ReadVendor,
	LOOT_READY = ReadLoot,
	LOOT_OPENED = ReadLoot,
	LOOT_SLOT_CLEARED = TakeLoot,
	PLAYER_ENTERING_WORLD = FindKnown,
	QUEST_ACCEPTED = Remember,
	QUEST_WATCH_UPDATE = Remember,
	QUEST_PROGRESS = ReadHandIn,
	QUEST_ITEM_UPDATE = ReadHandIn,
})

-- What a newer seed covers leaves the saved data, except what a hand-in window named. A sold item leaves it whole.
function ns.PruneLearned()
	ForgetSold()
	local learned = ns.db.learned
	for item, creatures in pairs(learned.items) do
		for creature in pairs(SeedCreatures(item)) do creatures[creature] = nil end
		if not next(creatures) then learned.items[item] = nil end
	end
	for questID, wants in pairs(learned.quests) do
		for item in pairs(SeedWants(questID)) do
			if wants[item] and not wants[item].sure then wants[item] = nil end
		end
		if not next(wants) then learned.quests[questID] = nil end
	end
	for questID, quest in pairs(ns.db.shared) do
		for item, want in pairs(quest) do
			for creature in pairs(SeedCreatures(item)) do want.creatures[creature] = nil end
			if not next(want.creatures) then quest[item] = nil end
		end
		if not next(quest) then ns.db.shared[questID] = nil end
	end
	wipe(seedCreatures)
	wipe(seedWants)
end
