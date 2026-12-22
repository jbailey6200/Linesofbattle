--!strict
--[[
	standardtest (Jeremy Dec 22, Standard mode): whole AI v AI matches on the hill scene with camps,
	20 s respawns, the loss limit and the 15:00 clock.
	  lune run tools/standardtest [seeds = 6] [horse a side = 0] [lives = 5]
	Prints how each match ended, its length, the respawns, and spawn killing: men shot or cut down
	within 15 s of coming back.
]]
local process = require("@lune/process")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local HillField = require("../src/shared/Maps/HillField")
local MatchRules = require("../src/shared/Sim/MatchRules")
local StatTiers = require("../src/shared/Config/StatTiers")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 6
local HORSE = tonumber(process.args[2]) or 0
local LIVES = tonumber(process.args[3]) or 5
local FIRST = tonumber(process.args[4]) or 1

for seed = FIRST, FIRST + SEEDS - 1 do
	local specs: { any } = {
		{ id = 1, side = 1, strength = 40, x = 0, z = -110, facing = 0 },
		{ id = 2, side = 2, strength = 40, x = 0, z = 110, facing = math.pi },
	}
	if HORSE > 0 then
		table.insert(specs, { id = 3, side = 1, role = "Cavalry", strength = HORSE, x = -90, z = -120, facing = 0 })
		table.insert(specs, { id = 4, side = 2, role = "Cavalry", strength = HORSE, x = 90, z = 120, facing = math.pi })
	end
	local s = Battle.new({
		seed = seed,
		balance = B,
		regiments = specs,
		statTiers = StatTiers,
		tickets = LIVES * (40 + HORSE),
		camps = HillField.CAMPS :: any,
		ai = AIPlanner.hook({ AIPlanner.new(1, seed), AIPlanner.new(2, seed) }),
	})
	local watch = MatchRules.newWatch()
	local back: { [number]: number } = {}
	local respawns, early = 0, 0
	local lastDeath, quiet = 0, 0
	local o = nil
	while o == nil do
		for _, e in Battle.step(s) do
			local ev = e :: any
			if ev.kind == "Respawn" then
				back[ev.regiment] = s.time
				respawns += 1
			elseif ev.kind == "Death" then
				if back[ev.regiment] and s.time - back[ev.regiment] < 15 then
					early += 1
				end
				quiet = math.max(quiet, s.time - lastDeath)
				lastDeath = s.time
			end
		end
		o = MatchRules.outcome(s, watch)
	end
	local r = o :: any
	print(
		string.format(
			"seed %d: side %d by %s at %d:%02d, losses %d / %d, %d respawns, %d killed within 15 s of one, longest quiet %d s",
			seed,
			r.winner,
			r.reason,
			s.time // 60,
			s.time % 60,
			s.lost[1],
			s.lost[2],
			respawns,
			early,
			quiet
		)
	)
end
