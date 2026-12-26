--!strict
--[[
	wet: does anybody get into the river? Whole battles with bots on both sides on Rivercross; counts, tick by
	tick, regiments whose middle is in deep water and living men who are, by what the regiment was doing.
	  lune run tools/wet [bridge | rearguard | hold | standard] [battles = 2] [first seed = 1]
]]
local process = require("@lune/process")

local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local BattleMode = require("../src/shared/Sim/BattleMode")
local Campaigns = require("../src/shared/Config/Campaigns")
local Catalog = require("../src/shared/Config/Catalog")
local Grid = require("../src/shared/Sim/Grid")
local Lobby = require("../src/shared/Config/Lobby")
local LobbyRules = require("../src/shared/Sim/LobbyRules")
local Map = require("../src/shared/Maps/Rivercross") :: any
local Scenario = require("../src/shared/Campaign/Scenario")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local StatTiers = require("../src/shared/Config/StatTiers")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")

local WHAT = process.args[1] or "bridge"
local BATTLES = tonumber(process.args[2]) or 2
local FIRST = tonumber(process.args[3]) or 1

local function start(seed: number): any
	local def = Campaigns.battle("valley_road", WHAT)
	if def then
		return (Scenario.start(def, { seed = seed * 7919, balance = Balance, statTiers = StatTiers }))
	end
	local specs: { any } = LobbyRules.roster(Map.STARTS, 40, { 0, 0 }, Lobby :: any, SimpleBots.campRoles(nil, 5), 20)
	for i, s in specs do
		if (seed + i) % 5 == 0 then
			s.role = "Cavalry"
		end
		s.arms = SimpleBots.arms(s.id, s.role)
		s.strength = Catalog.UNITS[s.role].men
	end
	local bots = SimpleBots.new(function()
		return false
	end)
	local config: any = {
		seed = seed,
		balance = Balance,
		regiments = specs,
		obstacles = Map.obstacles(),
		statTiers = StatTiers,
		tickets = 400,
		camps = Map.CAMPS,
		ai = function(state)
			SimpleBots.step(bots, state)
		end,
		respawnAs = function(_, r)
			return { role = r.role, strength = Catalog.UNITS[r.role].men, arms = SimpleBots.arms(r.id, r.role) }
		end,
	}
	BattleMode.apply(config, Map, TakeAndHold, WHAT == "hold")
	return Battle.new(config)
end

local function doing(r: any): string
	return if r.brawl
		then "brawl"
		elseif r.charge then `charge {r.charge.phase or r.charge.state or ""}`
		elseif r.moraleState == "Broken" then "rout"
		elseif r.move then `march {r.formation}`
		else `stand {r.formation}`
end

local middles: { [string]: number }, men: { [string]: number }, first: { [string]: string } = {}, {}, {}
for seed = FIRST, FIRST + BATTLES - 1 do
	local s = start(seed)
	while s.time < 600 and not Battle.isOver(s) do
		Battle.step(s)
		for _, r in s.regiments do
			if r.strength <= 0 then
				continue
			end
			local what = `{r.role} {doing(r)}`
			if Grid.terrainAt(s.grid, r.x, r.z) == "river" then
				middles[what] = (middles[what] or 0) + 1
			end
			local n = 0
			for slot, m in r.men or {} do
				if r.alive[slot] and Grid.terrainAt(s.grid, m.x, m.z) == "river" then
					n += 1
				end
			end
			if n > 0 then
				men[what] = (men[what] or 0) + n
				first[what] = first[what]
					or `seed {seed} {s.time // 1} s, regiment {r.id} at {r.x // 1},{r.z // 1}, {n} men`
			end
		end
	end
end
local keys = {}
for k in men do
	table.insert(keys, k)
end
for k in middles do
	if men[k] == nil then
		table.insert(keys, k)
	end
end
table.sort(keys)
for _, k in keys do
	print(string.format("%-32s middle %5d ticks   men %6d ticks   %s", k, middles[k] or 0, men[k] or 0, first[k] or ""))
end
print(`{WHAT} {FIRST}: {BATTLES} battles, {#keys} kinds`)
