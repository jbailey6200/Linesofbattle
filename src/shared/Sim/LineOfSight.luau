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

export type Reason = "none" | "terrain" | "building" | "woods" | "friend"

--[[
	The full answer: result, what blocked it, and for terrain the distance from the target back to the
	crest that blocked it (where the ground rises highest above the sight line). Round shot uses that to
	tell a reverse slope (crest 10+ studs in front of the target) from dead ground.
]]
function LineOfSight.detail(
	grid: Grid.Grid?,
	ax: number,
	az: number,
	aEye: number,
	bx: number,
	bz: number,
	bEye: number,
	balance: Balance,
	blockers: { Box }?
): (Result, Reason, number)
	if blockers then
		for _, box in blockers do
			if LineOfSight.segmentHitsBox(ax, az, bx, bz, box) then
				return "blocked", "friend", 0
			end
		end
	end
	if grid == nil then
		return "clear", "none", 0
	end
	local los = balance.los
	local ya = Grid.heightAt(grid, ax, az) + aEye
	local yb = Grid.heightAt(grid, bx, bz) + bEye
	local dx, dz = bx - ax, bz - az
	local length = math.sqrt(dx * dx + dz * dz)
	local steps = math.max(1, math.floor(length / los.sampleStep))
	local woods = 0
	local minClear = math.huge
	local crest: number? = nil -- distance from the target to the crest top (most-over blocking sample)
	local worst = 0
	for k = 1, steps - 1 do
		local t = k / steps
		local x, z = ax + dx * t, az + dz * t
		local terrain = Grid.terrainAt(grid, x, z)
		if terrain == "building" then
			return "blocked", "building", 0
		elseif terrain == "wood" then
			woods += length / steps
			if woods > los.woodsSight then
				return "blocked", "woods", 0
			end
		end
		local clear = ya + (yb - ya) * t - Grid.heightAt(grid, x, z)
		if clear < worst then
			worst = clear
			crest = length * (1 - t)
		end
		minClear = math.min(minClear, clear)
	end
	if crest ~= nil then
		return "blocked", "terrain", crest
	end
	return if minClear < los.partialClearance then "partial" else "clear", "none", 0
end

-- Grids that have a building cell at all (looked up once per grid).
local withBuildings: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function LineOfSight.hasBuildings(grid: Grid.Grid?): boolean
	if grid == nil then
		return false
	end
	local known = withBuildings[grid]
	if known == nil then
		known = false
		for _, t in grid.terrain do
			if t == "building" then
				known = true
				break
			end
		end
		withBuildings[grid] = known
	end
	return known
end

--[[
	Dec 24 (Jeremy: "some shoot through buildings"): how far along the line from (ax, az), heading
	(dx, dz) (a unit vector), the first building cell is, within `length` studs; nil if none. Sampled
	every half cell from WALL_START out (a man standing at a wall's foot still fires past it).
	Buildings only: not woods, smoke, ground or friends.
]]
LineOfSight.WALL_START = 2

function LineOfSight.wallAt(grid: Grid.Grid?, ax: number, az: number, dx: number, dz: number, length: number): number?
	if grid == nil or not LineOfSight.hasBuildings(grid) then
		return nil
	end
	local step = grid.cell * 0.5
	local t = LineOfSight.WALL_START
	while t <= length do
		if Grid.terrainAt(grid, ax + dx * t, az + dz * t) == "building" then
			return t
		end
		t += step
	end
	return nil
end

-- Does a building stand between (ax, az) and (bx, bz)?
function LineOfSight.wallBetween(grid: Grid.Grid?, ax: number, az: number, bx: number, bz: number): boolean
	if grid == nil or not LineOfSight.hasBuildings(grid) then
		return false
	end
	local dx, dz = bx - ax, bz - az
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		return false
	end
	return LineOfSight.wallAt(grid, ax, az, dx / len, dz / len, len) ~= nil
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
	local result = LineOfSight.detail(grid, ax, az, aEye, bx, bz, bEye, balance, blockers)
	return result
end

return LineOfSight
