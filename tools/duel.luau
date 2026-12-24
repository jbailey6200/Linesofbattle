--!strict
--[[
	duel (Dec 23, Jeremy: "Let's clear our AI decisions and just build and test the unit types"): the
	matchup table. One regiment against another on open ground, no AI at all, scripted orders only,
	so the unit numbers can be judged directly.
	  lune run tools/duel [seeds = 20] [only: a filter on the row's name, e.g. horse]
	  DUEL_TUNE="charge.impactLoose=2,morale.enabled=true" tries Balance numbers without editing it.
	Morale is off in the game (Balance.morale.enabled), so by default nobody breaks: a side wins by
	wiping the other out (or, with morale on, breaking it), else "on losses" at the time limit, by
	the smaller share of its men lost (within 5 points of each other: even).

	Scenes (side 1 = the attacker, side 2 = the defender):
	  fire 180 / 160 / 100: both stand and fire at that gap (horse doesn't fire)
	  charge front: the attacker charges from 100 studs ahead of the defender (the defender fires)
	  charge flank: from 100 studs off the defender's left flank, the defender facing ahead
	  horse on square: horse charges foot standing in square
	The expected shape (the designer's): horse beats light and any flank; square beats horse; line
	beats light up close; light beats line at long range only if left alone.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local B = Balance :: any
local tune = process.env.DUEL_TUNE
if tune and tune ~= "" then
	local function copy(t: any): any
		local out = {}
		for k, v in t do
			out[k] = if type(v) == "table" then copy(v) else v
		end
		return out
	end
	B = copy(Balance)
	for path, value in string.gmatch(tune, "([%w%.]+)=([^,]+)") do
		local keys = string.split(path, ".")
		local t = B
		for i = 1, #keys - 1 do
			t = t[keys[i]]
		end
		t[keys[#keys]] = if value == "true" then true elseif value == "false" then false else tonumber(value)
	end
end

local SEEDS = tonumber(process.args[1]) or 20
local ONLY = process.args[2]
local STRENGTH: { [string]: number } = { Line = 40, Light = 20, Cavalry = 20 } -- the camp's (Catalog.UNITS)
-- DUEL_STRENGTH="Light=20,Line=40" sets the sizes (regiment sizes differ by unit type).
local envStrength = process.env.DUEL_STRENGTH
if envStrength then
	for name, n in string.gmatch(envStrength, "(%a+)=(%d+)") do
		STRENGTH[name] = tonumber(n) :: number
	end
end
local ROLES = { "Line", "Light", "Cavalry" }

type Scene = "fire 180" | "fire 160" | "fire 100" | "charge front" | "charge flank" | "horse on square"
type Row = { scene: Scene, a: string, b: string, seconds: number }

local rows: { Row } = {}
for _, scene in { "fire 180", "fire 160", "fire 100" } :: { Scene } do
	for _, a in { "Line", "Light" } do
		for _, b in { "Line", "Light" } do
			table.insert(rows, { scene = scene, a = a, b = b, seconds = 180 })
		end
	end
end
for _, scene in { "charge front", "charge flank" } :: { Scene } do
	for _, a in ROLES do
		for _, b in ROLES do
			table.insert(rows, { scene = scene, a = a, b = b, seconds = 60 })
		end
	end
end
table.insert(rows, { scene = "horse on square", a = "Cavalry", b = "Line", seconds = 60 })

local function out(r: any): boolean
	return r.strength <= 0 or r.moraleState == "Broken" or r.moraleState == "Spent"
end

local function fmt(x: number): string
	return string.format("%5.1f", x)
end

-- One duel: returns the winner (1, 2, 0 even), men lost by each, seconds, and what killed them.
local function duel(row: Row, seed: number, causes: { [string]: number }): (number, number, number, number)
	local a: any = { id = 1, side = 1, role = row.a, strength = STRENGTH[row.a], x = 0, z = 0, facing = 0 }
	local b: any = { id = 2, side = 2, role = row.b, strength = STRENGTH[row.b], x = 0, z = 100, facing = math.pi }
	if row.scene == "fire 160" then
		b.z = 160
	elseif row.scene == "fire 180" then
		b.z = 180
	elseif row.scene == "charge flank" then
		-- The defender faces +z; the attacker stands 100 studs off its left (-x... its left is +x
		-- when facing +z? right = (cos f, -sin f) = (1, 0), so its left is -x), facing it.
		b.z, b.facing = 0, 0
		a.x, a.z, a.facing = -100 - 50, -5, math.pi / 2
		b.x = 0
	end
	local s = Battle.new({ seed = seed, balance = B, statTiers = StatTiers, regiments = { a, b } :: any })
	local ra, rb = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
	rb.holdFacing = true -- the defender doesn't turn to face a flank charge on its own
	if row.scene == "horse on square" then
		rb.formation = "Square"
		rb.files = 9
	end
	if row.scene == "charge front" or row.scene == "charge flank" or row.scene == "horse on square" then
		Battle.order(s, 1, { kind = "Charge", targetId = 2 } :: any)
	end
	while s.time < row.seconds and not out(ra) and not out(rb) do
		for _, e in Battle.step(s) do
			local ev = e :: any
			if ev.kind == "Death" then
				local key = `{if ev.regiment == 1 then row.a else row.b} by {ev.cause}`
				causes[key] = (causes[key] or 0) + 1
			end
		end
	end
	local la, lb = ra.startingStrength - ra.strength, rb.startingStrength - rb.strength
	local winner = 0
	if out(rb) and not out(ra) then
		winner = 1
	elseif out(ra) and not out(rb) then
		winner = 2
	else
		local sa, sb = la / ra.startingStrength, lb / rb.startingStrength
		winner = if sb - sa > 0.05 then 1 elseif sa - sb > 0.05 then 2 else 0
	end
	return winner, la, lb, s.time
end

print(
	`{SEEDS} seeds a row, morale {if B.morale.enabled then "on" else "off (nobody breaks)"}; wins count wipe-outs and losses at the limit`
)
print(
	string.format(
		"%-16s %-8s %-8s | %-6s %-6s %-5s | %-13s %-13s %-6s",
		"scene",
		"attacker",
		"defender",
		"att.",
		"def.",
		"even",
		"att. lost",
		"def. lost",
		"secs"
	)
)
for _, row in rows do
	local name = `{row.scene} {row.a} {row.b}`
	if row.scene == "horse on square" then
		name = "horse on square"
	end
	if ONLY and not string.find(string.lower(name), string.lower(ONLY), 1, true) then
		continue
	end
	local wins = { 0, 0, 0 }
	local lostA, lostB, time = 0, 0, 0
	local causes: { [string]: number } = {}
	for seed = 1, SEEDS do
		local w, la, lb, t = duel(row, seed, causes)
		wins[if w == 0 then 3 else w] += 1
		lostA += la
		lostB += lb
		time += t
	end
	print(
		string.format(
			"%-16s %-8s %-8s | %-6d %-6d %-5d | %s of %-5d %s of %-5d %s",
			row.scene,
			row.a,
			if row.scene == "horse on square" then "Square" else row.b,
			wins[1],
			wins[2],
			wins[3],
			fmt(lostA / SEEDS),
			STRENGTH[row.a],
			fmt(lostB / SEEDS),
			STRENGTH[row.b],
			fmt(time / SEEDS)
		)
	)
	if process.env.DUEL_CAUSES then
		local list: { string } = {}
		for k, n in causes do
			table.insert(list, `{k} {string.format("%.1f", n / SEEDS)}`)
		end
		table.sort(list)
		print("    " .. table.concat(list, ", "))
	end
end
