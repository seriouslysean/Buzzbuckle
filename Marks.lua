local _, ns = ...
local toolkit = ns.toolkit

-- A tiny shape left of a unit's nameplate and at the target portrait while one of the player's own active quests
-- still needs that unit. The shape and color say what the quest wants of it (docs/design.md).

-- Kill is hostile red, loot a light blue that holds at 9 px, use the game's quest gold. Unsure stays neutral white.
local LOOKS = {
	kill = { shape = "triangle", color = { 1, 0.15, 0.1 } },
	loot = { shape = "square", color = { 0.3, 0.7, 1 } },
	use = { shape = "circle", color = { 1, 0.82, 0 } },
	unsure = { shape = "diamond", color = { 1, 1, 1 } },
}
-- C_QuestLog.GetQuestObjectives types.
local KINDS = { monster = "kill", item = "loot", object = "use", event = "use" }
-- A hint, not a badge: sizes and offsets set by eye from the Deck mockups, to measure in game.
local PLATE_SIZE = 9
local PLATE_GAP = 2 -- between the mark and the health bar's left edge
local PORTRAIT_SIZE = 9
-- The mark sits on the 58 px portrait ring (Blizzard_UnitFrame/Mainline/TargetFrame.xml, Portrait), up or down
-- and to the left of its center.
local RING_OFFSET = 21
local PORTRAIT_LEVEL = 10
local CORNER_Y = 1 -- 1 sits above the center. A bottom-left build to compare lives on its own branch.
-- Built ahead of need under a hidden holder, a few a frame (toolkit docs/rules.md, "Performance").
local PREBUILT, PER_FRAME = 20, 4
local LINE = Enum.TooltipDataLineType

local holder = CreateFrame("Frame")
holder:Hide()
local pool = CreateFramePool("Frame", holder, nil, function(_, mark)
	mark:Hide()
	mark:ClearAllPoints()
	mark:SetParent(holder)
end)

-- A white alpha circle Blizzard uses as a round mask (Blizzard_ObjectiveTracker, CircleMask).
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
-- The stroke is the fill's color darkened, like the plate's level box border.
local STROKE_SHADE = 0.45
-- Vertex offsets per shape, as fractions of the side (UPPER_LEFT 1, LOWER_LEFT 2, UPPER_RIGHT 3, LOWER_RIGHT 4).
local CORNERS = {
	diamond = { { 1, 0.5, 0 }, { 2, 0, 0.5 }, { 3, 0, -0.5 }, { 4, -0.5, 0 } },
	triangle = { { 1, 0.5, 0 }, { 3, -0.5, 0 } },
}

local function Shape(texture, shape, side)
	for vertex = 1, 4 do texture:SetVertexOffset(vertex, 0, 0) end
	if shape == "circle" then
		texture:SetTexture(CIRCLE)
	else
		texture:SetColorTexture(1, 1, 1)
	end
	for _, corner in ipairs(CORNERS[shape] or {}) do
		texture:SetVertexOffset(corner[1], corner[2] * side, corner[3] * side)
	end
end

-- The working build's preview (Preview.lua) sets ns.preview to a look to try on every live plate.
local function Paint(mark, side, kind)
	local look = ns.preview or LOOKS[kind] or LOOKS.unsure
	local r, g, b = look.color[1], look.color[2], look.color[3]
	Shape(mark.stroke, look.shape, side)
	mark.stroke:SetVertexColor(r * STROKE_SHADE, g * STROKE_SHADE, b * STROKE_SHADE)
	Shape(mark.icon, look.shape, side - 2)
	mark.icon:SetVertexColor(r, g, b)
end

local function MakeMark(mark)
	if mark.icon then return end
	mark.stroke = mark:CreateTexture(nil, "ARTWORK")
	mark.stroke:SetAllPoints()
	mark.icon = mark:CreateTexture(nil, "OVERLAY")
	mark.icon:SetPoint("TOPLEFT", 1, -1)
	mark.icon:SetPoint("BOTTOMRIGHT", -1, 1)
end

local built = 0
local function Prebuild()
	local made = {}
	for _ = 1, math.min(PER_FRAME, PREBUILT - built) do
		local mark = pool:Acquire()
		MakeMark(mark)
		table.insert(made, mark)
	end
	built = built + #made
	for _, mark in ipairs(made) do pool:Release(mark) end
end

-- The game pools plates, so a mark is kept by its plate, never by the unit.
local plateMarks = setmetatable({}, { __mode = "k" })
local portraitMark

-- The player's own need is an unfinished objective line outside another player's block in the unit's tooltip.
-- A tooltip the client hides falls back to the game's yes or no. A hidden answer counts as no.
-- A field the line lacks is skipped. Only a hidden one falls back.
local function Hidden(value)
	return value ~= nil and not toolkit.Readable(value)
end

local function Related(unit)
	local related = C_QuestLog.UnitIsRelatedToActiveQuest(unit)
	return toolkit.Readable(related) and related == true, "related"
end

-- A unit's tooltip lists only the objectives that unit counts for, so a line cannot be matched to its objective by
-- place. The quest's unfinished objectives give the kind when they all share one, else it is unsure.
local function QuestKind(questID)
	if not toolkit.Readable(questID) or not questID then return nil end
	local kind
	for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		if not objective.finished then
			local this = KINDS[objective.type]
			if not this or (kind and kind ~= this) then return nil end
			kind = this
		end
	end
	return kind
end

function ns.OwnNeed(unit)
	local data = C_TooltipInfo.GetUnit(unit)
	if not data or not toolkit.Readable(data.lines) then return Related(unit) end
	local player, ours, questID = UnitGUID("player"), true, nil
	for _, line in ipairs(data.lines) do
		local kind = line.type
		if not toolkit.Readable(kind) then return Related(unit) end
		if kind == LINE.QuestTitle then
			questID, ours = line.id, true
		elseif kind == LINE.QuestPlayer then
			if Hidden(line.guid) then return Related(unit) end
			ours = line.guid == nil or line.guid == player
		elseif kind == LINE.QuestObjective and ours then
			if Hidden(line.completed) then return Related(unit) end
			if line.completed == false then return true, "tooltip", QuestKind(questID) end
		end
	end
	return false, "tooltip"
end

-- Players, objects and the dead are never marked: a corpse's loot has the game's own sparkle.
local function Markable(unit)
	if not toolkit.Readable(UnitExists(unit)) or not UnitExists(unit) then return false end
	for _, test in ipairs({ UnitIsPlayer, UnitIsGameObject, UnitIsDead }) do
		local value = test(unit)
		if not toolkit.Readable(value) or value then return false end
	end
	return true
end

local function Wanted(unit)
	if ns.db.enabled == false or not Markable(unit) then return false end
	if ns.preview then return true end
	local need, _, kind = ns.OwnNeed(unit)
	return need, kind
end

local function PlaceOnPlate(mark, plate)
	local frame = plate.UnitFrame or plate
	local bar = plate.UnitFrame and plate.UnitFrame.HealthBarsContainer and plate.UnitFrame.HealthBarsContainer.healthBar
	mark:SetParent(frame)
	mark:SetSize(PLATE_SIZE, PLATE_SIZE)
	mark:ClearAllPoints()
	mark:SetPoint("RIGHT", bar or frame, "LEFT", -PLATE_GAP, 0)
end

function ns.UpdatePlate(unit)
	local started = ns.Perf and debugprofilestop()
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	if not plate then return end
	local want, kind = Wanted(unit)
	local mark = plateMarks[plate]
	if want then
		if not mark then
			mark = pool:Acquire()
			MakeMark(mark)
			plateMarks[plate] = mark
		end
		-- Placed on every read, since the plate's UnitFrame may arrive after the mark.
		PlaceOnPlate(mark, plate)
		Paint(mark, PLATE_SIZE, kind)
		mark:Show()
	elseif not want and mark then
		plateMarks[plate] = nil
		pool:Release(mark)
	end
	if ns.Perf then ns.Perf("plate read", started) end
end

function ns.ReleasePlate(unit)
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	local mark = plate and plateMarks[plate]
	if not mark then return end
	plateMarks[plate] = nil
	pool:Release(mark)
end

local function PlacePortrait()
	local portrait = TargetFrame.TargetFrameContainer.Portrait
	portraitMark:ClearAllPoints()
	portraitMark:SetPoint("CENTER", portrait, "CENTER", -RING_OFFSET, CORNER_Y * RING_OFFSET)
end

-- The target frame is a secure button, so the mark is never its child. It only points at the portrait and takes the
-- frame's scale.
local function MakePortraitMark()
	portraitMark = CreateFrame("Frame", nil, UIParent)
	MakeMark(portraitMark)
	portraitMark:SetSize(PORTRAIT_SIZE, PORTRAIT_SIZE)
	portraitMark:SetFrameStrata(TargetFrame:GetFrameStrata())
	-- Above the target frame's own art, which covers the portrait ring.
	portraitMark:SetFrameLevel((tonumber(TargetFrame:GetFrameLevel()) or 0) + PORTRAIT_LEVEL)
	portraitMark:Hide()
	PlacePortrait()
end

function ns.UpdateTarget()
	if not portraitMark then return end
	local started = ns.Perf and debugprofilestop()
	portraitMark:SetScale(TargetFrame:GetEffectiveScale() / UIParent:GetEffectiveScale())
	local want, kind = Wanted("target")
	Paint(portraitMark, PORTRAIT_SIZE, kind)
	portraitMark:SetShown(TargetFrame:IsShown() and want)
	if ns.Perf then ns.Perf("target read", started) end
end

function ns.RefreshMarks()
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		-- The client's plates hold their unit as GetUnit (Blizzard_NamePlateBase.lua).
		local unit = plate.GetUnit and plate:GetUnit()
		if unit then ns.UpdatePlate(unit) end
	end
	ns.UpdateTarget()
end

-- A quest change fires several events in a burst: read every shown plate once, on the next frame.
local refreshLater = toolkit:Coalesce(ns.module, ns.RefreshMarks, nil, "quest refresh")

-- A target that dies stays targeted with no target change.
local function TargetHealth()
	if not (portraitMark and portraitMark:IsShown()) then return end
	local dead = UnitIsDead("target")
	if not toolkit.Readable(dead) or dead then portraitMark:Hide() end
end

toolkit:EventFrame(ns.module, {
	NAME_PLATE_UNIT_ADDED = ns.UpdatePlate,
	NAME_PLATE_UNIT_REMOVED = ns.ReleasePlate,
	PLAYER_TARGET_CHANGED = ns.UpdateTarget,
	UNIT_QUEST_LOG_CHANGED = refreshLater,
	QUEST_LOG_UPDATE = refreshLater,
	-- A reload keeps the target and fires no target change.
	PLAYER_ENTERING_WORLD = refreshLater,
	UNIT_HEALTH = TargetHealth,
}, { unit = { UNIT_QUEST_LOG_CHANGED = "player", UNIT_HEALTH = "target" } })

EventUtil.ContinueOnPlayerLogin(function()
	MakePortraitMark()
	local rounds = math.ceil(PREBUILT / PER_FRAME)
	for round = 1, rounds do C_Timer.After(round * 0.05, Prebuild) end
end)
