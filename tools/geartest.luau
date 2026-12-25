--!strict
--[[
	geartest (Dec 25): what weapon tiers and stars are worth, line 40 against line 40 with the line musket.
	  lune run tools/geartest [case = all] [battles = 100] [accuracy misfire power (a Masterwork to try)]
	Cases, each A against B by weapon tier (1 Cracked .. 4 Masterwork) and stars in every skill (0..4):
	fire: standing at 100 studs for 180 s. charge: A charges from 50 studs, both holding their fire, and a win
	is the fight hand to hand. Cases of a name run side by side (their sides swap every other battle in `fire`).
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local ONLY = process.args[1] or "all"
local SEEDS = tonumber(process.args[2]) or 100

local B = table.clone(Balance :: any)
if process.args[3] then
	B.tiers = table.clone(B.tiers)
	B.tiers[4] = {
		accuracy = tonumber(process.args[3]),
		misfire = tonumber(process.args[4]),
		power = tonumber(process.args[5]),
		blade = B.tiers[4].blade,
	}
end

type Gear = { tier: number, stars: number }
type Case = { name: string, a: Gear, b: Gear, charge: boolean? }

local function g(tier: number, stars: number): Gear
	return { tier = tier, stars = stars }
end

local CASES: { Case } = {
	{ name = "mirror", a = g(2, 0), b = g(2, 0) },
	{ name = "standard_cracked", a = g(2, 0), b = g(1, 0) },
	{ name = "fine_standard", a = g(3, 0), b = g(2, 0) },
	{ name = "master_fine", a = g(4, 0), b = g(3, 0) },
	{ name = "master_standard", a = g(4, 0), b = g(2, 0) },
	{ name = "master_cracked", a = g(4, 0), b = g(1, 0) },
	{ name = "stars_none", a = g(2, 4), b = g(2, 0) },
	{ name = "rawmaster_vs_elitecracked", a = g(4, 0), b = g(1, 4) },
	{ name = "rawmaster_vs_elitestandard", a = g(4, 0), b = g(2, 4) },
	{ name = "charge_mirror", a = g(2, 0), b = g(2, 0), charge = true },
	{ name = "charge_master_standard", a = g(4, 0), b = g(2, 0), charge = true },
	{ name = "charge_standard_master", a = g(2, 0), b = g(4, 0), charge = true },
	{ name = "charge_stars_none", a = g(2, 4), b = g(2, 0), charge = true },
	{ name = "charge_none_stars", a = g(2, 0), b = g(2, 4), charge = true },
}

local function spec(id: number, gear: Gear, x: number, z: number, facing: number): any
	return {
		id = id,
		side = id,
		strength = 40,
		x = x,
		z = z,
		facing = facing,
		tier = gear.stars + 1,
		arms = { musket = "wpn_musket_line", blade = "side_bayonet" },
		armTiers = { musket = gear.tier, blade = gear.tier },
	}
end

-- Men left on each side.
local function fight(c: Case, seed: number): (number, number)
	local swap = not c.charge and seed % 2 == 0
	local one, two = if swap then c.b else c.a, if swap then c.a else c.b
	local gap = if c.charge then 50 else 100
	local s = Battle.new({
		seed = seed,
		balance = B,
		statTiers = StatTiers,
		regiments = { spec(1, one, 0, 0, 0), spec(2, two, 0, gap, math.pi) },
	} :: any)
	local ra, rb = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
	if c.charge then
		ra.holdFire, rb.holdFire = true, true
		Battle.order(s, 1, { kind = "Charge", targetId = 2 })
	end
	local fought = false
	while s.time < 180 and ra.strength > 0 and rb.strength > 0 do
		Battle.step(s)
		fought = fought or ra.brawl ~= nil
		if c.charge and fought and ra.brawl == nil and rb.brawl == nil then
			break
		end
	end
	if swap then
		return rb.strength, ra.strength
	end
	return ra.strength, rb.strength
end

for _, c in CASES do
	if ONLY == "all" or ONLY == c.name then
		local wins, leftA, leftB = 0, 0, 0
		for seed = 1, SEEDS do
			local a, b = fight(c, seed)
			wins += if a > b then 1 elseif a == b then 0.5 else 0
			leftA += a
			leftB += b
		end
		print(
			string.format(
				"%-28s A wins %3.0f%%  left %4.1f v %4.1f  (%d battles)",
				c.name,
				wins / SEEDS * 100,
				leftA / SEEDS,
				leftB / SEEDS,
				SEEDS
			)
		)
	end
end
