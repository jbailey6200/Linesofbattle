--!strict
--[[
	battlesim (bible 7.8, 12.4): headless AI-vs-AI battles with the real Sim and Balance.
	  lune run tools/battlesim [battles per scenario = 100] [out.csv = build/battlesim.csv] [name filter] [lock]
	Each battle runs until a side has no regiment left that can fight (all Broken or Spent for
	30 s), tickets run out, or 15 minutes pass. Writes one CSV row per battle and prints a summary
	per scenario: wins, draws, length, losses, and the share of battles that end with both sides'
	tickets within 30% of each other (the 7.8 gate asks for 60% of battles in the full 8v8).
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")

-- A copy, so a run can try other values (Balance is frozen).
local function copy(t: any): any
	local out = {}
	for k, v in t do
		out[k] = if type(v) == "table" then copy(v) else v
	end
	return out
end
local B = copy(Balance)
local COUNT = tonumber(process.args[1]) or 100
local OUT = process.args[2] or "build/battlesim.csv"
local ONLY = process.args[3] -- run only scenarios whose name contains this
if process.args[4] then -- the infantry lock distance to try (item 19)
	B.charge.infantryLock = tonumber(process.args[4])
end
local MAX_SECONDS = 15 * 60

type Scenario = { name: string, regiments: { any } }

local SCENARIOS: { Scenario } = {
	{
		name = "1v1 line",
		regiments = {
			{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = 500, facing = math.pi },
		},
	},
	{
		name = "2v2 line+horse",
		regiments = {
			{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = 500, facing = math.pi },
			{ id = 3, side = 1, role = "Cavalry", strength = 40, x = 120, z = -40, facing = 0 },
			{ id = 4, side = 2, role = "Cavalry", strength = 40, x = -120, z = 540, facing = math.pi },
		},
	},
	{
		name = "line+guns v line+horse",
		regiments = {
			{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = 500, facing = math.pi },
			{ id = 3, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = -60, facing = 0 },
			{ id = 4, side = 2, role = "Cavalry", strength = 40, x = -120, z = 540, facing = math.pi },
		},
	},
}

local function canFight(state: any, side: number): boolean
	for _, r in state.regiments do
		if r.side == side and r.strength > 0 and r.moraleState ~= "Broken" and r.moraleState ~= "Spent" then
			return true
		end
	end
	return false
end

local rows = { "scenario,seed,seconds,winner,tickets1,tickets2,losses1,losses2,actions" }
for _, scenario in SCENARIOS do
	if ONLY and not string.find(scenario.name, ONLY, 1, true) then
		continue
	end
	local wins, draws, seconds, close = { 0, 0 }, 0, 0, 0
	local losses = { 0, 0 }
	local charges: { [string]: number } = {}
	local clock = os.clock()
	for seed = 1, COUNT do
		local planners = { AIPlanner.new(1, seed), AIPlanner.new(2, seed) }
		local actions = 0
		for _, p in planners do
			p.log = {}
		end
		local state =
			Battle.new({ seed = seed, balance = B, regiments = scenario.regiments, ai = AIPlanner.hook(planners) })
		local downSince: { [number]: number? } = {}
		local loser: number? = nil
		while state.time < MAX_SECONDS and not Battle.isOver(state) and loser == nil do
			for _, e in Battle.step(state) do
				if e.kind == "Charge" then
					charges[e.what] = (charges[e.what] or 0) + 1
				end
			end
			if state.tick % 10 == 0 then
				for side = 1, 2 do
					if canFight(state, side) then
						downSince[side] = nil
					elseif downSince[side] == nil then
						downSince[side] = state.time
					elseif state.time - (downSince[side] :: number) >= 30 then
						loser = side
					end
				end
			end
		end
		for _, p in planners do
			actions += #(p.log :: { string })
		end
		local t1, t2 = state.tickets[1], state.tickets[2]
		local winner = if loser then 3 - loser elseif t1 > t2 then 1 elseif t2 > t1 then 2 else 0
		if winner == 0 then
			draws += 1
		else
			wins[winner] += 1
		end
		local lost = { 0, 0 }
		for _, r in state.regiments do
			lost[r.side] += r.startingStrength - r.strength
		end
		losses[1] += lost[1]
		losses[2] += lost[2]
		local spent1, spent2 = B.tickets - t1, B.tickets - t2
		if math.abs(spent1 - spent2) <= 0.3 * math.max(spent1, spent2, 1) then
			close += 1
		end
		seconds += state.time
		table.insert(
			rows,
			`{scenario.name},{seed},{math.round(state.time)},{winner},{t1},{t2},{lost[1]},{lost[2]},{actions}`
		)
	end
	print(
		string.format(
			"%-24s %d battles  side1 %d  side2 %d  draws %d  avg %.0f s  losses %.1f / %.1f  close %d%%  (%.1f s)",
			scenario.name,
			COUNT,
			wins[1],
			wins[2],
			draws,
			seconds / COUNT,
			losses[1] / COUNT,
			losses[2] / COUNT,
			math.round(close / COUNT * 100),
			os.clock() - clock
		)
	)
	print(
		string.format(
			"%-24s charges a battle: started %.2f  locked %.2f  missed %.2f  hit home %.2f",
			"",
			(charges.start or 0) / COUNT,
			(charges.locked or 0) / COUNT,
			(charges.missed or 0) / COUNT,
			(charges.impact or 0) / COUNT
		)
	)
end
fs.writeFile(OUT, table.concat(rows, "\n") .. "\n")
print(`wrote {OUT}`)
