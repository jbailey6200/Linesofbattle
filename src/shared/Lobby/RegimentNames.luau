--!strict
--[[
	RegimentNames: what a regiment that isn't named after its player is called, on its plate, its button and in
	the player list: "16th Line", or the name a campaign battle gives it (Config/Campaigns: "Hale's Regiment").
	Also whose it is to me, for the colour of its plate (UI/SideColors.plate). Pure: tests/RegimentNames.spec.luau.
]]

local Campaigns = require("../Config/Campaigns")
local Ordinal = require("../Sim/Ordinal")

local RegimentNames = {}

export type Whose = "own" | "friend" | "foe" | "none"

-- battle: Workspace CampaignBattle ("campaign/battle"), or nil in an ordinary one.
function RegimentNames.plain(id: number, role: string?, battle: any, strings: any): string
	local named = Campaigns.regimentName(battle, id)
	if named then
		return named
	end
	local words = strings.Labels.Ai
	return strings.format(words[role or "Line"] or words.Line, { n = Ordinal.of(id) })
end

-- mine: the regiments I command. mySide: nil while I only watch, when nobody is friend or foe.
function RegimentNames.whose(id: number, side: number, mine: { number }, mySide: number?): Whose
	if table.find(mine, id) then
		return "own"
	elseif mySide == nil then
		return "none"
	end
	return if side == mySide then "friend" else "foe"
end

return RegimentNames
