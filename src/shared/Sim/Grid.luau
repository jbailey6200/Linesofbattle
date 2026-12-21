--!strict
--[[
	Grid (bible 12.4, 7B.3, 7B.4): the map's 10-stud cells. Heights are stored at cell corners and read
	with bilinear interpolation; each cell has a terrain class and a cover type, and linear cover
	(hedge, wall, earthwork) has an outward direction in radians (same convention as facing).
	Paths (A*) are in Path.luau.

	Baked maps arrive as `<Map>.grid.luau` (one buffer string per layer); tests build small grids with
	Grid.new and the setters below. Arrays only; cell (i, j) is index j * cols + i + 1.
]]

local Grid = {}

export type Terrain = "open" | "wood" | "road" | "ford" | "river" | "building" | "sunken" | "bridge"
export type CoverType = "none" | "hedge" | "wall" | "earthwork" | "woods" | "building" | "crops"

export type Grid = {
	cols: number,
	rows: number,
	cell: number,
	originX: number, -- world x of the grid's corner (cell 0, 0)
	originZ: number,
	heights: { number }, -- (cols + 1) * (rows + 1) corner heights
	terrain: { Terrain },
	cover: { CoverType },
	coverDir: { number }, -- outward direction of linear cover, radians
}

function Grid.new(cols: number, rows: number, cell: number?, originX: number?, originZ: number?): Grid
	local n = cols * rows
	return {
		cols = cols,
		rows = rows,
		cell = cell or 10,
		originX = originX or 0,
		originZ = originZ or 0,
		heights = table.create((cols + 1) * (rows + 1), 0),
		terrain = table.create(n, "open" :: Terrain),
		cover = table.create(n, "none" :: CoverType),
		coverDir = table.create(n, 0),
	}
end

-- Cell indices (0-based) of a world point, or nil outside the grid.
function Grid.cellAt(grid: Grid, x: number, z: number): (number?, number?)
	local i = math.floor((x - grid.originX) / grid.cell)
	local j = math.floor((z - grid.originZ) / grid.cell)
	if i < 0 or j < 0 or i >= grid.cols or j >= grid.rows then
		return nil, nil
	end
	return i, j
end

function Grid.index(grid: Grid, i: number, j: number): number
	return j * grid.cols + i + 1
end

-- World center of a cell.
function Grid.cellCenter(grid: Grid, i: number, j: number): (number, number)
	return grid.originX + (i + 0.5) * grid.cell, grid.originZ + (j + 0.5) * grid.cell
end

local function corner(grid: Grid, i: number, j: number): number
	i = math.clamp(i, 0, grid.cols)
	j = math.clamp(j, 0, grid.rows)
	return grid.heights[j * (grid.cols + 1) + i + 1]
end

function Grid.setCorner(grid: Grid, i: number, j: number, h: number)
	grid.heights[j * (grid.cols + 1) + i + 1] = h
end

-- Sets every corner from a function of world position.
function Grid.setHeights(grid: Grid, fn: (x: number, z: number) -> number)
	for j = 0, grid.rows do
		for i = 0, grid.cols do
			Grid.setCorner(grid, i, j, fn(grid.originX + i * grid.cell, grid.originZ + j * grid.cell))
		end
	end
end

-- Ground height at a world point (bilinear between corners; clamped at the edges).
function Grid.heightAt(grid: Grid, x: number, z: number): number
	local fx = (x - grid.originX) / grid.cell
	local fz = (z - grid.originZ) / grid.cell
	local i, j = math.floor(fx), math.floor(fz)
	local tx, tz = fx - i, fz - j
	local h00, h10 = corner(grid, i, j), corner(grid, i + 1, j)
	local h01, h11 = corner(grid, i, j + 1), corner(grid, i + 1, j + 1)
	local a = h00 + (h10 - h00) * tx
	local b = h01 + (h11 - h01) * tx
	return a + (b - a) * tz
end

function Grid.terrainAt(grid: Grid, x: number, z: number): Terrain
	local i, j = Grid.cellAt(grid, x, z)
	if i == nil or j == nil then
		return "open"
	end
	return grid.terrain[Grid.index(grid, i, j)]
end

-- Cover type and outward direction of the cell at a world point.
function Grid.coverAt(grid: Grid, x: number, z: number): (CoverType, number)
	local i, j = Grid.cellAt(grid, x, z)
	if i == nil or j == nil then
		return "none", 0
	end
	local k = Grid.index(grid, i, j)
	return grid.cover[k], grid.coverDir[k]
end

function Grid.setCell(grid: Grid, i: number, j: number, terrain: Terrain?, cover: CoverType?, dir: number?)
	local k = Grid.index(grid, i, j)
	if terrain then
		grid.terrain[k] = terrain
	end
	if cover then
		grid.cover[k] = cover
		grid.coverDir[k] = dir or 0
	end
end

return Grid
