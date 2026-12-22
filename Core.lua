local addonName, ns = ...
-- The toolkit's work file (Libs/JigBoltgripToolkit/Work.lua) has set ns.toolkit by now. The locale is looked up once.
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)

-- The module's record, from file load on. Every file names the module to the kit with ns.module. The class
-- is the one whose color the name takes in chat.
ns.module = ns.toolkit:NewModule(addonName, "WARRIOR")

local migrations = {}

-- The drops matched by count, a friend's drops and the vendors' goods have no use to the way drops are learned now.
migrations[5] = function(db)
	db.learned, db.shared, db.sold, db.exchange, db.sourceLevel = nil, nil, nil, nil, nil
end

-- Saved data is read here only, once the game has loaded it. The kit runs the migrations (one function per
-- schema step, in order) and fills the defaults.
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	ns.db = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = 5, migrations = migrations, defaults = { drops = {} } })
	ns.PruneDrops()
	local started = ns.Perf and debugprofilestop()
	ns.InitSettings()
	if ns.Perf then ns.Perf("settings", started) end
	-- Only a working build has it. Troubleshooting.lua defines it inside its debug markers (docs/rules.md, "Working build").
	if ns.StartWorkingLog then ns.StartWorkingLog() end
end)
