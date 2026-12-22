--!strict
-- Item 9: musket ball trails.
local ShotTrails = require("../src/client/Render/ShotTrails")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Shot trails (item 9)", function()
		t.it("the same seed gives every client the same misses", function()
			local a, b = ShotTrails.rng(1234), ShotTrails.rng(1234)
			for _ = 1, 20 do
				local ax, az = ShotTrails.miss(a, 0, 0, 0, math.rad(6), 80)
				local bx, bz = ShotTrails.miss(b, 0, 0, 0, math.rad(6), 80)
				t.expect(ax).toBe(bx)
				t.expect(az).toBe(bz)
			end
		end)

		t.it("a tighter spread (a veteran regiment) lands its misses closer to the line of fire", function()
			local function side(spread: number): number
				local r = ShotTrails.rng(7)
				local sum = 0
				for _ = 1, 400 do
					local x, z = ShotTrails.miss(r, 0, 0, 0, spread, 80)
					sum += math.abs(math.atan2(x, z))
				end
				return sum / 400
			end
			t.expect(side(math.rad(3)) < 0.6 * side(math.rad(8))).toBe(true)
		end)

		t.it("misses come down short of, among and beyond the enemy", function()
			local r = ShotTrails.rng(99)
			local short, long = 0, 0
			for _ = 1, 400 do
				local _, _, d = ShotTrails.miss(r, 0, 0, 0, math.rad(5), 80)
				if d < 80 then
					short += 1
				else
					long += 1
				end
				t.expect(d > 30 and d < 220).toBe(true)
			end
			t.expect(short > 40 and long > 200).toBe(true)
		end)

		t.it("finds how close a ball passes the camera", function()
			local d, at = ShotTrails.closest(0, 4, 0, 0, 4, 100, 3, 4, 50)
			t.expect(d).toBeNear(3, 1e-6)
			t.expect(at).toBeNear(0.5, 1e-6)
		end)
	end)
end
