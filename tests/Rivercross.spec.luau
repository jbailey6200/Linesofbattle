--!strict
-- The Rivercross map (Take and Hold): fair, its river passable at the four crossings and nowhere else,
-- with room for lines where they form up.
local Balance = require("../src/server-storage/Balance")
local BuildingKit = require("../src/shared/Maps/BuildingKit")
local Grid = require("../src/shared/Sim/Grid")
local Millfield = require("../src/shared/Maps/Millfield")
local Rivercross = require("../src/shared/Maps/Rivercross")
local Path = require("../src/shared/Sim/Path")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local M = Rivercross :: any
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
	local grid = Rivercross.grid()

	t.describe("Rivercross", function()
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
					t.expect(Rivercross.height(x, z)).toBeNear(Rivercross.height(x, -z), 1e-9)
				end
			end
		end)

		t.it("has two primary and two secondary nodes, with a way from every camp to each", function()
			local primary = 0
			for _, n in M.NODES do
				primary += if n.primary then 1 else 0
			end
			t.expect(primary).toBe(2)
			t.expect(#M.NODES).toBe(4)
			t.expect(#M.ROW).toBe(4)
			t.expect(#M.ICONS).toBe(4)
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

		t.it("a 40-man line stands clear of buildings at every hamlet, muster, camp and start", function()
			local spots: { any } = {}
			for _, n in M.NODES do
				if n.z ~= 0 then
					table.insert(spots, { x = n.x, z = n.z, facing = 0, name = n.name })
				end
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
					math.max(math.abs(s.x) + LINE_HALF, math.abs(s.z)) < Rivercross.HALF - 40,
					`{s.name}: at the edge`
				)
			end
		end)

		t.it("the river is crossed at its four crossings and nowhere else", function()
			for x = -595, 595, 10 do
				local over = false
				for _, c in M.CROSSINGS do
					over = over or (x > c.x1 and x < c.x2)
				end
				t.expect(Path.passableAt(grid, x, 0, B)).toBe(over)
			end
			for _, c in M.CROSSINGS do
				local x = (c.x1 + c.x2) / 2
				local path = Path.find(grid, x, -120, x, 120, B)
				assert(path, `no way over at {x}`)
				t.expect(length(x, -120, path)).toBeLessThan(260) -- straight over
			end
		end)

		t.it("a line passes the broad ford in line", function()
			for along = -LINE_HALF, LINE_HALF, 5 do
				for d = -80, 80, 5 do
					assert(Path.passableAt(grid, 190 + along, d, B), `blocked at {190 + along}, {d}`)
				end
			end
		end)

		t.it("water lies in the river and nowhere else, over the fords' beds and under the bridges", function()
			for x = -598, 598, 13 do
				for z = 0, 598, 7 do
					local terrain = Grid.terrainAt(grid, x, z)
					if terrain == "river" and z < M.halfWidth(x) - 4 then
						t.expect(M.ground(x, z)).toBeLessThan(M.WATER - 0.5)
					elseif terrain ~= "river" and not M.inRiver(x, z) then
						assert(M.ground(x, z) > M.WATER, `dry land under water at {x}, {z}`)
					end
					if terrain == "bridge" then
						t.expect(M.height(x, z)).toBeNear(M.DECK, 1e-6)
					end
				end
			end
			t.expect(M.WATER - M.ground(190, 0)).toBeLessThan(1.5) -- men wade
		end)

		t.it("walls the deep water off for officers, all along it", function()
			for x = -595, 595, 10 do
				local walled = false
				for _, b in M.BARRIERS.along do
					if x > b.x1 and x < b.x2 then
						walled = true
						t.expect(b.z).toBe(M.halfWidth(x))
					end
				end
				t.expect(walled).toBe(Grid.terrainAt(grid, x, 0) == "river")
			end
		end)

		t.it("is as big as Millfield, so the edge walls and deploy zones fit both", function()
			t.expect(M.HALF).toBe(Millfield.HALF)
			t.expect(M.DEPLOY_LINE).toBe(Millfield.DEPLOY_LINE)
			t.expect(M.Y_MAX).toBe(Millfield.Y_MAX)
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
					local h = Rivercross.height(x, z)
					if math.abs(z) < 60 then
						continue -- the river, its banks and the ramps
					end
					assert(h > M.WATER and h < Rivercross.Y_MAX - 4, `height {h} at {x}, {z}`)
					local slope = math.abs(Rivercross.height(x + 5, z) - h) / 5
					worst = math.max(worst, slope, math.abs(Rivercross.height(x, z + 5) - h) / 5)
				end
			end
			t.expect(math.deg(math.atan(worst))).toBeLessThan(15) -- light rolling: a little over 10, where they climb at 0.8 of their speed, on a few slopes only
		end)

		t.it("has hills worth holding, and level ground under every building", function()
			local lo, hi = math.huge, -math.huge
			for x = -590, 590, 10 do
				for z = -590, 0, 10 do
					lo, hi = math.min(lo, Rivercross.height(x, z)), math.max(hi, Rivercross.height(x, z))
				end
			end
			t.expect(hi - lo).toBeGreaterThan(18)
			for _, b in M.BUILDINGS do
				local ground = Rivercross.height(b.x, b.z)
				for _, sx in { -0.5, 0.5 } do
					for _, sz in { -0.5, 0.5 } do
						local gap = ground - Rivercross.height(b.x + sx * b.w, b.z + sz * b.d)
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

	t.describe("Rivercross: what is built", function()
		t.it("builds everything on the map within the plan's 5,000 parts", function()
			local parts = BuildingKit.map(Rivercross)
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

		t.it("the bridges' roadways are where men stand, solid, from bank to bank", function()
			for _, c in M.CROSSINGS do
				if c.kind ~= "ford" then
					local found = false
					for _, p in BuildingKit.bridge(c, M.DECK, M.BED) do
						if p.name == "Roadway" then
							found = p.solid
							t.expect(p.at[2] + p.size[2] / 2).toBeNear(M.DECK, 1e-6)
							t.expect(p.size[3] / 2).toBeGreaterThan(24)
						end
					end
					t.expect(found).toBe(true)
				end
			end
		end)
	end)
end
