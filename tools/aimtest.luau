--!strict
--[[
	aimtest: how deadly a regiment's fire is by where the target stands, for before/after numbers on
	the aim rule (Dec 24: men aim at the target's centre if it is within 45° of the front).
	  lune run tools/aimtest [seeds = 20]
	Each case: an 80-man regiment fires for 60 s at an 80-man line 100 studs off that holds its fire
	(head-on, both fire, too). Men lost by the target.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 20

local function lost(s: any, id: number): number
	for _, r in s.regiments do
		if r.id == id then
			return r.startingStrength - r.strength
		end
	end
	return 0
end

local function case(offsetDeg: number, shape: string, both: boolean): (number, number)
	local a, b = 0, 0
	local o = math.rad(offsetDeg)
	for seed = 1, SEEDS do
		local tx, tz = 100 * math.sin(o), 100 * math.cos(o)
		local s = Battle.new({
			seed = seed,
			balance = B,
			regiments = {
				{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0, formation = shape },
				{ id = 2, side = 2, strength = 80, x = tx, z = tz, facing = o + math.pi },
			},
		} :: any)
		s.regiments[2].holdFire = not both
		for _ = 1, math.floor(60 / B.tickSeconds) do
			Battle.step(s)
		end
		a += lost(s, 1)
		b += lost(s, 2)
	end
	return a / SEEDS, b / SEEDS
end

print(`aimtest, 80 v 80 at 100 studs, 60 s, mean of {SEEDS} seeds`)
local a, b = case(0, "Line", true)
print(string.format("line v line head-on, both fire:     lost %.1f / %.1f", a, b))
for _, c in { { 0, "Line" }, { 30, "Line" }, { 40, "Line" }, { 0, "Column" }, { 30, "Column" } } do
	local _, t = case(c[1] :: number, c[2] :: string, false)
	print(string.format("%-6s firing, target %2d° off: target lost %.1f", c[2] :: string, c[1] :: number, t))
end
