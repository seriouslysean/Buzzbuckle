local addonName, ns = ...
-- The toolkit's work file (Libs/JigBoltgripToolkit/Work.lua) has set ns.toolkit by now; the locale is looked up once.
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)

-- The module's record, from file load on: every file names the module to the kit with ns.module. The class
-- is the one whose color the name takes in chat.
ns.module = ns.toolkit:NewModule(addonName, "WARRIOR", "buzzbuckle")

local migrations = {}

-- Drops learned before the bags had settled can name the wrong item. Play teaches them again.
migrations[2] = function(db)
	db.learned = nil
end

-- Each learned fact keeps how often it was seen. An older match has no objective, so it stands alone under its own item.
migrations[3] = function(db)
	local learned = db.learned or {}
	for _, wants in pairs(learned.quests or {}) do
		for item, need in pairs(wants) do wants[item] = { need = need, seen = 1, objective = -item } end
	end
	for item, list in pairs(learned.items or {}) do
		local creatures = {}
		for _, creature in ipairs(list) do creatures[creature] = 1 end
		learned.items[item] = creatures
	end
end

-- Saved data is read here only, once the game has loaded it: the kit runs the migrations (one function per
-- schema step, in order) and fills the defaults.
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	ns.db = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = 3, migrations = migrations, defaults = { learned = { quests = {}, items = {} } } })
	ns.PruneLearned()
	local started = ns.Perf and debugprofilestop()
	ns.InitSettings()
	if ns.Perf then ns.Perf("settings", started) end
	-- Working builds only: the module's Troubleshooting.lua defines it inside its debug markers (docs/rules.md, "Working build").
	if ns.StartWorkingLog then ns.StartWorkingLog() end
end)
