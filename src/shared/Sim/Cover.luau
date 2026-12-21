--!strict
--[[
	Cover (bible 7B.4)
	Hits taken: hedge or fence ×0.75, stone wall ×0.5, earthwork ×0.45 (these three only against fire
	from within ±70° of their outward direction), woods ×0.6 and building ×0.35 (every direction),
	crops ×1.0. Each living man looks up the cover of his own cell, or of the cell 5 studs toward the
	attacker (a man standing just behind a hedge line is behind it even if the line runs along a cell
	edge). The regiment's cover is the average over its living men, so half behind a wall gets half.
	While at least half the men are covered against the attacker, fire costs morale ×0.7.

	Line-up snap: a move that ends within 15 studs of a hedge or wall, with its facing within 45° of the
	cover's outward direction, snaps the front to 2 studs behind the cover, facing outward.
	Garrisons (buildings as a formation) come with the village objectives.
]]

local Formations = require("./Formations")
local Grid = require("./Grid")
local SimTypes = require("./SimTypes")

type Balance = SimTypes.Balance
type Vec2 = Formations.Vec2

local Cover = {}

local LINEAR: { [string]: boolean } = { hedge = true, wall = true, earthwork = true }

-- Hits-taken multiplier for one man at (x, z) against fire coming from (ax, az).
function Cover.forMan(grid: Grid.Grid, x: number, z: number, ax: number, az: number, balance: Balance): number
	local dx, dz = ax - x, az - z
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		return 1
	end
	local toward = math.atan2(dx, dz)
	local half = balance.cover.arcDeg * math.pi / 180
	local best = 1
	local step = balance.cover.lookAhead
	for _, p in { { x, z }, { x + dx / len * step, z + dz / len * step } } do
		local kind, dir = Grid.coverAt(grid, p[1], p[2])
		local mult = balance.cover.taken[kind] or 1
		if LINEAR[kind] then
			local off = math.abs((toward - dir + math.pi) % (2 * math.pi) - math.pi)
			if off > half then
				mult = 1
			end
		end
		best = math.min(best, mult)
	end
	return best
end

--[[
	Regiment cover against an attacker: (average multiplier over living men, share of men covered).
	positions are the target's world positions keyed by slot; slots 1..count are checked.
]]
function Cover.forRegiment(
	grid: Grid.Grid?,
	positions: { [number]: Vec2 },
	count: number,
	ax: number,
	az: number,
	balance: Balance
): (number, number)
	if grid == nil then
		return 1, 0
	end
	local sum, n, covered = 0, 0, 0
	for i = 1, count do
		local p = positions[i]
		if p then
			local m = Cover.forMan(grid, p.x, p.z, ax, az, balance)
			sum += m
			n += 1
			if m < 1 then
				covered += 1
			end
		end
	end
	if n == 0 then
		return 1, 0
	end
	return sum / n, covered / n
end

-- Morale multiplier for fire on a regiment with this share of its men covered.
function Cover.moraleMult(coveredShare: number, balance: Balance): number
	return if coveredShare >= 0.5 then balance.cover.moraleMult else 1
end

--[[
	Line-up snap for a move order ending at (x, z) with `facing`. Returns the adjusted
	(x, z, facing), or the inputs unchanged when no hedge or wall qualifies.
]]
function Cover.snap(grid: Grid.Grid?, x: number, z: number, facing: number, balance: Balance): (number, number, number)
	if grid == nil then
		return x, z, facing
	end
	local c = balance.cover
	local reach = math.ceil(c.snapDistance / grid.cell)
	local ci, cj = Grid.cellAt(grid, x, z)
	if ci == nil or cj == nil then
		return x, z, facing
	end
	local bestD, bx, bz, bf = math.huge, x, z, facing
	for j = cj - reach, cj + reach do
		for i = ci - reach, ci + reach do
			if i >= 0 and j >= 0 and i < grid.cols and j < grid.rows then
				local k = Grid.index(grid, i, j)
				local kind = grid.cover[k]
				if kind == "hedge" or kind == "wall" then
					local dir = grid.coverDir[k]
					local off = math.abs((facing - dir + math.pi) % (2 * math.pi) - math.pi)
					if off <= c.snapFacingDeg * math.pi / 180 then
						-- The cover line runs through the cell center, across its outward direction.
						local cx, cz = Grid.cellCenter(grid, i, j)
						local fx, fz = math.sin(dir), math.cos(dir)
						local along = (x - cx) * fz - (z - cz) * fx -- distance along the line
						local px, pz = cx + fz * along, cz - fx * along
						local d = math.sqrt((px - x) ^ 2 + (pz - z) ^ 2)
						if d <= c.snapDistance and d < bestD then
							bestD = d
							bx, bz, bf = px - fx * c.snapBehind, pz - fz * c.snapBehind, dir
						end
					end
				end
			end
		end
	end
	return bx, bz, bf
end

return Cover
