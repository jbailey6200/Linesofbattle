--!strict
--[[
	horsetest (Jeremy Dec 22: the charge on horseback): 30 horse charge from 90 studs.
	  lune run tools/horsetest [seeds = 200] [case]
	"wedge" is "fresh" with the horse in a wedge.
	Against 40 foot: fresh (loaded, steady, facing), fired (reloading), flank, march, square; and
	horse against horse. For each: how often the horse wins (enemy wiped out, or more men left
	after 90 s), the enemy killed by the impact (both men each horseman rides at), what each side has
	left, and how long the fight lasts. Then the impact by the horse's Bayonet (Charge) tier.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 200
local ONLY = process.args[2]

type Result = { won: boolean, impact: number, left: number, enemyLeft: number, length: number }

local function fight(case: string, seed: number, tier: number): Result
	local horse: any = { id = 1, side = 1, role = "Cavalry", strength = 30, x = 0, z = 0, facing = 0, tier = tier }
	local target: any = { id = 2, side = 2, strength = 40, x = 0, z = 90, facing = math.pi, holdFire = true, tier = 1 }
	if case == "wedge" then
		horse.formation = "Wedge"
	elseif case == "flank" then
		horse.x, horse.z, horse.facing = 48 + 90, 92, -math.pi / 2
	elseif case == "square" then
		target.formation = "Square"
		target.holdFire = false
	elseif case == "horse" then
		target.role, target.strength = "Cavalry", 30
	end
	local s = Battle.new({ seed = seed, balance = B, regiments = { horse, target }, statTiers = StatTiers })
	local a, t = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
	t.holdFacing = true
	if case == "fresh" or case == "wedge" then
		t.holdFire = false
		t.reload = 0
	elseif case == "fired" then
		t.reload = 15
	elseif case == "march" then
		Battle.order(s, 2, { kind = "Move", x = 300, z = 90, facing = math.pi })
	elseif case == "impact" then
		t.reload = 0
	end
	Battle.order(s, 1, { kind = "Charge", targetId = 2 })
	local impact = 0
	local started, ended: number?
	for _ = 1, math.floor(90 / B.tickSeconds) do
		for _, e in Battle.step(s) do
			local ev = e :: any
			if ev.kind == "Death" and ev.cause == "charge" and ev.regiment == 2 then
				impact += 1
			end
		end
		if a.brawl and not started then
			started = s.time
		end
		if started and not a.brawl then
			ended = s.time
			break
		end
		if case == "impact" and started and s.time > started + 4 then
			break
		end
	end
	local length = if started then (ended or s.time) - started else -1
	return {
		won = a.strength / 30 > t.strength / target.strength,
		impact = impact / target.strength,
		left = a.strength,
		enemyLeft = t.strength,
		length = length,
	}
end

print(`horsetest, {SEEDS} seeds, 30 horse from 90 studs`)
for _, case in { "fresh", "wedge", "fired", "flank", "march", "square", "horse" } do
	if ONLY == nil or ONLY == case then
		local wins, impact, left, enemy, length, n = 0, 0, 0, 0, 0, 0
		for seed = 1, SEEDS do
			local r = fight(case, seed, 1)
			wins += if r.won then 1 else 0
			impact += r.impact
			left += r.left
			enemy += r.enemyLeft
			if r.length >= 0 then
				length += r.length
				n += 1
			end
		end
		print(
			string.format(
				"%-6s horse wins %3.0f%%, impact %4.1f%%, horse left %4.1f, enemy left %4.1f, fight %.0f s (%d of %d)",
				case,
				wins / SEEDS * 100,
				impact / SEEDS * 100,
				left / SEEDS,
				enemy / SEEDS,
				length / math.max(n, 1),
				n,
				SEEDS
			)
		)
	end
end
if ONLY == nil or ONLY == "impact" then
	for tier = 1, 5 do
		local sum = 0
		for seed = 1, SEEDS do
			sum += fight("impact", seed, tier).impact
		end
		print(string.format("impact, horse tier %d: %.1f%% of a steady line", tier, sum / SEEDS * 100))
	end
end
