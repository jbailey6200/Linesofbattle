--!strict
--[[
	Path (bible 7.3, task 1.2): A* on the 10-stud grid, each cell costing its terrain (Balance.paths.cost;
	river and building cells are impassable), with uphill steps over 10° costing ×1.25. Eight
	neighbours, no corner cutting past an impassable cell. The path is then smoothed: a waypoint is
	skipped when the straight line to a later one stays on passable ground no dearer than the cells
	it replaces. Deterministic: ties in the open list break on cell index.

	Path.width measures the passable width across a direction, for the auto-column rule (a Line turns to
	Column on its own for bridges and gaps narrower than its front).
]]

local Grid = require("./Grid")
local SimTypes = require("./SimTypes")

type Balance = SimTypes.Balance
type Point = { x: number, z: number }

local Path = {}

-- Cost per stud of a cell, or nil when it can't be entered.
function Path.cellCost(grid: Grid.Grid, i: number, j: number, balance: Balance): number?
	if i < 0 or j < 0 or i >= grid.cols or j >= grid.rows then
		return nil
	end
	return balance.paths.cost[grid.terrain[Grid.index(grid, i, j)]]
end

function Path.passableAt(grid: Grid.Grid, x: number, z: number, balance: Balance): boolean
	local i, j = Grid.cellAt(grid, x, z)
	return i ~= nil and j ~= nil and Path.cellCost(grid, i, j, balance) ~= nil
end

-- Binary min-heap of { f, index } (ties broken by index, for determinism).
type Heap = { f: { number }, k: { number } }

local function less(h: Heap, a: number, b: number): boolean
	return h.f[a] < h.f[b] or (h.f[a] == h.f[b] and h.k[a] < h.k[b])
end

local function swap(h: Heap, a: number, b: number)
	h.f[a], h.f[b] = h.f[b], h.f[a]
	h.k[a], h.k[b] = h.k[b], h.k[a]
end

local function push(h: Heap, f: number, k: number)
	table.insert(h.f, f)
	table.insert(h.k, k)
	local i = #h.f
	while i > 1 do
		local p = i // 2
		if less(h, i, p) then
			swap(h, i, p)
			i = p
		else
			break
		end
	end
end

local function pop(h: Heap): number
	local top = h.k[1]
	local n = #h.f
	swap(h, 1, n)
	table.remove(h.f)
	table.remove(h.k)
	n -= 1
	local i = 1
	while true do
		local l, r, m = i * 2, i * 2 + 1, i
		if l <= n and less(h, l, m) then
			m = l
		end
		if r <= n and less(h, r, m) then
			m = r
		end
		if m == i then
			break
		end
		swap(h, i, m)
		i = m
	end
	return top
end

-- Every terrain class, as an array (Sim never iterates hash tables, for determinism).
local TERRAINS: { string } = { "open", "wood", "road", "ford", "river", "building", "sunken", "bridge" }

local NEIGHBOURS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

-- Cost of a step from cell a to neighbour b: distance × b's cost, × uphillCost when steep uphill.
local function stepCost(
	grid: Grid.Grid,
	ai: number,
	aj: number,
	bi: number,
	bj: number,
	cost: number,
	balance: Balance
): number
	local ax, az = Grid.cellCenter(grid, ai, aj)
	local bx, bz = Grid.cellCenter(grid, bi, bj)
	local dist = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	local rise = Grid.heightAt(grid, bx, bz) - Grid.heightAt(grid, ax, az)
	local c = dist * cost
	if rise / dist > math.tan(balance.paths.uphillDeg * math.pi / 180) then
		c *= balance.paths.uphillCost
	end
	return c
end

-- Raw A* over cell centers. Returns cell indices (1-based, start excluded), or nil if unreachable.
local function astar(grid: Grid.Grid, si: number, sj: number, ti: number, tj: number, balance: Balance): { number }?
	local cols = grid.cols
	local startK, goalK = Grid.index(grid, si, sj), Grid.index(grid, ti, tj)
	local g: { [number]: number } = { [startK] = 0 }
	local came: { [number]: number } = {}
	local closed: { [number]: boolean } = {}
	local heap: Heap = { f = {}, k = {} }
	local minCost = math.huge
	for _, name in TERRAINS do
		local c = balance.paths.cost[name]
		if c then
			minCost = math.min(minCost, c)
		end
	end
	local function h(i: number, j: number): number
		local dx, dz = math.abs(i - ti), math.abs(j - tj)
		return (math.max(dx, dz) + (math.sqrt(2) - 1) * math.min(dx, dz)) * grid.cell * minCost
	end
	push(heap, h(si, sj), startK)
	while #heap.f > 0 do
		local k = pop(heap)
		if k == goalK then
			local out: { number } = {}
			while k ~= startK do
				table.insert(out, 1, k)
				k = came[k]
			end
			return out
		end
		if not closed[k] then
			closed[k] = true
			local i, j = (k - 1) % cols, (k - 1) // cols
			for _, d in NEIGHBOURS do
				local ni, nj = i + d[1], j + d[2]
				local cost = Path.cellCost(grid, ni, nj, balance)
				-- No diagonal past a corner that is impassable or dearer than where the step lands.
				local diagonalOk = true
				if cost ~= nil and d[1] ~= 0 and d[2] ~= 0 then
					local c1 = Path.cellCost(grid, i + d[1], j, balance)
					local c2 = Path.cellCost(grid, i, j + d[2], balance)
					diagonalOk = c1 ~= nil and c2 ~= nil and c1 <= cost and c2 <= cost
				end
				if cost ~= nil and diagonalOk then
					local nk = Grid.index(grid, ni, nj)
					if not closed[nk] then
						local ng = g[k] + stepCost(grid, i, j, ni, nj, cost, balance)
						if g[nk] == nil or ng < g[nk] then
							g[nk] = ng
							came[nk] = k
							push(heap, ng + h(ni, nj), nk)
						end
					end
				end
			end
		end
	end
	return nil
end

-- Highest cost along a straight segment, sampled on the line and `clearance` studs either side
-- (so a shortcut can't clip the corner of a wood or a bank). nil if any sample is impassable.
local function segmentCost(grid: Grid.Grid, a: Point, b: Point, balance: Balance): number?
	local dx, dz = b.x - a.x, b.z - a.z
	local len = math.sqrt(dx * dx + dz * dz)
	local steps = math.max(1, math.ceil(len / balance.paths.smoothStep))
	local off = balance.paths.clearance
	local rx, rz = 0, 0
	if len > 0 then
		rx, rz = dz / len * off, -dx / len * off
	end
	local worst = 0
	for s = 0, steps do
		local t = s / steps
		for side = -1, 1 do
			local i, j = Grid.cellAt(grid, a.x + dx * t + rx * side, a.z + dz * t + rz * side)
			if i == nil or j == nil then
				return nil
			end
			local c = Path.cellCost(grid, i, j, balance)
			if c == nil then
				return nil
			end
			worst = math.max(worst, c)
		end
	end
	return worst
end

--[[
	A path from (sx, sz) to (tx, tz): smoothed waypoints in world space, ending exactly at the target.
	nil when the target can't be reached (or either end is impassable).
]]
function Path.find(grid: Grid.Grid, sx: number, sz: number, tx: number, tz: number, balance: Balance): { Point }?
	local si, sj = Grid.cellAt(grid, sx, sz)
	local ti, tj = Grid.cellAt(grid, tx, tz)
	if si == nil or sj == nil or ti == nil or tj == nil then
		return nil
	end
	if Path.cellCost(grid, ti, tj, balance) == nil then
		return nil
	end
	local cells = astar(grid, si, sj, ti, tj, balance)
	if cells == nil then
		return nil
	end
	-- Raw points: start, each cell center, the exact target.
	local raw: { Point } = { { x = sx, z = sz } }
	for n = 1, #cells - 1 do
		local k = cells[n]
		local cx, cz = Grid.cellCenter(grid, (k - 1) % grid.cols, (k - 1) // grid.cols)
		table.insert(raw, { x = cx, z = cz })
	end
	table.insert(raw, { x = tx, z = tz })

	-- Smooth: from each anchor, jump to the farthest point whose straight line is no dearer.
	local out: { Point } = {}
	local a = 1
	while a < #raw do
		local best = a + 1
		local worstOnPath = 0
		for b = a + 1, #raw do
			worstOnPath = math.max(worstOnPath, segmentCost(grid, raw[b - 1], raw[b], balance) or math.huge)
			local direct = segmentCost(grid, raw[a], raw[b], balance)
			if direct ~= nil and direct <= worstOnPath then
				best = b
			end
		end
		table.insert(out, raw[best])
		a = best
	end
	return out
end

-- Passable width (studs) across direction (dx, dz) at a point, measured up to maxHalf each side.
function Path.width(
	grid: Grid.Grid,
	x: number,
	z: number,
	dx: number,
	dz: number,
	maxHalf: number,
	balance: Balance
): number
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-9 then
		return maxHalf * 2
	end
	local rx, rz = dz / len, -dx / len
	local step = balance.paths.smoothStep
	local width = 0
	for _, side in { 1, -1 } do
		local d = step
		while d <= maxHalf and Path.passableAt(grid, x + rx * d * side, z + rz * d * side, balance) do
			d += step
		end
		width += d - step
	end
	return width + step
end

return Path
