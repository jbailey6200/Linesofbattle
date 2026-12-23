--!strict
--[[
	TestGround: the unit testing ground's map (workspace GameMode "UnitTest", Jeremy Dec 23). Flat open
	grass where the two sides start 250 studs apart across the middle (z = -125 and +125), with one
	small wood off to the west (+x) and one house off to the east (-x), both clear of the fighting
	ground in the middle so a unit can be walked into them on purpose.
	HillField's interface (HALF, TREES, obstacles, height, dirt, CAMPS) plus BUILDINGS, LINES, NODES
	(none) and grid, so MapService and MapBuilder build it with BuildingKit's pieces.
]]

local Grid = require("../Sim/Grid")

local TestGround = {}

TestGround.NAME = "TestGround"
TestGround.HALF = 400 -- the ground covers ±HALF studs on x and z
local CELL = 10

-- The wood: an ellipse of trees; its cells are "wood" for the battle (cover, slower going).
TestGround.WOOD = table.freeze({ x = 250, z = 0, rx = 45, rz = 55 })

-- One house, its rectangle on whole tens (the grid cells nobody walks through).
TestGround.BUILDINGS = table.freeze({
	{ kind = "house", x = -250, z = 0, w = 40, d = 20, yaw = 0, look = 1 },
})
TestGround.LINES = table.freeze({})
TestGround.NODES = table.freeze({})

-- Where a side comes back if it ever has camps (UnitTest gives the battle none: Reset instead).
TestGround.CAMPS = table.freeze({
	table.freeze({ { x = 0, z = -330, facing = 0 } }),
	table.freeze({ { x = 0, z = 330, facing = math.pi } }),
})

local function inWood(x: number, z: number, grow: number): boolean
	local w = TestGround.WOOD
	local dx, dz = (x - w.x) / (w.rx + grow), (z - w.z) / (w.rz + grow)
	return dx * dx + dz * dz <= 1
end

-- The trees: a loose grid with a little jitter, the three looks mixed (x, z, s, look).
local function plant(): { { x: number, z: number, s: number, look: number } }
	local out = {}
	local w = TestGround.WOOD
	for gx = w.x - w.rx, w.x + w.rx, 14 do
		for gz = w.z - w.rz, w.z + w.rz, 14 do
			local h = math.abs(math.sin(gx * 12.9898 + gz * 78.233) * 43758.5453) % 1
			local x, z = gx + (h - 0.5) * 8, gz + ((h * 7) % 1 - 0.5) * 8
			if inWood(x, z, -4) then
				table.insert(out, { x = x, z = z, s = 0.85 + h * 0.35, look = math.floor(h * 3) % 3 + 1 })
			end
		end
	end
	return out
end
TestGround.TREES = table.freeze(plant())
-- Nothing grows under them; set so MapService builds the trees with BuildingKit's pieces (MapBuilder.plants).
TestGround.FOLIAGE = table.freeze({})

function TestGround.obstacles(): { { x: number, z: number, r: number } }
	local out = {}
	for _, t in TestGround.TREES do
		table.insert(out, { x = t.x, z = t.z, r = 1.1 * t.s })
	end
	return out
end

-- Flat.
function TestGround.height(_x: number, _z: number): number
	return 0
end

function TestGround.dirt(_x: number, _z: number): number
	return 0
end

-- Heights, the wood and the house on 10-stud cells. A new one each call: the battle owns it.
function TestGround.grid(): Grid.Grid
	local n = TestGround.HALF * 2 / CELL
	local grid = Grid.new(n, n, CELL, -TestGround.HALF, -TestGround.HALF)
	Grid.setHeights(grid, TestGround.height)
	for j = 0, n - 1 do
		for i = 0, n - 1 do
			local x, z = Grid.cellCenter(grid, i, j)
			if inWood(x, z, 0) then
				Grid.setCell(grid, i, j, "wood", "woods")
			end
		end
	end
	for _, b in TestGround.BUILDINGS do
		local w, d = b.w, b.d -- along x and z, whichever way it faces (as Millfield)
		for j = 0, d / CELL - 1 do
			for i = 0, w / CELL - 1 do
				local ci, cj = Grid.cellAt(grid, b.x - w / 2 + (i + 0.5) * CELL, b.z - d / 2 + (j + 0.5) * CELL)
				if ci and cj then
					Grid.setCell(grid, ci, cj, "building", "none")
				end
			end
		end
	end
	return grid
end

return TestGround
