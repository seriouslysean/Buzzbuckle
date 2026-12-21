-- What the player's own loot teaches, and which mobs a known drop marks, through the addon's real files on the kit's stand-in
-- client. Run by scripts/check (busted).
local it, describe, assert = it, describe, assert
setfenv(1, getfenv(0))

local ADDON = "Buzzbuckle"
local LISTED, NEW = 555, 99001 -- a quest the seed holds, and one past its last
local ITEM, CREATURE, NEED = 777001, 4001, 5
local FIRST_BODY = ("Creature-0-1-1-1-%d-0000000001"):format(CREATURE)
local BODY = FIRST_BODY
local FILES = { "Libs/LibStub/LibStub.lua", "Libs/AceLocale-3.0/AceLocale-3.0.lua",
	"Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua", "Libs/JigBoltgripToolkit/Work.lua",
	"Locales/enUS.lua", "Core.lua", "Voice.lua", "Settings.lua", "Data/QuestDrops.lua", "Drops.lua", "Marks.lua" }

-- A fresh copy of the addon, on a quest that asks for NEED Dewy Fronds. The loot window holds one item from BODY.
local function Load(quest, looted, item)
	rawset(_G, "BuzzbuckleDB", nil)
	local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")
	client.unset.BuzzbuckleDB = true
	OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional)"
	C_QuestLog = { IsOnQuest = function(id) return id == quest end, GetNumQuestLogEntries = function() return 1, 1 end,
		GetQuestIDForLogIndex = function() return quest end, IsFailed = function() return false end,
		GetQuestObjectives = function()
			return { { type = "item", text = "0/5 Dewy Frond", numFulfilled = 0, numRequired = NEED, finished = false } }
		end }
	C_Item = { GetItemCount = function() return 0 end, GetItemInfoInstant = function() return item or ITEM end }
	GetNumLootItems = function() return 1 end
	GetLootSlotInfo = function() return 1, looted, 1, nil, 1, false, false end
	GetLootSlotLink = function() return "item:" .. ITEM end
	GetLootSourceInfo = function() return BODY, 1 end
	C_TooltipInfo = { GetUnit = function() return { lines = {} } end }
	UnitGUID = function() return BODY end
	UnitName = function() return "Lasher" end
	UnitCanAttack = function() return true end
	local ns = {}
	for _, file in ipairs(FILES) do assert(loadfile(file))(ADDON, ns) end
	for _, waiting in ipairs(client.loaded or {}) do
		if waiting.name == ADDON then waiting.callback() end
	end
	ns.db.chatAlerts = false -- the stand-in client has no item names to say
	ns.ReadDrops()
	return ns, client
end

describe("a loot window", function()
	-- Contract: one body teaches a new quest's drop. Regression: a listed quest learned rare world drops, which marked a whole
	-- kind of mob.
	it("teaches only a new quest, and only the item its text names", function()
		for _, case in ipairs({ { NEW, "Dewy Frond", true }, { NEW, "Broken Fang", false }, { LISTED, "Dewy Frond", false } }) do
			local ns, client = Load(case[1], case[2])
			client.Fire("LOOT_READY")
			ns.ReadDrops()
			assert(ns.DropNeeded(CREATURE) == case[3], case[1] .. " " .. case[2])
		end
	end)
end)

describe("a body the seed lists", function()
	-- Regression: the first listed mob looted for a new quest was saved and told in chat as a new find.
	it("teaches the quest's item and is no find of its own", function()
		local item, listed = 723, 157 -- a seed item and a creature the seed holds for it
		BODY = ("Creature-0-1-1-1-%d-0000000001"):format(listed)
		local ns, client = Load(NEW, "Dewy Frond", item)
		client.Fire("LOOT_READY")
		ns.ReadDrops()
		local drop = ns.db.drops[NEW][item]
		assert(drop and next(drop.mobs) == nil, "the item is saved and the mob is not")
		assert(ns.DropNeeded(listed), "the seed's mob is marked for the new quest")
		BODY = FIRST_BODY
	end)
end)

describe("a known drop", function()
	-- Regression: a friendly quest giver on the drop list got the gear, with nothing to loot from it or use on it.
	it("marks its creature only while the player can attack it", function()
		local ns, client = Load(NEW, "Dewy Frond")
		client.Fire("LOOT_READY")
		ns.ReadDrops()
		for _, attackable in ipairs({ true, false }) do
			UnitCanAttack = function() return attackable end
			assert(ns.Need("target", ns.Creature("target")) == attackable, "attackable " .. tostring(attackable))
		end
	end)
end)
