-- A working-build preview to show one kind's icon on every live plate, off to see the quest marks.
local _, ns = ...

--@debug@
local toolkit = ns.toolkit

local KINDS = { "kill", "loot", "use", "unsure" }

-- ns.db.preview holds the kind across reloads, so a pick survives walking to new mobs. Nil is off.
local function SetPreview(kind)
	ns.db.preview, ns.preview = kind, kind
	ns.RefreshMarks()
	toolkit:Debug(("icon preview kind=%s"):format(kind or "off"))
end

local function NextIcon()
	local step = 0
	for index, kind in ipairs(KINDS) do
		if kind == ns.preview then step = index end
	end
	SetPreview(KINDS[step + 1])
end

table.insert(ns.commands, { action = "icon", label = "Next Mark Icon", button = "Next", troubleshooting = true,
	description = "Show the next icon on every plate, then the quest marks", run = NextIcon })

EventUtil.ContinueOnPlayerLogin(function()
	local saved = ns.db and ns.db.preview
	if type(saved) == "string" then SetPreview(saved) end
end)
--@end-debug@
