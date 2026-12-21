--!strict
local EventCodec = require("../src/shared/Net/EventCodec")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")
local Words = require("../src/client/Render/Words")

return function(t: TestKit.Kit)
	t.describe("Combat words (7B.20)", function()
		t.it("maps charge events, morale changes and the disordered flag to words in Strings", function()
			t.expect(Words.fromCharge("start")).toBe("Charge")
			t.expect(Words.fromCharge("braced")).toBe("Braced")
			t.expect(Words.fromCharge("faltered")).toBe("Faltered")
			t.expect(Words.fromCharge("bounce")).toBe("Disordered")
			t.expect(Words.fromCharge("impact")).toBe(nil)
			t.expect(Words.fromMorale("Shaken", "Broken")).toBe("Routing")
			t.expect(Words.fromMorale("Broken", "Shaken")).toBe("Rallied")
			t.expect(Words.fromMorale("Steady", "Shaken")).toBe(nil)
			t.expect(Words.fromFlags(0, 0x0100, 0x0100)).toBe("Disordered")
			t.expect(Words.fromFlags(0x0100, 0x0100, 0x0100)).toBe(nil)
			for _, key in { "Charge", "Braced", "Faltered", "Disordered", "Routing", "Rallied" } do
				t.expect(type((Strings.Words :: any)[key])).toBe("string")
			end
		end)

		t.it("shows at most one word per regiment per 2 s", function()
			local th: Words.Throttle = {}
			t.expect(Words.allow(th, 1, 10)).toBe(true)
			t.expect(Words.allow(th, 1, 11)).toBe(false)
			t.expect(Words.allow(th, 2, 11)).toBe(true)
			t.expect(Words.allow(th, 1, 12)).toBe(true)
		end)

		t.it("sends charge records through the BattleEvent codec", function()
			local b = EventCodec.encode({
				battleId = 3,
				tick = 77,
				records = { { kind = "Charge", regiment = 4, target = 9, what = "braced" } :: any },
			})
			local back = EventCodec.decode(b) :: any
			t.expect(back.records[1].kind).toBe("Charge")
			t.expect(back.records[1].regiment).toBe(4)
			t.expect(back.records[1].target).toBe(9)
			t.expect(back.records[1].what).toBe("braced")
		end)
	end)
end
