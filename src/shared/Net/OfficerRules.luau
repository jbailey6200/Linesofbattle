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

local OfficerRules = {}

OfficerRules.CHECK_SECONDS = 0.5
OfficerRules.SPEED_SLACK = 1.3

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
