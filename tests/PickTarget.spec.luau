--!strict
-- Picking a target (Dec 24, Jeremy: "allow you to select which unit to focus fire on or charge
-- instead of it being 'closer' all the time").
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local HitTest = require("../src/shared/Net/HitTest")
local InputMachine = require("../src/client/Input/InputMachine")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function battle(specs: { any })
	return Battle.new({ seed = 1, balance = B, regiments = specs })
end

local function me()
	return { id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 }
end

local function enemy(id: number, x: number, z: number)
	return { id = id, side = 2, strength = 40, x = x, z = z, facing = math.pi }
end

local ENEMY = { kind = "enemy", regimentId = 9 } :: InputMachine.Hit
local GROUND = { kind = "ground" } :: InputMachine.Hit

local function orders(intents: { any }): { any }
	local out = {}
	for _, i in intents do
		if i.kind == "Order" then
			table.insert(out, i.order)
		end
	end
	return out
end

return function(t: TestKit.Kit)
	t.describe("Picking a target (Dec 24)", function()
		t.it("the pick is fired on ahead of a nearer enemy", function()
			local s = battle({ me(), enemy(2, 0, 80), enemy(3, 10, 130) })
			Battle.order(s, 1, { kind = "Target", targetId = 3 })
			Battle.step(s)
			local r = Battle.regiment(s, 1) :: any
			local target = Targeting.update(s, r, 200)
			t.expect((target :: any).id).toBe(3)
		end)

		t.it("out of range the pick is kept, the men fire on another, then go back to the pick", function()
			local s = battle({ me(), enemy(2, 0, 90), enemy(3, 0, 400) })
			Battle.order(s, 1, { kind = "Target", targetId = 3 })
			Battle.step(s)
			local r = Battle.regiment(s, 1) :: any
			local target = Targeting.update(s, r, 200)
			t.expect((target :: any).id).toBe(2)
			t.expect(r.assignedTargetId).toBe(3)
			local far = Battle.regiment(s, 3) :: any
			far.z = 140
			target = Targeting.update(s, r, 200)
			t.expect((target :: any).id).toBe(3)
		end)

		t.it("the pick ends when that regiment is dead or spent; a broken one stays picked", function()
			local s = battle({ me(), enemy(2, 0, 90), enemy(3, 0, 140) })
			local r = Battle.regiment(s, 1) :: any
			local picked = Battle.regiment(s, 3) :: any
			Battle.order(s, 1, { kind = "Target", targetId = 3 })
			Battle.step(s)
			picked.moraleState = "Broken"
			Targeting.update(s, r, 200)
			t.expect(r.assignedTargetId).toBe(3)
			picked.moraleState = "Spent"
			Targeting.update(s, r, 200)
			t.expect(r.assignedTargetId).toBe(nil)
		end)

		t.it("a Target order with no id clears the pick", function()
			local s = battle({ me(), enemy(2, 0, 90), enemy(3, 0, 140) })
			Battle.order(s, 1, { kind = "Target", targetId = 3 })
			Battle.step(s)
			Battle.order(s, 1, { kind = "Target" })
			Battle.step(s)
			local r = Battle.regiment(s, 1) :: any
			t.expect(r.assignedTargetId).toBe(nil)
			t.expect((Targeting.update(s, r, 200) :: any).id).toBe(2)
		end)

		t.it("a finger tap on an enemy picks him; a finger drag over him only turns the camera", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.pointerDown(m, { x = 300, y = 200 }, { x = 0, z = 90 }, ENEMY, 0, true)
			local out = orders(InputMachine.pointerUp(m, { x = 0, z = 90 }, ENEMY, false, 0.1))
			t.expect(#out).toBe(1)
			t.expect(out[1].kind).toBe("Target")
			t.expect(out[1].targetId).toBe(9)

			InputMachine.pointerDown(m, { x = 300, y = 200 }, { x = 0, z = 90 }, ENEMY, 1, true)
			InputMachine.pointerMove(m, { x = 360, y = 210 }, { x = 20, z = 90 })
			t.expect(#orders(InputMachine.pointerUp(m, { x = 20, z = 90 }, ENEMY, false, 1.2))).toBe(0)
		end)

		t.it("a tap on the enemy already picked clears the pick", function()
			local m = InputMachine.new(1)
			m.focus = 9
			InputMachine.pointerDown(m, { x = 300, y = 200 }, { x = 0, z = 90 }, ENEMY, 0, true)
			local out = orders(InputMachine.pointerUp(m, { x = 0, z = 90 }, ENEMY, false, 0.1))
			t.expect(out[1].kind).toBe("Target")
			t.expect(out[1].targetId).toBe(nil)
		end)

		t.it("a click on an enemy picks him; a finger tap on the ground picks nothing", function()
			local m = InputMachine.new(1)
			m.selected = 1
			InputMachine.pointerDown(m, { x = 300, y = 200 }, { x = 0, z = 90 }, ENEMY, 0)
			local out = orders(InputMachine.pointerUp(m, { x = 0, z = 90 }, ENEMY, false, 0.1))
			t.expect(out[1].kind).toBe("Target")
			t.expect(out[1].targetId).toBe(9)

			local phone = InputMachine.new(1)
			InputMachine.pointerDown(phone, { x = 300, y = 200 }, { x = 0, z = 50 }, GROUND, 0, true)
			t.expect(#orders(InputMachine.pointerUp(phone, { x = 0, z = 50 }, GROUND, false, 0.1))).toBe(0)
		end)

		t.it("on screen: the regiment with a man nearest the tap, within the pad, never one behind", function()
			local list = {
				{ id = 2, men = { { x = 100, y = 100, depth = 80 }, { x = 140, y = 100, depth = 80 } } },
				{ id = 3, men = { { x = 160, y = 104, depth = 150 } } },
				{ id = 4, men = { { x = 400, y = 400, depth = -20 } } },
			}
			t.expect(HitTest.pickOnScreen(list, 156, 103, 30)).toBe(3)
			t.expect(HitTest.pickOnScreen(list, 104, 100, 30)).toBe(2)
			t.expect(HitTest.pickOnScreen(list, 400, 400, 30)).toBe(nil)
			t.expect(HitTest.pickOnScreen(list, 250, 250, 30)).toBe(nil)
		end)
	end)
end
