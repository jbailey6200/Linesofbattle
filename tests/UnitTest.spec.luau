--!strict
-- The unit testing ground (shared/Net/UnitTestRules): request checks, the roster, and the AI-off switch.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local RateLimiter = require("../src/server/Util/RateLimiter")
local TestKit = require("./lib/TestKit")
local UnitTest = require("../src/shared/Net/UnitTestRules")

local B = Fixtures.realBalance

-- A UnitTest battle as BattleService builds it: an AI hook for both sides, then the switch.
local function battle(setup: UnitTest.Setup, switch: boolean): any
	local planners = { AIPlanner.new(1, 7), AIPlanner.new(2, 7) }
	local config: any = {
		seed = 7,
		balance = B,
		regiments = UnitTest.roster(setup, 40),
		ai = AIPlanner.hook(planners),
		isHuman = function(_id: number): boolean
			return false
		end,
		camps = { { { x = 0, z = -400, facing = 0 } }, { { x = 0, z = 400, facing = math.pi } } },
	}
	if switch then
		UnitTest.battle(config)
	end
	return Battle.new(config)
end

-- Steps n ticks; counts the orders the AI queued (they wait in state.orders for the next tick).
local function run(state: any, n: number): number
	local queued = 0
	for _ = 1, n do
		Battle.step(state)
		queued += #state.orders
	end
	return queued
end

return function(t: TestKit.Kit)
	t.describe("UnitTest requests", function()
		t.it("takes only Line, Light, Cavalry and Artillery", function()
			t.expect(UnitTest.kind("Line")).toBe("Line")
			t.expect(UnitTest.kind("Light")).toBe("Light")
			t.expect(UnitTest.kind("Cavalry")).toBe("Cavalry")
			t.expect(UnitTest.kind("Artillery")).toBe("Artillery")
			t.expect(UnitTest.kind("line")).toBe(nil)
			t.expect(UnitTest.kind(1)).toBe(nil)
			t.expect(UnitTest.kind(nil)).toBe(nil)
			t.expect(UnitTest.kind({})).toBe(nil)
		end)

		t.it("takes counts of 1 or 2 only, whole and finite", function()
			t.expect(UnitTest.count(1)).toBe(1)
			t.expect(UnitTest.count(2)).toBe(2)
			for _, bad in { 0, 3, -1, 1.5, 0 / 0, math.huge, "1", true } do
				t.expect(UnitTest.count(bad)).toBe(nil)
			end
		end)

		t.it("rejects a Start with any bad argument", function()
			t.expect(UnitTest.setup("Line", 1, "Cavalry", 2)).toEqual({
				mine = "Line",
				mineCount = 1,
				enemy = "Cavalry",
				enemyCount = 2,
			})
			t.expect(UnitTest.setup("Line", 1, "Cavalry", 3)).toBe(nil)
			t.expect(UnitTest.setup("Guns", 1, "Line", 1)).toBe(nil)
			t.expect(UnitTest.setup("Line", nil, "Line", 1)).toBe(nil)
			t.expect(UnitTest.setup()).toBe(nil)
		end)

		t.it("knows only the panel's enemy orders", function()
			for _, name in UnitTest.ORDERS do
				t.expect(UnitTest.orderName(name)).toBe(name)
			end
			t.expect(UnitTest.orderName("rout")).toBe(nil)
			t.expect(UnitTest.orderName(3)).toBe(nil)
		end)

		t.it("lets Start/Reset through once in 2 s, buttons 8 in 2 s", function()
			local start = RateLimiter.new(UnitTest.START_LIMIT)
			t.expect((RateLimiter.check(start, "p", 0))).toBe(true)
			t.expect((RateLimiter.check(start, "p", 1))).toBe(false)
			t.expect((RateLimiter.check(start, "p", 2.1))).toBe(true)
			local buttons = RateLimiter.new(UnitTest.BUTTON_LIMIT)
			local passed = 0
			for k = 1, 20 do
				if RateLimiter.check(buttons, "p", k * 0.05) then
					passed += 1
				end
			end
			t.expect(passed).toBe(8)
		end)
	end)

	t.describe("UnitTest roster", function()
		t.it("puts the sides 250 studs apart facing each other, ids 1, 3 and 2, 4", function()
			local specs = UnitTest.roster({ mine = "Cavalry", mineCount = 2, enemy = "Light", enemyCount = 1 }, 40)
			t.expect(#specs).toBe(3)
			local mine, enemy = UnitTest.ids(specs)
			t.expect(mine).toEqual({ 1, 3 })
			t.expect(enemy).toEqual({ 2 })
			for _, s in specs do
				if s.side == 1 then
					t.expect(s.z).toBe(-125)
					t.expect(s.facing).toBe(0)
					t.expect(s.role).toBe("Cavalry")
					t.expect(s.strength).toBe(UnitTest.HORSE)
				else
					t.expect(s.z).toBe(125)
					t.expect(s.facing).toBe(math.pi)
					t.expect(s.role).toBe("Light")
					t.expect(s.strength).toBe(40)
					t.expect(s.x).toBe(0)
				end
			end
		end)
	end)

	t.describe("UnitTest spacing", function()
		t.it("puts two of a side far enough apart that their fronts don't touch, and face to face", function()
			local specs = UnitTest.roster({ mine = "Light", mineCount = 2, enemy = "Line", enemyCount = 2 }, 40)
			local x = {}
			for _, s in specs do
				x[s.id] = s.x
			end
			-- Loose: 20 files 10 studs apart, 200 wide.
			t.expect(x[3] - x[1] >= 200 + UnitTest.SIDE_ROOM).toBe(true)
			t.expect(x[1]).toBe(x[2])
			t.expect(x[3]).toBe(x[4])
		end)
	end)

	t.describe("UnitTest AI switch", function()
		t.it("without the switch the AI does give orders (the check below means something)", function()
			local state = battle(UnitTest.DEFAULT, false)
			t.expect(run(state, 300)).toBeGreaterThan(0)
		end)

		for _, kinds in { { "Line", "Line" }, { "Cavalry", "Light" }, { "Line", "Cavalry" }, { "Light", "Light" } } do
			t.it(`with it no AI order comes in 600 ticks, and nobody moves ({kinds[1]} v {kinds[2]})`, function()
				local state = battle({ mine = kinds[1], mineCount = 2, enemy = kinds[2], enemyCount = 2 }, true)
				t.expect(state.ai).toBe(nil)
				t.expect(state.camps).toBe(nil)
				t.expect(state.hold).toBe(nil)
				local before = {}
				for _, r in state.regiments do
					before[r.id] = { x = r.x, z = r.z, facing = r.facing, formation = r.formation }
				end
				t.expect(run(state, 600)).toBe(0)
				for _, r in state.regiments do
					local b = before[r.id]
					t.expect(r.x).toBeNear(b.x, 0.01)
					t.expect(r.z).toBeNear(b.z, 0.01)
					t.expect(r.facing).toBeNear(b.facing, 0.01)
					t.expect(r.formation).toBe(b.formation)
					t.expect(r.charge).toBe(nil)
					t.expect(r.move).toBe(nil)
				end
			end)
		end
	end)

	t.describe("UnitTest standing fire", function()
		t.it("left alone within range, both stand where they are and fire", function()
			local state = battle(UnitTest.DEFAULT, true)
			for _, r in state.regiments do
				r.z = if r.side == 1 then -60 else 60 -- 120 studs apart: in musket range
			end
			local volleys = 0
			for _ = 1, 300 do
				for _, e in Battle.step(state) do
					if e.kind == "Volley" then
						volleys += 1
					end
				end
				t.expect(#state.orders).toBe(0)
			end
			t.expect(volleys).toBeGreaterThan(1)
			for _, r in state.regiments do
				t.expect(r.z).toBeNear(if r.side == 1 then -60 else 60, 0.01)
				t.expect(r.move).toBe(nil)
			end
		end)
	end)

	t.describe("UnitTest enemy orders", function()
		t.it("turns each button into Sim orders for the enemy only", function()
			local state = battle({ mine = "Line", mineCount = 1, enemy = "Cavalry", enemyCount = 2 }, true)
			local _, enemy = UnitTest.ids(state.regiments)
			local walk, charging = UnitTest.enemyOrders(state, "walk", enemy)
			t.expect(#walk).toBe(4) -- Pace and Move, for each of two
			t.expect(#charging).toBe(0)
			for _, o in walk do
				t.expect(o.id % 2).toBe(0)
				if o.order.kind == "Move" then
					t.expect(o.order.x).toBe(0)
					t.expect(o.order.z).toBe(-125)
				else
					t.expect(o.order.run).toBe(false)
				end
			end
			local _, charge = UnitTest.enemyOrders(state, "charge", enemy)
			t.expect(charge).toEqual(enemy)
			-- Horse can't form square; it can form column.
			t.expect(#(UnitTest.enemyOrders(state, "square", enemy))).toBe(0)
			t.expect(#(UnitTest.enemyOrders(state, "column", enemy))).toBe(2)
			-- Light infantry: no square; its "Line" is Loose.
			local light = battle({ mine = "Line", mineCount = 1, enemy = "Light", enemyCount = 1 }, true)
			t.expect(#(UnitTest.enemyOrders(light, "square", { 2 }))).toBe(0)
			local loose = UnitTest.enemyOrders(light, "line", { 2 })
			t.expect(loose[1].order.formation).toBe("Loose")
			local hold = UnitTest.enemyOrders(state, "hold", enemy)
			t.expect(hold[1].order.holdFire).toBe(true)
		end)

		t.it("a walk order brings the enemy in, and they fight", function()
			local state = battle(UnitTest.DEFAULT, true)
			for _, o in UnitTest.enemyOrders(state, "walk", { 2 }) do
				Battle.order(state, o.id, o.order)
			end
			local volleys = 0
			for _ = 1, 600 do
				for _, e in Battle.step(state) do
					if e.kind == "Volley" then
						volleys += 1
					end
				end
			end
			t.expect(volleys).toBeGreaterThan(0)
		end)
	end)
end
