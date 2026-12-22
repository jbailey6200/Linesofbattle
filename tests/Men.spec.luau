--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Men = require("../src/shared/Sim/Men")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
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
