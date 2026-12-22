--!strict
local Arcs = require("../src/shared/Sim/Arcs")
local Disorder = require("../src/shared/Sim/Disorder")
local Fixtures = require("./lib/Fixtures")
local Formations = require("../src/shared/Sim/Formations")
local Movement = require("../src/shared/Sim/Movement")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

return function(t: TestKit.Kit)
	t.describe("Square (7.2)", function()
		t.it("is 4 faces of 19 plus 4 corners for 80 men, bearers in the middle, nobody on the same spot", function()
			local mask = Formations.fullMask(80)
			local p = Formations.layout("Square", Formations.defaultFiles("Square", 80), mask)
			t.expect(Formations.defaultFiles("Square", 80)).toBe(19)
			local seen: { [string]: boolean } = {}
			local n = 0
			for i = 1, 82 do
				local v = p[i]
				assert(v, `slot {i} missing`)
				local key = string.format("%.2f,%.2f", v.x, v.z)
				assert(not seen[key], `two men at {key}`)
				seen[key] = true
				n += 1
			end
			t.expect(n).toBe(82)
			-- R7: 5-stud files, so the square (and its middle) is twice the size it was.
			t.expect(p[81].z).toBeNear(50)
			t.expect(math.abs(p[81].x)).toBeNear(Formations.BEARER_HALF_GAP)
		end)

		t.it("has no flank or rear (fire into it is always Front) and moves at ×0.3", function()
			local sq = Fixtures.regiment(1, 1, 0, 0, 0, { formation = "Square" })
			t.expect(Arcs.band(sq, 200, 0, B)).toBe("Front")
			t.expect(Arcs.band(sq, 0, -300, B)).toBe("Front")
			sq.running = true
			t.expect(Movement.speed(sq, B)).toBeNear(B.movement.speeds.Line * 0.3)
			t.expect(Arcs.inArc(sq, 0, -300, B)).toBe(true)
		end)

		t.it("fires from the face toward the target", function()
			local sq = Fixtures.regiment(1, 1, 0, 0, 0, { formation = "Square" })
			local front, ff = Arcs.squareFace(sq, 0, 200)
			local right, rf = Arcs.squareFace(sq, 300, -25)
			local rear, bf = Arcs.squareFace(sq, 0, -300)
			t.expect(#front).toBe(21) -- the face plus its two corners
			t.expect(#right).toBe(21)
			t.expect(#rear).toBe(21)
			t.expect(ff).toBeNear(0)
			t.expect(rf).toBeNear(math.pi / 2)
			t.expect(bf).toBeNear(math.pi)
		end)
	end)

	t.describe("Disorder (7B.9)", function()
		t.it("takes hits ÷ 0.7, fires ×0.7 and loses morale ×1.2 until it clears", function()
			local r = Fixtures.regiment(1, 1, 0, 0, 0)
			t.expect(Disorder.taken(r, 0, B)).toBe(1)
			Disorder.set(r, 0, 5)
			t.expect(Disorder.taken(r, 1, B)).toBeNear(1 / 0.7)
			t.expect(Disorder.fire(r, 1, B)).toBe(0.7)
			t.expect(Disorder.morale(r, 1, B)).toBe(1.2)
			Disorder.set(r, 1, 1) -- a shorter timer doesn't cut a longer one
			t.expect(Disorder.active(r, 4.9)).toBe(true)
			t.expect(Disorder.active(r, 5)).toBe(false)
		end)
	end)
end
