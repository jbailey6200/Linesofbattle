--!strict
-- The horse's two new rules (Jeremy Dec 23: the horse rode at foot about once a minute, mostly to see
-- it form square, then rode out and straight back in): it rides only at foot that can't simply square
-- against it, and after a ride out it rests by its partner a while.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local Charge = require("../src/shared/Sim/Charge")
local Fixtures = require("./lib/Fixtures")
local HorsePlan = require("../src/shared/Sim/HorsePlan")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance
local C = B.charge
local H = HorsePlan.tune(B)

-- The horse's old rule (ai.horse.engagedPrey): steady line foot in a firefight with ours counts as prey.
-- Off since Dec 23 (light infantry: the horse's job is light in the open and foot that can't square).
local function withEngaged(fn: () -> ())
	local was = B :: any
	local copy = table.clone(was)
	copy.ai = table.clone(was.ai)
	copy.ai.horse = table.clone(was.ai.horse)
	copy.ai.horse.engagedPrey = true
	B = copy
	local ok, err = pcall(fn)
	B = was
	if not ok then
		error(err, 0)
	end
end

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

local function thin(r: any, left: number)
	for slot = 1, r.startingStrength - left do
		RegimentSim.kill(r, slot)
	end
end

-- Our foot 1 at the origin facing north; enemy foot 2 150 north facing it, worn to half; our horse 3
-- off the enemy's flank `out` studs east of it.
local function scene(out: number): (any, any, any, any)
	local s = battle({
		regiment(1, 1, 0, 0, 0),
		regiment(2, 2, 0, 150, math.pi),
		horse(3, 1, out, 150, -math.pi / 2),
	})
	thin(get(s, 2), 20)
	return s, get(s, 1), get(s, 2), get(s, 3)
end

return function(t: TestKit.Kit)
	t.describe("The horse rides only where foot can't just square (rule 1)", function()
		t.it("has its numbers in Balance ai.horse", function()
			t.expect(H.restAfter > 0 and H.restStrike > 0).toBe(true)
		end)

		t.it("no charge at unengaged line foot that can form square before it gets there", function()
			local s, own, foot, h = scene(260)
			local gap = Charge.gap(h, foot)
			t.expect(gap > HorsePlan.squareSeconds(foot, s.time) * C.cavalrySpeed).toBe(true)
			t.expect(gap <= C.horseSees).toBe(true)
			t.expect(HorsePlan.squaresInTime(h, foot, s.time, B)).toBe(true)
			-- Worn to half and round on its flank: an opening by the old list, but it would square.
			t.expect(HorsePlan.opening(h, foot, { h, own }, nil, s.time, B)).toBe(0)
		end)

		t.it("leaves the same steady foot alone in a firefight with ours (Dec 23), unless engagedPrey", function()
			local s0, own0, foot0, h0 = scene(260)
			own0.targetId = foot0.id
			t.expect(HorsePlan.opening(h0, foot0, { h0, own0 }, nil, s0.time, B)).toBe(0)
			withEngaged(function()
				local s, own, foot, h = scene(260)
				own.targetId = foot.id
				t.expect(HorsePlan.engaged(foot, { h, own }, B)).toBe(true)
				t.expect(HorsePlan.opening(h, foot, { h, own }, nil, s.time, B) > 0).toBe(true)
				-- ... or once it shoots at our foot,
				own.targetId = nil
				foot.targetId = own.id
				t.expect(HorsePlan.opening(h, foot, { h, own }, nil, s.time, B) > 0).toBe(true)
			end)
		end)

		t.it("charges foot in column, shaken foot, and foot too near to square in time", function()
			local s, own, foot, h = scene(260)
			foot.formation = "Column"
			t.expect(HorsePlan.fairPrey(h, foot, { h, own }, s.time, B)).toBe(true)
			foot.formation = "Line"
			foot.moraleState = "Shaken"
			t.expect(HorsePlan.fairPrey(h, foot, { h, own }, s.time, B)).toBe(true)
			foot.moraleState = "Steady"
			t.expect(HorsePlan.fairPrey(h, foot, { h, own }, s.time, B)).toBe(false)
			-- Close in, it can't square before the horse is on it.
			local s2, own2, foot2, h2 = scene(110)
			t.expect(HorsePlan.squaresInTime(h2, foot2, s2.time, B)).toBe(false)
			t.expect(HorsePlan.opening(h2, foot2, { h2, own2 }, nil, s2.time, B) > 0).toBe(true)
		end)

		t.it("never foot in square or forming it, engaged or not", function()
			local s, own, foot, h = scene(110)
			own.targetId = foot.id
			foot.formingTo, foot.formingUntil = "Square", s.time + 6
			t.expect(HorsePlan.fairPrey(h, foot, { h, own }, s.time, B)).toBe(false)
			t.expect(HorsePlan.opening(h, foot, { h, own }, nil, s.time, B)).toBe(0)
		end)

		t.it("doesn't ride at unengaged foot from afar in the plan (engagedPrey: then does once engaged)", function()
			withEngaged(function()
				local s = scene(260)
				local p: any = AIPlanner.new(1, 1)
				p.slots, p.partners = {}, { [3] = 1 }
				HorsePlan.plan(p, s)
				t.expect(p.horse[3].prey).toBe(nil)
				get(s, 1).targetId = 2
				HorsePlan.plan(p, s)
				t.expect(p.horse[3].prey).toBe(2)
			end)
		end)
	end)

	t.describe("After a ride out the horse rests by its partner (rule 2)", function()
		local function planner(): any
			local p: any = AIPlanner.new(1, 1)
			p.slots, p.partners = {}, { [3] = 1 }
			return p
		end

		t.it("rests restAfter s after a fight, then goes again", function()
			withEngaged(function()
				local s, own = scene(260)
				own.targetId = 2 -- an opening, 200 studs off
				local p = planner()
				HorsePlan.plan(p, s)
				local m = p.horse[3]
				m.prey, m.inAction = nil, true -- it was in a fight, and it is out of it now
				HorsePlan.plan(p, s)
				t.expect(m.restTill).toBe(s.time + H.restAfter)
				t.expect(m.prey).toBe(nil)
				t.expect(m.why ~= "prey").toBe(true)
				-- Its slot is its waiting place by its partner.
				local slot = p.slots[3]
				t.expect(slot ~= nil).toBe(true)
				t.expect(RegimentSim.distance(slot.x, slot.z, 0, 0) <= HorsePlan.STRAYS + 60).toBe(true)
				s.time += H.restAfter + 1
				HorsePlan.plan(p, s)
				t.expect(m.prey).toBe(2)
			end)
		end)

		t.it("rests after a ride given up (the prey formed square)", function()
			withEngaged(function()
				local s, own, foot = scene(260)
				own.targetId = 2
				local p = planner()
				HorsePlan.plan(p, s)
				local m = p.horse[3]
				t.expect(m.prey).toBe(2)
				foot.formingTo, foot.formingUntil = "Square", s.time + 6
				s.time += 1
				HorsePlan.plan(p, s)
				t.expect((m.restTill or 0) > s.time).toBe(true)
				-- The square stands again in line, still worn and engaged: it waits out its rest.
				foot.formingTo, foot.formingUntil = nil, nil
				m.left = {}
				s.time += 5
				HorsePlan.plan(p, s)
				t.expect(m.prey).toBe(nil)
			end)
		end)

		t.it("a clear opening close in, or enemy horse after its partner, still takes it out", function()
			withEngaged(function()
				local s, own, foot, h = scene(110)
				own.targetId = 2
				local p = planner()
				HorsePlan.plan(p, s)
				local m = p.horse[3]
				m.prey, m.restTill = nil, s.time + H.restAfter
				t.expect(Charge.gap(h, foot) <= H.restStrike).toBe(true)
				HorsePlan.plan(p, s)
				t.expect(m.prey).toBe(2)
				-- Enemy horse charging its partner, far off its rest: met at once.
				local s2 = battle({
					regiment(1, 1, 0, 0, 0),
					horse(3, 1, 150, -40, 0),
					horse(4, 2, 0, 150, math.pi),
				})
				local e = get(s2, 4)
				e.charge = { targetId = 1, phase = "Run", startedAt = s2.time, startX = 0, startZ = 150, runup = 0 }
				local p2 = planner()
				HorsePlan.plan(p2, s2)
				p2.horse[3].restTill = s2.time + H.restAfter
				p2.horse[3].prey = nil
				HorsePlan.plan(p2, s2)
				t.expect(p2.horse[3].prey).toBe(4)
			end)
		end)
	end)
end
