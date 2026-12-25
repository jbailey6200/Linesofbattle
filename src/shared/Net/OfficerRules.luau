--!strict
--[[
	OfficerRules (bible 8.7, 12.3): the server's check of a Follow-mode officer's reported position,
	run every 0.5 s. Pure, so it is tested in Lune.
	- A move faster than the role's max speed × 1.3 is a violation: the officer snaps back to the
	  last checked point.
	- The follow point is the checked position clamped to the map, and it stays put rather than
	  enter an impassable cell (river, building), so walking the officer into a river or off the
	  map only brings the regiment to the edge.
]]

local Grid = require("../Sim/Grid")
local Movement = require("../Sim/Movement")
local RegimentSim = require("../Sim/RegimentSim")
local Visibility = require("../Sim/Visibility")

local OfficerRules = {}

OfficerRules.CHECK_SECONDS = 0.5
OfficerRules.WALK_SPEED = 16 -- an officer on foot walks like any Roblox character
OfficerRules.SPEED_SLACK = 1.3
OfficerRules.SPEED_GRACE = 1.5 -- seconds a higher top speed still counts in the check after it drops
OfficerRules.REAR_GAP = 4 -- studs behind the rear rank, in Command mode
OfficerRules.HORSE_SCALE = 0.88 -- as the regiments' horses (Render/Horses.SCALE), one of which is drawn for it

-- Command mode (8.7): the officer stands at the regiment's center rear, facing its way.
function OfficerRules.commandPoint(r: any): (number, number, number)
	local box = Visibility.footprint(r)
	local fx, fz = RegimentSim.forward(r.facing)
	local back = box.halfDepth + OfficerRules.REAR_GAP
	return box.cx - fx * back, box.cz - fz * back, r.facing
end

-- Studio test spot (Dec 24, for the spyglass check): Workspace attribute DevOfficerAt, a Vector3
-- (x, facing in degrees, z), puts the officer there. Only in Studio, and off when unset or not a
-- Vector3. Returns x, z, facing (radians) or nil.
function OfficerRules.devSpot(value: any, isStudio: boolean): (number?, number?, number?)
	if not isStudio or value == nil or type(value) == "string" or type(value) == "number" then
		return nil, nil, nil
	end
	local ok, x, y, z = pcall(function()
		return value.X, value.Y, value.Z
	end)
	if not ok or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
		return nil, nil, nil
	end
	if x ~= x or z ~= z or y ~= y then
		return nil, nil, nil
	end
	return x, z, math.rad(y)
end

-- Mounted for cavalry and artillery, on foot for line and light (8.7).
function OfficerRules.mounted(role: string): boolean
	return role == "Cavalry" or role == "Artillery"
end

-- His top speed (Dec 24): on foot the walk; mounted, his regiment's pace now if that is faster, so he
-- keeps up with a run and rides in with a charge (he was left behind by both).
function OfficerRules.topSpeed(mounted: boolean, r: any, balance: any): number
	if not mounted then
		return OfficerRules.WALK_SPEED
	end
	local pace = if r.charge ~= nil and r.role == "Cavalry"
		then balance.charge.cavalrySpeed
		else Movement.speed(r, balance)
	return math.max(OfficerRules.WALK_SPEED, pace)
end

-- R6 HipHeight that puts the rider's seat (the bottom of the torso) at the saddle's height.
-- An R6 root stands 3 studs up (2 of leg, half a torso) plus HipHeight.
function OfficerRules.hipHeight(saddleHeight: number): number
	return math.max(0, saddleHeight - 2)
end

export type Checked = { x: number, z: number }

-- Returns the new checked point and whether the report was a violation (snap the officer back).
function OfficerRules.check(
	last: Checked,
	reportedX: number,
	reportedZ: number,
	dt: number,
	maxSpeed: number,
	halfSize: number,
	grid: any?
): (Checked, boolean)
	if reportedX ~= reportedX or reportedZ ~= reportedZ then
		return last, true -- NaN
	end
	local dx, dz = reportedX - last.x, reportedZ - last.z
	if math.sqrt(dx * dx + dz * dz) > maxSpeed * OfficerRules.SPEED_SLACK * dt + 0.5 then
		return last, true
	end
	local x = math.clamp(reportedX, -halfSize, halfSize)
	local z = math.clamp(reportedZ, -halfSize, halfSize)
	if grid then
		local terrain = Grid.terrainAt(grid, x, z)
		if terrain == "river" or terrain == "building" then
			return last, false
		end
	end
	return { x = x, z = z }, false
end

return OfficerRules
