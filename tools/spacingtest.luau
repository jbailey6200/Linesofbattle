--!strict
--[[
	spacingtest (Dec 24, the audit's B2): is opening a line's ranks a free win in a fire fight? A 40-man
	line at each spacing against one at normal spacing, both standing and firing until one is gone.
	  lune run tools/spacingtest [seeds = 40] [spacings = 1.1,1.2,1.3] [studs = 120]
	Spacings over Formations.MAX_SPACING are clamped to it (the most a player's drag can order).
]]

local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local StatTiers = require("../src/shared/Config/StatTiers")

local SEEDS = tonumber(process.args[1]) or 40
local RANGE = tonumber(process.args[3]) or 120

for _, text in string.split(process.args[2] or "1.1,1.2,1.3", ",") do
	local spacing = tonumber(text) :: number
	local wins, even, margin = { 0, 0 }, 0, 0
	for seed = 1, SEEDS do
		-- The open line is side 1 on odd seeds, side 2 on even ones.
		local open = if seed % 2 == 1 then 1 else 2
		local s = Battle.new({
			seed = seed,
			balance = Balance :: any,
			statTiers = StatTiers,
			regiments = {
				{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = RANGE, facing = math.pi },
			},
		} :: any)
		s.regiments[open].spacing = spacing
		local a, b = s.regiments[open], s.regiments[3 - open]
		while s.time < 900 and a.strength > 0 and b.strength > 0 do
			Battle.step(s)
		end
		margin += a.strength - b.strength
		if a.strength > b.strength then
			wins[1] += 1
		elseif b.strength > a.strength then
			wins[2] += 1
		else
			even += 1
		end
	end
	print(
		string.format(
			"spacing %.2f at %d studs: open line wins %d of %d (%d even), %.1f men more left on average",
			spacing,
			RANGE,
			wins[1],
			SEEDS,
			even,
			margin / SEEDS
		)
	)
end
