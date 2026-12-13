local _, ns = ...
local L = ns.L

-- The library prints "Boltgrip's Buzzbuckle <noise>. <report>". The noise has no end mark; each beat of the report
-- ends in "!".
ns.voice = {
	-- The first time the player's own loot shows that a kind of mob drops an item a quest wants. Behind Show Chat Alerts.
	dropFound = { noise = L["crackles"], report = L["Signal descrambled! %s traced to %s!"] },
	-- The same, when the client gives no name for the mob.
	dropFoundUnnamed = { noise = L["crackles"], report = L["Signal descrambled! %s located!"] },
}
