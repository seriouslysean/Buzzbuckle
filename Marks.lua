local _, ns = ...
local toolkit = ns.toolkit

-- A small gear left of a unit's nameplate and at the target portrait while one of the player's own active quests
-- still needs that unit (docs/design.md).

local GEAR = "Interface\\WorldMap\\GEAR_64GREY" -- the toolkit's Boltgrip-message icon
-- A hint, not a badge: sizes and offsets set by eye from the Deck mockups, to measure in game.
local PLATE_SIZE = 9
local PLATE_GAP = 2 -- between the gear and the health bar's left edge
local PORTRAIT_SIZE = 9
-- The gear sits on the 58 px portrait ring (Blizzard_UnitFrame/Mainline/TargetFrame.xml, Portrait), up or down
-- and to the left of its center.
local RING_OFFSET = 21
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

-- The working build's icon preview (IconSheet.lua) sets ns.preview to try other art on live plates.
local function Skin(icon)
	if ns.preview then return ns.preview.Apply(icon) end
	icon:SetDesaturated(false)
	icon:SetVertexColor(1, 1, 1)
	icon:SetTexture(GEAR)
end

local function MakeMark(mark)
	if mark.icon then return end
	mark.icon = mark:CreateTexture(nil, "OVERLAY")
	mark.icon:SetAllPoints()
	Skin(mark.icon)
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

function ns.OwnNeed(unit)
	local data = C_TooltipInfo.GetUnit(unit)
	if not data or not toolkit.Readable(data.lines) then return Related(unit) end
	local player, ours = UnitGUID("player"), true
	for _, line in ipairs(data.lines) do
		local kind = line.type
		if not toolkit.Readable(kind) then return Related(unit) end
		if kind == LINE.QuestPlayer then
			if Hidden(line.guid) then return Related(unit) end
			ours = line.guid == nil or line.guid == player
		elseif kind == LINE.QuestObjective and ours then
			if Hidden(line.completed) then return Related(unit) end
			if line.completed == false then return true, "tooltip" end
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
	return (ns.OwnNeed(unit))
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
	local want = Wanted(unit)
	local mark = plateMarks[plate]
	if want then
		if not mark then
			mark = pool:Acquire()
			MakeMark(mark)
			plateMarks[plate] = mark
		end
		-- Placed on every read, since the plate's UnitFrame may arrive after the mark.
		PlaceOnPlate(mark, plate)
		Skin(mark.icon)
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
	portraitMark:Hide()
	PlacePortrait()
end

function ns.UpdateTarget()
	if not portraitMark then return end
	local started = ns.Perf and debugprofilestop()
	portraitMark:SetScale(TargetFrame:GetEffectiveScale() / UIParent:GetEffectiveScale())
	Skin(portraitMark.icon)
	portraitMark:SetShown(TargetFrame:IsShown() and Wanted("target"))
	if ns.Perf then ns.Perf("target read", started) end
end

function ns.RefreshMarks()
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		if plate.namePlateUnitToken then ns.UpdatePlate(plate.namePlateUnitToken) end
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
