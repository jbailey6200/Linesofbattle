--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function battle(specs: { any })
	local state = Battle.new({ seed = 1, balance = B, regiments = specs })
	return state
end

local function me()
	return { id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 }
end

return function(t: TestKit.Kit)
	t.describe("Targeting (7B.2)", function()
		t.it("takes the nearest enemy inside the arc", function()
			local s = battle({
				me(),
				{ id = 2, side = 2, strength = 80, x = 0, z = 140, facing = math.pi },
				{ id = 3, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
			})
			local r = Battle.regiment(s, 1) :: any
			local target, inArc = Targeting.update(s, r, 200)
			t.expect((target :: any).id).toBe(3)
			t.expect(inArc).toBe(true)
		end)

		t.it("prefers the assigned target over a nearer one, even outside the arc", function()
			local s = battle({
				me(),
				{ id = 2, side = 2, strength = 80, x = 150, z = 60, facing = math.pi },
				{ id = 3, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
			})
			Battle.order(s, 1, { kind = "Target", targetId = 2 })
			Battle.step(s)
			local r = Battle.regiment(s, 1) :: any
			local target, inArc = Targeting.update(s, r, 200)
			t.expect((target :: any).id).toBe(2)
			t.expect(inArc).toBe(false)
		end)

		t.it("prefers an enemy charging it within 80 studs", function()
			local s = battle({
				me(),
				{ id = 2, side = 2, strength = 30, role = "Cavalry", x = 30, z = 70, facing = math.pi },
				{ id = 3, side = 2, strength = 80, x = 0, z = 60, facing = math.pi },
			})
			local cav = Battle.regiment(s, 2) :: any
			cav.charging, cav.chargeTargetId = true, 1
			local target = Targeting.update(s, Battle.regiment(s, 1) :: any, 200)
			t.expect((target :: any).id).toBe(2)
		end)

		t.it("breaks near-ties by the files that can reach, then the weaker", function()
			-- Two enemies about 100 studs off: one square ahead, one offset half a line.
			local s = battle({
				me(),
				{ id = 2, side = 2, strength = 80, x = 50, z = 98, facing = math.pi },
				{ id = 3, side = 2, strength = 80, x = 0, z = 101, facing = math.pi },
			})
			t.expect((Targeting.update(s, Battle.regiment(s, 1) :: any, 200) :: any).id).toBe(3)
			-- R7: a 40-man line is now half as wide as an 80-man one, so fewer files reach it and the
			-- files rule decides first; equal lines, one of them Shaken, test "then the weaker".
			local w = battle({
				me(),
				{ id = 2, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
				{ id = 3, side = 2, strength = 80, x = 0, z = 102, facing = math.pi },
			})
			local shaken = Battle.regiment(w, 3) :: any
			shaken.moraleState = "Shaken"
			t.expect((Targeting.update(w, Battle.regiment(w, 1) :: any, 200) :: any).id).toBe(3)
		end)

		t.it("keeps its target for 3 s after it leaves the arc, then lets go", function()
			local s = battle({
				me(),
				{ id = 2, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
				{ id = 3, side = 2, strength = 80, x = 20, z = 120, facing = math.pi },
			})
			local r = Battle.regiment(s, 1) :: any
			r.holdFacing = true
			Targeting.update(s, r, 200)
			t.expect(r.targetId).toBe(2)
			local e = Battle.regiment(s, 2) :: any
			e.x = 120 -- now 50° off
			s.time = 1
			Targeting.update(s, r, 200)
			t.expect(r.targetId).toBe(2)
			s.time = 4.1
			Targeting.update(s, r, 200)
			t.expect(r.targetId).toBe(3)
		end)
	end)
end
