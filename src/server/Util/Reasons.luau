--!strict
--[[
	Reasons (bible 11.1): why gold moved. Every EconomyService grant or spend names one.
]]

local CODES: { [string]: boolean } = {
	battle_pay = true, -- the end of a battle (ProgressionService.matchEnded)
	campaign_pay = true, -- the end of a campaign battle (ProgressionService.campaignEnded)
	first_win = true, -- the first win of the UTC day
	starter = true, -- a new profile's first gold (Lobby/Profile.fresh)
	login_reward = true, -- the 7-day calendar
	shop_buy = true, -- bought with gold
	pack_open = true, -- a weapon or colour pack (ArmouryService)
	pack_repeat = true, -- gold back for a colour or flag piece he had
	weapon_sell = true, -- a weapon sold to the quartermaster
	weapon_buy = true, -- a weapon bought one by one (players who can't be offered packs)
	robux_pack = true, -- a Robux gold pack (PurchaseService)
	robux_repeat = true, -- Robux paid for something already owned: its gold price
	test_tools = true, -- the test panel's +10,000 (Studio or TEST_TOOLS only)
}

local Reasons = {}

Reasons.CODES = table.freeze(CODES)

function Reasons.valid(code: any): boolean
	return type(code) == "string" and CODES[code] == true
end

return table.freeze(Reasons)
