--!strict
local Fixtures = require("./lib/Fixtures")
local Morale = require("../src/shared/Sim/Morale")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function fresh()
	return Fixtures.regiment(1, 1, 0, 0, 0)
end

return function(t: TestKit.Kit)
	t.describe("Morale", function()
		t.it("casualties alone stop at 40 (one man at a time, from the front)", function()
			local r = fresh()
			for i = 1, 80 do
				Morale.apply(r, Morale.fireLoss(r, 2, { kills = 1, band = "Front" }, i * 30, B), i * 30)
			end
			t.expect(r.morale).toBeNear(40, 1e-6)
		end)

		t.it("a volley killing 12%+ costs an extra 8", function()
			local r = fresh()
			t.expect(Morale.fireLoss(r, 2, { kills = 10, band = "Front" }, 0, B)).toBeNear(10 * 0.75 + 8)
			t.expect(Morale.fireLoss(r, 2, { kills = 9, band = "Front" }, 0, B)).toBeNear(9 * 0.75)
		end)

		t.it("flank and rear shocks fire once per attacker per 10 s", function()
			local r = fresh()
			t.expect(Morale.fireLoss(r, 2, { kills = 0, band = "Flank" }, 0, B)).toBe(12)
			t.expect(Morale.fireLoss(r, 2, { kills = 0, band = "Flank" }, 5, B)).toBe(0)
			t.expect(Morale.fireLoss(r, 3, { kills = 0, band = "Flank" }, 5, B)).toBe(12) -- another attacker
			t.expect(Morale.fireLoss(r, 2, { kills = 0, band = "Flank" }, 10, B)).toBe(12)
			t.expect(Morale.fireLoss(r, 2, { kills = 0, band = "Rear" }, 11, B)).toBe(20)
		end)

		t.it("caps one volley's morale loss at 30", function()
			local r = fresh()
			local loss = Morale.fireLoss(r, 2, { kills = 40, band = "Rear", crossfire = true }, 0, B)
			t.expect(loss).toBe(30)
		end)

		t.it("crossfire raises fire morale loss by 25% (±1%) and needs shots 60°+ apart", function()
			local a = fresh()
			local plain = Morale.fireLoss(a, 2, { kills = 4, band = "Front" }, 0, B)
			local cross = Morale.fireLoss(a, 2, { kills = 4, band = "Front", crossfire = true }, 0, B)
			t.expect(cross / plain).toBeNear(1.25, 0.0125)
			local r = fresh()
			Morale.recordFire(r, 2, 0, -1, 0, B)
			t.expect(Morale.inCrossfire(r, 3, 0.2, -0.98, 1, B)).toBe(false) -- ~11° apart
			t.expect(Morale.inCrossfire(r, 3, -1, 0, 1, B)).toBe(true) -- 90° apart
			t.expect(Morale.inCrossfire(r, 3, -1, 0, 20, B)).toBe(false) -- too long ago
		end)

		t.it("artillery: -1.5 per death, or -4 per raking ball", function()
			local r = fresh()
			t.expect(Morale.fireLoss(r, 2, { kills = 2, band = "Front", artillery = true }, 0, B))
				.toBeNear(2 * 0.75 + 3)
			t.expect(Morale.fireLoss(r, 2, { kills = 4, band = "Front", artillery = true, raking = true }, 0, B))
				.toBeNear(4 * 0.75 + 4)
		end)

		t.it("goes Shaken under 60, Broken under 25, and rallies to 45 after 8 s clear", function()
			local r = fresh()
			r.morale = 59
			t.expect(Morale.update(r, 0.1, 0, 300, B)).toBe("Shaken")
			r.morale = 24
			r.lastUnderFireAt = 0
			t.expect(Morale.update(r, 0.1, 0.1, 300, B)).toBe("Broken")
			t.expect(r.breaks).toBe(1)
			-- Enemy close: no rally.
			for i = 1, 100 do
				Morale.update(r, 0.1, 0.1 + i * 0.1, 100, B)
			end
			t.expect(r.moraleState).toBe("Broken")
			-- Clear for 8 s: rally.
			local now = 11
			local changed = nil
			for i = 1, 81 do
				changed = Morale.update(r, 0.1, now + i * 0.1, 200, B) or changed
			end
			t.expect(changed).toBe("Shaken")
			t.expect(r.morale).toBeNear(45, 0.2)
		end)

		t.it("is Spent on the 3rd break or under 15% strength", function()
			local r = fresh()
			r.breaks = 2
			r.morale = 10
			r.lastUnderFireAt = 0
			t.expect(Morale.update(r, 0.1, 0.1, 300, B)).toBe("Spent")
			local s = fresh()
			s.strength = 11
			t.expect(Morale.update(s, 0.1, 0, 300, B)).toBe("Spent")
		end)

		t.it("recovers 1.5 per second after 5 s without fire", function()
			local r = fresh()
			r.morale = 70
			r.lastUnderFireAt = 0
			Morale.update(r, 1, 4, 300, B)
			t.expect(r.morale).toBe(70)
			Morale.update(r, 1, 6, 300, B)
			t.expect(r.morale).toBeNear(71.5)
		end)

		t.it("costs -15 for a cavalry charge, -3 in square, once per attacker per 10 s", function()
			local r = fresh()
			Morale.charged(r, 5, false, 0, B)
			Morale.charged(r, 5, false, 3, B)
			t.expect(r.morale).toBe(85)
			Morale.charged(r, 6, true, 3, B)
			t.expect(r.morale).toBe(82)
		end)
	end)
end
