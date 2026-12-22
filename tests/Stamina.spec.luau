--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Movement = require("../src/shared/Sim/Movement")
local SnapshotBuilder = require("../src/shared/Net/SnapshotBuilder")
local SnapshotCodec = require("../src/shared/Net/SnapshotCodec")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance

local function battle(specs: { any }): any
	return Battle.new({ seed = 1, balance = B, regiments = specs })
end

local function run(state: any, seconds: number)
	for _ = 1, math.round(seconds / B.tickSeconds) do
		Battle.step(state)
	end
end

return function(t: TestKit.Kit)
	t.describe("Walk, run and stamina (Jeremy Dec 22)", function()
		t.it("walks unless told to run: a move is made at the walk, and spends nothing", function()
			local s = battle({ { id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 } })
			local r = Battle.regiment(s, 1) :: any
			t.expect(r.running).toBe(false)
			t.expect(Movement.speed(r, B)).toBeNear(B.movement.speeds.Line * B.stamina.walk)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 500, facing = 0 })
			run(s, 20)
			t.expect(r.z).toBeLessThan(B.movement.speeds.Line * B.stamina.walk * 20 + 1)
			t.expect(r.z).toBeGreaterThan(B.movement.speeds.Line * B.stamina.walk * 17)
			t.expect(r.stamina).toBe(100)
		end)

		t.it("runs on the Pace order at the full speed, tires, and drops to the walk when blown", function()
			local s = battle({ { id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 } })
			local r = Battle.regiment(s, 1) :: any
			Battle.order(s, 1, { kind = "Move", x = 0, z = 2000, facing = 0 })
			Battle.order(s, 1, { kind = "Pace", run = true })
			run(s, 10)
			t.expect(r.running).toBe(true)
			t.expect(r.z).toBeGreaterThan(B.movement.speeds.Line * 8)
			t.expect(r.stamina).toBeLessThan(100 - B.stamina.run * 8)
			run(s, 100 / B.stamina.run)
			t.expect(r.running).toBe(false) -- blown
			t.expect(r.marching).toBe(true) -- still going, at the walk
			-- It cannot run again until it has some wind back.
			Battle.order(s, 1, { kind = "Pace", run = true })
			run(s, 0.2)
			t.expect(r.running).toBe(false)
		end)

		t.it("gets its wind back standing still, faster than at the walk", function()
			local s = battle({
				{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 1, strength = 40, x = 300, z = 0, facing = 0 },
			})
			local stood, walked = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			stood.stamina, walked.stamina = 0, 0
			Battle.order(s, 2, { kind = "Move", x = 300, z = 2000, facing = 0 })
			run(s, 10)
			t.expect(stood.stamina).toBeNear(B.stamina.restGain * 10, 1)
			t.expect(walked.stamina).toBeLessThan(stood.stamina)
			t.expect(walked.stamina).toBeGreaterThan(0)
		end)

		t.it("a blown regiment cannot charge", function()
			local s = battle({
				{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = 80, facing = math.pi, holdFire = true },
			})
			local r = Battle.regiment(s, 1) :: any
			r.holdFire = true
			r.stamina = B.stamina.minRun - 5
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 0.3)
			t.expect(r.charge).toBe(nil)
		end)

		t.it("sends stamina and the running flag in the snapshot", function()
			local s = battle({ { id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 } })
			local r = Battle.regiment(s, 1) :: any
			r.stamina, r.running = 42, true
			local snap = SnapshotBuilder.snapshot(s, { battleId = 1, originX = -1000, originZ = -1000 })
			local back = SnapshotCodec.decode(SnapshotCodec.encode(snap), 1) :: any
			t.expect(back.regiments[1].stamina).toBe(42)
			t.expect(bit32.band(back.regiments[1].flags, SnapshotCodec.FLAGS.running) ~= 0).toBe(true)
		end)
	end)
end
