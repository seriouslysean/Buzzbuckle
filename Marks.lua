local _, ns = ...
local toolkit = ns.toolkit

-- A small icon left of a unit's nameplate and the target's name while one of the player's own active quests
-- still needs that unit. The icon says what the quest wants of it (docs/design.md).

-- Blizzard's cursor art in its own colors, from the size drawn for small use.
local ICONS = {
	kill = "Crosshair_Attack_32",
	loot = "Crosshair_pickup_32",
	use = "Crosshair_interact_32",
	unsure = "Crosshair_Quest_32",
}
-- Each icon is drawn on a 32 texel square with its own empty edges. The drawn part's left, width and height (build 71346,
-- alpha 64 and up), then the height its visual weight sits at, averaged over snow, night, grass and sand behind it.
local CELL = 32
local ART = {
	kill = { 0, 31, 30, 15.4 },
	loot = { 8, 23, 31, 18.6 },
	use = { 4, 28, 28, 17.8 },
	unsure = { 10, 12, 30, 15 },
}
-- Every icon covers the same area, since a narrow one at equal height looks smaller. A very narrow one stops at this many
-- times the size, 14 beside a level of 10, inside the level box.
local TALLEST = 7 / 6
-- C_QuestLog.GetQuestObjectives types.
local KINDS = { monster = "kill", item = "loot", object = "use", event = "use" }
-- The level box's gap as it looks, border to border. That is its 5 (Blizzard_NamePlates/Camelot/Blizzard_NamePlateLevelFrame.xml)
-- with the empty edges of both borders' art, then the bar's border on this side.
local BOX_GAP = 6.4
-- Beside an elite or rare icon there is no bar border, and the icon's own art starts 0.8 in from its 20 wide frame.
local ELITE_GAP = 4.2
-- The box reaches 3 above the health bar and 2 below it, so its middle, and the level's, is half a unit over the bar's.
local BOX_RAISE = 0.5
local LEVEL_HEIGHT = 10 -- LEVEL_FONT_HEIGHT (Camelot/Blizzard_NamePlateConstants.lua), before the plate size setting scales it
local ICON_TO_LEVEL = 1.2 -- 12 beside a level of 10
-- The frame's border stands 1.6 out from the name bar and the icon's art about as far in from its edge, so the gap
-- shown is about 3 more than this.
local TARGET_GAP = 1.5
local FRIEND_ALPHA = 0.5 -- on a mark only a friend needs
local LINE = Enum.TooltipDataLineType

local holder = CreateFrame("Frame")
holder:Hide()
local pool = CreateUnsecuredFramePool("Frame", holder, nil, function(_, mark)
	mark.anchor = nil
	mark:Hide()
	mark:ClearAllPoints()
	mark:SetParent(holder)
end)

-- size is the side of the square whose area each icon's drawn part covers. The square icon hangs over the mark by its empty
-- edges, never stretched, with its visual weight on the mark's middle.
-- The gap and the raise are inside the mark. The plate's left icons collapse when hidden, and an offset from one goes with it.
-- A mark that already looks right is left alone.
local function Paint(mark, kind, size, friend, gap, raise)
	if not ICONS[kind] then kind = "unsure" end
	friend = friend == true
	if mark.kind == kind and mark.size == size and mark.friend == friend and mark.gap == gap then return end
	mark.kind, mark.size, mark.friend, mark.gap = kind, size, friend, gap
	local left, width, tall, middle = unpack(ART[kind])
	local scale = math.min(size / math.sqrt(width * tall), size * TALLEST / tall)
	mark:SetSize(width * scale + gap, size)
	mark.icon:SetSize(CELL * scale, CELL * scale)
	mark.icon:SetPoint("TOPLEFT", -left * scale, middle * scale - size / 2 + (raise or 0))
	mark.icon:SetAtlas(ICONS[kind])
	mark.icon:SetAlpha(friend and FRIEND_ALPHA or 1)
end

local function MakeMark(mark)
	if mark.icon then return end
	mark.icon = mark:CreateTexture(nil, "OVERLAY")
	-- A whole pixel is a tenth of an icon this small, and shows as off the middle.
	mark.icon:SetSnapToPixelGrid(false)
	mark.icon:SetTexelSnappingBias(0)
end

-- The game pools plates, so a mark is kept by its plate, never by the unit.
local plateMarks = setmetatable({}, { __mode = "k" })
local targetMark
local targetWanted = false -- whether the target needs a mark, shown or not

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

-- A tooltip line does not say which objective it is, so the count it needs picks out the quest's unfinished objectives
-- that could be it. The kind is unsure unless they all share one. A friend may still need one the player has finished. The
-- client may know nothing of a quest the player is not on, which leaves the kind unsure.
local function QuestKind(questID, required, friend)
	if not toolkit.Readable(questID) then return nil end
	if not toolkit.Readable(required) then required = nil end
	local kind
	for _, objective in ipairs(C_QuestLog.GetQuestObjectives(questID) or {}) do
		if (friend or not objective.finished) and (not required or objective.numRequired == required) then
			local this = KINDS[objective.type]
			if not this or (kind and kind ~= this) then return nil end
			kind = this
		end
	end
	return kind
end

-- A mob must die to be looted, so loot stands for both. A known kind beats an unsure one.
local RANK = { loot = 3, kill = 2, use = 1 }
local function Stronger(a, b)
	return (RANK[b] or 0) > (RANK[a] or 0) and b or a
end

-- A hidden line never takes back a need already read.
local function Fallback(unit, need, needed, friend, friendNeeded)
	if need then return need, "tooltip", needed end
	local related, source = Related(unit)
	if friend and not related then return true, "friend", friendNeeded, true end
	return related, source
end

-- Whether the unit is needed, where that was read, the kind, and whether only a friend needs it. In a group the tooltip
-- names each member over their objectives, the player too. The player's own need always wins.
local function TooltipNeed(unit)
	local data = C_TooltipInfo.GetUnit(unit)
	if not data or not toolkit.Readable(data.lines) then return Related(unit) end
	local player, ours, questID = UnitGUID("player"), true, nil
	local need, needed, friend, friendNeeded = false, nil, false, nil
	for _, line in ipairs(data.lines) do
		local kind = line.type
		if not toolkit.Readable(kind) then return Fallback(unit, need, needed, friend, friendNeeded) end
		if kind == LINE.QuestTitle then
			questID, ours = line.id, true
		elseif kind == LINE.QuestPlayer then
			if Hidden(line.guid) then return Fallback(unit, need, needed, friend, friendNeeded) end
			ours = line.guid == nil or line.guid == player
		elseif kind == LINE.QuestObjective and (ours or ns.db.markFriends ~= false) then
			if ours and Hidden(line.completed) then return Fallback(unit, need, needed, friend, friendNeeded) end
			if ours and line.completed == false then
				need, needed = true, Stronger(needed, QuestKind(questID, line.numRequired))
			elseif not ours and toolkit.Readable(line.completed) and line.completed == false then
				friend, friendNeeded = true, Stronger(friendNeeded, QuestKind(questID, line.numRequired, true))
			end
		end
	end
	if friend and not need then return true, "friend", friendNeeded, true end
	return need, "tooltip", needed
end

-- One answer serves every mob of a kind until something a mark depends on changes. By whether the player can attack it, then
-- creature ID. A mob that turns into another can keep its ID, so an answer holds for one name only.
local answers = { [true] = {}, [false] = {} }

-- The creature ID and whether the player can attack it. Nil is one the client hides.
function ns.Creature(unit)
	local _, id = toolkit.GUID(UnitGUID(unit))
	local attackable = UnitCanAttack("player", unit)
	if not toolkit.Readable(attackable) then attackable = nil end
	return id, attackable
end

-- The need as the client gives it now. The log reads this one, so it can show an answer that went stale.
function ns.ReadNeed(unit, id, attackable)
	-- A unit the player cannot attack has no loot to take.
	if attackable ~= false and ns.DropNeeded(id) then return true, "drops", "loot" end
	return TooltipNeed(unit)
end

function ns.Need(unit, id, attackable)
	local name = UnitName(unit)
	local held = id and attackable ~= nil and toolkit.Readable(name) and answers[attackable]
	if not held then return ns.ReadNeed(unit, id, attackable) end
	local answer = held[id]
	if not answer or answer.name ~= name then
		answer = { name = name }
		answer.need, answer.source, answer.kind, answer.friend = ns.ReadNeed(unit, id, attackable)
		-- The game's yes or no stands in for a line the client hides, which can open with no quest change.
		if answer.source ~= "related" then held[id] = answer end
	end
	return answer.need, answer.source, answer.kind, answer.friend
end

-- Players, objects and the dead are never marked. A corpse's loot has the game's own sparkle.
local UNMARKABLE = { UnitIsPlayer, UnitIsGameObject, UnitIsDead }
local function Markable(unit)
	local exists = UnitExists(unit)
	if not toolkit.Readable(exists) or not exists then return false end
	for _, test in ipairs(UNMARKABLE) do
		local value = test(unit)
		if not toolkit.Readable(value) or value then return false end
	end
	return true
end

-- A unit the player cannot attack wants an interaction first, a talk or a quest item used on it. One that then turns
-- hostile shows the sword, whatever the quest wants of it, so the two steps read apart. Kept by creature ID for the session.
local interactFirst = {}
local function ActionKind(id, attackable, kind)
	if attackable == nil then return kind end
	if not attackable then
		if id then interactFirst[id] = true end
		return "use"
	end
	return id and interactFirst[id] and "kill" or kind
end

-- A mob someone outside the group tagged gives the player no kill and no loot. UNIT_FACTION fires when that changes.
local function TaggedByOthers(unit)
	local denied = UnitIsTapDenied(unit)
	return toolkit.Readable(denied) and denied
end

-- place is the option for where the mark goes. One that is off costs no read. The last two returns are for the log. They say
-- why, and where the need was read.
local function Wanted(unit, place)
	if ns.db.enabled == false or ns.db[place] == false then return false, nil, nil, "off" end
	if not Markable(unit) then return false end
	--@debug@
	local test = ns.db.testIcon
	if test and test ~= "off" and not toolkit.IsTester(ns.module) then
		if test == "party" then return true, "kill", true, "test" end
		return true, test, nil, "test"
	end
	--@end-debug@
	local id, attackable = ns.Creature(unit)
	local need, source, kind, friend = ns.Need(unit, id, attackable)
	if not need then return false, nil, nil, "not_needed", source end
	kind = ActionKind(id, attackable, kind)
	if (kind == "kill" or kind == "loot") and TaggedByOthers(unit) then return false, kind, friend, "tagged", source end
	return true, kind, friend, "needed", source
end

-- Hangs the mark on the plate, unless it hangs there already, and gives its gap.
local function PlaceOnPlate(mark, plate)
	local frame = plate.UnitFrame or plate
	local bar = plate.UnitFrame and plate.UnitFrame.HealthBarsContainer and plate.UnitFrame.HealthBarsContainer.healthBar
	-- The elite icon and the raid icon stand left of the bar and close up when hidden. Blizzard hangs its buff list on them
	-- the same way (Blizzard_NamePlates/Blizzard_NamePlates.xml, BuffListFrame). On a name-only plate they sit above the name.
	local icons = frame.ClassificationFrame
	if icons and frame.IsShowOnlyName and frame:IsShowOnlyName() then icons = nil end
	local anchor = icons or bar or frame
	if mark.anchor ~= anchor then
		mark.anchor = anchor
		mark:SetParent(frame)
		mark:ClearAllPoints()
		mark:SetPoint("RIGHT", anchor, "LEFT")
		mark:Show()
	end
	-- Set while the elite or rare icon shows (Blizzard_NamePlates/Blizzard_NamePlateClassificationFrame.lua, ShouldBeShown).
	return icons and icons.classificationAtlasElement and ELITE_GAP or BOX_GAP
end

local function Release(plate)
	pool:Release(plateMarks[plate])
	plateMarks[plate] = nil
end

local function UpdatePlate(unit)
	local started = ns.Perf and debugprofilestop()
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	if not plate then return end
	local want, kind, friend = Wanted(unit, "markPlates")
	local mark = plateMarks[plate]
	if want then
		if not mark then
			mark = pool:Acquire()
			MakeMark(mark)
			plateMarks[plate] = mark
		end
		-- Checked on every read, since the plate's UnitFrame may arrive after the mark.
		local gap = PlaceOnPlate(mark, plate)
		Paint(mark, kind, (NamePlateSetupOptions.levelFontHeight or LEVEL_HEIGHT) * ICON_TO_LEVEL, friend, gap, BOX_RAISE)
	elseif mark then
		Release(plate)
	end
	if ns.Perf then ns.Perf("plate read", started) end
end

local function ReleasePlate(unit)
	local plate = C_NamePlate.GetNamePlateForUnit(unit)
	if plate and plateMarks[plate] then Release(plate) end
end

local function Dead(unit)
	local dead = UnitIsDead(unit)
	return not toolkit.Readable(dead) or dead
end

-- A kill that only moves a count changes no other mark, and the dead mob's plate stays up a while.
local function ReleaseDead()
	for plate in pairs(plateMarks) do
		local unit = plate.GetUnit and plate:GetUnit()
		if unit and Dead(unit) then Release(plate) end
	end
end

-- The target mark stands left of the name bar as the plate's stands left of the health bar, sized to the name as the
-- plate's is to the level (Blizzard_UnitFrame/Mainline/TargetFrame.xml, ReputationColor and Name).
local function TargetMarkSize()
	local _, height = TargetFrame.TargetFrameContent.TargetFrameContentMain.Name:GetFont()
	return (height or LEVEL_HEIGHT) * ICON_TO_LEVEL
end

local function ShowTargetMark()
	targetMark:SetShown(targetWanted and TargetFrame:IsShown())
end

-- The target frame is a secure button, so the mark is never its child. It only points at the name bar and takes the
-- frame's scale.
local function MakeTargetMark()
	targetMark = CreateFrame("Frame", nil, UIParent)
	MakeMark(targetMark)
	-- The client raises the target frame, a LOW top-level one, past the level it reports, so the mark takes the next
	-- strata, at the bottom of it and under every window.
	targetMark:SetFrameStrata("MEDIUM")
	targetMark:SetFrameLevel(1)
	targetMark:Hide()
	targetMark:SetPoint("RIGHT", TargetFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor, "LEFT")
	-- Blizzard shows and hides the frame from its own PLAYER_TARGET_CHANGED handler, which may run after this module's
	-- (Blizzard_UnitFrame/Mainline/TargetFrame.lua, Update). A post-hook only reads (toolkit docs/game.md, B10).
	TargetFrame:HookScript("OnShow", ShowTargetMark)
	TargetFrame:HookScript("OnHide", ShowTargetMark)
end

--@debug@
local lastTarget -- the target's last answer in the log, so the same one is logged once
--@end-debug@
function ns.UpdateTarget()
	if not targetMark then return end
	local started = ns.Perf and debugprofilestop()
	targetMark:SetScale(TargetFrame:GetEffectiveScale() / UIParent:GetEffectiveScale())
	local want, kind, friend, why, source = Wanted("target", "markTarget")
	if want then Paint(targetMark, kind, TargetMarkSize(), friend, TARGET_GAP) end
	targetWanted = want
	ShowTargetMark()
	--@debug@
	if toolkit:Keeps(ns.module, "target mark") then
		local _, id = toolkit.GUID(UnitGUID("target"))
		-- The client hides the GUID in a dungeon, the place this line is kept to study.
		if not id and toolkit.Readable(UnitExists("target")) and UnitExists("target") then id = "hidden" end
		local answer = why and id and table.concat({ id, why, source or "-", kind or "-", tostring(friend == true) }, " ")
		if answer and answer ~= lastTarget then
			toolkit:Trace(ns.module, "target mark", "creature", id, "why", why, "source", source, "kind", kind, "friend", friend == true)
		end
		lastTarget = answer
	end
	--@end-debug@
	if ns.Perf then ns.Perf("target read", started) end
end

-- What the next redraw has to read. The drops change with the player's own quests and finds. The marks change with the drops,
-- a finished objective, the group, a party member's quests and the options.
local dropsChanged, marksChanged = false, false

-- Every shown plate and the target, unless nothing a mark depends on changed. A count that only moved changes none.
local function Redraw()
	if dropsChanged then
		dropsChanged = false
		local started = ns.Perf and debugprofilestop()
		marksChanged = ns.ReadDrops() or marksChanged
		if ns.Perf then ns.Perf("drops read", started) end
	end
	if not marksChanged then
		ReleaseDead()
		-- One unreadable health event hides the target's mark, so the next quest event reads the target again.
		return ns.UpdateTarget()
	end
	marksChanged = false
	wipe(answers[true])
	wipe(answers[false])
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
		-- The client's plates hold their unit as GetUnit (Blizzard_NamePlateBase.lua).
		local unit = plate.GetUnit and plate:GetUnit()
		if unit then UpdatePlate(unit) end
	end
	ns.UpdateTarget()
end

function ns.RedrawMarks()
	marksChanged = true
	Redraw()
end

function ns.RefreshMarks()
	dropsChanged = true
	ns.RedrawMarks()
end

-- A quest change fires several events in a burst, so the marks are read once, on the next frame. Every refresh an event asks
-- for comes through here.
local RunRedraw = toolkit:Coalesce(ns.module, Redraw, nil, "marks redraw")

local function RedrawLater()
	marksChanged = true
	RunRedraw()
end

-- In a group, any quest event may follow a member's progress, and only the tooltips tell what a member needs.
function ns.RefreshLater()
	dropsChanged = true
	if ns.db.markFriends ~= false and IsInGroup() then marksChanged = true end
	RunRedraw()
end

-- A target that dies stays targeted with no target change.
local function TargetHealth()
	if not (targetMark and targetMark:IsShown()) then return end
	if Dead("target") then
		targetWanted = false
		targetMark:Hide()
	end
end

-- A mob can turn hostile, or into another mob, with its plate up and no quest change. Blizzard's plates and target frame
-- read the same events (Blizzard_NamePlateUnitFrame.lua, Blizzard_NamePlateClassificationFrame.lua).
local function UnitChanged(unit)
	if unit == "target" then
		ns.UpdateTarget()
	elseif unit:find("^nameplate") then
		UpdatePlate(unit)
	end
end

-- Blizzard resizes the plates already up on these two settings (Blizzard_NamePlates.lua, optionCVars).
local function SettingChanged(name)
	if name == NamePlateConstants.SIZE_CVAR or name == NamePlateConstants.STYLE_CVAR then RedrawLater() end
end

-- The client sends this for other units too. Blizzard's quest log checks the unit itself (QuestMapFrame.lua).
local function QuestLogChanged(unit)
	if unit == "player" then
		ns.RefreshLater()
	elseif ns.db.markFriends ~= false and unit:find("^party%d") then
		RedrawLater()
	end
end

toolkit:EventFrame(ns.module, {
	CVAR_UPDATE = SettingChanged,
	UNIT_FACTION = UnitChanged,
	UNIT_CLASSIFICATION_CHANGED = UnitChanged,
	UNIT_NAME_UPDATE = UnitChanged,
	NAME_PLATE_UNIT_ADDED = UpdatePlate,
	NAME_PLATE_UNIT_REMOVED = ReleasePlate,
	PLAYER_TARGET_CHANGED = ns.UpdateTarget,
	UNIT_QUEST_LOG_CHANGED = QuestLogChanged,
	-- A party member's need and who tagged a mob change with the group. Neither is in the drops.
	GROUP_ROSTER_UPDATE = RedrawLater,
	QUEST_LOG_UPDATE = ns.RefreshLater,
	-- A reload keeps the target and fires no target change.
	PLAYER_ENTERING_WORLD = function()
		dropsChanged = true
		RedrawLater()
	end,
	-- A raid icon hides the elite icon the mark keeps clear of (Blizzard_NamePlateClassificationFrame.lua).
	RAID_TARGET_UPDATE = RedrawLater,
	UNIT_HEALTH = TargetHealth,
}, { unit = { UNIT_HEALTH = "target" } })

EventUtil.ContinueOnPlayerLogin(function()
	local started = ns.Perf and debugprofilestop()
	MakeTargetMark()
	if ns.Perf then ns.Perf("target mark setup", started) end
end)
