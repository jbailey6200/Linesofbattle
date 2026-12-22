--!strict
--[[
	firetest (stage 2 items 7+8): how deadly fire is, for before/after numbers on a rules change.
	  lune run tools/firetest [seeds = 20]
	- Line v line: two 80-man lines 80 studs apart, standing and firing for 60 s; men lost per side.
	- The same with the target at 1x, 1.5x and 2.5x spacing (open order): Jeremy's rule is that
	  bunched-up men lose more than men in open order to the same fire.
	- Round shot: a 5-gun battery at 300 studs from a standing line, 60 s.
	- Canister: the same battery at 60 studs, 30 s.
	No AI: nobody moves; the regiments fire on their own at what is in front of them.
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 20

local function run(regiments: { any }, seconds: number, seed: number, setup: ((any) -> ())?): any
	local s = Battle.new({ seed = seed, balance = B, regiments = regiments })
	if setup then
		setup(s)
	end
	for _ = 1, math.floor(seconds / B.tickSeconds) do
		Battle.step(s)
	end
	return s
end

local function lost(s: any, id: number): number
	for _, r in s.regiments do
		if r.id == id then
			return r.startingStrength - r.strength
		end
	end
	return 0
end

local function mean(f: (seed: number) -> number): number
	local sum = 0
	for seed = 1, SEEDS do
		sum += f(seed)
	end
	return sum / SEEDS
end

local function lines(spacing: number): { any }
	return {
		{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
		{ id = 2, side = 2, strength = 80, x = 0, z = 80, facing = math.pi },
	}
end

print(`firetest, mean of {SEEDS} seeds`)
for _, spacing in { 1, 1.5, 2.5 } do
	local a, b = 0, 0
	for seed = 1, SEEDS do
		local s = run(lines(spacing), 60, seed, function(st: any)
			st.regiments[2].spacing = spacing -- the target side in open order
		end)
		a += lost(s, 1)
		b += lost(s, 2)
	end
	print(
		string.format(
			"line v line, 80 studs, 60 s, side 2 at %.1fx spacing: side 1 lost %.1f, side 2 lost %.1f",
			spacing,
			a / SEEDS,
			b / SEEDS
		)
	)
end
-- By shape: the same line fires for 60 s at a target that holds its fire, in each formation.
for _, shape in { "Line", "Column", "Square" } do
	local volleyLoss = mean(function(seed: number): number
		local s = run(
			{
				{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 80, x = 0, z = 80, facing = math.pi, formation = shape },
			},
			60,
			seed,
			function(st: any)
				st.regiments[2].holdFire = true
			end
		)
		return lost(s, 2)
	end)
	local gunLoss = mean(function(seed: number): number
		local s = run(
			{
				{ id = 1, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 80, x = 0, z = 300, facing = math.pi, formation = shape },
			},
			60,
			seed,
			function(st: any)
				st.regiments[2].holdFire = true
			end
		)
		return lost(s, 2)
	end)
	print(
		string.format(
			"%s target, holding fire: lost %.1f to a line's fire at 80 studs, %.1f to 5 guns at 300 (60 s)",
			shape,
			volleyLoss,
			gunLoss
		)
	)
end
local roundShot = mean(function(seed: number): number
	local s = run({
		{ id = 1, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = 0, facing = 0 },
		{ id = 2, side = 2, strength = 80, x = 0, z = 300, facing = math.pi },
	}, 60, seed)
	return lost(s, 2)
end)
print(string.format("round shot, 5 guns at 300 studs, 60 s: line lost %.1f", roundShot))
local canister = mean(function(seed: number): number
	local s = run(
		{
			{ id = 1, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = 60, facing = math.pi },
		},
		30,
		seed,
		function(st: any)
			st.regiments[2].holdFire = true
		end
	)
	return lost(s, 2)
end)
print(string.format("canister, 5 guns at 60 studs, 30 s: line lost %.1f", canister))
