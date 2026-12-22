--!strict
--[[
	flanktest: an 80-man line fires into the end of another 80-man line for 60 s, the flanker's
	front `d` studs past the target's end. Men lost by each side, with the target held facing its
	front (doesn't turn) and left to turn on its own.
	  lune run tools/flanktest [seeds = 20]
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 20

for _, turns in { false, true } do
	for _, d in { 30, 50, 80 } do
		local lostF, lostT = 0, 0
		for seed = 1, SEEDS do
			local s = Battle.new({
				seed = seed,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 80, x = 97.5 + d, z = -2, facing = -math.pi / 2 },
					{ id = 2, side = 2, strength = 80, x = 0, z = 0, facing = 0 },
				},
			})
			s.regiments[2].holdFacing = not turns
			for _ = 1, math.floor(60 / B.tickSeconds) do
				Battle.step(s)
			end
			lostF += s.regiments[1].startingStrength - s.regiments[1].strength
			lostT += s.regiments[2].startingStrength - s.regiments[2].strength
		end
		print(
			string.format(
				"%d studs past the end, target %s: flanker lost %.1f, flanked lost %.1f",
				d,
				if turns then "turns" else "doesn't turn",
				lostF / SEEDS,
				lostT / SEEDS
			)
		)
	end
end
