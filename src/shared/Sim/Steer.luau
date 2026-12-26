--!strict
--[[
	Steer (stage 2 item 11, "individual pathfinding"): one man's way round what's in his path. Used
	by the Sim's men (Men) and by the drawn men (RegimentView), so both take the same route.

	Cheap, and pure:
	- What blocks: round obstacles (tree trunks: x, z, r) and impassable grid cells (river,
	  building). A man is about MAN_RADIUS wide, so he keeps that far off them.
	- His spot inside an obstacle: he walks to the nearest free point instead (rings of 1 stud).
	- Walking: Locomotion moves him as usual; if that step or the point LOOK studs ahead is blocked,
	  the step is turned by the smallest angle (±25° steps, toward his goal first) that is free, so he
	  slides along or curves round. Nothing free: he waits where he is.
	- Stuck for STUCK_TIME seconds (still far off and barely moving): a short path on a 1-stud
	  lattice round the obstacle (breadth first, within a small box), followed waypoint by waypoint.
	  Only then, and only for him: no per-tick A* for everyone.
]]

local Grid = require("./Grid")
local Locomotion = require("./Locomotion")
local Water = require("./Water")

local Steer = {}

Steer.MAN_RADIUS = 0.7
Steer.LOOK = 2 -- studs ahead checked while walking
Steer.STUCK_TIME = 2
Steer.FREE_SEARCH = 10 -- studs: how far round a blocked spot to look for a free point
Steer.PATH_BOX = 14 -- studs: the half size of the box a stuck man's path is searched in

export type Obstacle = { x: number, z: number, r: number }
export type World = {
	obstacles: { Obstacle },
	grid: Grid.Grid?,
	-- The obstacles that can block a man in each NEAR_CELL square, so a map with woods costs a man
	-- no more than a map with a few trees.
	near: { [number]: { Obstacle } },
}
local NEAR_CELL = 8

local function nearKey(i: number, j: number): number
	return i * 100003 + j
end

function Steer.world(obstacles: { Obstacle }?, grid: Grid.Grid?): World
	local near: { [number]: { Obstacle } } = {}
	for _, o in obstacles or {} do
		local r = o.r + Steer.MAN_RADIUS
		for i = math.floor((o.x - r) / NEAR_CELL), math.floor((o.x + r) / NEAR_CELL) do
			for j = math.floor((o.z - r) / NEAR_CELL), math.floor((o.z + r) / NEAR_CELL) do
				local k = nearKey(i, j)
				near[k] = near[k] or {}
				table.insert(near[k], o)
			end
		end
	end
	return { obstacles = obstacles or {}, grid = grid, near = near }
end

-- True when a man standing at (x, z) would be inside something.
function Steer.blocked(w: World, x: number, z: number): boolean
	local list = w.near[nearKey(math.floor(x / NEAR_CELL), math.floor(z / NEAR_CELL))]
	if list then
		for _, o in list do
			local dx, dz = x - o.x, z - o.z
			local r = o.r + Steer.MAN_RADIUS
			if dx * dx + dz * dz < r * r then
				return true
			end
		end
	end
	local g = w.grid
	if g then
		local t = Grid.terrainAt(g, x, z)
		if t == "river" or t == "building" then
			return true
		end
	end
	return false
end

-- (x, z) if free, else the nearest free point found on rings of 1 stud (or (x, z) if none).
function Steer.freeNear(w: World, x: number, z: number): (number, number)
	if not Steer.blocked(w, x, z) then
		return x, z
	end
	if Water.at(w.grid, x, z) then
		-- A spot out in the river (a line drawn up along the bank): he stands on the bank.
		x, z = Water.bank(w.grid, x, z)
		if not Steer.blocked(w, x, z) then
			return x, z
		end
	end
	for ring = 1, Steer.FREE_SEARCH do
		local n = math.max(8, ring * 8)
		for k = 0, n - 1 do
			local a = k / n * 2 * math.pi
			local px, pz = x + math.cos(a) * ring, z + math.sin(a) * ring
			if not Steer.blocked(w, px, pz) then
				return px, pz
			end
		end
	end
	return x, z
end

-- A short path (waypoints) from (sx, sz) toward (tx, tz) on a 1-stud lattice, breadth first, or nil.
function Steer.path(w: World, sx: number, sz: number, tx: number, tz: number): { { x: number, z: number } }?
	local half = Steer.PATH_BOX
	local ox, oz = math.floor(sx) - half, math.floor(sz) - half
	local size = half * 2 + 1
	local function idx(i: number, j: number): number
		return j * size + i + 1
	end
	-- Aim at the free point nearest the goal inside the box.
	local gx = math.clamp(math.floor(tx + 0.5) - ox, 0, size - 1)
	local gz = math.clamp(math.floor(tz + 0.5) - oz, 0, size - 1)
	local si, sj = math.floor(sx + 0.5) - ox, math.floor(sz + 0.5) - oz
	local from: { [number]: number } = {}
	local queue = { idx(si, sj) }
	from[idx(si, sj)] = 0
	local head = 1
	local best, bestD = idx(si, sj), (si - gx) ^ 2 + (sj - gz) ^ 2
	local steps = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
	while head <= #queue do
		local k = queue[head]
		head += 1
		local i, j = (k - 1) % size, (k - 1) // size
		local d = (i - gx) ^ 2 + (j - gz) ^ 2
		if d < bestD then
			best, bestD = k, d
		end
		if d == 0 then
			break
		end
		for _, st in steps do
			local ni, nj = i + st[1], j + st[2]
			if ni >= 0 and nj >= 0 and ni < size and nj < size then
				local nk = idx(ni, nj)
				if from[nk] == nil and not Steer.blocked(w, ox + ni, oz + nj) then
					from[nk] = k
					table.insert(queue, nk)
				end
			end
		end
	end
	if best == idx(si, sj) then
		return nil
	end
	local out: { { x: number, z: number } } = {}
	local k = best
	while k ~= 0 and k ~= idx(si, sj) do
		local i, j = (k - 1) % size, (k - 1) // size
		table.insert(out, 1, { x = ox + i, z = oz + j })
		k = from[k]
	end
	return out
end

local function free(w: World, x: number, z: number, dx: number, dz: number): boolean
	return not Steer.blocked(w, x, z) and not Steer.blocked(w, x + dx * Steer.LOOK, z + dz * Steer.LOOK)
end

--[[
	Locomotion.step for a man in a world with obstacles: same arguments, same result (his speed).
	His state gains `path` (waypoints while getting unstuck) and `stuck` (seconds).
]]
function Steer.step(
	w: World,
	s: Locomotion.State,
	tx: number,
	tz: number,
	facing: number,
	dt: number,
	cap: number,
	delay: number
): number
	if #w.obstacles == 0 and w.grid == nil then
		return Locomotion.step(s, tx, tz, facing, dt, cap, delay)
	end
	local gx, gz = Steer.freeNear(w, tx, tz)
	-- Getting unstuck: follow the short path first.
	local path = s.path
	local aimX, aimZ = gx, gz
	if path then
		local p = path[1]
		while p and (s.x - p.x) ^ 2 + (s.z - p.z) ^ 2 < 0.6 do
			table.remove(path, 1)
			p = path[1]
		end
		if p then
			aimX, aimZ = p.x, p.z
		else
			s.path = nil
		end
	end
	local ox, oz = s.x, s.z
	local before = math.sqrt((gx - ox) ^ 2 + (gz - oz) ^ 2)
	-- Already inside something (an officer walked into him): he just walks out to his free point.
	local inside = Steer.blocked(w, ox, oz)
	local speed = Locomotion.step(s, aimX, aimZ, facing, dt, cap, if inside then 0 else delay)
	local mx, mz = s.x - ox, s.z - oz
	local len = math.sqrt(mx * mx + mz * mz)
	if len > 1e-6 and not inside then
		local ux, uz = mx / len, mz / len
		if not free(w, s.x, s.z, ux, uz) then
			-- Turn the step by the smallest free angle, toward the goal's side first.
			local toX, toZ = aimX - ox, aimZ - oz
			local side = if ux * toZ - uz * toX >= 0 then -1 else 1
			local moved = false
			for k = 1, 4 do
				for _, sign in { side, -side } do
					local a = sign * k * math.rad(25)
					local c, sn = math.cos(a), math.sin(a)
					local rx, rz = ux * c - uz * sn, ux * sn + uz * c
					local nx, nz = ox + rx * len, oz + rz * len
					if free(w, nx, nz, rx, rz) or (not Steer.blocked(w, nx, nz) and k == 4) then
						s.x, s.z = nx, nz
						s.vx, s.vz = rx * speed, rz * speed
						if s.mounted then
							s.yaw = math.atan2(rx, rz) -- a horse goes where it points
						end
						moved = true
						break
					end
				end
				if moved then
					break
				end
			end
			if not moved then
				s.x, s.z = ox, oz
				s.vx, s.vz = 0, 0
				speed = 0
			end
		end
	end
	-- Stuck: far from his goal and not getting closer.
	local after = math.sqrt((gx - s.x) ^ 2 + (gz - s.z) ^ 2)
	if after > 1 and before - after < 0.2 * cap * dt and s.wait <= 0 then
		local stuck = (s.stuck or 0) + dt
		s.stuck = stuck
		if stuck >= Steer.STUCK_TIME and s.path == nil then
			s.path = Steer.path(w, s.x, s.z, gx, gz)
			s.stuck = 0
		end
	else
		s.stuck = 0
	end
	return speed
end

return Steer
