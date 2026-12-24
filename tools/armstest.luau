--!strict
--[[
	armstest (Dec 23, the Arms tab): how often a regiment with one weapon beats the same regiment with
	another, everything else new. Line infantry unless the last word is Light or Cavalry.
	  lune run tools/armstest <seeds> <studs apart> <a> <b> [Line|Light|Cavalry]
	A weapon is range:reload:spread:bayonet (effective range in studs, seconds, times the ball's spread,
	times hand to hand); max range is 50 more (40 for a rifle's own), as Balance has it.
	Studs apart "melee": both charge from 60.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Catalog = require("../src/shared/Config/Catalog")
local StatTiers = require("../src/shared/Config/StatTiers")

local function copy(t: any): any
	local out = {}
	for k, v in t do
		out[k] = if type(v) == "table" then copy(v) else v
	end
	return out
end

local args = process.args
local seeds = tonumber(args[1]) or 20
local melee = args[2] == "melee"
local gap = if melee then 60 else tonumber(args[2]) or 80
local role = args[5] or "Line"
local B = copy(Balance)
local bayonet = {}
for i, key in { "gunA", "gunB" } do
	local v = string.split(args[2 + i], ":")
	local range = tonumber(v[1]) or 150
	B.weapons[key] = {
		effectiveRange = range,
		maxRange = range + (if role == "Light" then 40 else 50),
		reload = tonumber(v[2]) or 20,
		spread = tonumber(v[3]) or 1,
	}
	bayonet[i] = tonumber(v[4]) or 1
end

local function fight(seed: number, swap: boolean): number
	local first, second = if swap then 2 else 1, if swap then 1 else 2
	local men = Catalog.UNITS[role].men
	local function spec(id: number, weapon: string, far: boolean): any
		return {
			id = id,
			side = id,
			role = role,
			weapon = weapon,
			strength = men,
			x = 0,
			z = if far then gap else 0,
			facing = if far then math.pi else 0,
		}
	end
	local s = Battle.new({
		seed = seed,
		balance = B,
		statTiers = StatTiers,
		regiments = (
				if swap -- (whoever is listed first acts first in a tick: take turns)
					then { spec(second, "gunB", false), spec(first, "gunA", true) }
					else { spec(first, "gunA", false), spec(second, "gunB", true) }
			) :: any,
	})
	for i, id in { first, second } do
		local r = Battle.regiment(s, id) :: any
		local t = table.clone(r.stats)
		t.bayonet *= bayonet[i]
		r.stats = t
	end
	if melee then
		Battle.order(s, first, { kind = "Charge", targetId = second } :: any)
		Battle.order(s, second, { kind = "Charge", targetId = first } :: any)
	end
	local a, b = Battle.regiment(s, first) :: any, Battle.regiment(s, second) :: any
	for _ = 1, math.floor(400 / B.tickSeconds) do
		Battle.step(s)
		if a.strength <= 0 or b.strength <= 0 then
			break
		end
	end
	return if a.strength > b.strength then 1 elseif a.strength < b.strength then 0 else 0.5
end

local wins = 0
for seed = 1, seeds do
	wins += fight(seed, false) + fight(seed + 100000, true)
end
print(string.format("%s: %5.1f%%", table.concat(args, " ", 2), wins / (seeds * 2) * 100))
