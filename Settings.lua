local addonName, ns = ...
local L = ns.L

-- One table drives the chat help and the Commands rows; the kit adds the "open the options" entry and help.
ns.commands = {}

function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	-- Off stops the sharing too.
	local function Enabled()
		ns.RefreshMarks()
		ns.share:Update()
	end
	local level, shareFinds = toolkit:SourceRows(module, ns.db, { label = L["Track Drops From"],
		self = L["Tracks only the quest drops you find yourself."], friends = true, onChange = ns.RefreshMarks,
		shareTooltip = L["Sends quest drops you find to party, guild and friends who use Buzzbuckle."],
		shareNote = L["Others can tell your characters are one player."] })
	local sections = {
		{ heading = GENERAL, place = "features", rows = {
			{ kind = "checkbox", key = "enabled", label = L["Enable Buzzbuckle"], default = true, onChange = Enabled,
				tooltip = L["Display a small mark on enemies and NPCs your active quests still need."] },
			{ kind = "checkbox", key = "markPlates", label = L["Show Marks on Nameplates"], default = true, under = "enabled",
				onChange = ns.RefreshMarks, tooltip = L["Display the mark to the left of the health bar on nameplates."] },
			{ kind = "checkbox", key = "markPortrait", label = L["Show Mark on Target Portrait"], default = true, under = "enabled",
				onChange = ns.UpdateTarget, tooltip = L["Display the mark on your target's portrait."] },
			{ kind = "checkbox", key = "markFriends", label = L["Show Marks for Party Members"], default = true, under = "enabled",
				onChange = ns.RefreshMarks, tooltip = L["Display a faded mark on enemies and NPCs only your party members still need."] },
			{ kind = "checkbox", key = "chatAlerts", label = L["Show Chat Alerts"], default = true, under = "enabled",
				tooltip = L["Display a message in chat for new quest drops you or your friends find."] },
		} },
		{ heading = L["Quest Drops"], place = "sources", rows = { level, shareFinds } },
	}
	--@debug@
	table.insert(sections, ns.previewSection) -- Preview.lua
	--@end-debug@
	toolkit:BuildOptions(module, ns.db, sections)
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end
