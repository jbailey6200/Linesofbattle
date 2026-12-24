--!strict
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local Fixtures = require("./lib/Fixtures")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Rng = require("../src/shared/Sim/Rng")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- Shooter at the origin facing +z, a target whose center is `range` studs ahead, holding fire.
local function duel(range: number, seed: number)
	local state = Battle.new({
		seed = seed,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = range - 1.25, facing = math.pi },
		},
	})
	Battle.order(state, 2, { kind = "FireMode", holdFire = true })
	return state
end

local function stepFor(state: any, seconds: number): { any }
	local events = {}
	for _ = 1, math.round(seconds / B.tickSeconds) do
		for _, e in Battle.step(state) do
			table.insert(events, e)
		end
	end
	return events
end

local function volleys(events: { any }): { any }
	local out = {}
	for _, e in events do
		if e.kind == "Volley" then
			table.insert(out, e)
		end
	end
	return out
end

return function(t: TestKit.Kit)
	t.describe("Fire by command", function()
		t.it("needs a 5 s hold; then fires 1.4 s after the order (Make ready, Present, Fire)", function()
			local state = duel(40, 1)
			Battle.order(state, 1, { kind = "FireMode", holdFire = true })
			stepFor(state, 3)
			local r1 = Battle.regiment(state, 1) :: any
			Battle.order(state, 1, { kind = "FireNow" }) -- only 3 s held: an ordinary fire-now
			stepFor(state, 0.1)
			t.expect(r1.commandFireAt).toBe(nil)
			t.expect(r1.holdFire).toBe(false)

			local s2 = duel(40, 2)
			Battle.order(s2, 1, { kind = "FireMode", holdFire = true })
			stepFor(s2, 6)
			Battle.order(s2, 1, { kind = "FireNow" })
			t.expect(#volleys(stepFor(s2, 1.3))).toBe(0)
			t.expect(#volleys(stepFor(s2, 0.2))).toBe(1)
			local r = Battle.regiment(s2, 1) :: any
			t.expect(r.holdFire).toBe(true) -- still holding for the next one
		end)

		t.it("at 40 studs beats auto-fire at 140 studs by at least ×2 kills per volley", function()
			local rng = Rng.new(4)
			local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
			local close = Fixtures.regiment(2, 2, 0, 38.75, math.pi)
			local far = Fixtures.regiment(3, 2, 0, 138.75, math.pi)
			local a, b = 0, 0
			for _ = 1, 4000 do
				a += Combat.volley(shooter, close, rng, B, { offense = B.command.closeAim }).hits
				b += Combat.volley(shooter, far, rng, B).hits
			end
			t.expect(a / b).toBeGreaterThan(2)
		end)

		t.it("costs the target an extra -5 morale within 50 studs", function()
			local state = duel(40, 3)
			Battle.order(state, 1, { kind = "FireMode", holdFire = true })
			stepFor(state, 6)
			local target = Battle.regiment(state, 2) :: any
			Battle.order(state, 1, { kind = "FireNow" })
			local events = stepFor(state, 1.5)
			local kills = volleys(events)[1].hits
			-- One volley's loss is capped at clamps.volleyMoraleMax (30).
			local expected =
				math.min(kills * 60 / 80 + (if kills >= 0.12 * 80 then 8 else 0) + 5, B.clamps.volleyMoraleMax)
			t.expect(100 - target.morale).toBeNear(expected, 1e-6)
		end)
	end)

	t.describe("Auto-face", function()
		local function setup(opts: { [string]: any }?)
			local o = opts or {}
			local state = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
					-- 60° off to the right, 120 studs away
					{ id = 2, side = 2, strength = 80, x = 104, z = 60, facing = math.rad(240) },
				},
			})
			Battle.order(state, 2, { kind = "FireMode", holdFire = true })
			if o.holdFacing then
				Battle.order(state, 1, { kind = "HoldFacing", on = true })
			end
			if o.facingOrder then
				Battle.order(state, 1, { kind = "Move", x = 0, z = 0, facing = 0 })
			end
			return state
		end

		t.it("turns a standing regiment toward an enemy outside its arc, at wheel speed", function()
			local state = setup()
			stepFor(state, 0.3)
			local r = Battle.regiment(state, 1) :: any
			t.expect(math.deg(r.facing)).toBeNear(B.movement.wheelDegPerSec * 0.3, 0.6)
			stepFor(state, 4.7)
			t.expect(r.targetId).toBe(2)
		end)

		t.it("does not auto-face with Hold facing, or within 10 s of a facing order", function()
			local held = setup({ holdFacing = true })
			stepFor(held, 3)
			t.expect((Battle.regiment(held, 1) :: any).facing).toBe(0)
			local ordered = setup({ facingOrder = true })
			stepFor(ordered, 9)
			t.expect((Battle.regiment(ordered, 1) :: any).facing).toBeNear(0, 1e-9)
			stepFor(ordered, 2)
			t.expect((Battle.regiment(ordered, 1) :: any).facing).toBeGreaterThan(0)
		end)
	end)

	t.describe("Round shot skip", function()
		t.it("never kills a man on the 8 studs where the ball skips over heads", function()
			local sure = Fixtures.balanceWith({ roundShot = { killChance = 1, killDecay = 1, maxKills = 100 } })
			local rng = Rng.new(2)
			local target = Fixtures.regiment(2, 2, 0, 0, 0)
			local positions = RegimentSim.worldPositions(target)
			-- Ball from the right flank along the ranks: graze at x = 30, skip zone x in [-18, -10].
			local shot = Combat.roundShot(300, -2, target, rng, sure, 0) :: any -- between the ranks (R7: 4 apart)
			local inGap, outside = 0, 0
			for _, slot in shot.victims do
				local x = positions[slot].x
				if x <= -10 and x >= -18 then
					inGap += 1
				else
					outside += 1
				end
			end
			t.expect(inGap).toBe(0)
			-- R7: files are 5 studs apart (were 2.5), so the 52 studs of path outside the skip pass
			-- about 20 men in the two ranks, not 40.
			t.expect(outside).toBeGreaterThan(14)
		end)
	end)
end
