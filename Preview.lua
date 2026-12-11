-- A working-build preview to try any shape and color on every live plate, off to see the quest marks.
local _, ns = ...

--@debug@
local toolkit = ns.toolkit

local SHAPES = { "circle", "square", "diamond", "triangle" }
-- Colors with a meaning in the game: hostile red, quest gold, item-quality green, blue and purple, plus white.
local COLORS = {
	{ "red", 1, 0.25, 0.2 },
	{ "orange", 1, 0.5, 0 },
	{ "gold", 1, 0.82, 0 },
	{ "green", 0.12, 1, 0 },
	{ "blue", 0, 0.44, 0.87 },
	{ "purple", 0.64, 0.21, 0.93 },
	{ "white", 1, 1, 1 },
}

-- ns.db.preview holds the step across reloads, so a pick survives walking to new mobs. Shape 0 is off.
local function SetPreview()
	local step = ns.db.preview
	local shape = step and SHAPES[step.shape]
	local color = COLORS[step and step.color or 1] or COLORS[1]
	ns.preview = shape and { shape = shape, color = { color[2], color[3], color[4] } } or nil
	ns.RefreshMarks()
	toolkit:Debug(("shape preview shape=%s color=%s"):format(shape or "off", color[1]))
end

local function Step()
	local step = ns.db.preview
	if type(step) ~= "table" or not step.color then step = { shape = 0, color = 1 } end
	ns.db.preview = step
	return step
end

local function NextShape()
	local step = Step()
	step.shape = (step.shape + 1) % (#SHAPES + 1)
	SetPreview()
end

local function NextColor()
	local step = Step()
	step.color = step.color % #COLORS + 1
	if step.shape == 0 then step.shape = 1 end
	SetPreview()
end

table.insert(ns.commands, { action = "shape", label = "Next Mark Shape", button = "Next", troubleshooting = true,
	description = "Show the next shape on every plate, then the quest marks", run = NextShape })
table.insert(ns.commands, { action = "color", label = "Next Mark Color", button = "Next", troubleshooting = true,
	description = "Show the mark in the next color", run = NextColor })

EventUtil.ContinueOnPlayerLogin(function()
	if ns.db and type(ns.db.preview) == "table" and ns.db.preview.color and ns.db.preview.shape > 0 then SetPreview() end
end)
--@end-debug@
