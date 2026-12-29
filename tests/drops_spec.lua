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
-- character is the save of a character that keeps its own options. collapsed puts the quest under a collapsed header.
local function Load(quest, looted, item, character, collapsed)
	rawset(_G, "LibStub", nil) -- a kept kit hands back the last copy's module
	rawset(_G, "BuzzbuckleDB", nil)
	rawset(_G, "BuzzbuckleCharDB", character)
	local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")
	client.unset.BuzzbuckleDB, client.unset.BuzzbuckleCharDB = true, true
	OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional)"
	C_QuestLog = { IsOnQuest = function(id) return id == quest end, GetNumQuestLogEntries = function() return 1, 1 end,
		GetQuestIDForLogIndex = function() return collapsed and 0 or quest end, IsFailed = function() return false end,
		GetQuestObjectives = function()
			return { { type = "item", text = "0/5 Dewy Frond", numFulfilled = 0, numRequired = NEED, finished = false } }
		end }
	C_Item = { GetItemCount = function() return 0 end, GetItemInfoInstant = function() return item or ITEM end }
	GetNumLootItems = function() return 1 end
	GetLootSlotInfo = function() return 1, looted, 1, nil, 1, false, false end
	GetLootSlotLink = function() return "item:" .. ITEM end
	GetLootSourceInfo = function() return BODY, 1 end
	C_TooltipInfo = { GetUnit = function() return { lines = {} } end }
	Enum.TooltipDataLineType = { QuestTitle = 1, QuestPlayer = 2, QuestObjective = 3 }
	UnitGUID = function() return BODY end
	UnitName = function() return "Lasher" end
	UnitCanAttack = function() return true end
	client.timers, client.now = {}, 0
	GetTime = function() return client.now end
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

-- Runs every timer of that many seconds or fewer, then the frame after it.
local function Pass(client, seconds)
	client.now = client.now + seconds
	local waiting = client.timers
	client.timers = {}
	for _, timer in ipairs(waiting) do
		if timer.seconds <= seconds then timer.run() else table.insert(client.timers, timer) end
	end
	for _, frame in ipairs(client.frames) do
		if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, seconds) end
	end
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
		client.Fire("QUEST_LOG_UPDATE") -- the two objectives, neither finished
		Pass(client, 0)
		Pass(client, 1)
		Pass(client, 0)
		assert(#client.timers == 0, "nothing waits before the finish")
		finished = true
		client.Fire("QUEST_LOG_UPDATE")
		Pass(client, 0)
		assert(ns.DropNeeded(MURLOC), "the bags are still one short")
		eyes = 3
		Pass(client, 1) -- the wait
		Pass(client, 0) -- the redraw it asks for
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

describe("a listed quest under a collapsed header", function()
	-- Regression: known quests were asked for at the loading screen alone, so a log that filled after it left their mobs unmarked.
	it("marks its mobs once the log fills", function()
		local STEW, MURLOC = 38, 126 -- Westfall Stew and a creature the seed holds for it
		local ns = Load(STEW)
		local filled = false
		C_QuestLog.GetNumQuestLogEntries = function() if filled then return 1, 1 end return 0, 0 end
		C_QuestLog.GetQuestIDForLogIndex = function() return 0 end
		C_QuestLog.IsOnQuest = function(id) return filled and id == STEW end
		ns.ReadDrops()
		assert(not ns.DropNeeded(MURLOC), "nothing is known of an empty log")
		filled = true
		ns.ReadDrops()
		assert(ns.DropNeeded(MURLOC), "the quest is found by its ID")
	end)
end)

describe("a failed quest", function()
	-- Regression: a failed quest stays in the log with its objectives unfinished, so its mobs kept their marks.
	it("marks nothing until it is taken again", function()
		local STEW, MURLOC = 38, 126 -- Westfall Stew and a creature the seed holds for it
		local named = { { type = 1, id = NEW }, { type = 3, completed = false, numRequired = NEED } }
		for _, case in ipairs({ { "drops", STEW, MURLOC, {} }, { "tooltip", NEW, CREATURE, named } }) do
			local source, quest, creature, lines = unpack(case)
			local ns, client = Load(quest)
			ns.UpdateTarget = function() end -- the stand-in client has no scale for the target frame
			UnitGUID = function() return ("Creature-0-1-1-1-%d-0000000001"):format(creature) end
			local held, failed = true, false
			C_TooltipInfo.GetUnit = function() return { lines = held and lines or {} } end
			C_NamePlate = { GetNamePlates = function() return {} end }
			IsInGroup = function() return false end -- in a group each quest event may read every mark again
			C_QuestLog.IsOnQuest = function(id) return held and id == quest end
			C_QuestLog.GetNumQuestLogEntries = function() if held then return 1, 1 end return 0, 0 end
			C_QuestLog.IsFailed = function() return failed end
			local function Marked()
				client.Fire("QUEST_LOG_UPDATE")
				Pass(client, 0)
				assert(#client.errors == 0, client.errors[1])
				return (ns.Need("target", ns.Creature("target")))
			end
			assert(Marked(), source .. ": under way")
			failed = true
			assert(not Marked(), source .. ": failed")
			held, failed = false, false
			assert(not Marked(), source .. ": abandoned")
			held = true
			assert(Marked(), source .. ": taken again")
		end
	end)

	-- Contract: a party member's need and another quest's stand, though both share the tooltip with the failed quest.
	it("leaves its mob marked for a party member and for another quest", function()
		local FAILED, OTHER = NEW, NEW + 1
		local short = { type = 3, completed = false, numRequired = NEED }
		for _, case in ipairs({ { { type = 2, guid = "Player-1-00000002" }, true }, { { type = 1, id = OTHER }, nil } }) do
			local line, friend = unpack(case)
			local ns = Load(FAILED)
			C_QuestLog.IsFailed = function(id) return id == FAILED end
			C_TooltipInfo.GetUnit = function() return { lines = { { type = 1, id = FAILED }, short, line, short } } end
			local need, _, _, isFriend = ns.Need("target", ns.Creature("target"))
			assert(need and isFriend == friend, friend and "party member" or "another quest")
		end
	end)
end)

describe("a mob that turned friendly for a while", function()
	-- Regression: one friendly read gave every mob of its kind the sword for the session, whatever the quest wanted of them.
	it("changes the icon of that mob alone", function()
		local atlas
		local function Nothing() end
		local icon = setmetatable({ SetAtlas = function(_, name) atlas = name end }, { __index = function() return Nothing end })
		local mark = { icon = icon, SetSize = Nothing, SetParent = Nothing, SetPoint = Nothing, ClearAllPoints = Nothing, Show = Nothing }
		-- Marks.lua keeps these as it loads.
		CreateUnsecuredFramePool = function() return { Acquire = function() return mark end } end
		for _, name in ipairs({ "UnitIsPlayer", "UnitIsGameObject", "UnitIsDead" }) do rawset(_G, name, function() return false end) end
		local _, client = Load(NEW, "Dewy Frond")
		NamePlateSetupOptions = {}
		C_NamePlate = { GetNamePlateForUnit = function(unit) return { unit = unit } end }
		UnitExists = function() return true end
		UnitIsTapDenied = function() return false end
		C_TooltipInfo.GetUnit = function()
			return { lines = { { type = 1, id = NEW }, { type = 3, completed = false, numRequired = NEED } } }
		end
		local friendly, other = "Creature-0-1-1-1-4001-0000000001", "Creature-0-1-1-1-4001-0000000002"
		local function Icon(guid, attackable)
			atlas = nil
			UnitGUID = function() return guid end
			UnitCanAttack = function() return attackable end
			client.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
			assert(#client.errors == 0, client.errors[1])
			return atlas
		end
		assert(Icon(friendly, false) == "Crosshair_interact_32", "friendly")
		assert(Icon(friendly, true) == "Crosshair_Attack_32", "the same mob, hostile again")
		assert(Icon(other, true) == "Crosshair_pickup_32", "another of its kind")
	end)
end)

describe("a quest that never names the item it needs", function()
	-- Regression: a quest listed only "Mementos buried", so the mobs that drop the mementos had no mark.
	it("marks the item's mobs until the bags hold what is left to use", function()
		local QUEST, MEMENTO, RAIDER = 94829, 266148, 256952
		local ns, client = Load(QUEST, "Farmers' Mementos", MEMENTO)
		ns.UpdateTarget = function() end -- the stand-in client has no scale for the target frame
		C_NamePlate = { GetNamePlates = function() return {} end }
		local held = 0
		C_Item.GetItemCount = function(item) return item == MEMENTO and held or 0 end
		C_QuestLog.GetQuestObjectives = function()
			return { { type = "object", text = "2/5 Mementos buried", numFulfilled = 2, numRequired = 5, finished = false } }
		end
		ns.ReadDrops()
		assert(ns.DropNeeded(RAIDER), "none held, three still to bury")
		assert(ns.DropObjectives(RAIDER)[1].id == QUEST, "the tooltip names the quest")
		client.Fire("LOOT_READY")
		Pass(client, 5) -- a loot window left open a while
		held = 3
		client.Fire("LOOT_CLOSED")
		Pass(client, 1) -- the wait for the bags
		Pass(client, 0) -- the redraw it asks for
		assert(not ns.DropNeeded(RAIDER), "the three left are in the bags")
	end)

	it("marks the mobs with the quest under a collapsed header", function()
		local QUEST, RAIDER = 94829, 256952
		local ns, client = Load(QUEST, "Farmers' Mementos", 266148, nil, true)
		assert(ns.DropNeeded(RAIDER) and #client.errors == 0, "a quest the log counts and does not list")
	end)
end)
