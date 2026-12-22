--!strict
-- Light infantry's stakes (Jeremy Dec 22).
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local OrderRules = require("../src/shared/Net/OrderRules")
local Stakes = require("../src/shared/Sim/Stakes")
local TestKit = require("./lib/TestKit")

local function scene(role: string, horseX: number, horseZ: number, facing: number): (any, any, any)
	local s = Battle.new({
		seed = 5,
		balance = Balance :: any,
		regiments = {
			{ id = 1, side = 1, role = "Cavalry", strength = 30, x = horseX, z = horseZ, facing = facing },
			{ id = 2, side = 2, role = role, strength = 40, x = 0, z = 0, facing = math.pi, holdFire = true },
		} :: any,
	})
	local foot = Battle.regiment(s, 2) :: any
	foot.holdFacing = true
	return s, Battle.regiment(s, 1) :: any, foot
end

local function steps(s: any, seconds: number, done: (() -> boolean)?): boolean
	for _ = 1, math.floor(seconds * 10) do
		Battle.step(s)
		if done and done() then
			return true
		end
	end
	return false
end

return function(t: TestKit.Kit)
	t.describe("Stakes", function()
		t.it("light infantry plants a row in 8 s standing still and takes it up in 4", function()
			local s, _, foot = scene("Light", 0, -400, 0)
			Battle.order(s, 2, { kind = "Stakes", on = true } :: any)
			steps(s, 7)
			t.expect(foot.stakes).toBe(nil)
			steps(s, 2)
			t.expect(foot.stakes.z).toBeNear(-Stakes.AHEAD, 0.01)
			Battle.order(s, 2, { kind = "Stakes", on = false } :: any)
			steps(s, 5)
			t.expect(foot.stakes).toBe(nil)
		end)

		t.it("marching off before they are done leaves none", function()
			local s, _, foot = scene("Light", 0, -400, 0)
			Battle.order(s, 2, { kind = "Stakes", on = true } :: any)
			steps(s, 3)
			Battle.order(s, 2, { kind = "Move", x = 0, z = 30, facing = math.pi } :: any)
			steps(s, 10)
			t.expect(foot.stakes).toBe(nil)
		end)

		t.it("only light infantry has them", function()
			local s = scene("Line", 0, -400, 0)
			local ctx = { state = s, regimentId = 2, originX = 0, originZ = 0, halfSize = 1600 }
			local _, why = OrderRules.toSim({ kind = "Stakes", x = 0, z = 0, arg = 1 }, ctx)
			t.expect(why).toBe("cannotOrder")
			s = scene("Light", 0, -400, 0)
			ctx.state = s
			t.expect((OrderRules.toSim({ kind = "Stakes", x = 0, z = 0, arg = 1 }, ctx) :: any).on).toBe(true)
		end)

		t.it("horse charging the front loses its front riders on them and turns away", function()
			local s, horse, foot = scene("Light", 0, -90, 0)
			foot.holdFire = true
			foot.stakes = { x = 0, z = -Stakes.AHEAD, facing = math.pi, half = 55 }
			Battle.order(s, 1, { kind = "Charge", targetId = 2 } :: any)
			t.expect(steps(s, 15, function()
				return horse.strength < 30
			end)).toBe(true)
			t.expect(horse.strength).toBe(24)
			t.expect(horse.z).toBeLessThan(-Stakes.AHEAD)
			steps(s, 8)
			t.expect(foot.brawl).toBe(nil)
			t.expect(foot.strength).toBe(40)
			t.expect(horse.z).toBeLessThan(-80)
		end)

		t.it("does nothing from the flank, or once the regiment has left its row", function()
			local s, horse, foot = scene("Light", 140, 4, -math.pi / 2)
			foot.stakes = { x = 0, z = -Stakes.AHEAD, facing = math.pi, half = 55 }
			Battle.order(s, 1, { kind = "Charge", targetId = 2 } :: any)
			t.expect(steps(s, 15, function()
				return horse.brawl ~= nil
			end)).toBe(true)
			t.expect(Stakes.between(foot, 0, -90) == nil).toBe(true) -- fighting already
			foot.brawl = nil
			foot.x, foot.z = 0, 0
			t.expect(Stakes.between(foot, 0, -90)).toBe(90 - Stakes.AHEAD)
			foot.z = 20
			t.expect(Stakes.between(foot, 0, -90)).toBe(nil)
		end)
	end)
end
