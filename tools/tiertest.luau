--!strict
--[[
	tiertest (Jeremy Dec 22): how much experience tiers decide a standing firefight.
	  lune run tools/tiertest [seeds = 200] [only = all]
	Two 40-man lines 80 studs apart on open flat ground, both standing and firing; the first to
	break (Broken or Spent) loses; after 5 minutes the side with more men left wins (a tie is half).
	Each matchup runs every seed twice with the sides swapped. Prints the win rate of the first
	regiment for: tier N (all stats) v tier 1, one stat at 5 v all 1, and the tactics checks.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 200
local ONLY = process.args[2]
local MAX_TICKS = math.floor(300 / B.tickSeconds)

type Side = { tier: number?, tiers: { [string]: number }?, x: number?, z: number?, facing: number?, extra: { any }? }

local function fight(a: Side, b: Side, seed: number, swap: boolean, setup: ((any) -> ())?): number
	local function spec(id: number, side: number, s: Side, z: number, facing: number): any
		return {
			id = id,
			side = side,
			strength = 40,
			x = s.x or 0,
			z = s.z or z,
			facing = s.facing or facing,
			tier = s.tier,
			tiers = s.tiers,
		}
	end
	local first, second = if swap then 2 else 1, if swap then 1 else 2
	local regiments = {
		spec(first, first, a, if swap then 80 else 0, if swap then math.pi else 0),
		spec(second, second, b, if swap then 0 else 80, if swap then 0 else math.pi),
	}
	for _, e in a.extra or {} do
		table.insert(regiments, e)
	end
	local s = Battle.new({ seed = seed, balance = B, regiments = regiments, statTiers = StatTiers })
	if setup then
		setup(s)
	end
	local function out(id: number): boolean
		for _, r in s.regiments do
			if r.id == id then
				return r.moraleState == "Broken" or r.moraleState == "Spent" or r.strength <= 0
			end
		end
		return true
	end
	local function men(side: number): number
		local n = 0
		for _, r in s.regiments do
			if r.side == side then
				n += r.strength
			end
		end
		return n
	end
	for _ = 1, MAX_TICKS do
		Battle.step(s)
		local aOut, bOut = out(first), out(second)
		if aOut or bOut then
			return if aOut and bOut then 0.5 elseif bOut then 1 else 0
		end
	end
	local ma, mb = men(first), men(second)
	return if ma > mb then 1 elseif ma < mb then 0 else 0.5
end

local function rate(a: Side, b: Side, setup: ((any) -> ())?): number
	local wins = 0
	for seed = 1, SEEDS do
		wins += fight(a, b, seed, false, setup)
		wins += fight(a, b, seed + 100000, true, setup)
	end
	return wins / (SEEDS * 2)
end

local function show(name: string, r: number)
	if ONLY == nil or string.find(name, ONLY, 1, true) then
		print(string.format("%-46s %5.1f%%", name, r * 100))
	end
end

print(`tiertest: 40 v 40 at 80 studs, {SEEDS} seeds x2 (sides swapped); win rate of the first named`)
show("tier 1 v tier 1", rate({ tier = 1 }, { tier = 1 }))
for t = 2, 5 do
	show(`tier {t} v tier 1`, rate({ tier = t }, { tier = 1 }))
end
for _, stat in { "Aim", "Reload", "Discipline", "Stamina", "Bayonet" } do
	if ONLY == "tier" then
		break
	end
	show(`only {stat} 5 v tier 1`, rate({ tier = 1, tiers = { [stat] = 5 } }, { tier = 1 }))
end
