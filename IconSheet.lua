-- Working-build tools to pick the icon each quest need wears: a sheet of every candidate, and a preview on live plates.
-- The crosshair atlases are the cursor art Blizzard's nameplates show for a soft target (SetUnitCursorTexture).
local addonName, ns = ...

--@debug@
local toolkit = ns.toolkit

local KINDS = {
	{
		title = "Quest",
		{ "Q1", "atlas", "SmallQuestBang" },
		{ "Q2", "atlas", "QuestNormal" },
		{ "Q3", "atlas", "UI-QuestPoi-QuestBangTurnIn" },
	},
	{
		title = "Kill",
		{ "K1", "atlas", "Crosshair_Attack_32" },
		{ "K2", "atlas", "crosshair_axe_32" },
		{ "K3", "atlas", "crosshair_crosshairs_32" },
		{ "K4", "file", "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },
		{ "K5", "atlas", "Crosshair_Quest_32" },
	},
	{
		title = "Loot",
		{ "L1", "atlas", "Crosshair_lootall_32" },
		{ "L2", "atlas", "Crosshair_pickup_32" },
		{ "L3", "atlas", "bags-icon-questitem" },
		{ "L4", "atlas", "Crosshair_GrabbingHand_32" },
		{ "L5", "atlas", "Crosshair_OpenHand_32" },
	},
	{
		title = "Use",
		{ "U1", "atlas", "Crosshair_interact_32" },
		{ "U2", "atlas", "Crosshair_questinteract_32" },
		{ "U3", "atlas", "Crosshair_cast_32" },
		{ "U4", "file", "Interface\\WorldMap\\GEAR_64GREY" },
		{ "U5", "atlas", "Crosshair_holdingHand_32" },
	},
}
local COLUMN_WIDTH, ROW_HEIGHT = 300, 48
local BIG, SMALL = 32, 9
-- Each icon flattened to one color, so the noise of the full art can be judged against a plain tint.
local TINTS = { { 1, 0.82, 0 }, { 1, 1, 1 } }
local TINT_NAMES = { "full", "gold", "white" }

-- false when the client lacks the art, so a missing icon reads as missing and not as a blank pick.
local function Apply(texture, kind, name, tint)
	if kind == "atlas" then
		if not C_Texture.GetAtlasInfo(name) then return false end
		texture:SetAtlas(name)
	elseif texture:SetTexture(name) == false then
		return false
	end
	if tint then
		texture:SetDesaturated(true)
		texture:SetVertexColor(tint[1], tint[2], tint[3])
	end
	return true
end

-- A stand-in health bar, so the plate size shows as a hint beside a bar and not alone.
local function PlateSample(frame, left, top, kind, name, tint)
	local bar = CreateFrame("StatusBar", nil, frame)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(1, 0, 0)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(1)
	bar:SetSize(50, 8)
	bar:SetPoint("TOPLEFT", left, top)
	local small = bar:CreateTexture(nil, "OVERLAY")
	small:SetSize(SMALL, SMALL)
	small:SetPoint("RIGHT", bar, "LEFT", -2, 0)
	return Apply(small, kind, name, tint)
end

local function AddRow(frame, column, row, entry)
	local code, kind, name = entry[1], entry[2], entry[3]
	local left = 16 + (column - 1) * COLUMN_WIDTH
	local top = -60 - (row - 1) * ROW_HEIGHT

	local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("TOPLEFT", left, top - 10)
	label:SetText(code)

	local found = true
	for index, tint in ipairs({ false, TINTS[1] }) do
		local big = frame:CreateTexture(nil, "ARTWORK")
		big:SetSize(BIG, BIG)
		big:SetPoint("TOPLEFT", left + 28 + (index - 1) * (BIG + 4), top)
		found = Apply(big, kind, name, tint or nil) and found
	end
	for index, tint in ipairs(TINTS) do
		found = PlateSample(frame, left + 28 + 2 * (BIG + 4) + 14, top - 4 - (index - 1) * 16, kind, name, tint) and found
	end

	local caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	caption:SetPoint("TOPLEFT", left + 28, top - BIG - 1)
	caption:SetWidth(COLUMN_WIDTH - 36)
	caption:SetJustifyH("LEFT")
	caption:SetText(found and name or ("|cffff2020missing|r " .. name))
	-- question icon sheet: which candidate icons does this client carry?
	toolkit:Trace(ns.module, "icon sheet", "code", code, "kind", kind, "name", name, "found", (found))
end

local function ShowSheet()
	local frame = CreateFrame("Frame", addonName .. "IconSheet", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(16 + #KINDS * COLUMN_WIDTH, 80 + 5 * ROW_HEIGHT)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	table.insert(UISpecialFrames, frame:GetName())
	local title = frame.TitleText or frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -5)
	title:SetText(addonName)
	for column, kind in ipairs(KINDS) do
		local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		heading:SetPoint("TOPLEFT", 16 + (column - 1) * COLUMN_WIDTH, -34)
		heading:SetText(kind.title)
		for row, entry in ipairs(kind) do
			AddRow(frame, column, row, entry)
		end
	end
	frame:Show()
	return frame
end

local sheet
local function ToggleSheet()
	if sheet then return sheet:SetShown(not sheet:IsShown()) end
	sheet = ShowSheet()
end

-- Every candidate in sheet order, so the plate preview steps through what the sheet shows.
local ICONS = {}
for _, kind in ipairs(KINDS) do
	for _, entry in ipairs(kind) do table.insert(ICONS, entry) end
end

-- ns.db.preview holds the step across reloads, so a pick survives walking to new mobs. Icon 0 is off.
local function SetPreview()
	local step = ns.db.preview
	local entry = step and ICONS[step.icon]
	if not entry then
		ns.preview = nil
	else
		local tint = TINTS[step.tint - 1]
		ns.preview = { Apply = function(icon)
			icon:SetDesaturated(false)
			icon:SetVertexColor(1, 1, 1)
			Apply(icon, entry[2], entry[3], tint)
		end }
	end
	ns.RefreshMarks()
	toolkit:Debug(("icon preview code=%s name=%s tint=%s"):format(entry and entry[1] or "off", entry and entry[3] or "-",
		TINT_NAMES[step and step.tint or 1]))
end

local function NextIcon()
	local step = ns.db.preview or { icon = 0, tint = 1 }
	step.icon = (step.icon + 1) % (#ICONS + 1)
	ns.db.preview = step
	SetPreview()
end

local function NextTint()
	local step = ns.db.preview or { icon = 1, tint = 0 }
	step.tint = step.tint % #TINT_NAMES + 1
	ns.db.preview = step
	SetPreview()
end

table.insert(ns.commands, { action = "icon", label = "Next Plate Icon", button = "Next", troubleshooting = true,
	description = "Show the next candidate icon on every plate, then off", run = NextIcon })
table.insert(ns.commands, { action = "tint", label = "Next Icon Tint", button = "Next", troubleshooting = true,
	description = "Show the plate icon in full color, gold or white", run = NextTint })
table.insert(ns.commands, { action = "icons", label = "Icon Sheet", button = "Show", troubleshooting = true,
	description = "Show or hide every candidate icon side by side", run = ToggleSheet })

EventUtil.ContinueOnPlayerLogin(function()
	if ns.db and ns.db.preview and ns.db.preview.icon > 0 then SetPreview() end
end)
--@end-debug@
