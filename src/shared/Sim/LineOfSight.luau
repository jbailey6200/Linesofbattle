--!strict
--[[
	LineOfSight (bible 7B.3, 7B.23)
	A sight line from the shooter's eye (5 studs infantry, 8 cavalry, 4 gun crews) to the target's eye,
	sampled every 5 studs against bilinear ground heights. Result:
	  "blocked"  ground above the line, a building cell, more than 40 studs of woods, or a friendly
	             regiment's footprint in the way (Loose light infantry never blocks; guns 8+ studs above a
	             friend fire over it)
	  "partial"  the line clears the ground by less than 2 studs somewhere (heads and shoulders show)
	  "clear"    otherwise
	This is the only authority for direct fire. Smoke does not block (it costs accuracy, Smoke.luau).
	Battle caches results per shooter-target pair for 1 s.
]]

local Grid = require("./Grid")
local SimTypes = require("./SimTypes")

type Balance = SimTypes.Balance

local LineOfSight = {}

export type Result = "clear" | "partial" | "blocked"

-- An oriented box on the ground: center, half extents along its right and forward axes, facing.
export type Box = { cx: number, cz: number, halfWidth: number, halfDepth: number, facing: number }

-- Does the segment a -> b pass through the box? (slab test in the box's frame)
function LineOfSight.segmentHitsBox(ax: number, az: number, bx: number, bz: number, box: Box): boolean
	local s, c = math.sin(box.facing), math.cos(box.facing)
	-- right = (c, -s), forward = (s, c)
	local function toLocal(x: number, z: number): (number, number)
		local dx, dz = x - box.cx, z - box.cz
		return dx * c - dz * s, dx * s + dz * c
	end
	local ux, uz = toLocal(ax, az)
	local vx, vz = toLocal(bx, bz)
	local t0, t1 = 0, 1
	local function clip(p: number, d: number, half: number): boolean
		if math.abs(d) < 1e-9 then
			return math.abs(p) <= half
		end
		local ta, tb = (-half - p) / d, (half - p) / d
		if ta > tb then
			ta, tb = tb, ta
		end
		t0, t1 = math.max(t0, ta), math.min(t1, tb)
		return t0 <= t1
	end
	return clip(ux, vx - ux, box.halfWidth) and clip(uz, vz - uz, box.halfDepth)
end

function LineOfSight.check(
	grid: Grid.Grid?,
	ax: number,
	az: number,
	aEye: number,
	bx: number,
	bz: number,
	bEye: number,
	balance: Balance,
	blockers: { Box }?
): Result
	if blockers then
		for _, box in blockers do
			if LineOfSight.segmentHitsBox(ax, az, bx, bz, box) then
				return "blocked"
			end
		end
	end
	if grid == nil then
		return "clear"
	end
	local los = balance.los
	local ya = Grid.heightAt(grid, ax, az) + aEye
	local yb = Grid.heightAt(grid, bx, bz) + bEye
	local dx, dz = bx - ax, bz - az
	local length = math.sqrt(dx * dx + dz * dz)
	local steps = math.max(1, math.floor(length / los.sampleStep))
	local woods = 0
	local minClear = math.huge
	for k = 1, steps - 1 do
		local t = k / steps
		local x, z = ax + dx * t, az + dz * t
		local terrain = Grid.terrainAt(grid, x, z)
		if terrain == "building" then
			return "blocked"
		elseif terrain == "wood" then
			woods += length / steps
			if woods > los.woodsSight then
				return "blocked"
			end
		end
		local clear = ya + (yb - ya) * t - Grid.heightAt(grid, x, z)
		if clear < 0 then
			return "blocked"
		end
		minClear = math.min(minClear, clear)
	end
	return if minClear < los.partialClearance then "partial" else "clear"
end

return LineOfSight
