--!strict
-- Range by man (Dec 22): a regiment fires when enemy men are within range of its men; each man
-- fires only at a mark within his range.
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local Fixtures = require("./lib/Fixtures")
local Rng = require("../src/shared/Sim/Rng")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance

return function(t: TestKit.Kit)
	t.describe("Range by man", function()
		t.it("reach is the gap from the front to the nearest men, not to the middle", function()
			local a = Fixtures.regiment(1, 1, 0, 0, 0)
			local facing = Fixtures.regiment(2, 2, 0, 80, math.pi)
			t.expect(Targeting.reach(a, facing)).toBeNear(80, 2)
			-- An enemy line beside, its end 80 studs off our right end: its middle is ~275 away.
			local beside = Fixtures.regiment(3, 2, 97.5 + 80 + 97.5, 0, 0)
			t.expect(Targeting.reach(a, beside)).toBeNear(75, 5) -- (each footprint reaches half a file past its end man)
		end)

		t.it("a line whose end is in range fires at it, though its middle is out of range", function()
			-- The enemy line runs straight away from our front: its nearest man 80 studs off, its
			-- centre about 180.
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 80, x = 0, z = 80 + 97.5, facing = math.pi / 2, holdFire = true },
				},
			})
			s.regiments[1].holdFacing = true
			for _ = 1, math.floor(30 / B.tickSeconds) do
				Battle.step(s)
			end
			t.expect(s.regiments[2].strength).toBeLessThan(80)
		end)

		t.it("men with no enemy man within range hold their shot", function()
			local rng = Rng.new(3)
			local target = Fixtures.regiment(2, 2, 0, 0, 0) -- 200 studs wide along x
			-- A shooter line facing the target from 140 studs, shifted far to the side: only its
			-- men near the target's end have anyone within 150 studs.
			local shooter = Fixtures.regiment(1, 1, 220, 140, math.pi)
			local r = Combat.volley(shooter, target, rng, B)
			t.expect(r.shooters > 0).toBe(true)
			t.expect(r.shooters < 60).toBe(true)
			local near = Combat.volley(Fixtures.regiment(3, 1, 0, 140, math.pi), target, rng, B)
			t.expect(near.shooters > r.shooters).toBe(true)
		end)
	end)
end
