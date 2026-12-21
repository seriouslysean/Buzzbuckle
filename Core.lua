local addonName, ns = ...
-- The toolkit's work file (Libs/JigBoltgripToolkit/Work.lua) has set ns.toolkit by now. The locale is looked up once.
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)

-- The module's record, from file load on. Every file names the module to the kit with ns.module. The class
-- is the one whose color the name takes in chat.
ns.module = ns.toolkit:NewModule(addonName, "WARRIOR")

local migrations = {}

-- Learned drops without their evidence cannot be told right from wrong. Play teaches them again.
local function ClearLearned(db)
	db.learned = nil
end
migrations[2], migrations[3] = ClearLearned, ClearLearned

-- Saves stamped 3 hold the target mark's setting as markPortrait.
migrations[4] = function(db)
	if db.markPortrait ~= nil then db.markTarget, db.markPortrait = db.markPortrait, nil end
end

-- Saved data is read here only, once the game has loaded it. The kit runs the migrations (one function per
-- schema step, in order) and fills the defaults.
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	ns.db = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = 4, migrations = migrations, defaults = { learned = { quests = {}, items = {} }, shared = {}, sold = {} } })
	ns.PruneLearned()
	ns.InitFinds()
	local started = ns.Perf and debugprofilestop()
	ns.InitSettings()
	if ns.Perf then ns.Perf("settings", started) end
	-- Only a working build has it. Troubleshooting.lua defines it inside its debug markers (docs/rules.md, "Working build").
	if ns.StartWorkingLog then ns.StartWorkingLog() end
end)
