--!strict
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local EventCodec = require("../src/shared/Net/EventCodec")
local Fixtures = require("./lib/Fixtures")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Rng = require("../src/shared/Sim/Rng")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- Average canister kills of one gun at (0, -d) into a line at z = 0 (facing toward the gun unless told).
local function average(d: number, facing: number?, trials: number?): number
	local n = trials or 2000
	local rng = Rng.new(7)
	local total = 0
	for _ = 1, n do
		local target = Fixtures.regiment(2, 2, 0, 0, facing or math.pi)
		local blast = Combat.canister(0, -d, target, rng, B)
		total += if blast then #blast.victims else 0
	end
	return total / n
end

return function(t: TestKit.Kit)
	t.describe("Canister (7.4, 7B.15)", function()
		t.it("kills about 2 a gun point-blank (10 a 5-gun salvo), and is always deadlier closer", function()
			local close, mid, far = average(15), average(70), average(115)
			t.expect(close).toBeGreaterThan(1.7)
			t.expect(close).toBeLessThan(2.3)
			t.expect(mid).toBeLessThan(close)
			t.expect(far).toBeLessThan(mid)
			t.expect(far).toBeGreaterThan(0.3) -- still bites at the edge of its range
			t.expect(Combat.canisterFalloff(10, B)).toBe(1)
			t.expect(Combat.canisterFalloff(120, B)).toBeNear(0.25)
		end)

		t.it("reaches 120 studs and no further, and only men inside its 30° cone", function()
			local target = Fixtures.regiment(2, 2, 0, 0, math.pi)
			t.expect(Combat.canister(0, -125, target, Rng.new(1), B)).toBe(nil)
			-- Point-blank at the left end of a wide line: nobody beyond the cone is hit.
			local rng = Rng.new(3)
			local positions = RegimentSim.worldPositions(target)
			for _ = 1, 300 do
				local blast = Combat.canister(-45, -20, target, rng, B) :: any
				for _, slot in blast.victims do
					local p = positions[slot]
					local off = math.abs(
						RegimentSim.angleDiff(
							RegimentSim.headingTo(-45, -20, p.x, p.z),
							RegimentSim.headingTo(-45, -20, RegimentSim.center(target))
						)
					)
					t.expect(off <= math.rad(15) + 1e-6).toBe(true)
				end
			end
		end)

		t.it("hits ×1.3 into a flank, and never kills a bearer while a soldier lives", function()
			local front = average(40, math.pi, 4000)
			local flank = average(40, math.pi / 2, 4000)
			t.expect(flank / front).toBeGreaterThan(1.15)
			local rng = Rng.new(11)
			for _ = 1, 2000 do
				local target = Fixtures.regiment(2, 2, 0, 0, math.pi)
				local blast = Combat.canister(0, -10, target, rng, B) :: any
				for _, slot in blast.victims do
					t.expect(RegimentSim.isBearer(target, slot)).toBe(false)
				end
			end
		end)

		t.it("is what guns fire inside 120 studs (round shot beyond), with its own event on the wire", function()
			local function run(gap: number): { [string]: number }
				local state = Battle.new({
					seed = 4,
					balance = B,
					regiments = {
						{ id = 1, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = 0, facing = 0 },
						{ id = 2, side = 2, strength = 80, x = 0, z = gap, facing = math.pi, holdFire = true } :: any,
					},
				})
				local seen: { [string]: number } = { Canister = 0, RoundShot = 0, canisterDeaths = 0 }
				for _ = 1, 20 do
					for _, e in Battle.step(state) do
						if e.kind == "Canister" or e.kind == "RoundShot" then
							seen[e.kind] += 1
						elseif e.kind == "Death" and e.cause == "canister" then
							seen.canisterDeaths += 1
						end
					end
				end
				return seen
			end
			local near, far = run(80), run(250)
			t.expect(near.Canister).toBe(5)
			t.expect(near.RoundShot).toBe(0)
			t.expect(near.canisterDeaths).toBeGreaterThan(0)
			t.expect(far.Canister).toBe(0)
			t.expect(far.RoundShot).toBe(5)
			local b = EventCodec.encode({
				battleId = 1,
				tick = 5,
				records = {
					{ kind = "Canister", from = 1, to = 2, hits = 3, gx = 10, gz = 20, heading = 1 } :: any,
					{ kind = "Death", regiment = 2, slot = 4, cause = "canister" } :: any,
				},
			})
			local back = EventCodec.decode(b) :: any
			t.expect(back.records[1].kind).toBe("Canister")
			t.expect(back.records[1].gz).toBeNear(20, 0.05)
			t.expect(back.records[2].cause).toBe("canister")
		end)
	end)
end
