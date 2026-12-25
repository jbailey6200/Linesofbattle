--!strict
--[[
	weapontest (Dec 25): the real-weapon numbers of tools/arms/weapon_stats.json (docs/weapon-stats.md) tried in
	the battle Sim, no AI, both sides standing and firing. Nothing here changes the game: each weapon is added to a
	copy of Balance.weapons and one regiment is handed it.
	  python3 tools/arms/weapon_stats.py && lune run tools/weapontest [seeds = 20] [line | 100 | 160 | 250]
	Each weapon's game numbers: effectiveRange, maxRange, reload, spread from the json; its misfires take that
	share off its hit chance (hit = 1 - misfire), the same for every weapon. The double rifle is tried as a single
	one: its second barrel is one extra shot, then it loads both (same rate over a fight). Rows:
	  Line 40 with each line musket against Line 40 with the Brown Bess, 100 studs
	  Light 20 with each light gun against Line 40 with the Brown Bess, at 100, 160 and 250 studs
	  today: the same rows with today's rifle (Balance.weapons.rifle) for comparison
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local SEEDS = tonumber(process.args[1]) or 20
local ONLY = process.args[2] -- "line", "100", "160" or "250" to run one part (parts can run side by side)
local data = serde.decode("json", fs.readFile("tools/arms/weapon_stats.json"))

local function copy(t: any): any
	local out = {}
	for k, v in t do
		out[k] = if type(v) == "table" then copy(v) else v
	end
	return out
end

local B = copy(Balance)
local guns: { [string]: any } = {}
for _, g in data.guns do
	local w = g.game
	B.weapons[g.id] = {
		effectiveRange = w.effectiveRange,
		maxRange = w.maxRange,
		reload = w.reload,
		spread = w.spread,
		hit = 1 - w.misfire,
	}
	guns[g.id] = g
end

local LINE = {
	"wpn_musket_line",
	"wpn_line_potsdam",
	"wpn_line_springfield",
	"wpn_musket_long",
	"wpn_musket_short",
	"wpn_short_pioneer",
	"wpn_short_paget",
	"wpn_short_blunderbuss",
}
local LIGHT = {
	"wpn_rifle",
	"wpn_rifle_harpers",
	"wpn_rifle_jaeger",
	"wpn_rifle_long",
	"wpn_rifle_long_double",
	"wpn_light_fowler",
	"wpn_long_jezail",
	"wpn_musket_light",
}

-- One stand-and-fire duel for 180 s. Returns men lost by each side.
local function duel(roleA: string, weaponA: string, nA: number, gap: number, seed: number): (number, number)
	local a: any = { id = 1, side = 1, role = roleA, strength = nA, x = 0, z = 0, facing = 0 }
	local b: any = { id = 2, side = 2, role = "Line", strength = 40, x = 0, z = gap, facing = math.pi }
	local s = Battle.new({ seed = seed, balance = B, statTiers = StatTiers, regiments = { a, b } :: any })
	local ra, rb = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
	ra.weapon = weaponA
	rb.weapon = "wpn_musket_line"
	while s.time < 180 and ra.strength > 0 and rb.strength > 0 do
		Battle.step(s)
	end
	return ra.startingStrength - ra.strength, rb.startingStrength - rb.strength
end

local function row(label: string, roleA: string, weaponA: string, nA: number, gap: number)
	local la, lb = 0, 0
	for seed = 1, SEEDS do
		local x, y = duel(roleA, weaponA, nA, gap, seed)
		la += x
		lb += y
	end
	print(
		string.format(
			"%-22s %4d studs | lost %5.1f of %-3d | Bess line lost %5.1f of 40",
			label,
			gap,
			la / SEEDS,
			nA,
			lb / SEEDS
		)
	)
end

print(`{SEEDS} seeds a row, 180 s of standing fire, morale off`)
if ONLY == nil or ONLY == "line" then
	print("Line 40 v Line 40 (Brown Bess)")
	for _, id in LINE do
		row(guns[id].name, "Line", id, 40, 100)
	end
end
for _, gap in { 100, 160, 250 } do
	if ONLY ~= nil and ONLY ~= tostring(gap) then
		continue
	end
	print(`Light 20 v Line 40 (Brown Bess), {gap} studs`)
	row("today's rifle", "Light", "rifle", 20, gap)
	for _, id in LIGHT do
		row(guns[id].name, "Light", id, 20, gap)
	end
end
