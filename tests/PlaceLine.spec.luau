--!strict
-- Take and Hold: the ghost line of my place in the AI's line, and when I count as on it.
local PlaceLine = require("../src/client/Render/PlaceLine")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Place line (Take and Hold)", function()
		t.it("lays the line across the place, centred on it, and ticks pointing ahead", function()
			local segs = PlaceLine.segments(10, 20, 0, 40) -- facing +z
			t.expect(#segs).toBe(3)
			local line = segs[1]
			t.expect(line.tick).toBe(false)
			t.expect(line.az).toBeNear(20)
			t.expect(line.bz).toBeNear(20)
			t.expect(math.abs(line.bx - line.ax)).toBeNear(40)
			t.expect((line.ax + line.bx) / 2).toBeNear(10)
			for k = 2, 3 do
				local tick = segs[k]
				t.expect(tick.tick).toBe(true)
				t.expect(tick.bz - tick.az).toBeNear(PlaceLine.TICK)
				t.expect(tick.bx - tick.ax).toBeNear(0)
			end
		end)

		t.it("turns with the facing", function()
			local line = PlaceLine.segments(0, 0, math.pi / 2, 20)[1] -- facing +x: the line runs along z
			t.expect(line.ax).toBeNear(0)
			t.expect(line.bx).toBeNear(0)
			t.expect(math.abs(line.bz - line.az)).toBeNear(20)
		end)

		t.it("is as wide as the regiment is drawn, and never too narrow to see", function()
			t.expect(PlaceLine.width(80, nil, 5)).toBeNear(39 * 5)
			t.expect(PlaceLine.width(80, 1.5, 5)).toBeNear(39 * 5 * 1.5)
			t.expect(PlaceLine.width(2, nil, 5)).toBeNear(PlaceLine.MIN_WIDTH)
		end)

		t.it("counts me on my place only near it and facing about its way", function()
			t.expect(PlaceLine.onPlace(0, 0, 0, 3, 3, 0.2)).toBe(true)
			t.expect(PlaceLine.onPlace(0, 0, 0, 10, 0, 0)).toBe(false)
			t.expect(PlaceLine.onPlace(0, 0, 0, 0, 0, math.pi)).toBe(false)
			-- Across 0: 350 degrees and 10 degrees are 20 apart.
			t.expect(PlaceLine.onPlace(0, 0, math.rad(350), 0, 0, math.rad(10))).toBe(true)
			t.expect(PlaceLine.turn(math.rad(350), math.rad(10))).toBeNear(math.rad(20))
		end)
	end)
end
