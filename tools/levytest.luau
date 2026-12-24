--!strict
--[[
	levytest (Jeremy Dec 23: a big regiment is "a bunch of levies"): two lines 80 studs apart, standing and
	firing, or fought hand to hand; how often the first wins with these multipliers on its men.
	  lune run tools/levytest <seeds> <men a> <aim> <reload> <bayonet> <men b> <aim> <reload> <bayonet> [melee|fire] [Light|Cavalry]
	Or by the real stars (Config/StatTiers, Config/Experience): "s" then Size and the five others' stars:
	  lune run tools/levytest <seeds> s <size a> <skills a> <size b> <skills b> [melee|fire] [Light|Cavalry]
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Experience = require("../src/shared/Lobby/Experience")
local StatTiers = require("../src/shared/Config/StatTiers")
local Stats = require("../src/shared/Sim/Stats")

local B = Balance :: any
local n: { number } = {}
for i = 1, 9 do
	n[i] = tonumber(process.args[i]) or 1
end
local stars = process.args[2] == "s"
local melee = process.args[if stars then 7 else 10] == "melee"
local role = process.args[if stars then 8 else 11]
if stars then
	local a, b = { n[3], n[4] }, { n[5], n[6] }
	for k, side in { [2] = a, [6] = b } do
		local f = Stats.freeze(StatTiers, role, side[2], { Size = side[1] })
		n[k], n[k + 1], n[k + 2], n[k + 3] = Experience.men(role or "Line", side[1]), f.aim, f.reload, f.bayonet
	end
end

local function fight(seed: number, swap: boolean): number
	local first, second = if swap then 2 else 1, if swap then 1 else 2
	local gap = if melee then (if role == "Cavalry" then 90 else 40) else 80
	local s = Battle.new({
		seed = seed,
		balance = B,
		statTiers = StatTiers,
		regiments = {
			{
				id = first,
				side = first,
				role = role,
				strength = n[2],
				x = 0,
				z = if swap then gap else 0,
				facing = if swap then math.pi else 0,
			},
			{
				id = second,
				side = second,
				role = role,
				strength = n[6],
				x = 0,
				z = if swap then 0 else gap,
				facing = if swap then 0 else math.pi,
			},
		} :: any,
	})
	local function of(id: number): any
		return Battle.regiment(s, id)
	end
	for id, k in { [first] = 3, [second] = 7 } do
		local t = table.clone(of(id).stats)
		t.aim, t.reload, t.bayonet = n[k], n[k + 1], n[k + 2]
		of(id).stats = t
	end
	if melee then
		Battle.order(s, first, { kind = "Charge", targetId = second } :: any)
		Battle.order(s, second, { kind = "Charge", targetId = first } :: any)
	end
	for _ = 1, math.floor(900 / B.tickSeconds) do
		Battle.step(s)
		local a, b = of(first).strength, of(second).strength
		if a <= 0 or b <= 0 then
			break
		end
	end
	-- Out of time: the one with the larger share of its men left.
	local a, b = of(first).strength / n[2], of(second).strength / n[6]
	return if a > b then 1 elseif a < b then 0 else 0.5
end

local wins = 0
for seed = 1, n[1] do
	wins += fight(seed, false) + fight(seed + 100000, true)
end
print(string.format("%s: %5.1f%%", table.concat(process.args, " ", 2), wins / (n[1] * 2) * 100))
