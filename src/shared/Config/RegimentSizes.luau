--!strict
--[[
	RegimentSizes (Jeremy Dec 21): infantry regiments come in four sizes, one setting for the whole
	battle and the same for both sides. The hill scene starts on Medium; a player alone picks one on
	the Deploy screen and the server checks it here. Cavalry (30) and gun crews (5) keep theirs.
]]

local RegimentSizes = {}

RegimentSizes.SIZES = table.freeze({ 25, 40, 60, 80 })
RegimentSizes.NAMES = table.freeze({ [25] = "Small", [40] = "Medium", [60] = "Large", [80] = "Extra large" })
RegimentSizes.DEFAULT = 40

function RegimentSizes.valid(n: any): boolean
	if type(n) ~= "number" then
		return false
	end
	for _, s in RegimentSizes.SIZES do
		if s == n then
			return true
		end
	end
	return false
end

return table.freeze(RegimentSizes)
