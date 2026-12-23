--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Locomotion = require("../src/shared/Sim/Locomotion")
local Men = require("../src/shared/Sim/Men")
local Grid = require("../src/shared/Sim/Grid")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Steer = require("../src/shared/Sim/Steer")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function battle(regiments: { any }): any
	return Battle.new({ seed = 1, balance = B, regiments = regiments })
end

local function line(id: number, side: number, x: number, z: number, facing: number): any
	return { id = id, side = side, strength = 40, x = x, z = z, facing = facing }
end

local function run(s: any, ticks: number)
	for _ = 1, ticks do
		Battle.step(s)
	end
end

return function(t: TestKit.Kit)
	t.describe("Men (stage 2 item 11)", function()
		t.it("each man stands on his spot until the regiment moves", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			run(s, 5)
			local mean, most = Men.drift(s.regiments[1])
			t.expect(mean).toBeNear(0, 1e-6)
			t.expect(most).toBeNear(0, 1e-6)
		end)

		t.it("men lag behind a moving block a little, step off at their own moments, and arrive", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			run(s, 2)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 30, facing = 0 })
			run(s, 3) -- 0.3 s: some men have stepped off, some are still waiting
			local r = s.regiments[1]
			local spread = {}
			for slot, p in Men.positions(r) do
				spread[slot] = p.z
			end
			local lo, hi = math.huge, -math.huge
			for _, z in spread do
				lo, hi = math.min(lo, z), math.max(hi, z)
			end
			t.expect(hi - lo > 0.05).toBe(true) -- not one block
			local _, most = Men.drift(r)
			t.expect(most).toBeLessThan(6) -- they keep up
			run(s, 100)
			t.expect(r.move).toBe(nil)
			local mean = Men.drift(r)
			t.expect(mean).toBeLessThan(0.01)
		end)

		t.it("when men fall, the living walk to the closed-up spots instead of jumping", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			run(s, 2)
			local r = s.regiments[1]
			for slot = 1, 6 do
				r.alive[slot] = false
			end
			r.strength -= 6
			run(s, 1)
			local _, most = Men.drift(r)
			t.expect(most > 0.5).toBe(true) -- the spots moved; the men are on their way
			run(s, 50)
			local mean = Men.drift(r)
			t.expect(mean).toBeLessThan(0.01)
		end)

		t.it("a man well behind his spot runs to it; near it, he walks (Dec 23)", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			run(s, 2)
			local r = s.regiments[1]
			local near, far = (r.men :: any)[1], (r.men :: any)[2]
			near.x -= 2 -- a little off: walks back at the re-forming pace
			far.x -= 30 -- left far behind (a long line turning): runs
			local topNear, topFar = 0, 0
			for _ = 1, 10 do
				Battle.step(s)
				topNear = math.max(topNear, math.sqrt(near.vx ^ 2 + near.vz ^ 2))
				topFar = math.max(topFar, math.sqrt(far.vx ^ 2 + far.vz ^ 2))
			end
			t.expect(topNear <= Locomotion.cap(0) + 1e-6).toBe(true)
			t.expect(topFar > Locomotion.cap(0) + 1).toBe(true)
			t.expect(topFar <= Men.RUN_CAP + 1e-6).toBe(true)
		end)

		t.it("men keep room between them", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			run(s, 2)
			local r = s.regiments[1]
			-- Throw three men onto one spot; a step parts them.
			local men = r.men :: any
			for slot = 2, 4 do
				men[slot].x, men[slot].z = men[1].x, men[1].z
			end
			Men.step(r, 0.1, 0)
			local p = Men.positions(r)
			for a = 1, 4 do
				for b = a + 1, 4 do
					local d = RegimentSim.distance(p[a].x, p[a].z, p[b].x, p[b].z)
					t.expect(d > 0.3).toBe(true)
				end
			end
		end)

		-- Every tick, nobody stands inside anything; at the end everyone is on (or beside) his spot.
		local function walkThrough(s: any, ticks: number): number
			local r = s.regiments[1]
			local inside = 0
			for _ = 1, ticks do
				Battle.step(s)
				for _, p in Men.positions(r) do
					if Steer.blocked(s.steer, p.x, p.z) then
						inside += 1
					end
				end
			end
			return inside
		end

		t.it("item 11: a line marching through a tree goes round it, nobody inside, all arrive", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = { line(1, 1, 0, 0, 0) },
				obstacles = { { x = 1, z = 20, r = 1.3 }, { x = -11, z = 24, r = 1.3 } },
			})
			run(s, 2)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 45, facing = 0 })
			local inside = walkThrough(s, 200)
			t.expect(inside).toBe(0)
			local r = s.regiments[1]
			t.expect(r.move).toBe(nil)
			local mean, most = Men.drift(r)
			t.expect(mean).toBeLessThan(0.05)
			t.expect(most).toBeLessThan(0.5)
		end)

		t.it("item 11: a man whose spot is in a tree stands beside it", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = { line(1, 1, 0, 0, 0) },
				obstacles = { { x = 1.25, z = 30, r = 1.3 } }, -- on a front-rank spot at z 30
			})
			run(s, 2)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 30, facing = 0 })
			t.expect(walkThrough(s, 200)).toBe(0)
			local _, most = Men.drift(s.regiments[1])
			t.expect(most > 0.5).toBe(true) -- one man is beside his spot, not in the tree
			t.expect(most < 4).toBe(true)
		end)

		t.it("item 11: through a gap in a wall, nobody walks through the wall, all arrive", function()
			local grid = Grid.new(20, 20, 10, -100, -100)
			-- A wall of buildings across z = 30..40, with a 20-stud gap at x = -10..10.
			for i = 0, 19 do
				local x = -100 + i * 10 + 5
				if math.abs(x) > 10 then
					local ci, cj = Grid.cellAt(grid, x, 35)
					Grid.setCell(grid, ci :: number, cj :: number, "building")
				end
			end
			local s = Battle.new({ seed = 1, balance = B, regiments = { line(1, 1, 0, 0, 0) }, grid = grid })
			run(s, 2)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 70, facing = 0 })
			t.expect(walkThrough(s, 600)).toBe(0)
			local r = s.regiments[1]
			t.expect(r.move).toBe(nil)
			local mean = Men.drift(r)
			t.expect(mean).toBeLessThan(0.5)
		end)

		t.it("awkward ground: a wide line through a wood and round a building, nobody stuck or inside", function()
			-- A 200-stud line of 80 marches 140 studs: through a wood (trees about every 12 studs,
			-- seeded jitter) between z 30 and 70, then past a 20 x 20 building in its path at z 85-105.
			local grid = Grid.new(40, 40, 10, -200, -100)
			for _, x in { -5, 5 } do
				for _, z in { 90, 100 } do
					local ci, cj = Grid.cellAt(grid, x, z)
					Grid.setCell(grid, ci :: number, cj :: number, "building")
				end
			end
			local trees = {}
			for i = 0, 20 do
				for j = 0, 3 do
					local jx = Men.hash01(i, j, 1) * 6 - 3
					local jz = Men.hash01(i, j, 2) * 6 - 3
					table.insert(trees, { x = -120 + i * 12 + jx, z = 34 + j * 11 + jz, r = 1.3 })
				end
			end
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = { { id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 } },
				grid = grid,
				obstacles = trees,
			})
			run(s, 2)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 140, facing = 0 })
			local inside = walkThrough(s, 1200)
			t.expect(inside).toBe(0)
			local r = s.regiments[1]
			t.expect(r.move).toBe(nil) -- the regiment got there
			local mean, most = Men.drift(r)
			t.expect(mean).toBeLessThan(0.5) -- everyone arrived
			t.expect(most).toBeLessThan(2) -- nobody left stuck behind a tree or the building
		end)

		t.it("item 21: a man an officer walks into steps out of his way and back when he has gone", function()
			local s = Battle.new({ seed = 1, balance = B, regiments = { line(1, 1, 0, 0, 0) }, obstacles = {} })
			run(s, 2)
			local r = s.regiments[1]
			local man = (r.men :: any)[5]
			local x0, z0 = man.x, man.z
			s.steer.obstacles = { { x = x0, z = z0, r = 1.4 } } -- the officer stands on him
			run(s, 20)
			t.expect(Steer.blocked(s.steer, man.x, man.z)).toBe(false)
			s.steer.obstacles = {} -- he walks on
			run(s, 30)
			t.expect(RegimentSim.distance(man.x, man.z, x0, z0)).toBeLessThan(0.05)
		end)

		t.it("is deterministic: the same battle gives the same men", function()
			local function final(): string
				local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 60, math.pi) })
				Battle.order(s, 1, { kind = "Move", x = 10, z = 20, facing = 0 })
				run(s, 60)
				local out = {}
				for slot, p in Men.positions(s.regiments[1]) do
					table.insert(out, string.format("%d:%.4f,%.4f", slot, p.x, p.z))
				end
				table.sort(out)
				return table.concat(out, ";")
			end
			t.expect(final()).toBe(final())
		end)
	end)
end
