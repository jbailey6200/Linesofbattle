--!strict
--[[
	Disorder (bible 7B.9): a short state from charge contact, being hit by cavalry, a cavalry bounce,
	pursuit's end, forming or leaving Square, and passing through friends. While disordered:
	defense ×0.7 (hits taken ÷ 0.7), fire ×0.7, morale losses ×1.2.
	Timers are set by whoever causes it; the longer of two timers wins.
]]

local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance

local Disorder = {}

function Disorder.set(r: Regiment, now: number, seconds: number)
	seconds *= r.stats.discipline -- disciplined regiments recover faster (Config/StatTiers)
	r.disorderedUntil = math.max(r.disorderedUntil, now + seconds)
end

function Disorder.active(r: Regiment, now: number): boolean
	return now < r.disorderedUntil
end

-- Multiplier on hits this regiment takes.
function Disorder.taken(r: Regiment, now: number, balance: Balance): number
	return if Disorder.active(r, now) then 1 / balance.disorder.defense else 1
end

-- Multiplier on this regiment's own fire.
function Disorder.fire(r: Regiment, now: number, balance: Balance): number
	return if Disorder.active(r, now) then balance.disorder.fire else 1
end

-- Multiplier on morale this regiment loses.
function Disorder.morale(r: Regiment, now: number, balance: Balance): number
	return if Disorder.active(r, now) then balance.disorder.morale else 1
end

return Disorder
