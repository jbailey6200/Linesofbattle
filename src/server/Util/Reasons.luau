--!strict
--[[
	Reasons (bible 11.1): why gold moved. Every EconomyService grant or spend names one.
]]

local CODES: { [string]: boolean } = {
	battle_pay = true, -- the end of a battle (ProgressionService.matchEnded)
	login_reward = true, -- the 7-day calendar
	shop_buy = true, -- bought with gold
	robux_pack = true, -- a Robux gold pack (PurchaseService)
	test_tools = true, -- the test panel's +10,000 (Studio or TEST_TOOLS only)
}

local Reasons = {}

Reasons.CODES = table.freeze(CODES)

function Reasons.valid(code: any): boolean
	return type(code) == "string" and CODES[code] == true
end

return table.freeze(Reasons)
