-- What play teaches and what a friend's copy does with a shared drop, through the addon's real files on the kit's stand-in
-- client. Run by scripts/check (busted).
local it, describe, assert = it, describe, assert
setfenv(1, getfenv(0))

local ADDON = "Buzzbuckle"
local QUEST, ITEM, CREATURE, NEED = 99001, 777001, 4001, 5 -- past the seed's last quest
local BODY = ("Creature-0-1-1-1-%d-0000000001"):format(CREATURE)
local FILES = { "Libs/LibStub/LibStub.lua", "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
	"Libs/AceComm-3.0/ChatThrottleLib.lua", "Libs/AceComm-3.0/AceComm-3.0.lua", "Libs/AceLocale-3.0/AceLocale-3.0.lua",
	"Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua", "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua",
	"Locales/enUS.lua", "Core.lua", "Voice.lua", "Settings.lua", "Data/QuestDrops.lua", "Finds.lua", "Drops.lua", "Marks.lua" }

-- A fresh copy of the addon, on a quest that asks for NEED of one item. world is what the client answers with.
local function Load()
	rawset(_G, "BuzzbuckleDB", nil)
	local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")
	client.unset.BuzzbuckleDB, client.unset.ChatThrottleLib = true, true
	local world = { now = 100, bags = 0, folded = false, cached = true, timers = {}, loading = {}, client = client,
		objectives = { { type = "item", text = "", numFulfilled = 0, numRequired = NEED, finished = false } } }
	OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional)"
	C_QuestLog = { IsOnQuest = function(id) return id == QUEST end, GetNumQuestLogEntries = function() return world.folded and 0 or 1, 1 end,
		GetQuestIDForLogIndex = function() return QUEST end, IsFailed = function() return false end, GetQuestObjectives = function() return world.objectives end }
	C_Item = { GetItemCount = function() return world.bags end, GetItemInfoInstant = function() return ITEM end,
		GetItemNameByID = function() return "Meat" end, DoesItemExistByID = function() return false end,
		RequestLoadItemDataByID = function() end, IsItemDataCachedByID = function(item) return item == ITEM and world.cached end,
		GetItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, 0 end }
	Item = { CreateFromItemID = function() return { ContinueOnItemLoad = function(_, read) table.insert(world.loading, read) end } end }
	C_Timer = { After = function(_, run) table.insert(world.timers, run) end }
	GetTime = function() return world.now end
	GetNumLootItems = function() return 1 end
	GetLootSlotLink = function() return "item:" .. ITEM end
	GetLootSourceInfo = function() return world.body, 1 end
	UnitGUID = function() return BODY end
	local ns = {}
	for _, file in ipairs(FILES) do assert(loadfile(file))(ADDON, ns) end
	for _, waiting in ipairs(client.loaded or {}) do
		if waiting.name == ADDON then waiting.callback() end
	end
	ns.db.chatAlerts = false -- the stand-in client has no item names to say
	world.timers = {}
	ns.ReadDrops()
	return ns, world
end

local function RunTimers(world)
	local due = world.timers
	world.timers = {}
	for _, run in ipairs(due) do run() end
end

local function Loot(world, body)
	world.body = body
	world.client.Fire("LOOT_READY")
end

-- The quest's count for one objective goes up by one, and the wait for the bags passes.
local function Rise(ns, world, index)
	local objective = world.objectives[index]
	objective.numFulfilled = objective.numFulfilled + 1
	world.bags = objective.numFulfilled
	ns.ReadDrops()
	RunTimers(world)
end

local function Learned(ns) return (ns.db.learned.quests[QUEST] or {})[ITEM] end

describe("a learned drop", function()
	-- Regression: one body counted as two matches, so a guess about the wrong objective was sent to friends.
	it("is dropped when one loot fits two objectives", function()
		local ns, world = Load()
		world.objectives[2] = { type = "item", text = "", numFulfilled = 0, numRequired = 2, finished = false }
		ns.ReadDrops()
		Loot(world, BODY)
		Rise(ns, world, 1)
		assert(Learned(ns) and Learned(ns).need == NEED, "the loot teaches the first objective")
		Rise(ns, world, 2)
		assert(not Learned(ns), "one loot cannot say which objective it was for")
	end)

	-- Regression: a match by count replaced the number a hand-in gave and stayed marked as certain.
	it("keeps the count a hand-in named", function()
		local ns, world = Load()
		world.objectives[1].numRequired = 2
		ns.db.learned.quests[QUEST] = { [ITEM] = { need = NEED, seen = 0, sure = true } }
		Loot(world, BODY)
		Rise(ns, world, 1)
		assert(Learned(ns).need == NEED and Learned(ns).sure, "the hand-in's count stands")
	end)

	-- Regression: an item that finished loading after the addon was turned off was still saved.
	it("is not saved once the addon is off", function()
		local ns, world = Load()
		world.cached = false
		Loot(world, BODY)
		Rise(ns, world, 1)
		assert(#world.loading > 0, "the read waits for the item")
		ns.db.enabled = false
		for _, read in ipairs(world.loading) do read() end
		assert(not Learned(ns) and not next(ns.db.learned.items), "nothing is saved")
	end)
end)

describe("a shared drop", function()
	-- Contract: a later build can add a field while released copies still read the row.
	it("marks its creature when the row has a field this build does not know", function()
		local ns = Load()
		assert(not ns.DropNeeded("target"), "nothing is known yet")
		ns.share:Merge({ { k = "drop", q = QUEST, i = ITEM, n = NEED, c = { CREATURE }, later = { 1, 2 } } })
		ns.ReadDrops()
		assert(ns.DropNeeded("target"), "the creature is needed")
	end)

	-- Regression: a friendly quest giver on the drop list got the gear, with nothing to loot from it or use on it.
	it("marks its creature only while the player can attack it", function()
		local ns = Load()
		ns.db.shared[QUEST] = { [ITEM] = { need = NEED, creatures = { [CREATURE] = true } } }
		ns.ReadDrops()
		C_TooltipInfo = { GetUnit = function() return { lines = {} } end }
		for _, attackable in ipairs({ true, false }) do
			UnitCanAttack = function() return attackable end
			assert(ns.Need("target", ns.Creature("target")) == attackable, "attackable " .. tostring(attackable))
		end
	end)

	-- Contract: friends' finds are kept at Self Found and show once the player picks Friends.
	it("is kept but not shown at Self Found", function()
		local ns = Load()
		ns.db.sourceLevel = ns.toolkit.SOURCE_LEVEL.SELF
		assert(ns.share.spec.receiving(), "it is taken in")
		ns.share:Merge({ { k = "drop", q = QUEST, i = ITEM, n = NEED, c = { CREATURE } } })
		ns.ReadDrops()
		assert(not ns.DropNeeded("target"), "it is not shown")
		ns.db.sourceLevel = ns.toolkit.SOURCE_LEVEL.FRIENDS
		ns.ReadDrops()
		assert(ns.DropNeeded("target"), "it shows at Friends")
	end)

	-- Regression: a quest under a collapsed header, known only from a friend, was never looked up.
	it("marks its creature for a quest under a collapsed header", function()
		local ns, world = Load()
		ns.db.shared[QUEST] = { [ITEM] = { need = NEED, creatures = { [CREATURE] = true } } }
		C_QuestLog.IsOnQuest = function() return false end
		ns.ReadDrops() -- forgets the quest, as at a fresh login
		C_QuestLog.IsOnQuest = function(id) return id == QUEST end
		world.folded = true
		world.client.Fire("PLAYER_ENTERING_WORLD")
		ns.ReadDrops()
		assert(ns.DropNeeded("target"), "the creature is needed")
	end)
end)
