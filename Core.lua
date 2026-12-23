local addonName, ns = ...
-- The toolkit's work file (Libs/JigBoltgripToolkit/Work.lua) has set ns.toolkit by now. The locale is looked up once.
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)

-- The module's record, from file load on. Every file names the module to the kit with ns.module. The class
-- is the one whose color the name takes in chat.
ns.module = ns.toolkit:NewModule(addonName, "WARRIOR")

-- What a report of a missing or wrong mark needs.
ns.module.stateCVars = { "nameplateShowEnemies", "nameplateShowFriendlyNpcs", "SoftTargetNameplateEnemy" }
function ns.module.state()
	return "enabled", ns.options.enabled ~= false, "plates", ns.options.markPlates ~= false, "target", ns.options.markTarget ~= false,
		"party", ns.options.markFriends ~= false, "gamepad_ui", ns.toolkit.IsGamepadUI()
end

local migrations = {}

-- The drops matched by count, a friend's drops and the vendors' goods have no use to the way drops are learned now.
migrations[5] = function(db)
	db.learned, db.shared, db.sold, db.exchange, db.sourceLevel = nil, nil, nil, nil, nil
end

-- Saved data is read here only, once the game has loaded it. The kit runs the migrations (one function per
-- schema step, in order) and fills the defaults.
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	ns.db = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = 5, oldest = 4, migrations = migrations, defaults = { drops = {} },
		character = addonName .. "CharDB" })
	-- Every option is read here. They are the account's, unless the character keeps its own (toolkit docs/rules.md, "Saved data").
	ns.options = ns.toolkit:CharacterSettings(ns.module, ns.db)
	ns.PruneDrops()
	ns.InitSettings()
	ns.toolkit:StartLog(ns.module, ns.db, { working = ns.workingEvents }) -- Troubleshooting.lua
end)
