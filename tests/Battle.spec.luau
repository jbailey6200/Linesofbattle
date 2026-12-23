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

	-- Studs covered in 1 s once up to pace (after 3 s of picking up speed; Dec 23 weight).
	local function cruise(r: any): number
		for _ = 1, 30 do
			Movement.step(r, 0.1, B)
		end
		local x0, z0 = r.x, r.z
		for _ = 1, 10 do
			Movement.step(r, 0.1, B)
		end
		return RegimentSim.distance(x0, z0, r.x, r.z)
	end

	t.describe("Movement", function()
		t.it("marches a Line at its Balance speed and a Column at columnSpeedMult", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			line.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(line, 0, 200)
			t.expect(cruise(line)).toBeNear(B.movement.speeds.Line, 1e-6)
			local col = Fixtures.regiment(2, 1, 0, 0, 0, { formation = "Column" })
			col.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(col, 0, 200)
			t.expect(cruise(col)).toBeNear(B.movement.speeds.Line * B.movement.columnSpeedMult, 1e-6)
		end)

		t.it("has weight: picks up speed over accelSeconds and brakes onto its spot (Dec 23)", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			line.running = true
			Movement.order(line, 0, 100, nil, nil, B)
			line.move.wait = nil -- (the word of command has its own spec)
			local v = B.movement.speeds.Line
			Movement.step(line, 0.1, B)
			t.expect(line.z).toBeNear(v * 0.1 / B.movement.accelSeconds * 0.1, 1e-6)
			for _ = 1, 4 do
				Movement.step(line, 0.1, B)
			end
			t.expect(line.pace).toBeNear(v * 0.5 / B.movement.accelSeconds, 1e-6) -- half a second in
			for _ = 1, 10 do
				Movement.step(line, 0.1, B)
			end
			t.expect(line.pace).toBeNear(v, 1e-6) -- up to pace by accelSeconds
			-- Coming up on its spot it slows down rather than stopping dead.
			local slowest, before = math.huge, 0
			while line.move ~= nil do
				before = line.pace
				Movement.step(line, 0.1, B)
				if line.move ~= nil then
					slowest = math.min(slowest, line.pace)
				end
			end
			t.expect(line.z).toBeNear(100, 1e-6)
			t.expect(before < v * 0.5).toBe(true)
			t.expect(slowest >= B.movement.creep - 1e-6).toBe(true)
			t.expect(line.pace).toBe(0)
		end)

		t.it("waits for the word of command before a standing regiment steps off (Dec 23)", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			Movement.order(line, 0, 100, nil, nil, B)
			local wait = line.move.wait
			t.expect(wait >= B.movement.stepOffSeconds * 0.6 * line.stats.discipline - 1e-6).toBe(true)
			t.expect(wait <= B.movement.stepOffSeconds * 1.4 * line.stats.discipline + 1e-6).toBe(true)
			local steps = 0
			while line.z == 0 and steps < 50 do
				Movement.step(line, 0.1, B)
				steps += 1
			end
			t.expect(math.abs(steps * 0.1 - wait) < 0.15).toBe(true)
			-- Already on the move: a new order goes on at once (the AI re-plans every second).
			Movement.order(line, 10, 100, nil, nil, B)
			t.expect(line.move.wait).toBe(nil)
			-- Re-ordered while still waiting: it keeps what is left, it doesn't start over.
			local other = Fixtures.regiment(2, 1, 50, 0, 0)
			Movement.order(other, 50, 100, nil, nil, B)
			Movement.step(other, 0.1, B)
			local left = other.move.wait
			Movement.order(other, 60, 100, nil, nil, B)
			t.expect(other.move.wait).toBeNear(left, 1e-9)
		end)

		t.it("turns in place toward a point nearer than its frontage, and gets there (no orbiting)", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			line.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(line, 40, 40)
			for _ = 1, 300 do
				Movement.step(line, B.tickSeconds, B)
			end
			t.expect(line.move).toBe(nil)
			t.expect(line.x).toBeNear(40)
			t.expect(line.z).toBeNear(40)
		end)

		t.it("steps a Line straight to a spot behind or beside it, turning to the asked facing on the way", function()
			-- Jeremy Dec 21: no wheel to face the march first. 40 studs back and to the right, facing
			-- right (90°): it moves at once, at line speed, and turns at the wheel rate as it goes.
			local line = Fixtures.regiment(1, 1, 0, 0, 0)
			line.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(line, 30, -40, math.pi / 2)
			for _ = 1, 10 do -- 1 s
				Movement.step(line, 0.1, B)
			end
			t.expect(line.marching).toBe(true)
			-- Moving like people (Jeremy Dec 21): back and sideways is slower than forwards.
			local went = RegimentSim.distance(0, 0, line.x, line.z)
			t.expect(went < B.movement.speeds.Line * B.movement.sidewaysMult).toBe(true)
			t.expect(went > 0).toBe(true)
			t.expect(math.deg(line.facing)).toBeNear(B.movement.wheelDegPerSec, 1e-6)
			for _ = 1, 100 do
				Movement.step(line, 0.1, B)
			end
			t.expect(line.move).toBe(nil)
			t.expect(line.x).toBeNear(30, 1e-6)
			t.expect(line.z).toBeNear(-40, 1e-6)
			t.expect(math.deg(line.facing)).toBeNear(90, 1e-6)
		end)

		t.it("walks backwards at the backwards speed and sideways at the sideways speed", function()
			local back = Fixtures.regiment(1, 1, 0, 0, 0) -- facing +Z
			back.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(back, 0, -90, 0)
			local side = Fixtures.regiment(2, 1, 0, 0, 0)
			side.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(side, 90, 0, 0)
			local front = Fixtures.regiment(3, 1, 0, 0, 0)
			front.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(front, 0, 90, 0)
			local v = B.movement.speeds.Line
			t.expect(cruise(front)).toBeNear(v, 1e-6)
			t.expect(cruise(side)).toBeNear(v * B.movement.sidewaysMult, 1e-6)
			t.expect(cruise(back)).toBeNear(v * B.movement.backwardsMult, 1e-6)
		end)

		t.it("turns and marches forwards on a long move that ends facing the way it goes", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0) -- facing +Z
			line.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(line, 0, -60, math.pi, nil, B) -- 60 studs straight back, to face -Z there
			t.expect(line.move.marchForward).toBe(true)
			for _ = 1, 90 do -- 9 s: it has turned round to march (word of command, then 180° at 30°/s)
				Movement.step(line, 0.1, B)
			end
			t.expect(math.abs(math.deg(RegimentSim.angleDiff(line.facing, math.pi)))).toBeNear(0, 1e-6)
			for _ = 1, 600 do
				Movement.step(line, 0.1, B)
			end
			t.expect(line.move).toBe(nil)
			t.expect(line.z).toBeNear(-60, 1e-6)
		end)

		t.it("falls back facing the enemy: a long move back that keeps its front is walked backwards", function()
			local line = Fixtures.regiment(1, 1, 0, 0, 0) -- facing +Z
			line.running = true -- (the speeds in Balance are the run; the walk is in Stamina.spec)
			Movement.order(line, 0, -60, 0, nil, B) -- 60 back, still facing +Z
			t.expect(line.move.marchForward).toBe(nil)
			t.expect(cruise(line)).toBeNear(B.movement.speeds.Line * B.movement.backwardsMult, 1e-6)
			t.expect(math.deg(RegimentSim.angleDiff(line.facing, 0))).toBeNear(0, 1e-6)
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
