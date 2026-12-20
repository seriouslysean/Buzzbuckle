local addonName, ns = ...
local L = ns.L

-- One table drives the chat help and the Commands rows. The kit adds the "open the options" entry and help.
ns.commands = {}

function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	-- Off stops the sharing too.
	local function EnabledChanged()
		ns.RefreshMarks()
		ns.share:Update()
	end
	local level = toolkit:SourceRows(module, ns.db, { label = L["Track Drops From"],
		self = L["Tracks only the quest drops you find yourself."], friends = true, onChange = ns.RefreshMarks,
		shareTooltip = L["Party, guild and friends with Buzzbuckle get your finds and can tell your characters are linked."] })
	local sections = {
		{ place = "lead", rows = {
			{ kind = "checkbox", key = "enabled", label = L["Enable Buzzbuckle"], default = true, onChange = EnabledChanged,
				tooltip = L["Turns Buzzbuckle on or off. Off also stops learning and sharing quest drops."] },
			{ kind = "checkbox", key = "markPlates", label = L["Show Marks on Nameplates"], default = true, under = "enabled",
				onChange = ns.RedrawMarks, tooltip = L["Display the mark to the left of the health bar on nameplates."] },
			{ kind = "checkbox", key = "markTarget", label = L["Show Mark on Target Frame"], default = true, under = "enabled",
				onChange = ns.UpdateTarget, tooltip = L["Display the mark beside your target's name."] },
			{ kind = "checkbox", key = "markFriends", label = L["Show Marks for Party Members"], default = true, under = "enabled",
				onChange = ns.RedrawMarks, tooltip = L["Display a faded mark on enemies and NPCs only your party members still need."] },
			{ kind = "checkbox", key = "chatAlerts", label = L["Show Chat Alerts"], default = true, under = "enabled",
				tooltip = L["Display a message in chat for new quest drops you or your friends find."] },
		} },
		{ heading = L["Quest Drop Sources"], place = "sources", rows = { level } },
	}
	--@debug@
	if ns.testIconSection then table.insert(sections, ns.testIconSection) end -- Troubleshooting.lua
	--@end-debug@
	toolkit:BuildOptions(module, ns.db, sections)
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end
