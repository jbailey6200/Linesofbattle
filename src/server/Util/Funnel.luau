--!strict
--[[
	Funnel: the pure half of TelemetryService. Which step of a funnel to log next, and what kind of
	thing each gold reason is.
	A step is logged once, and only straight after the one before it. So the drop between two steps is
	real: a player whose men fire by themselves before he has ever given an order stays at "marched out"
	until he gives one, and the next volley after that counts.
]]

local Funnel = {}

Funnel.ONBOARDING = table.freeze({
	"Joined",
	"Camp ready",
	"Marched out",
	"First order",
	"First volley",
	"Battle finished",
	"Second battle",
})
Funnel.SHOP = table.freeze({ "Opened a panel", "Pressed buy", "Bought" })

-- The step's number if it is the next one after `done`, else nil.
function Funnel.next(steps: { string }, done: number, name: string): number?
	return if steps[done + 1] == name then done + 1 else nil
end

-- A gold reason (Util/Reasons) as an AnalyticsEconomyTransactionType name.
local KINDS: { [string]: string } = {
	battle_pay = "Gameplay",
	campaign_pay = "Gameplay",
	first_win = "TimedReward",
	login_reward = "TimedReward",
	starter = "Onboarding",
	shop_buy = "Shop",
	pack_open = "Shop",
	pack_repeat = "Shop",
	weapon_buy = "Shop",
	weapon_sell = "Gameplay",
	robux_pack = "IAP",
	robux_repeat = "IAP",
}
function Funnel.kind(reason: string): string?
	return KINDS[reason] -- (nil: the test tools' gold isn't counted)
end

return table.freeze(Funnel)
