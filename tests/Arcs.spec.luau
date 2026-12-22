--!strict
local Arcs = require("../src/shared/Sim/Arcs")
local Fixtures = require("./lib/Fixtures")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- Share of the shooter's front-rank files that fire fully and obliquely at an enemy line `distance`
-- ahead, offset sideways by `offset` studs. Both lines are 80 men (40 files, ~200 studs at R7's
-- real 5-stud spacing: every distance here is twice what it was, so the shares are unchanged).
local function fileShares(distance: number, offset: number): (number, number)
	local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
	local enemy = Fixtures.regiment(2, 2, offset, distance, math.pi)
	-- The front rank's soldiers (slot order fills the front rank first, around the colours).
	local slots = {}
	local layout = RegimentSim.layout(shooter)
	for i = 1, #shooter.alive - 2 do
		local p = layout[i]
		if p and p.z < 0.01 then
			table.insert(slots, i)
		end
	end
	local w = Arcs.fileWeights(
		RegimentSim.worldPositions(shooter),
		slots,
		shooter.facing,
		RegimentSim.worldPositions(enemy),
		#enemy.alive,
		B
	)
	local full, oblique = 0, 0
	for _, slot in slots do
		if w[slot] >= 1 then
			full += 1
		elseif w[slot] > 0 then
			oblique += 1
		end
	end
	return full / #slots, oblique / #slots
end

return function(t: TestKit.Kit)
	t.describe("Arcs", function()
		-- Since the colours stand in the centre of the front rank (Dec 21) its 38 soldiers are counted;
		-- the centre two files no longer fire, so the full share is a little lower than the 40-file 61%.
		t.it("half-offset lines at 100 studs: ~58% full, ~13% oblique (±3%)", function()
			local full, oblique = fileShares(100, 100)
			t.expect(full).toBeNear(0.58, 0.03)
			t.expect(oblique).toBeNear(0.13, 0.03)
		end)

		t.it("half-offset lines at 300 studs: ~79% full (±3%)", function()
			local full = fileShares(300, 100)
			t.expect(full).toBeNear(0.79, 0.03)
		end)

		t.it("lines squarely opposite: 100% full", function()
			local full, oblique = fileShares(50, 0)
			t.expect(full).toBe(1)
			t.expect(oblique).toBe(0)
		end)

		t.it("uses the regiment arc: ±35° in Line, ±15° in Column", function()
			local r = Fixtures.regiment(1, 1, 0, 0, 0)
			t.expect(Arcs.inArc(r, 60, 100, B)).toBe(true) -- 31°
			t.expect(Arcs.inArc(r, 80, 100, B)).toBe(false) -- 38.7°
			local c = Fixtures.regiment(2, 1, 0, 0, 0, { formation = "Column" })
			t.expect(Arcs.inArc(c, 20, 100, B)).toBe(true) -- 11.3°
			t.expect(Arcs.inArc(c, 30, 100, B)).toBe(false) -- 16.7°
		end)

		t.it("angle bands: front under 60°, flank to 135°, rear beyond", function()
			local target = Fixtures.regiment(1, 1, 0, 0, 0) -- faces +z; center at z = -1.25
			t.expect(Arcs.band(target, 0, 100, B)).toBe("Front")
			t.expect(Arcs.band(target, 100, -1.25, B)).toBe("Flank")
			t.expect(Arcs.band(target, 0, -100, B)).toBe("Rear")
			t.expect(Arcs.enfilade("Flank", B)).toBe(1.5)
			t.expect(Arcs.enfilade("Front", B)).toBe(1)
		end)

		t.it("lets the front 2 ranks fire in Line and the front rank in Column", function()
			-- 78: the two men behind the colours stand in a third rank (bearers in the front rank, Dec 21).
			t.expect(#Arcs.firingSlots(Fixtures.regiment(1, 1, 0, 0, 0), B)).toBe(78)
			t.expect(#Arcs.firingSlots(Fixtures.regiment(2, 1, 0, 0, 0, { formation = "Column" }), B)).toBe(6) -- 8 less the colours' 2
		end)
	end)
end
