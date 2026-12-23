local addonName, ns = ...
local L = ns.L

-- One table drives the chat help and the Commands rows. The kit adds the "open the options" entry and help.
ns.commands = {}

function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	local sections = {
		{ place = "lead", rows = {
			{ kind = "checkbox", key = "enabled", label = L["Enable Buzzbuckle"], default = true, onChange = ns.RefreshMarks,
				tooltip = L["Display marks on enemies and NPCs your quests still need. Disabling this also stops learning quest drops."] },
			{ kind = "checkbox", key = "markPlates", label = L["Show Marks on Nameplates"], default = true, under = "enabled",
				onChange = ns.RedrawMarks, tooltip = L["Display the mark to the left of the health bar on nameplates."] },
			{ kind = "checkbox", key = "markTarget", label = L["Show Mark on Target Frame"], default = true, under = "enabled",
				onChange = ns.UpdateTarget, tooltip = L["Display the mark beside your target's name."] },
			{ kind = "checkbox", key = "markFriends", label = L["Show Marks for Party Members"], default = true, under = "enabled",
				onChange = ns.RedrawMarks, tooltip = L["Display a faded mark on enemies and NPCs only your party members still need."] },
			{ kind = "checkbox", key = "chatAlerts", label = L["Show Chat Alerts"], default = true, under = "enabled",
				tooltip = L["Display a message in chat when you find a new quest drop."] },
		} },
	}
	if ns.testIconSection then table.insert(sections, ns.testIconSection) end -- Troubleshooting.lua
	toolkit:BuildOptions(module, ns.options, sections)
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end

ns.InitSettings = ns.toolkit:Timed(ns.module, "settings", ns.InitSettings)
