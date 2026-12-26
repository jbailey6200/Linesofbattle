--!strict
--[[
	Water (Jeremy, Dec 25: "There's a part of the river that is not supposed to be crossable but somehow
	the bot did and they were just underwater"): the deep river, for everything that moves without a path.

	Marches go by A* (Path), which never enters deep water. Charges, routs, men fighting hand to hand and a
	line's spots do not, so they ask here: is this point in the river, is there river between two points,
	and where is the bank. Fords and bridges are not water. Pure; a battle without a grid has none.
]]

local Grid = require("./Grid")

local Water = {}

Water.LOOK = 4 -- studs between the points looked at along a line
Water.EDGE = 0.5 -- studs: how far up the bank a man is put
Water.SEARCH = 12 -- cells: how far to look for a bank

-- Is (x, z) in deep water?
function Water.at(grid: Grid.Grid?, x: number, z: number): boolean
	return grid ~= nil and Grid.terrainAt(grid, x, z) == "river"
end

-- Is there deep water on the straight line from (ax, az) to (bx, bz)?
function Water.between(grid: Grid.Grid?, ax: number, az: number, bx: number, bz: number): boolean
	if grid == nil then
		return false
	end
	local dx, dz = bx - ax, bz - az
	local n = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / Water.LOOK))
	for k = 0, n do
		if Water.at(grid, ax + dx * k / n, az + dz * k / n) then
			return true
		end
	end
	return false
end

-- The point on dry ground (not in the river, not in a house) nearest to (x, z); (x, z) itself if it is out
-- of the water already, or if there is no bank within SEARCH cells.
function Water.bank(grid: Grid.Grid?, x: number, z: number): (number, number)
	if grid == nil or not Water.at(grid, x, z) then
		return x, z
	end
	local i, j = Grid.cellAt(grid, x, z)
	if i == nil or j == nil then
		return x, z
	end
	local cell = grid.cell
	local bestX, bestZ, best = x, z, math.huge
	for ring = 1, Water.SEARCH do
		if best <= ((ring - 1) * cell) ^ 2 then
			break -- every cell of this ring is farther off than the one found
		end
		for cj = math.max(j - ring, 0), math.min(j + ring, grid.rows - 1) do
			local edge = cj == j - ring or cj == j + ring
			for ci = i - ring, i + ring, if edge then 1 else ring * 2 do
				if ci >= 0 and ci < grid.cols then
					local t = grid.terrain[Grid.index(grid, ci, cj)]
					if t ~= "river" and t ~= "building" then
						local x0, z0 = grid.originX + ci * cell, grid.originZ + cj * cell
						local px = math.clamp(x, x0 + Water.EDGE, x0 + cell - Water.EDGE)
						local pz = math.clamp(z, z0 + Water.EDGE, z0 + cell - Water.EDGE)
						local d = (px - x) ^ 2 + (pz - z) ^ 2
						if d < best then
							bestX, bestZ, best = px, pz, d
						end
					end
				end
			end
		end
	end
	return bestX, bestZ
end

-- Where a man at (x, z) gets to on a step to (tx, tz): there, or along the bank, or no further.
function Water.step(grid: Grid.Grid?, x: number, z: number, tx: number, tz: number): (number, number)
	if not Water.at(grid, tx, tz) then
		return tx, tz
	end
	if Water.at(grid, x, z) then
		return Water.bank(grid, x, z) -- he was in it: out
	end
	if not Water.at(grid, tx, z) then
		return tx, z
	end
	if not Water.at(grid, x, tz) then
		return x, tz
	end
	return x, z
end

return Water
