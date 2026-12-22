--!strict
--[[
	gunsdig: why "line+guns v line+horse" swings. Runs the battlesim scenario and, per battle,
	records who killed whom (by cause), every charge (who at whom, and how it ended), and how each
	regiment ended. Prints totals and the split between battles side 1 won and lost.
	  lune run tools/gunsdig [seeds = 40] [flank]
]]

local process = require("@lune/process")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")

local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 40
local GUNS_ON_FLANK = process.args[2] == "flank" -- the battery beside the line, not behind it

local NAMES = { "line1", "line2", "guns1", "horse2" }
local function regiments(): { any }
	return {
		{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
		{ id = 2, side = 2, strength = 80, x = 0, z = 500, facing = math.pi },
		if GUNS_ON_FLANK
			then { id = 3, side = 1, role = "Artillery", strength = 20, guns = 5, x = 140, z = 0, facing = 0 }
			else { id = 3, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = -60, facing = 0 },
		{ id = 4, side = 2, role = "Cavalry", strength = 40, x = -120, z = 540, facing = math.pi },
	}
end

type Tally = { [string]: number }
local function add(t: Tally, k: string, n: number?)
	t[k] = (t[k] or 0) + (n or 1)
end

local groups: { [string]: { n: number, t: Tally } } = { won = { n = 0, t = {} }, lost = { n = 0, t = {} } }

for seed = 1, SEEDS do
	local planners = { AIPlanner.new(1, seed), AIPlanner.new(2, seed) }
	local s = Battle.new({ seed = seed, balance = B, regiments = regiments(), ai = AIPlanner.hook(planners) })
	local t: Tally = {}
	local fireFrom: { [number]: number } = {}
	while s.time < 900 and not Battle.isOver(s) do
		for _, e in Battle.step(s) do
			local ev = e :: any
			if ev.kind == "Volley" or ev.kind == "RoundShot" or ev.kind == "Canister" or ev.kind == "Shell" then
				fireFrom[ev.to] = ev.from
				add(t, `{ev.kind} {NAMES[ev.from]}>{NAMES[ev.to]} hits`, ev.hits)
			elseif ev.kind == "Charge" then
				if
					ev.what == "start"
					or ev.what == "impact"
					or ev.what == "bounce"
					or ev.what == "missed"
					or ev.what == "pursuit"
				then
					add(t, `charge {ev.what} {NAMES[ev.regiment]}>{NAMES[ev.target] or "?"}`)
				end
			elseif ev.kind == "Death" then
				add(t, `dead {NAMES[ev.regiment]} by {ev.cause}`)
			end
		end
		local alive1, alive2 = false, false
		for _, r in s.regiments do
			if r.strength > 0 and r.moraleState ~= "Spent" then
				if r.side == 1 then
					alive1 = true
				else
					alive2 = true
				end
			end
		end
		if not alive1 or not alive2 then
			break
		end
	end
	for _, r in s.regiments do
		add(t, `end strength {NAMES[r.id]}`, r.strength)
	end
	local won = s.tickets[1] > s.tickets[2]
	local g = groups[if won then "won" else "lost"]
	g.n += 1
	for k, v in t do
		add(g.t, k, v)
	end
end

for _, name in { "won", "lost" } do
	local g = groups[name]
	print(`== side 1 {name}: {g.n} battles (per battle)`)
	local keys = {}
	for k in g.t do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		print(string.format("  %-40s %7.2f", k, g.t[k] / math.max(g.n, 1)))
	end
end
