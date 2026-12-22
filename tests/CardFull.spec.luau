--!strict
-- The card keeps the deployed strength while the regiment is down ("0 of 40 men", not "0 of 0").
local Card = require("../src/client/Render/Card")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Card full strength", function()
		t.it("keeps the full count when every man is gone", function()
			local v = Card.view({
				strength = 0,
				full = 40,
				morale = 100,
				moraleState = "Steady",
				reloadPhase = 255,
				disordered = false,
				braced = false,
			}, {}, 0)
			t.expect(v.men).toBe(0)
			t.expect(v.full).toBe(40)
			t.expect(v.strength).toBe(0)
		end)
	end)
end
