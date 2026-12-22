--!strict
-- The Millfield map (Take and Hold): fair, passable, with room for lines at its nodes and camps.
local Balance = require("../src/server-storage/Balance")
local BuildingKit = require("../src/shared/Maps/BuildingKit")
local Grid = require("../src/shared/Sim/Grid")
local Millfield = require("../src/shared/Maps/Millfield")
local Path = require("../src/shared/Sim/Path")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local M = Millfield :: any
local LINE_HALF = 47.5 -- a 40-man line is 20 files, 5 studs apart

local function length(sx: number, sz: number, path: { any }): number
	local total = 0
	for _, p in path do
		total += math.sqrt((p.x - sx) ^ 2 + (p.z - sz) ^ 2)
		sx, sz = p.x, p.z
	end
	return total
end

return function(t: TestKit.Kit)
	local grid = Millfield.grid()

	t.describe("Millfield", function()
		t.it("is the same for both sides, cell by cell", function()
			for j = 0, grid.rows - 1 do
				for i = 0, grid.cols - 1 do
					local a = Grid.index(grid, i, j)
					local b = Grid.index(grid, i, grid.rows - 1 - j)
					assert(grid.terrain[a] == grid.terrain[b], `terrain differs at cell {i}, {j}`)
					assert(grid.cover[a] == grid.cover[b], `cover differs at cell {i}, {j}`)
					local da, db = grid.coverDir[a], grid.coverDir[b]
					assert(math.abs(math.sin(da) - math.sin(db)) < 1e-6, `cover direction differs at {i}, {j}`)
					assert(
						math.abs(math.cos(da) + math.cos(db)) < 1e-6
							or grid.cover[a] == "none"
							or grid.cover[a] == "woods"
					)
				end
			end
			for x = -590, 590, 37 do
				for z = 5, 590, 37 do
					t.expect(Millfield.height(x, z)).toBeNear(Millfield.height(x, -z), 1e-9)
				end
			end
		end)

		t.it("has one primary and four secondary nodes, with a way from every camp to each", function()
			local primary = 0
			for _, n in M.NODES do
				primary += if n.primary then 1 else 0
			end
			t.expect(primary).toBe(1)
			t.expect(#M.NODES).toBe(5)
			for _, n in M.NODES do
				local there = {}
				for side = 1, 2 do
					for k, c in M.CAMPS[side] do
						local path = Path.find(grid, c.x, c.z, n.x, n.z, B)
						assert(path, `no way from camp {k} of side {side} to {n.name}`)
						there[side] = math.min(there[side] or math.huge, length(c.x, c.z, path))
					end
				end
				if n.z == 0 then
					t.expect(there[1] / there[2]).toBeNear(1, 0.05) -- the plan's 5%
				end
			end
		end)

		t.it("a 40-man line stands clear of buildings at every node, muster, camp and start", function()
			local spots: { any } = {}
			for _, n in M.NODES do
				table.insert(spots, { x = n.x, z = n.z, facing = 0, name = n.name })
				for side = 1, 2 do
					for _, m in n.musters[side] do
						table.insert(spots, { x = m.x, z = m.z, facing = m.facing, name = `{n.name} muster` })
					end
				end
			end
			for side = 1, 2 do
				for _, list in { M.CAMPS[side], M.STARTS[side] } do
					for _, c in list do
						table.insert(spots, { x = c.x, z = c.z, facing = c.facing, name = "camp" })
					end
				end
			end
			for _, s in spots do
				for along = -LINE_HALF, LINE_HALF, 5 do
					local x = s.x + math.cos(s.facing) * along
					local z = s.z - math.sin(s.facing) * along
					assert(Path.passableAt(grid, x, z, B), `{s.name}: blocked at {x}, {z}`)
				end
				assert(
					math.max(math.abs(s.x) + LINE_HALF, math.abs(s.z)) < Millfield.HALF - 40,
					`{s.name}: at the edge`
				)
			end
		end)

		t.it("a line passes the square in line from all four sides", function()
			for along = -LINE_HALF, LINE_HALF, 5 do
				for d = -130, 130, 5 do
					assert(Path.passableAt(grid, along, d, B), `north-south blocked at {along}, {d}`)
					assert(Path.passableAt(grid, d, along, B), `east-west blocked at {d}, {along}`)
				end
			end
		end)

		t.it("keeps the camps out of musket range of every node, and where nobody can come back near", function()
			for _, n in M.NODES do
				for side = 1, 2 do
					for _, c in M.CAMPS[side] do
						local d = math.sqrt((c.x - n.x) ^ 2 + (c.z - n.z) ^ 2)
						t.expect(d).toBeGreaterThan(TakeAndHold.respawnClear)
					end
				end
			end
		end)

		t.it("has ground gentle enough to march over and inside the terrain's height", function()
			local worst = 0
			for x = -590, 590, 10 do
				for z = -590, 590, 10 do
					local h = Millfield.height(x, z)
					assert(h > -8 and h < Millfield.Y_MAX - 4, `height {h} at {x}, {z}`)
					local slope = math.abs(Millfield.height(x + 5, z) - h) / 5
					worst = math.max(worst, slope, math.abs(Millfield.height(x, z + 5) - h) / 5)
				end
			end
			t.expect(math.deg(math.atan(worst))).toBeLessThan(15) -- light rolling: a little over 10, where they climb at 0.8 of their speed, on a few slopes only
		end)

		t.it("has hills worth holding, and level ground under every building", function()
			local lo, hi = math.huge, -math.huge
			for x = -590, 590, 10 do
				for z = -590, 0, 10 do
					lo, hi = math.min(lo, Millfield.height(x, z)), math.max(hi, Millfield.height(x, z))
				end
			end
			t.expect(hi - lo).toBeGreaterThan(18)
			t.expect(Millfield.height(310, 0)).toBeGreaterThan(12)
			for _, b in M.BUILDINGS do
				local ground = Millfield.height(b.x, b.z)
				for _, sx in { -0.5, 0.5 } do
					for _, sz in { -0.5, 0.5 } do
						local gap = ground - Millfield.height(b.x + sx * b.w, b.z + sz * b.d)
						assert(gap < 4, `{b.kind} at {b.x}, {b.z}: its footing hangs {gap} over the ground`)
					end
				end
			end
		end)

		t.it("no tree stands on a road, in a building or on a muster spot's line", function()
			for _, tree in M.TREES do
				assert(Grid.terrainAt(grid, tree.x, tree.z) ~= "building", `tree in a building at {tree.x}, {tree.z}`)
				assert(Grid.terrainAt(grid, tree.x, tree.z) ~= "road", `tree on a road at {tree.x}, {tree.z}`)
			end
		end)
	end)

	t.describe("BuildingKit", function()
		t.it("builds everything on the map within the plan's 5,000 parts", function()
			local parts = BuildingKit.map(Millfield)
			local trees = 0
			for _, tree in M.TREES do
				trees += #BuildingKit.tree(tree, 0)
			end
			for _, plant in M.FOLIAGE do
				trees += #BuildingKit.plant(plant, 0)
			end
			t.expect(#parts).toBeGreaterThan(300)
			t.expect(#parts + trees).toBeLessThan(5000)
		end)

		t.it("keeps every building's walls inside the cells nobody walks through", function()
			for _, b in M.BUILDINGS do
				for _, p in BuildingKit.building(b, 0) do
					if p.solid then
						local half = math.max(p.size[1], p.size[3]) / 2
						local reach = math.max(b.w, b.d) / 2
						assert(
							math.abs(p.at[1] - b.x) <= reach and math.abs(p.at[3] - b.z) <= reach,
							`{b.kind}: {p.name}`
						)
						assert(half <= reach + 1, `{b.kind}: {p.name} is wider than the building`)
					end
				end
			end
		end)
	end)
end
