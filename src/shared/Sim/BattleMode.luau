--!strict
--[[
	BattleMode: what a battle's config (Sim/Battle) takes from its map and its mode. Pure, so Lune
	tests what the server really builds (HoldMode.battle).
	- Every mode on a map with a village plays on that map's own grid: its houses stop men and balls
	  (Jeremy Dec 23: nobody shoots with a building in between). Until Dec 24 a voted deathmatch
	  kept BattleService's empty grid, so both went through the houses.
	- Only Take and Hold has nodes and points.
	- Batteries begin limbered; mortars, which never move, set up forward (Ordnance.deploy).
	- A worn regiment is filled up at its camp (Respawn.REFILL).
	- seconds: the mode's own clock (a voted deathmatch had Take and Hold's 25:00).
]]

local MatchRules = require("./MatchRules")
local Objectives = require("./Objectives")
local Ordnance = require("./Ordnance")
local Respawn = require("./Respawn")

local BattleMode = {}

function BattleMode.apply(config: any, map: any, rules: any, hold: boolean)
	config.grid = map.grid()
	for _, spec in config.regiments or {} do
		Ordnance.deploy(spec, config.balance, config.grid)
	end
	config.refill = Respawn.REFILL
	if hold then
		config.hold = Objectives.new(map.NODES, rules)
	end
end

function BattleMode.seconds(mode: string, holdSeconds: number): number
	return if mode == "Standard" then MatchRules.BATTLE_SECONDS else holdSeconds
end

return table.freeze(BattleMode)
