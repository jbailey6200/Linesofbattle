--!strict
-- Dec 24: a job for the officer during the reload. His regiment loads faster while he stands by it, a
-- volley held for his word is worth it out to 100 studs, and mounted he keeps up with his horse.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local OfficerRules = require("../src/shared/Net/OfficerRules")
local SnapshotBuilder = require("../src/shared/Net/SnapshotBuilder")
local SnapshotCodec = require("../src/shared/Net/SnapshotCodec")
local TestKit = require("./lib/TestKit")

local B = Balance :: any

local function battle(gap: number): any
	return Battle.new({
		seed = 3,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 40, x = 0, z = gap, facing = math.pi },
		},
	} :: any)
end

return function(t: TestKit.Kit)
	t.describe("The officer beside his regiment", function()
		local function loaded(x: number?, z: number?): number
			local s = battle(600)
			local r = s.regiments[1]
			r.reload = 20
			for _ = 1, 400 do
				Battle.setOfficer(s, 1, x, z)
				Battle.step(s)
				if r.reload <= 0 then
					break
				end
			end
			return s.time
		end

		t.it("within 25 studs of it, it loads in 9 tenths of the time; farther off, or gone, it doesn't", function()
			t.expect(loaded(nil, nil)).toBeNear(20, 0.15)
			t.expect(loaded(0, -15)).toBeNear(18, 0.15)
			t.expect(loaded(70, 0)).toBeNear(18, 0.15) -- 20 or so past the end of the line
			t.expect(loaded(0, -60)).toBeNear(20, 0.15)
		end)

		t.it("clients see it in the snapshot", function()
			local s = battle(600)
			Battle.setOfficer(s, 1, 0, -10)
			local wire =
				SnapshotCodec.encode(SnapshotBuilder.snapshot(s, { battleId = 1, originX = -1600, originZ = -1600 }))
			local snap = SnapshotCodec.decode(wire, 2) :: any
			t.expect(bit32.btest(snap.regiments[1].flags, SnapshotCodec.FLAGS.officerNear)).toBe(true)
			t.expect(bit32.btest(snap.regiments[2].flags, SnapshotCodec.FLAGS.officerNear)).toBe(false)
			Battle.setOfficer(s, 1, nil, nil)
			t.expect(s.regiments[1].officerNear).toBe(nil)
		end)
	end)

	t.describe("A volley held for his word", function()
		-- The offense his volley goes off with (Combat.volley is asked).
		local function offense(gap: number, held: boolean): number
			local s = battle(gap)
			local r = s.regiments[1]
			s.regiments[2].holdFire = true
			r.holdFire = held
			local seen = 0
			local real = Combat.volley
			local module: any = Combat
			module.volley = function(shooter: any, target: any, rng: any, balance: any, mods: any)
				if shooter.id == 1 and seen == 0 then
					seen = mods.offense
				end
				return real(shooter, target, rng, balance, mods)
			end
			for i = 1, 90 do
				if held and i == 60 then
					Battle.order(s, 1, { kind = "FireNow" })
				end
				Battle.step(s)
			end
			module.volley = real
			return seen
		end

		t.it("aims better out to 100 studs, not beyond, and not when they just fire", function()
			t.expect(offense(90, true)).toBeNear(B.command.closeAim, 1e-6)
			t.expect(offense(45, true)).toBeNear(B.command.closeAim, 1e-6)
			t.expect(offense(125, true)).toBeNear(1, 1e-6)
			t.expect(offense(90, false)).toBeNear(1, 1e-6)
		end)
	end)

	t.describe("The officer's speed", function()
		t.it("mounted: his regiment's pace when that is faster than his own, up to its charge", function()
			local r: any = { role = "Cavalry", formation = "Line", running = false, moraleState = "Steady" }
			t.expect(OfficerRules.topSpeed(true, r, B)).toBe(OfficerRules.WALK_SPEED)
			r.running = true
			t.expect(OfficerRules.topSpeed(true, r, B)).toBe(B.movement.speeds.Cavalry)
			r.charge = {}
			t.expect(OfficerRules.topSpeed(true, r, B)).toBe(B.charge.cavalrySpeed)
			t.expect(OfficerRules.topSpeed(false, r, B)).toBe(OfficerRules.WALK_SPEED)
		end)
	end)
end
