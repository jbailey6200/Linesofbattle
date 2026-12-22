--!strict
--[[
	volleytest: what one volley does, by range: men who fired, men hit, the share of balls that hit,
	and how long a duel lasts.  lune run tools/volleytest [seeds = 200] [men = 25]
]]
local process = require("@lune/process")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 200
local MEN = tonumber(process.args[2]) or 25

local function pair(seed: number, range: number, tier: number): any
	return Battle.new({
		seed = seed,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = MEN, x = 0, z = 0, facing = 0, tier = tier },
			{ id = 2, side = 2, strength = MEN, x = 0, z = range, facing = math.pi, tier = tier },
		},
	} :: any)
end

print(`volleytest: {MEN} v {MEN} lines, {SEEDS} seeds`)
for _, tier in { 1, 5 } do
	for _, range in { 30, 50, 80, 100, 120 } do
		local hits, shots = 0, 0
		for seed = 1, SEEDS do
			local s = pair(seed, range, tier)
			local r = Combat.volley(s.regiments[1], s.regiments[2], s.rng, B)
			hits += r.hits
			shots += r.shooters
		end
		local pct = if shots > 0 then 100 * hits / shots else 0
		print(
			string.format(
				"tier %d, %3d studs: %.1f fire, %.2f hit a volley (%.0f%% of balls)",
				tier,
				range,
				shots / SEEDS,
				hits / SEEDS,
				pct
			)
		)
	end
end
-- A standing duel at 80 studs: when is one side down to half, and gone?
local half, gone = 0, 0
local D = math.max(1, math.floor(SEEDS / 5))
for seed = 1, D do
	local s = pair(seed, 80, 1)
	local h: number? = nil
	for i = 1, 6000 do
		Battle.step(s)
		local low = math.min(s.regiments[1].strength, s.regiments[2].strength)
		if h == nil and low <= MEN / 2 then
			h = i * B.tickSeconds
		end
		if low <= 0 or i == 6000 then
			half += h or 600
			gone += i * B.tickSeconds
			break
		end
	end
end
print(string.format("duel at 80 studs: one side at half after %.0f s, gone after %.0f s", half / D, gone / D))
