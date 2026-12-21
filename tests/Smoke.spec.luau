--!strict
local Fixtures = require("./lib/Fixtures")
local Smoke = require("../src/shared/Sim/Smoke")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

return function(t: TestKit.Kit)
	t.describe("Smoke", function()
		t.it("puts a cloud 15 studs in front of the line, as wide as the line and 20 deep", function()
			local clouds = {}
			Smoke.add(clouds, 0, 0, 0, 100, 0, nil, B)
			local c = clouds[1]
			t.expect(c.cz).toBeNear(15)
			t.expect(c.halfWidth).toBe(50)
			t.expect(c.halfDepth).toBe(10)
		end)

		t.it("lasts 12 s, or 8 s in wind or rain, and drifts 1 stud/s with the wind", function()
			local clouds = {}
			Smoke.add(clouds, 0, 0, 0, 100, 0, nil, B)
			for i = 1, 119 do
				Smoke.update(clouds, 0.1, i * 0.1, nil, B)
			end
			t.expect(#clouds).toBe(1)
			Smoke.update(clouds, 0.1, 12, nil, B)
			t.expect(#clouds).toBe(0)
			local windy = { windX = 3, windZ = 0, shortSmoke = true }
			Smoke.add(clouds, 0, 0, 0, 100, 0, windy, B)
			for i = 1, 50 do
				Smoke.update(clouds, 0.1, i * 0.1, windy, B)
			end
			t.expect(clouds[1].cx).toBeNear(5, 1e-6)
			for i = 51, 80 do
				Smoke.update(clouds, 0.1, i * 0.1, windy, B)
			end
			t.expect(#clouds).toBe(0)
		end)

		t.it("costs ×0.85 per cloud on the shot's path, down to ×0.6", function()
			local clouds = {}
			t.expect(Smoke.factor(clouds, 0, 0, 0, 200, B)).toBe(1)
			Smoke.add(clouds, 0, 0, 0, 100, 0, nil, B)
			t.expect(Smoke.factor(clouds, 0, 0, 0, 200, B)).toBeNear(0.85)
			t.expect(Smoke.factor(clouds, 200, 0, 200, 200, B)).toBe(1) -- passes beside it
			for k = 1, 3 do
				Smoke.add(clouds, 0, 30 * k, 0, 100, 0, nil, B)
			end
			t.expect(Smoke.factor(clouds, 0, 0, 0, 200, B)).toBe(0.6)
		end)

		t.it("keeps at most 40 clouds, dropping the oldest", function()
			local clouds = {}
			for i = 1, 45 do
				Smoke.add(clouds, i, 0, 0, 10, i, nil, B)
			end
			t.expect(#clouds).toBe(40)
			t.expect(clouds[1].bornAt).toBe(6)
		end)
	end)
end
