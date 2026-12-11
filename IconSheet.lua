-- A working-build sheet of the icons each quest need could wear, opened at login so the pick needs no typing.
-- The crosshair atlases are the cursor art Blizzard's nameplates show for a soft target (SetUnitCursorTexture).
local addonName, ns = ...

--@debug@
local toolkit = ns.toolkit

local KINDS = {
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
local COLUMN_WIDTH, ROW_HEIGHT = 250, 44
local BIG, SMALL = 32, 9

-- false when the client lacks the art, so a missing icon reads as missing and not as a blank pick.
local function Apply(texture, kind, name)
	if kind == "atlas" then
		if not C_Texture.GetAtlasInfo(name) then return false end
		texture:SetAtlas(name)
		return true
	end
	return texture:SetTexture(name) ~= false
end

local function AddRow(frame, column, row, entry)
	local code, kind, name = entry[1], entry[2], entry[3]
	local left = 16 + (column - 1) * COLUMN_WIDTH
	local top = -60 - (row - 1) * ROW_HEIGHT

	local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("TOPLEFT", left, top - 10)
	label:SetText(code)

	local big = frame:CreateTexture(nil, "ARTWORK")
	big:SetSize(BIG, BIG)
	big:SetPoint("TOPLEFT", left + 28, top)

	-- A stand-in health bar, so the plate size shows as a hint beside a bar and not alone.
	local bar = CreateFrame("StatusBar", nil, frame)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(1, 0, 0)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(1)
	bar:SetSize(70, 8)
	bar:SetPoint("TOPLEFT", left + 28 + BIG + 18, top - 12)
	local small = bar:CreateTexture(nil, "OVERLAY")
	small:SetSize(SMALL, SMALL)
	small:SetPoint("RIGHT", bar, "LEFT", -2, 0)

	local caption = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	caption:SetPoint("TOPLEFT", left + 28, top - BIG - 1)
	caption:SetWidth(COLUMN_WIDTH - 36)
	caption:SetJustifyH("LEFT")

	local found = Apply(big, kind, name) and Apply(small, kind, name)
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
end

EventUtil.ContinueOnPlayerLogin(function()
	C_Timer.After(2, ShowSheet)
end)
--@end-debug@
