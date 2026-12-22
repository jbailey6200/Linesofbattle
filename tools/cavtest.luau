--!strict
--[[
	cavtest (Dec 22): how the AI uses its horse. Two AI sides on open ground, 40 foot and 30 horse
	each, or one side without horse.
	  lune run tools/cavtest [seeds = 30] [both | one]
	Prints how many horse charges are ordered a battle, what they hit (flank, front, horse, a
	brawl; bounced = turned back by a square), wins, and the length.
]]

local process = require("@lune/process")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Arcs = require("../src/shared/Sim/Arcs")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 30
local ONLY = process.args[2]
local LIMIT = 300

for _, case in { "both", "one" } do
	if ONLY ~= nil and ONLY ~= case then
		continue
	end
	local count: { [string]: number } = {}
	local wins, length, first, charged = { 0, 0, 0 }, 0, 0, 0
	for seed = 1, SEEDS do
		local specs: { any } = {
			{ id = 1, side = 1, strength = 40, x = 0, z = -110, facing = 0 },
			{ id = 2, side = 2, strength = 40, x = 0, z = 110, facing = math.pi },
			{ id = 3, side = 1, role = "Cavalry", strength = 30, x = -90, z = -120, facing = 0 },
		}
		if case == "both" then
			table.insert(
				specs,
				{ id = 4, side = 2, role = "Cavalry", strength = 30, x = 90, z = 120, facing = math.pi }
			)
		end
		local s = Battle.new({
			seed = seed,
			balance = B,
			regiments = specs,
			ai = AIPlanner.hook({ AIPlanner.new(1, seed), AIPlanner.new(2, seed) }),
		})
		local seen = false
		while s.time < LIMIT do
			for _, e in Battle.step(s) do
				local ev = e :: any
				if ev.kind == "Charge" then
					local r = Battle.regiment(s, ev.regiment) :: any
					local t = Battle.regiment(s, ev.target) :: any
					if r and t and r.role == "Cavalry" then
						local what = ev.what
						if ev.what == "start" then
							what = "start on "
								.. (
									if t.brawl
										then "brawl"
										elseif t.role == "Cavalry" then "horse"
										else Arcs.band(t, r.x, r.z, B)
								)
							if not seen then
								seen = true
								first += s.time
								charged += 1
							end
						end
						count[what] = (count[what] or 0) + 1
					end
				end
			end
			local men = { 0, 0 }
			for _, r in s.regiments do
				men[r.side] += r.strength
			end
			if men[1] == 0 or men[2] == 0 then
				break
			end
		end
		local men = { 0, 0 }
		for _, r in s.regiments do
			men[r.side] += r.strength
		end
		wins[if men[1] > men[2] then 1 elseif men[2] > men[1] then 2 else 3] += 1
		length += s.time
	end
	print(
		string.format(
			"%s: side 1 wins %d, side 2 %d, even %d; %.0f s; horse charged in %d of %d, first at %.0f s",
			case,
			wins[1],
			wins[2],
			wins[3],
			length / SEEDS,
			charged,
			SEEDS,
			first / math.max(charged, 1)
		)
	)
	local keys = {}
	for k in count do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		print(string.format("  %-16s %.2f a battle", k, count[k] / SEEDS))
	end
end
