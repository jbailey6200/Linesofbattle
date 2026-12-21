--!strict
local EventCodec = require("../src/shared/Net/EventCodec")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")
local Card = require("../src/client/Render/Card")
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

		t.it("puts ENFILADE! on the shooter and FLANKED! on the target from a flank, and IN COVER", function()
			local front = Words.fromFire(1, 2, "Front", 0, false)
			t.expect(#front).toBe(0)
			local flank = Words.fromFire(1, 2, "Flank", 0, false)
			t.expect(flank[1].regiment).toBe(1)
			t.expect(flank[1].key).toBe("Enfilade")
			t.expect(flank[2].regiment).toBe(2)
			t.expect(flank[2].key).toBe("Flanked")
			t.expect(#Words.fromFire(3, 2, nil, nil, true)).toBe(2) -- a raking ball
			local covered = Words.fromFire(1, 2, "Front", 0.6, false)
			t.expect(covered[1].key).toBe("InCover")
			t.expect(#Words.fromFire(1, 2, "Front", 0.4, false)).toBe(0)
			for _, key in { "Flanked", "Enfilade", "InCover" } do
				t.expect(type((Strings.Words :: any)[key])).toBe("string")
				t.expect(type((Strings.Card :: any)[key])).toBe("string")
			end
		end)

		t.it("builds the regiment card: bars, and icons lit for 5 s or from the flags", function()
			local view = Card.view({
				strength = 60,
				full = 80,
				morale = 55,
				moraleState = "Shaken",
				reloadPhase = 255,
				disordered = true,
				braced = false,
			}, { Flanked = 10, InCover = 2 }, 12)
			t.expect(view.strength).toBeNear(0.75)
			t.expect(view.morale).toBeNear(0.55)
			t.expect(view.reload).toBe(1)
			local on: { [string]: boolean } = {}
			for _, icon in view.icons do
				on[icon.key] = icon.on
			end
			t.expect(on.Flanked).toBe(true)
			t.expect(on.InCover).toBe(false) -- 10 s ago
			t.expect(on.Disordered).toBe(true)
			t.expect(on.Braced).toBe(false)
			t.expect(on.Enfilade).toBe(false)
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
