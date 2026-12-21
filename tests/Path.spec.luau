--!strict
local Battle = require("../src/shared/Sim/Battle")
local Collisions = require("../src/shared/Sim/Collisions")
local Fixtures = require("./lib/Fixtures")
local Grid = require("../src/shared/Sim/Grid")
local Movement = require("../src/shared/Sim/Movement")
local Path = require("../src/shared/Sim/Path")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

--[[
	The task 1.2 test map, 400 × 400 studs (x and z from -200 to 200):
	  a wood block x -40..40, z 0..80; a river across z 100..120, crossable only at a 20-stud bridge
	  at x -10..10.
]]
local function testMap(): Grid.Grid
	local g = Grid.new(40, 40, 10, -200, -200)
	for j = 20, 27 do
		for i = 16, 23 do
			Grid.setCell(g, i, j, "wood", "woods")
		end
	end
	for j = 30, 31 do
		for i = 0, 39 do
			Grid.setCell(g, i, j, if i == 19 or i == 20 then "bridge" else "river")
		end
	end
	return g
end

local function terrainAlong(g: Grid.Grid, points: { any }, sx: number, sz: number): { [string]: boolean }
	local seen: { [string]: boolean } = {}
	local px, pz = sx, sz
	for _, p in points do
		local dx, dz = p.x - px, p.z - pz
		local len = math.sqrt(dx * dx + dz * dz)
		for s = 0, math.ceil(len) do
			local t = if len > 0 then s / math.ceil(len) else 0
			seen[Grid.terrainAt(g, px + dx * t, pz + dz * t)] = true
		end
		px, pz = p.x, p.z
	end
	return seen
end

return function(t: TestKit.Kit)
	t.describe("Path (A*)", function()
		t.it("goes straight over open ground in one smoothed leg", function()
			local g = Grid.new(40, 40, 10, -200, -200)
			local path = Path.find(g, -150, -150, 150, 120, B) :: { any }
			t.expect(#path).toBe(1)
			t.expect(path[1].x).toBe(150)
			t.expect(path[1].z).toBe(120)
		end)

		t.it("walks around the wood and crosses the river only at the bridge", function()
			local g = testMap()
			local path = Path.find(g, 0, -100, 0, 180, B) :: { any }
			t.expect(path ~= nil).toBe(true)
			local seen = terrainAlong(g, path, 0, -100)
			t.expect(seen.wood).toBe(nil)
			t.expect(seen.river).toBe(nil)
			t.expect(seen.bridge).toBe(true)
		end)

		t.it("returns nil when the target can't be reached, and is deterministic", function()
			local g = testMap()
			t.expect(Path.find(g, 0, -100, 50, 110, B)).toBe(nil) -- in the river
			local a = Path.find(g, -100, -150, 30, 170, B) :: { any }
			local b = Path.find(g, -100, -150, 30, 170, B) :: { any }
			t.expect(a).toEqual(b)
		end)

		t.it("measures the passable width across a direction", function()
			local g = testMap()
			t.expect(Path.width(g, 0, 110, 0, 1, 60, B)).toBeNear(20, 2.6)
			t.expect(Path.width(g, 0, -100, 0, 1, 60, B)).toBeGreaterThan(100)
		end)
	end)

	t.describe("Movement on the map", function()
		t.it("a regiment walks around the wood and over the bridge in column, then forms line again", function()
			local state = Battle.new({
				seed = 1,
				balance = B,
				grid = testMap(),
				regiments = { { id = 1, side = 1, strength = 80, x = 0, z = -100, facing = 0 } },
			})
			Battle.order(state, 1, { kind = "Move", x = 0, z = 180 })
			local formations: { string } = {}
			local onBridgeAs: { [string]: boolean } = {}
			local inWood = false
			local r = Battle.regiment(state, 1) :: any
			for _ = 1, 1500 do
				for _, e in Battle.step(state) do
					if e.kind == "Formation" then
						table.insert(formations, `{e.formation}{if e.auto then " (auto)" else ""}`)
					end
				end
				local kind = Grid.terrainAt(state.grid :: any, r.x, r.z)
				if kind == "bridge" then
					onBridgeAs[r.formation] = true
				elseif kind == "wood" then
					inWood = true
				end
			end
			t.expect(onBridgeAs.Column).toBe(true)
			t.expect(onBridgeAs.Line).toBe(nil)
			t.expect(inWood).toBe(false)
			t.expect(formations[1]).toBe("Column (auto)")
			t.expect(formations[#formations]).toBe("Line")
			t.expect(r.formation).toBe("Line")
			t.expect(r.z).toBeNear(180, 0.5)
		end)

		t.it("moves at half speed in woods and ×0.8 up a slope over 10°", function()
			local g = Grid.new(40, 40, 10, -200, -200)
			for j = 0, 39 do
				for i = 0, 39 do
					Grid.setCell(g, i, j, "wood")
				end
			end
			local r = Fixtures.regiment(1, 1, 0, 0, 0)
			t.expect(Movement.terrainMult(g, r, 0, B)).toBe(0.5)
			local hill = Grid.new(40, 40, 10, -200, -200)
			Grid.setHeights(hill, function(_x: number, z: number): number
				return z * 0.3 -- about 17°
			end)
			t.expect(Movement.terrainMult(hill, r, 0, B)).toBeNear(0.8)
			t.expect(Movement.terrainMult(hill, r, math.pi, B)).toBe(1) -- downhill
		end)
	end)

	t.describe("Collisions", function()
		t.it("two friendly regiments sent to the same spot end up side by side, not overlapping", function()
			local state = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 80, x = -60, z = 0, facing = 0 },
					{ id = 2, side = 1, strength = 80, x = 60, z = 0, facing = 0 },
				},
			})
			Battle.order(state, 1, { kind = "Move", x = 0, z = 60, facing = 0 })
			Battle.order(state, 2, { kind = "Move", x = 0, z = 60, facing = 0 })
			for _ = 1, 600 do
				Battle.step(state)
			end
			local a, b = Battle.regiment(state, 1) :: any, Battle.regiment(state, 2) :: any
			local depth = Collisions.overlap(Targeting.footprint(a), Targeting.footprint(b))
			t.expect(depth <= 1e-6).toBe(true)
		end)

		t.it("finds the overlap of two boxes along the shallowest axis", function()
			local a = { cx = 0, cz = 0, halfWidth = 10, halfDepth = 2, facing = 0 }
			local b = { cx = 18, cz = 0, halfWidth = 10, halfDepth = 2, facing = 0 }
			local depth, nx, nz = Collisions.overlap(a, b)
			t.expect(depth).toBeNear(2)
			t.expect(nx).toBeNear(1)
			t.expect(nz).toBeNear(0)
			local far = { cx = 30, cz = 0, halfWidth = 10, halfDepth = 2, facing = 0 }
			t.expect((Collisions.overlap(a, far))).toBe(0)
		end)
	end)
end
