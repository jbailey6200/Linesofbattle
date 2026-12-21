--!strict
--[[
	Movement (bible 7.3, basic): straight-line moves to an order point, then an optional final facing.
	Speeds: line 8, light 10, cavalry walk 12, artillery limbered 6 studs/s; Column ×1.3.
	A Line that must turn more than 30° wheels first at 15°/s before stepping off; smaller turns are
	made while marching. A Column turns freely (90°/s) as it goes.

	Not yet: A* paths on the grid, terrain speeds, wheeling about one end (Line turns about its
	center for now), collisions. Those come with Grid in task 1.2.
]]

local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance

local Movement = {}

function Movement.speed(regiment: Regiment, balance: Balance): number
	local mv = balance.movement
	local speed = mv.speeds[regiment.role]
	if regiment.formation == "Column" then
		speed *= mv.columnSpeedMult
	end
	return speed
end

local function turnRate(regiment: Regiment, balance: Balance): number
	local deg = if regiment.formation == "Column"
		then balance.movement.columnTurnDegPerSec
		else balance.movement.wheelDegPerSec
	return deg * math.pi / 180
end

-- Turns toward a heading by at most rate × dt. Returns the angle still to turn (radians, >= 0).
local function turnToward(regiment: Regiment, heading: number, maxStep: number): number
	local diff = RegimentSim.angleDiff(heading, regiment.facing)
	local step = math.clamp(diff, -maxStep, maxStep)
	regiment.facing = (regiment.facing + step) % (2 * math.pi)
	return math.abs(diff - step)
end

function Movement.order(regiment: Regiment, x: number, z: number, facing: number?)
	regiment.move = { x = x, z = z, facing = facing }
end

function Movement.halt(regiment: Regiment)
	regiment.move = nil
	regiment.marching = false
end

function Movement.step(regiment: Regiment, dt: number, balance: Balance)
	local move = regiment.move
	regiment.marching = false
	if not move then
		return
	end
	local rate = turnRate(regiment, balance) * dt
	local dist = RegimentSim.distance(regiment.x, regiment.z, move.x, move.z)

	if dist > balance.movement.arriveDistance then
		local heading = RegimentSim.headingTo(regiment.x, regiment.z, move.x, move.z)
		local offDeg = math.abs(RegimentSim.angleDiff(heading, regiment.facing)) * 180 / math.pi
		if regiment.formation ~= "Column" and offDeg > balance.movement.wheelThresholdDeg then
			turnToward(regiment, heading, rate) -- wheel in place first
			return
		end
		turnToward(regiment, heading, rate)
		local stepLen = math.min(Movement.speed(regiment, balance) * dt, dist)
		local fx, fz = RegimentSim.forward(heading)
		regiment.x += fx * stepLen
		regiment.z += fz * stepLen
		regiment.marching = true
		return
	end

	regiment.x, regiment.z = move.x, move.z
	if move.facing == nil or turnToward(regiment, move.facing, rate) <= 1e-6 then
		regiment.move = nil
	end
end

return Movement
