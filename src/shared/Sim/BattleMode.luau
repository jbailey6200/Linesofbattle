--!strict
--[[
	BattleMode: what a battle's config (Sim/Battle) takes from its map and its mode. Pure, so Lune
	tests what the server really builds (HoldMode.battle).
	- Every mode on a map with a village plays on that map's own grid: its houses stop men and balls
	  (Jeremy Dec 23: nobody shoots with a building in between). Until Dec 24 a voted deathmatch
	  kept BattleService's empty grid, so both went through the houses.
	- Only Take and Hold has nodes and points.
	- Batteries begin limbered; mortars, which never move, set up forward (Ordnance.deploy).
	- A regiment gets fresh men at its camp (Respawn.REFILL), and each camp its circle (SpawnZone).
	- seconds: the mode's own clock (a voted deathmatch had Take and Hold's 25:00).
]]

local MatchRules = require("./MatchRules")
local Objectives = require("./Objectives")
local Ordnance = require("./Ordnance")
local SpawnZone = require("./SpawnZone")

local BattleMode = {}

function BattleMode.apply(config: any, map: any, rules: any, hold: boolean)
	config.grid = map.grid()
	for _, spec in config.regiments or {} do
		Ordnance.deploy(spec, config.balance, config.grid, SpawnZone.RADIUS + SpawnZone.EDGE)
	end
	config.refill = true
	config.spawnZone = SpawnZone.RADIUS
	if hold then
		config.hold = Objectives.new(map.NODES, rules)
	else
		config.shelterSeconds = SpawnZone.LINGER
	end
end

function BattleMode.seconds(mode: string, holdSeconds: number): number
	return if mode == "Standard" then MatchRules.BATTLE_SECONDS else holdSeconds
end

return table.freeze(BattleMode)
