--!strict
-- Item 19: the reach and lock lines on the grass, and the card's Charging / Engaged.
local Card = require("../src/client/Render/Card")
local ChargeLines = require("../src/client/Render/ChargeLines")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Charge lines (item 19)", function()
		t.it("lays the reach and lock lines across the front, at their distances ahead", function()
			local segs = ChargeLines.segments(10, 20, 0, 100, 60, 30) -- facing +z
			t.expect(#segs).toBe(2)
			t.expect(segs[1].line).toBe("reach")
			t.expect(segs[1].az).toBeNear(80)
			t.expect(segs[1].bz).toBeNear(80)
			t.expect(math.abs(segs[1].bx - segs[1].ax)).toBeNear(100)
			t.expect(segs[2].line).toBe("lock")
			t.expect(segs[2].az).toBeNear(50)
			t.expect((segs[2].ax + segs[2].bx) / 2).toBeNear(10)
		end)

		t.it("shows near an enemy or while charging, and not otherwise", function()
			t.expect(ChargeLines.visible(90, 60, false, false)).toBe(true)
			t.expect(ChargeLines.visible(200, 60, false, false)).toBe(false)
			t.expect(ChargeLines.visible(200, 60, true, false)).toBe(true)
			t.expect(ChargeLines.visible(200, 60, false, true)).toBe(true)
		end)

		t.it("the card says Charging, then Engaged once locked and fighting", function()
			local base = {
				strength = 80,
				full = 80,
				morale = 100,
				moraleState = "Steady",
				reloadPhase = 255,
				disordered = false,
				braced = false,
			}
			t.expect(Card.view(base, {}, 0).stance).toBe(nil)
			local charging = table.clone(base) :: any
			charging.charging = true
			t.expect(Card.view(charging, {}, 0).stance).toBe("Charging")
			local engaged = table.clone(base) :: any
			engaged.locked = true
			engaged.inMelee = true
			t.expect(Card.view(engaged, {}, 0).stance).toBe("Engaged")
		end)
	end)
end
