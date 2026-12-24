--!strict
local Arcs = require("../src/shared/Sim/Arcs")
local Fixtures = require("./lib/Fixtures")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- Where each of the shooter's firing men aims at `enemy` (Arcs.aimPoint, Dec 24): the aim
-- points keyed by slot (nil: he holds) and how many firing men there are.
local function aims(shooter: any, enemy: any, range: number?): ({ [number]: { x: number, z: number } }, number)
	local men = {}
	for _, slot in RegimentSim.hittableSlots(enemy) do
		local p = RegimentSim.worldPositions(enemy)[slot]
		table.insert(men, { slot = slot, x = p.x, z = p.z, down = false })
	end
	local positions = RegimentSim.worldPositions(shooter)
	local out = {}
	local slots = Arcs.firingSlots(shooter, B)
	for _, slot in slots do
		local x, z = Arcs.aimPoint(positions[slot], shooter.facing, Arcs.manHalfAngle(shooter, B), range or 150, men)
		if x and z then
			out[slot] = { x = x, z = z }
		end
	end
	return out, #slots
end

local function count(t: { [number]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return function(t: TestKit.Kit)
	t.describe("Arcs", function()
		-- Since the colours stand in the centre of the front rank (Dec 21) its 38 soldiers are counted;
		-- the centre two files no longer fire, so the full share is a little lower than the 40-file 61%.
		-- Jeremy (Dec 24): "when you fire your guys who can (within 45 degrees) all aim at the center
		-- of the target either in line or column".
		t.it("every man who can bear on a column aims at its centre; men with none of it within 45° hold", function()
			local shooter = Fixtures.regiment(1, 1, 0, 0, 0) -- an 80-man line, ~200 studs wide
			local column = Fixtures.regiment(2, 2, 60, 60, math.pi, { formation = "Column" })
			-- Its centre: the middle of its men (the colour party in the middle is not aimed at).
			local cx, cz, n = 0, 0, 0
			for _, slot in RegimentSim.hittableSlots(column) do
				local p = RegimentSim.worldPositions(column)[slot]
				cx, cz, n = cx + p.x, cz + p.z, n + 1
			end
			cx, cz = cx / n, cz / n
			local points, firing = aims(shooter, column)
			local positions = RegimentSim.worldPositions(shooter)
			local held = 0
			for _, slot in Arcs.firingSlots(shooter, B) do
				local p = positions[slot]
				local off = math.abs(RegimentSim.angleDiff(RegimentSim.headingTo(p.x, p.z, cx, cz), 0))
				local a = points[slot]
				if off <= math.rad(30) then
					-- The whole column is in his cone: at its centre, not straight ahead of him.
					t.expect(a ~= nil).toBe(true)
					t.expect(RegimentSim.distance(a.x, a.z, cx, cz) < 1.5).toBe(true)
				elseif off > math.rad(62) then -- none of the column within 45° of him
					t.expect(a).toBe(nil)
					held += 1
				end
			end
			t.expect(held > 0 and held < firing).toBe(true)
		end)

		t.it("a line offset 30° is aimed at by men all along the shooter's front", function()
			local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
			local o = math.rad(30)
			local enemy = Fixtures.regiment(2, 2, 120 * math.sin(o), 120 * math.cos(o), o + math.pi)
			local points, firing = aims(shooter, enemy)
			-- Most bear: only the far left end has none of the target within its 150 studs.
			t.expect(count(points) / firing > 0.75).toBe(true)
			-- Nobody aims to the right of the target's right end or off into empty ground.
			local cx = RegimentSim.center(enemy)
			for _, a in points do
				t.expect(math.abs(a.x - cx) < 110).toBe(true)
			end
		end)

		t.it("lines squarely opposite close up: every firing man has a mark", function()
			local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
			local enemy = Fixtures.regiment(2, 2, 0, 40, math.pi)
			local points, firing = aims(shooter, enemy)
			t.expect(count(points)).toBe(firing)
		end)

		t.it("nobody aims at men out of his range", function()
			local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
			local enemy = Fixtures.regiment(2, 2, 0, 170, math.pi)
			local points = aims(shooter, enemy, 150)
			t.expect(count(points)).toBe(0)
		end)

		t.it("uses the regiment arc: ±45° in Line and Column", function()
			local r = Fixtures.regiment(1, 1, 0, 0, 0)
			t.expect(Arcs.inArc(r, 95, 100, B)).toBe(true) -- 43.5°
			t.expect(Arcs.inArc(r, 110, 100, B)).toBe(false) -- 47.7°
			local c = Fixtures.regiment(2, 1, 0, 0, 0, { formation = "Column" })
			t.expect(Arcs.inArc(c, 95, 100, B)).toBe(true)
			t.expect(Arcs.inArc(c, 110, 100, B)).toBe(false)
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
