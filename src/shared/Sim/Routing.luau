--!strict
--[[
	Routing (bible 7B.12): a Broken regiment runs for its own spawn at trot speed (infantry 11, cavalry
	20 studs/s), or straight away from the nearest enemy when the battle has no spawn points. It can't
	fire and doesn't fight back (Fire and Melee check its state) and takes ×1.5 in melee. It rallies
	through Morale (no enemy within 120 studs for 8 s).
	With the river in the way it runs for the nearest crossing (Path) or along the bank (Water).
	First pass: a straight line; avoiding enemies by 60 studs comes with the AI's path costs.
]]

local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Water = require("./Water")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Routing = {}

function Routing.step(state: BattleState, r: Regiment, dt: number)
	local spawn = state.spawns and state.spawns[r.side]
	local heading: number
	if spawn then
		if RegimentSim.distance(r.x, r.z, spawn.x, spawn.z) < 5 then
			r.marching = false
			return
		end
		local tx, tz = spawn.x, spawn.z
		local grid = state.grid
		if grid and Water.between(grid, r.x, r.z, tx, tz) then
			local path = r.routPath
			if path == nil then
				path = Path.find(grid, r.x, r.z, tx, tz, state.balance) or {}
				r.routPath = path
			end
			local p = (path :: any)[1]
			while p and RegimentSim.distance(r.x, r.z, p.x, p.z) < 3 do
				table.remove(path :: any, 1)
				p = (path :: any)[1]
			end
			if p then
				tx, tz = p.x, p.z
			end
		else
			r.routPath = nil
		end
		heading = RegimentSim.headingTo(r.x, r.z, tx, tz)
	else
		local nearest: Regiment? = nil
		local best = math.huge
		for _, e in state.regiments do
			if e.side ~= r.side and RegimentSim.isAlive(e) and e.moraleState ~= "Spent" then
				local d = RegimentSim.distance(r.x, r.z, e.x, e.z)
				if d < best then
					nearest, best = e, d
				end
			end
		end
		if nearest == nil then
			r.marching = false
			return
		end
		heading = RegimentSim.headingTo(nearest.x, nearest.z, r.x, r.z)
	end
	local speed = if r.role == "Cavalry"
		then state.balance.routing.cavalrySpeed
		else state.balance.routing.infantrySpeed
	local fx, fz = RegimentSim.forward(heading)
	r.facing = heading
	r.x, r.z = Water.step(state.grid, r.x, r.z, r.x + fx * speed * dt, r.z + fz * speed * dt)
	r.marching = true
end

return Routing
