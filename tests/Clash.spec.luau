--!strict
-- Dec 24, the fun audit: two regiments that bumped with no charge ordered stood locked together for
-- minutes, unable to fire or charge. Touching for 3 s now starts the hand to hand (Clash), the Charge
-- order works in contact, and only real contact counts. Also the charge's reaction volley (B9).
local Battle = require("../src/shared/Sim/Battle")
local Charge = require("../src/shared/Sim/Charge")
local Fixtures = require("./lib/Fixtures")
local Grid = require("../src/shared/Sim/Grid")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance

local function battle(regiments: { any }, extra: { [string]: any }?): any
	local config: any = { seed = 1, balance = B, regiments = regiments }
	for k, v in extra or {} do
		config[k] = v
	end
	local s = Battle.new(config)
	for _, r in s.regiments do
		r.holdFire = true
	end
	return s
end

local function foot(id: number, side: number, z: number, facing: number, more: { [string]: any }?): any
	local spec: any = { id = id, side = side, strength = 40, x = 0, z = z, facing = facing }
	for k, v in more or {} do
		spec[k] = v
	end
	return spec
end

-- Steps until `done` or `seconds` have gone; returns the time it took, or nil.
local function untilTrue(s: any, seconds: number, done: () -> boolean): number?
	local from = s.time
	while s.time - from < seconds do
		if done() then
			return s.time - from
		end
		Battle.step(s)
	end
	return nil
end

return function(t: TestKit.Kit)
	t.describe("Clash: touching regiments fight", function()
		t.it("two lines touching with no charge ordered both go hand to hand after about 3 s", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 2, math.pi) })
			local took = untilTrue(s, 10, function(): boolean
				return s.regiments[1].brawl ~= nil
			end)
			t.expect(took ~= nil).toBe(true)
			t.expect(took :: number).toBeNear(B.melee.clashAfter, 0.4)
			t.expect(s.regiments[2].brawl).toBe(s.regiments[1].brawl)
			untilTrue(s, 60, function(): boolean
				return s.regiments[1].brawl == nil
			end)
			t.expect(s.regiments[1].strength < 40 and s.regiments[2].strength < 40).toBe(true)
			t.expect(math.min(s.regiments[1].strength, s.regiments[2].strength)).toBe(0)
		end)

		t.it("lines near each other but not touching are left alone", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 12, math.pi) })
			t.expect(untilTrue(s, 30, function(): boolean
				return s.regiments[1].brawl ~= nil or s.inMelee[1] == true
			end)).toBe(nil)
		end)

		t.it("one told to march off before that gets away", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 2, math.pi) })
			untilTrue(s, 2, function(): boolean
				return false
			end)
			Battle.order(s, 1, { kind = "Move", x = 0, z = -80, facing = 0 })
			t.expect(untilTrue(s, 30, function(): boolean
				return s.regiments[1].brawl ~= nil
			end)).toBe(nil)
			t.expect(s.regiments[1].z).toBeLessThan(-20)
		end)

		t.it("a player may pull out of it after 3 s of fighting", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 2, math.pi) })
			untilTrue(s, 10, function(): boolean
				return s.regiments[1].brawl ~= nil
			end)
			untilTrue(s, B.charge.pullBackAfter + 0.5, function(): boolean
				return false
			end)
			Battle.order(s, 1, { kind = "Move", x = 0, z = -150, facing = 0 })
			Battle.step(s)
			t.expect(s.regiments[1].brawl).toBe(nil)
			t.expect(s.regiments[1].move ~= nil).toBe(true)
		end)

		t.it("horse standing against a square is thrown back, and the square stays one", function()
			local s = battle({
				foot(1, 1, 0, 0, { role = "Cavalry", strength = 20 }),
				foot(2, 2, 2, math.pi, { formation = "Square" }),
			})
			untilTrue(s, 12, function(): boolean
				return false
			end)
			t.expect(s.regiments[1].brawl).toBe(nil)
			t.expect(s.regiments[2].brawl).toBe(nil)
			t.expect(s.regiments[2].formation).toBe("Square")
			t.expect(s.inMelee[1]).toBe(nil)
			t.expect(s.regiments[1].z).toBeLessThan(-40)
		end)

		t.it("a regiment standing among men who are fighting its friends is drawn in", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 2, math.pi), foot(3, 1, -90, 0) })
			local third = s.regiments[3]
			untilTrue(s, 10, function(): boolean
				return s.regiments[1].brawl ~= nil
			end)
			third.z = -4 -- (it came up behind them)
			untilTrue(s, 60, function(): boolean
				return third.brawl ~= nil or s.regiments[2].strength == 0
			end)
			t.expect(third.brawl ~= nil).toBe(true)
		end)
	end)

	t.describe("Charge in contact", function()
		t.it("is taken at once, tired or just after another charge, and has no impact", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 2, math.pi) })
			untilTrue(s, 1, function(): boolean
				return false
			end)
			local r = s.regiments[1]
			r.stamina, r.chargeStartedAt = 5, s.time - 1
			t.expect((Charge.check(s, r, s.regiments[2]))).toBe(true)
			Battle.order(s, 1, { kind = "Charge" })
			local impacts = 0
			for _ = 1, 30 do
				for _, e in Battle.step(s) :: { any } do
					if e.kind == "Death" and e.cause == "charge" then
						impacts += 1
					end
				end
			end
			t.expect(r.brawl ~= nil and s.regiments[2].brawl == r.brawl).toBe(true)
			t.expect(impacts).toBe(0)
		end)

		t.it("still not at someone else, nor by horse against a square", function()
			local s = battle({
				foot(1, 1, 0, 0),
				foot(2, 2, 2, math.pi),
				foot(4, 2, 80, math.pi),
			})
			Battle.step(s)
			t.expect((Charge.check(s, s.regiments[1], s.regiments[3]))).toBe(false)
			local q = battle({
				foot(1, 1, 0, 0, { role = "Cavalry", strength = 20 }),
				foot(2, 2, 2, math.pi, { formation = "Square" }),
			})
			Battle.step(q)
			t.expect((Charge.check(q, q.regiments[1], q.regiments[2]))).toBe(false)
		end)
	end)

	t.describe("The volley at a charge", function()
		-- Regiment 1 charges 2, which is loaded; returns 2's volleys and its reload at the lock.
		local function charged(facing: number, grid: any?): (number, number)
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 60, facing) }, { grid = grid })
			local target = s.regiments[2]
			target.holdFacing = true
			target.formation = "Line"
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local volleys, reload = 0, 0
			for _ = 1, 200 do
				local c = s.regiments[1].charge
				-- (Free to fire only as the charge locks, so no aimed volley goes before.)
				target.holdFire = not (c ~= nil and Charge.gap(s.regiments[1], target) <= B.charge.infantryLock + 2)
				for _, e in Battle.step(s) :: { any } do
					if e.kind == "Volley" and e.from == 2 then
						volleys += 1
					end
				end
				c = s.regiments[1].charge
				if c and c.locked then
					reload = target.reload
					break
				end
			end
			return volleys, reload
		end

		t.it("goes off at one from the front", function()
			local volleys, reload = charged(math.pi)
			t.expect(volleys).toBe(1)
			t.expect(reload).toBeGreaterThan(10)
		end)

		t.it("a charge from behind doesn't eat the loaded volley", function()
			local volleys, reload = charged(0)
			t.expect(volleys).toBe(0)
			t.expect(reload).toBe(0)
		end)

		t.it("doesn't go through a wall", function()
			local grid = Grid.new(60, 60, 10, -300, -300)
			for x = -290, 290, 10 do
				local i, j = Grid.cellAt(grid, x, 45)
				grid.terrain[Grid.index(grid, i :: number, j :: number)] = "building"
			end
			local s = battle({ foot(1, 1, 30, 0), foot(2, 2, 62, math.pi) }, { grid = grid })
			local r = s.regiments[1]
			s.regiments[2].holdFire = false
			s.regiments[2].reload = 0
			-- (A charge that began before the house came between: Charge.check wants sight.)
			r.charge = { targetId = 2, phase = "Run", startedAt = 0, startX = 0, startZ = 0, runup = 20 }
			r.charging, r.chargeTargetId = true, 2
			local volleys = 0
			for _ = 1, 10 do
				for _, e in Battle.step(s) :: { any } do
					if e.kind == "Volley" and e.from == 2 then
						volleys += 1
					end
				end
			end
			t.expect(r.charge ~= nil and r.charge.locked == true).toBe(true)
			t.expect(volleys).toBe(0)
			t.expect(s.regiments[2].reload < 2).toBe(true)
		end)
	end)
end
