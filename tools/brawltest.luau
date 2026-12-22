--!strict
--[[
	brawltest (Jeremy Dec 22: the charge as a clash): 40-man line charges 40-man line from 50 studs.
	  lune run tools/brawltest [seeds = 200]
	- Impact: the share of the defenders killed by the charge's impact, by the charger's Bayonet
	  tier (defender a fresh line, holding fire, tier 1).
	- Win rate of the charger (more men left when the brawl ends) against: a fresh loaded line (it
	  gives its point-blank volley), one that has just fired (reloading), one charged in the flank,
	  one on the march. And how long the brawl lasts.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 200

type Case = "fresh" | "fired" | "flank" | "march" | "impact"

local function fight(case: Case, seed: number, chargerTier: number): (boolean, number, number, number)
	local charger = { id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0, holdFire = true, tier = chargerTier }
	local target = { id = 2, side = 2, strength = 40, x = 0, z = 50, facing = math.pi, holdFire = true, tier = 1 }
	if case == "flank" then
		-- The charger comes from beside the target's end, along its line.
		charger.x, charger.z, charger.facing = 48 + 50, 52, -math.pi / 2
	end
	local s = Battle.new({ seed = seed, balance = B, regiments = { charger, target }, statTiers = StatTiers })
	local t = Battle.regiment(s, 2) :: any
	t.holdFacing = true
	if case == "fresh" then
		t.holdFire = false
		t.reload = 0
	elseif case == "fired" then
		t.reload = 15
	elseif case == "march" then
		Battle.order(s, 2, { kind = "Move", x = 300, z = 50, facing = math.pi })
	else
		t.reload = 0 -- loaded but holding fire: no volley, and not caught unready
	end
	Battle.order(s, 1, { kind = "Charge", targetId = 2 })
	local impact = 0
	local started, ended: number?
	for _ = 1, math.floor(120 / B.tickSeconds) do
		for _, e in Battle.step(s) do
			local ev = e :: any
			if ev.kind == "Death" and ev.cause == "charge" and ev.regiment == 2 then
				impact += 1
			end
		end
		local a = Battle.regiment(s, 1) :: any
		if a.brawl and not started then
			started = s.time
		end
		if started and not a.brawl and not t.brawl then
			ended = s.time
			break
		end
	end
	local a = Battle.regiment(s, 1) :: any
	local length = if started and ended then ended - started else -1
	return a.strength > t.strength, impact, length, (if started then 1 else 0)
end

print(`brawltest, {SEEDS} seeds, 40 v 40, charge from 50 studs`)
for tier = 1, 5 do
	local sum, n = 0, 0
	for seed = 1, SEEDS do
		local _, impact, _, brawled = fight("impact", seed, tier)
		if brawled == 1 then
			sum += impact
			n += 1
		end
	end
	print(string.format("impact, charger Bayonet %d: %.1f%% of the defenders", tier, sum / math.max(n, 1) / 40 * 100))
end
for _, case in { "fresh", "fired", "flank", "march" } :: { Case } do
	local wins, lengths, n, brawls, impacts = 0, 0, 0, 0, 0
	for seed = 1, SEEDS do
		local won, impact, length, brawled = fight(case, seed, 1)
		impacts += impact
		if won then
			wins += 1
		end
		brawls += brawled
		if length > 0 then
			lengths += length
			n += 1
		end
	end
	print(
		string.format(
			"%-6s charger wins %.0f%%, impact %.1f%%, brawl in %d of %d, fight %.0f s on average",
			case,
			wins / SEEDS * 100,
			impacts / SEEDS / 40 * 100,
			brawls,
			SEEDS,
			lengths / math.max(n, 1)
		)
	)
end
