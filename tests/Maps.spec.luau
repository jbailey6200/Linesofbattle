--!strict
-- What every newer Take and Hold map must be (Ridge, Pinewood, FrozenLake): fair, passable, with room
-- for lines where they form up, gentle ground, few enough parts. Millfield and Rivercross have their own.
local Balance = require("../src/server-storage/Balance")
local BuildingKit = require("../src/shared/Maps/BuildingKit")
local FrozenLake = require("../src/shared/Maps/FrozenLake")
local Grid = require("../src/shared/Sim/Grid")
local HoldModel = require("../src/client/UI/HoldModel")
local Millfield = require("../src/shared/Maps/Millfield")
local Path = require("../src/shared/Sim/Path")
local Pinewood = require("../src/shared/Maps/Pinewood")
local Ridge = require("../src/shared/Maps/Ridge")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local LINE_HALF = 47.5 -- a 40-man line is 20 files, 5 studs apart

return function(t: TestKit.Kit)
	for _, map in { Ridge, Pinewood, FrozenLake } :: { any } do
		local grid = map.grid()
		t.describe(map.NAME, function()
			t.it("is the same for both sides, cell by cell", function()
				for j = 0, grid.rows - 1 do
					for i = 0, grid.cols - 1 do
						local a, b = Grid.index(grid, i, j), Grid.index(grid, i, grid.rows - 1 - j)
						assert(grid.terrain[a] == grid.terrain[b], `terrain differs at cell {i}, {j}`)
						assert(grid.cover[a] == grid.cover[b], `cover differs at cell {i}, {j}`)
					end
				end
				for x = -590, 590, 37 do
					for z = 5, 590, 37 do
						t.expect(map.height(x, z)).toBeNear(map.height(x, -z), 1e-9)
						t.expect(map.dirt(x, z)).toBe(map.dirt(x, -z))
					end
				end
			end)

			t.it("is as big as Millfield, so the edge walls and deploy zones fit it", function()
				t.expect(map.HALF).toBe(Millfield.HALF)
				t.expect(map.DEPLOY_LINE).toBe(Millfield.DEPLOY_LINE)
			end)

			t.it("has a badge for each node, a primary one, and a way from every camp to each", function()
				HoldModel.use(map)
				local primary = 0
				t.expect(#map.ROW).toBe(#map.NODES)
				for _, n in map.NODES do
					primary += if n.primary then 1 else 0
					t.expect(table.find(map.ROW, n.id) ~= nil and map.ICONS[n.id] ~= nil).toBe(true)
					for side = 1, 2 do
						for k, c in map.CAMPS[side] do
							assert(Path.find(grid, c.x, c.z, n.x, n.z, B), `no way from camp {k} to {n.name}`)
							t.expect(math.sqrt((c.x - n.x) ^ 2 + (c.z - n.z) ^ 2))
								.toBeGreaterThan(TakeAndHold.respawnClear)
						end
					end
				end
				t.expect(primary).toBe(1)
				HoldModel.use(Millfield)
			end)

			t.it("a 40-man line stands clear of buildings and woods at every node, muster, camp and start", function()
				local spots: { any } = {}
				for _, n in map.NODES do
					table.insert(spots, { x = n.x, z = n.z, facing = 0, name = n.name })
					for side = 1, 2 do
						for _, m in n.musters[side] do
							table.insert(spots, { x = m.x, z = m.z, facing = m.facing, name = `{n.name} muster` })
						end
					end
				end
				for side = 1, 2 do
					for _, list in { map.CAMPS[side], map.STARTS[side] } do
						for _, c in list do
							table.insert(spots, { x = c.x, z = c.z, facing = c.facing, name = "camp" })
						end
					end
				end
				for _, s in spots do
					for along = -LINE_HALF, LINE_HALF, 5 do
						local x, z = s.x + math.cos(s.facing) * along, s.z - math.sin(s.facing) * along
						assert(Path.passableAt(grid, x, z, B), `{s.name}: blocked at {x}, {z}`)
						assert(Grid.terrainAt(grid, x, z) ~= "wood", `{s.name}: in the woods at {x}, {z}`)
					end
				end
			end)

			t.it("has ground gentle enough to march over, and level under every building", function()
				local worst = 0
				for x = -590, 590, 10 do
					for z = -590, 0, 10 do
						local h = map.height(x, z)
						assert(h > -8 and h < map.Y_MAX - 4, `height {h} at {x}, {z}`)
						worst = math.max(
							worst,
							math.abs(map.height(x + 5, z) - h) / 5,
							math.abs(map.height(x, z + 5) - h) / 5
						)
					end
				end
				t.expect(math.deg(math.atan(worst))).toBeLessThan(16)
				for _, b in map.BUILDINGS do
					for _, sx in { -0.5, 0.5 } do
						for _, sz in { -0.5, 0.5 } do
							local gap = map.height(b.x, b.z) - map.height(b.x + sx * b.w, b.z + sz * b.d)
							assert(gap < 4, `{b.kind} at {b.x}, {b.z}: its footing hangs {gap} over the ground`)
						end
					end
				end
			end)

			t.it("plants no tree on a road or in a building, and stays within 5,000 parts", function()
				local count = #BuildingKit.map(map)
				for _, tree in map.TREES do
					local ground = Grid.terrainAt(grid, tree.x, tree.z)
					assert(ground ~= "building" and ground ~= "road", `tree on a {ground} at {tree.x}, {tree.z}`)
					count += #BuildingKit.tree(tree, 0)
				end
				for _, plant in map.FOLIAGE do
					count += #BuildingKit.plant(plant, 0)
				end
				t.expect(count).toBeLessThan(5000)
			end)
		end)
	end

	t.describe("What each map is for", function()
		t.it("the Ridge hides each side from the other", function()
			t.expect(Ridge.height(0, 0) - Ridge.height(0, -260)).toBeGreaterThan(15)
		end)

		t.it("a line marches down every lane of Pinewood, and the lanes run through woods", function()
			local grid = Pinewood.grid()
			for d = -430, 430, 10 do
				for along = -LINE_HALF, LINE_HALF, 5 do
					assert(Grid.terrainAt(grid, along, d) ~= "wood", `the middle lane is wooded at {along}, {d}`)
				end
			end
			for d = -330, 330, 10 do
				for along = -LINE_HALF, LINE_HALF, 5 do
					assert(Grid.terrainAt(grid, d, along) ~= "wood", `the cross lane is wooded at {d}, {along}`)
				end
			end
			local wood = 0
			for _, terrain in grid.terrain do
				wood += if terrain == "wood" then 1 else 0
			end
			t.expect(wood / #grid.terrain).toBeGreaterThan(0.3)
		end)

		t.it("the lake's ice is slow and level, and its island dry", function()
			local grid = FrozenLake.grid()
			t.expect(Grid.terrainAt(grid, 180, 0)).toBe("ford")
			t.expect(Grid.terrainAt(grid, 0, 100)).toBe("ford")
			t.expect(Grid.terrainAt(grid, 0, 0)).toBe("open")
			t.expect(Grid.terrainAt(grid, 300, 0)).toBe("open")
			t.expect(FrozenLake.height(180, 5)).toBeNear(FrozenLake.height(0, 100), 0.05)
		end)
	end)
end
