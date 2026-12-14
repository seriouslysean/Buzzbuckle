-- What a friend's copy does with a shared drop, through the addon's real files on the kit's stand-in client. Run by
-- scripts/check (busted). Contract guarded: a row with a field this build does not know keeps the rest of the row, so a
-- later build can add one while released copies still read it.
local it, describe, assert = it, describe, assert
setfenv(1, getfenv(0))

local ADDON = "Buzzbuckle"
local QUEST, ITEM, CREATURE, NEED = 99001, 777001, 4001, 5 -- past the seed's last quest
local FILES = { "Libs/LibStub/LibStub.lua", "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
	"Libs/AceComm-3.0/ChatThrottleLib.lua", "Libs/AceComm-3.0/AceComm-3.0.lua", "Libs/AceLocale-3.0/AceLocale-3.0.lua",
	"Libs/JigBoltgripToolkit/JigBoltgripToolkit.lua", "Libs/JigBoltgripToolkit/Work.lua", "Libs/JigBoltgripToolkit/Share.lua",
	"Locales/enUS.lua", "Core.lua", "Voice.lua", "Settings.lua", "Data/QuestDrops.lua", "Finds.lua", "Drops.lua", "Marks.lua" }

-- A fresh copy of the addon, on a quest that asks for NEED of one item.
local function Load()
	rawset(_G, "BuzzbuckleDB", nil)
	local client = dofile("Libs/JigBoltgripToolkit/tests/stubs.lua")
	client.unset.BuzzbuckleDB, client.unset.ChatThrottleLib = true, true
	OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION = "%s (Optional)"
	C_QuestLog = { IsOnQuest = function(id) return id == QUEST end, GetNumQuestLogEntries = function() return 1 end,
		GetInfo = function() return { questID = QUEST, isHeader = false } end,
		GetQuestObjectives = function() return { { type = "item", text = "", numFulfilled = 0, numRequired = NEED, finished = false } } end }
	C_Item = { GetItemCount = function() return 0 end }
	C_Timer = { After = function() end }
	UnitGUID = function() return ("Creature-0-1-1-1-%d-0000000001"):format(CREATURE) end
	local ns = {}
	for _, file in ipairs(FILES) do assert(loadfile(file))(ADDON, ns) end
	for _, waiting in ipairs(client.loaded or {}) do
		if waiting.name == ADDON then waiting.callback() end
	end
	return ns
end

describe("a shared drop", function()
	it("marks its creature when the row has a field this build does not know", function()
		local ns = Load()
		ns.ReadDrops()
		assert(not ns.DropNeeded("target"), "nothing is known yet")
		ns.share:Merge({ { k = "drop", q = QUEST, i = ITEM, n = NEED, c = { CREATURE }, later = { 1, 2 } } })
		ns.ReadDrops()
		assert(ns.DropNeeded("target"), "the creature is needed")
	end)
end)
