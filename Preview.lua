-- Working-build rows: one kind's icon on every live mob, to check a size or place on any of them, and the drop list's sweep.
local _, ns = ...

--@debug@
local toolkit = ns.toolkit

-- The row saves its pick in ns.db.preview, so it survives a reload. Off shows the quest marks again.
local function SetPreview(kind)
	ns.preview = kind ~= "off" and kind or nil
	ns.RefreshMarks()
	toolkit:Debug(("icon preview kind=%s"):format(kind or "off"))
end

local function SetFriend(on)
	ns.previewFriend = on
	ns.RefreshMarks()
end

ns.previewSection = { heading = "Working Build", place = "features", rows = {
	{ kind = "choice", key = "preview", label = "Test Icon", default = "off", onChange = SetPreview,
		tooltip = "Show one icon on every living mob and NPC.", values = {
			{ value = "off", label = "Off" },
			{ value = "kill", label = "Sword" },
			{ value = "loot", label = "Pouch" },
			{ value = "use", label = "Gear" },
			{ value = "unsure", label = "Exclamation" },
		} },
	{ kind = "checkbox", key = "previewFriend", label = "Test Party Icon", default = false, onChange = SetFriend,
		tooltip = "Fade the test icon, as for a mob only a party member needs." },
	{ kind = "checkbox", key = "sweep", label = "Read All Quest Drops", default = false, onChange = function(on) ns.Sweep(on) end,
		tooltip = "Ask the game once for every quest and mob on the drop list. Takes about five minutes. Close the game after it says done." },
} }

EventUtil.ContinueOnPlayerLogin(function()
	ns.previewFriend = ns.db and ns.db.previewFriend
	local saved = ns.db and ns.db.preview
	if type(saved) == "string" and saved ~= "off" then SetPreview(saved) end
end)
--@end-debug@
