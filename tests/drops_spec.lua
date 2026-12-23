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
-- character is the save of a character that keeps its own options.
local function Load(quest, looted, item, character)
	rawset(_G, "LibStub", nil) -- a kept kit hands back the last copy's module
	rawset(_G, "BuzzbuckleDB", nil)
	rawset(_G, "BuzzbuckleCharDB", character)
	local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")
	client.unset.BuzzbuckleDB, client.unset.BuzzbuckleCharDB = true, true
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
	client.timers = {}
	C_Timer = { After = function(seconds, run) table.insert(client.timers, { seconds = seconds, run = run }) end }
	local ns = {}
	for _, file in ipairs(FILES) do assert(loadfile(file))(ADDON, ns) end
	for _, waiting in ipairs(client.loaded or {}) do
		if waiting.name == ADDON then waiting.callback() end
	end
	ns.options.chatAlerts = false -- the stand-in client has no item names to say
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

describe("the last piece of one item, with another still short", function()
	-- Regression: the count finished before the bags held the piece, and nothing read them again, so the item's mobs kept a mark.
	it("unmarks its mobs once the bags catch up", function()
		local STEW, EYE, MURLOC = 38, 730, 126 -- Westfall Stew, Murloc Eye and a creature the seed holds for it alone
		local ns, client = Load(STEW)
		ns.UpdateTarget = function() end -- the stand-in client has no scale for the target frame
		local eyes, finished = 2, false
		C_Item.GetItemCount = function(item) return item == EYE and eyes or 0 end
		C_QuestLog.GetQuestObjectives = function()
			return { { type = "item", finished = finished }, { type = "item", finished = false } }
		end
		local now = 0
		GetTime = function() return now end
		-- Runs every timer of that many seconds or fewer, then the frame after it.
		local function Pass(seconds)
			now = now + seconds
			local waiting = client.timers
			client.timers = {}
			for _, timer in ipairs(waiting) do
				if timer.seconds <= seconds then timer.run() else table.insert(client.timers, timer) end
			end
			for _, frame in ipairs(client.frames) do
				if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, seconds) end
			end
		end
		client.Fire("QUEST_LOG_UPDATE") -- the two objectives, neither finished
		Pass(0)
		Pass(1)
		Pass(0)
		assert(#client.timers == 0, "nothing waits before the finish")
		finished = true
		client.Fire("QUEST_LOG_UPDATE")
		Pass(0)
		assert(ns.DropNeeded(MURLOC), "the bags are still one short")
		eyes = 3
		Pass(1) -- the wait
		Pass(0) -- the redraw it asks for
		assert(not ns.DropNeeded(MURLOC), "the bags hold them all")
	end)
end)

describe("a character with its own options", function()
	-- Regression: the plate and target switches were read from the account's save, whatever the character chose. The key is put
	-- together as it runs, so conformance does not see it.
	it("reads no unit for a mark that character turned off", function()
		for _, own in ipairs({ true, false }) do
			local _, client = Load(NEW, "Dewy Frond", nil, { schema = 5, characterSettings = own, settings = { markPlates = false } })
			local read = false
			C_NamePlate = { GetNamePlateForUnit = function() return {} end }
			UnitExists = function() read = true return false end
			client.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
			assert(read ~= own, "character settings " .. tostring(own))
		end
	end)
end)
