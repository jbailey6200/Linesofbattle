--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Movement = require("../src/shared/Sim/Movement")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- Two lines 220 studs apart, a battery off side 1's flank, both lines ordered to close to 120 studs.
local function setup(seed: number)
	local state = Battle.new({
		seed = seed,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = 220, facing = math.pi },
			-- The battery stands off the line's flank: friendly regiments block fire (7B.3).
			{
				id = 3,
				side = 1,
				role = "Artillery",
				strength = 20,
				guns = 5,
				x = 120,
				z = -20,
				facing = math.atan2(-120, 190),
			},
		},
	})
	Battle.order(state, 1, { kind = "Move", x = 0, z = 50 })
	Battle.order(state, 2, { kind = "Move", x = 0, z = 170 })
	return state
end

local function run(state: any, ticks: number): { [string]: number }
	local counts: { [string]: number } = { Volley = 0, RoundShot = 0, Death = 0, MoraleState = 0 }
	for _ = 1, ticks do
		for _, e in Battle.step(state) do
			counts[e.kind] += 1
		end
	end
	return counts
end

return function(t: TestKit.Kit)
	t.describe("Battle", function()
		t.it("is deterministic: same seed and orders give the same state, byte for byte", function()
			local a, b = setup(42), setup(42)
			run(a, 1200)
			run(b, 1200)
			t.expect(Battle.fingerprint(a)).toBe(Battle.fingerprint(b))
			local c = setup(43)
			run(c, 1200)
			t.expect(Battle.fingerprint(c) ~= Battle.fingerprint(a)).toBe(true)
		end)

		t.it("closes, fires volleys and round shot, and charges tickets per death", function()
			local state = setup(7)
			local counts = run(state, 1200) -- 2 minutes
			t.expect(counts.Volley).toBeGreaterThan(4)
			t.expect(counts.RoundShot).toBeGreaterThan(10)
			local lost = (B.tickets - state.tickets[1]) + (B.tickets - state.tickets[2])
			-- Every death costs a ticket; a Spent regiment's survivors cost half (7.6).
			local half = 0
			for _, r in state.regiments do
				if r.spentCounted then
					half += math.ceil(r.strength / 2)
				end
			end
			t.expect(lost).toBe(counts.Death + half)
			local r1 = Battle.regiment(state, 1) :: any
			t.expect(r1.z).toBeNear(50, 0.5)
		end)

		t.it("applies at most one order of each kind per regiment per tick", function()
			local state = setup(1)
			Battle.order(state, 1, { kind = "Move", x = 10, z = 0 })
			Battle.order(state, 1, { kind = "FireMode", holdFire = true })
			Battle.step(state)
			-- The setup's Move went first; this tick's second Move waits for the next tick.
			local r1 = Battle.regiment(state, 1) :: any
			t.expect(r1.move.x).toBe(0)
			t.expect(r1.holdFire).toBe(true)
			Battle.step(state)
			t.expect(r1.move.x).toBe(10)
		end)

		t.it("holds fire when told to", function()
			local state = setup(3)
			Battle.order(state, 1, { kind = "FireMode", holdFire = true })
			Battle.order(state, 2, { kind = "FireMode", holdFire = true })
			Battle.order(state, 3, { kind = "FireMode", holdFire = true })
			local counts = run(state, 600)
			t.expect(counts.Volley + counts.RoundShot).toBe(0)
		end)
	end)

	t.describe("Movement", function()
		t.it("marches a Line at 8 studs/s and a Column at ×1.3", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			Movement.order(line, 0, 100)
			for _ = 1, 10 do
				Movement.step(line, 0.1, B)
			end
			t.expect(line.z).toBeNear(8, 1e-6)
			local col = Fixtures.regiment(2, 1, 0, 0, 0, { formation = "Column" })
			Movement.order(col, 0, 100)
			for _ = 1, 10 do
				Movement.step(col, 0.1, B)
			end
			t.expect(col.z).toBeNear(10.4, 1e-6)
		end)

		t.it("turns in place toward a point nearer than its frontage, and gets there (no orbiting)", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			Movement.order(line, 40, 40)
			for _ = 1, 300 do
				Movement.step(line, B.tickSeconds, B)
			end
			t.expect(line.move).toBe(nil)
			t.expect(line.x).toBeNear(40)
			t.expect(line.z).toBeNear(40)
		end)

		t.it("wheels a Line about its inside end at 15°/s before a turn of more than 30°", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			Movement.order(line, 100, -40) -- well to the right: wheel on the right end
			for _ = 1, 30 do -- 3 s: 45°
				Movement.step(line, 0.1, B)
			end
			t.expect(math.deg(line.facing)).toBeNear(45, 1e-6)
			-- The right end (48.75 studs right of center at the start) has not moved.
			local rx, rz = RegimentSim.right(line.facing)
			t.expect(line.x + rx * 48.75).toBeNear(48.75, 1e-6)
			t.expect(line.z + rz * 48.75).toBeNear(0, 1e-6)
			t.expect(line.marching).toBe(false)
		end)

		t.it("turns to the ordered facing on arrival, then clears the order", function()
			local r = Fixtures.regiment(1, 1, 0, 0, 0)
			Movement.order(r, 0, 4, math.rad(20))
			for _ = 1, 100 do
				Movement.step(r, 0.1, B)
			end
			t.expect(r.move).toBe(nil)
			t.expect(math.deg(r.facing)).toBeNear(20, 1e-6)
		end)
	end)
end
