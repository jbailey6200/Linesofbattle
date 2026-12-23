--!strict
-- The horse's commitment (Dec 23 Studio watch: AI cavalry faced a new way every few seconds, riding
-- short legs here and there). It waits still beside its partner while the partner shuffles (the guard
-- dead zone), carries a ride at its prey through unless the prey squares or is gone, and turns where
-- it stands only to an enemy coming within its reach.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local HorsePlan = require("../src/shared/Sim/HorsePlan")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance
local H = HorsePlan.tune(B)

local function regiment(id: number, side: number, x: number, z: number, facing: number, extra: any?): any
	local out: any = { id = id, side = side, strength = 40, x = x, z = z, facing = facing }
	for k, v in extra or {} do
		out[k] = v
	end
	return out
end

local function horse(id: number, side: number, x: number, z: number, facing: number): any
	return regiment(id, side, x, z, facing, { role = "Cavalry", strength = 30 })
end

local function battle(specs: { any }): any
	return Battle.new({ seed = 1, balance = B, regiments = specs })
end

local function get(s: any, id: number): any
	return Battle.regiment(s, id) :: any
end

return function(t: TestKit.Kit)
	t.describe("The horse's commitment", function()
		t.it("has its numbers in Balance ai.horse", function()
			for _, k in { "guardDead", "guardTurnDeg", "faceReach", "faceOffDeg", "rideCommit", "lead", "wardSwap" } do
				t.expect((B.ai.horse :: any)[k] ~= nil).toBe(true)
			end
		end)

		t.it(
			"guard dead zone: keeps a fair place by its partner, leaves one out in front, strayed or under muskets",
			function()
				local old = { x = 100, z = -40, facing = 0 }
				local near = { x = 120, z = -50, facing = math.rad(10) }
				local far = { x = 100, z = 80, facing = math.rad(90) }
				-- A little off: the same place.
				t.expect(HorsePlan.keeps(old, near, 400, 400, 60, -40, B)).toBe(true)
				-- Far off (the partner turned), but still a fair place behind its line: kept.
				t.expect(HorsePlan.keeps(old, far, 400, 400, 60, -40, B)).toBe(true)
				-- ... but its partner marching off, it goes along (only a little off is the same place).
				t.expect(HorsePlan.keeps(old, far, 400, 400, 60, -40, B, false, true)).toBe(false)
				t.expect(HorsePlan.keeps(old, near, 400, 400, 60, -40, B, false, true)).toBe(true)
				-- ... not once it is out in front of the line,
				t.expect(HorsePlan.keeps(old, far, 400, 400, 60, 50, B)).toBe(false)
				-- ... nor fallen behind a partner that went forward,
				t.expect(HorsePlan.keeps(old, { x = 100, z = 20, facing = 0 }, 400, 400, 60, -40, B)).toBe(false)
				-- ... nor strayed from its partner,
				t.expect(HorsePlan.keeps(old, near, 400, 400, HorsePlan.STRAYS + 1, -40, B)).toBe(false)
				-- ... nor with enemy muskets come near it and a safer place to go to.
				t.expect(HorsePlan.keeps(old, near, 120, 200, 60, -40, B)).toBe(false)
				t.expect(HorsePlan.keeps(old, near, 120, 130, 60, -40, B)).toBe(true)
				-- Resting, a place level with the line won't do: it goes back.
				t.expect(HorsePlan.keeps(old, near, 400, 400, 60, -5, B, true)).toBe(false)
				t.expect(HorsePlan.keeps(old, near, 400, 400, 60, -80, B, true)).toBe(true)
			end
		)

		t.it(
			"stands still while its partner shuffles and turns a little; goes with it when it marches forward",
			function()
				local s = battle({
					regiment(1, 1, 0, 0, 0),
					horse(3, 1, 120, -40, 0),
					regiment(2, 2, 0, 700, math.pi),
				})
				local p: any = AIPlanner.new(1, 1)
				p.slots = {}
				p.partners = { [3] = 1 }
				HorsePlan.plan(p, s)
				local first = p.slots[3]
				local f = get(s, 1)
				-- The partner steps 25 studs aside and wheels 30 degrees: the horse keeps its place and front.
				f.x += 25
				f.facing = math.rad(30)
				HorsePlan.plan(p, s)
				t.expect(p.slots[3]).toBe(first)
				-- Sent 400 studs forward: the horse goes on to a place along its partner's way (lead).
				f.move = { x = 0, z = 400, facing = 0 }
				HorsePlan.plan(p, s)
				t.expect(p.slots[3] ~= first).toBe(true)
				t.expect(p.slots[3].z > first.z + 60).toBe(true)
			end
		)

		t.it("carries a ride through, unless the prey squares, it is out of wind or the ride is old", function()
			local s = battle({
				horse(3, 1, 0, 0, 0),
				regiment(2, 2, 0, 150, math.pi),
			})
			local h, e = get(s, 3), get(s, 2)
			local m: any = { prey = 2, preySince = s.time, resting = false, left = {} }
			t.expect(HorsePlan.carriesOn(m, h, e, s.time + 1, B)).toBe(true)
			t.expect(HorsePlan.carriesOn(m, h, e, s.time + H.rideCommit + 0.1, B)).toBe(false)
			e.formingTo = "Square"
			t.expect(HorsePlan.carriesOn(m, h, e, s.time + 1, B)).toBe(false)
			e.formingTo = nil
			m.resting = true
			t.expect(HorsePlan.carriesOn(m, h, e, s.time + 1, B)).toBe(false)
			m.resting = false
			m.left[2] = s.time + 30
			t.expect(HorsePlan.carriesOn(m, h, e, s.time + 1, B)).toBe(false)
		end)

		t.it("turns where it stands only to an enemy within its reach and well off its front", function()
			local at = { x = 0, z = 0, facing = 0 }
			local function enemyAt(x: number, z: number): any
				local s = battle({ regiment(2, 2, x, z, 0) })
				return { get(s, 2) }
			end
			-- Off its flank, close: it turns to it.
			local h = HorsePlan.turnTo(at, enemyAt(150, 0), B)
			t.expect(h ~= nil).toBe(true)
			-- In front: it already faces it.
			t.expect(HorsePlan.turnTo(at, enemyAt(0, 150), B)).toBe(nil)
			-- Off its flank but beyond its reach: no turn.
			t.expect(HorsePlan.turnTo(at, enemyAt(H.faceReach + 60, 0), B)).toBe(nil)
		end)

		t.it("does not leave the fight for a partner coming back from the camp until it is near", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				regiment(5, 1, 0, -600, 0), -- its own partner, back at the camp
				horse(3, 1, 120, -40, 0),
				regiment(2, 2, 0, 700, math.pi),
			})
			local p: any = AIPlanner.new(1, 1)
			p.slots = {}
			p.partners = { [3] = 1 }
			HorsePlan.plan(p, s)
			t.expect(HorsePlan.wardOf(p, get(s, 3))).toBe(1)
			p.partners = { [3] = 5 }
			HorsePlan.plan(p, s)
			t.expect(HorsePlan.wardOf(p, get(s, 3))).toBe(1)
			local back = get(s, 5)
			back.z += 500
			HorsePlan.plan(p, s)
			t.expect(HorsePlan.wardOf(p, get(s, 3))).toBe(5)
		end)
	end)
end
