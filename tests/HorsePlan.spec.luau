--!strict
-- The AI's horse (HorsePlan, Dec 22): a threat that waits for an opening, hits, and rides out again.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local HorsePlan = require("../src/shared/Sim/HorsePlan")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")
local Visibility = require("../src/shared/Sim/Visibility")

local B = Fixtures.realBalance
local C = B.charge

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

local function battle(specs: { any }, sides: { number }): any
	local planners: { any } = {}
	for _, side in sides do
		table.insert(planners, AIPlanner.new(side, 1))
	end
	return Battle.new({ seed = 1, balance = B, regiments = specs, ai = AIPlanner.hook(planners) })
end

local function get(s: any, id: number): any
	return Battle.regiment(s, id) :: any
end

local function thin(r: any, left: number)
	for slot = 1, r.startingStrength - left do
		RegimentSim.kill(r, slot)
	end
end

return function(t: TestKit.Kit)
	t.describe("The AI's horse (HorsePlan)", function()
		t.it(
			"sees an opening in foot that fights, marches in column, or is worn down; not in a line facing it",
			function()
				local s = battle(
					{ horse(1, 1, 0, 0, 0), regiment(2, 2, 0, 75, math.pi), regiment(3, 1, 200, 0, 0) },
					{}
				)
				local h, foot, own = get(s, 1), get(s, 2), get(s, 3)
				local friends = { h, own }
				local function opening(): number
					return HorsePlan.opening(h, foot, friends, nil, 100, B)
				end
				t.expect(opening()).toBe(0) -- a full line facing it
				foot.brawl, own.brawl = 3, 3
				local pinned = opening()
				t.expect(pinned > 0).toBe(true)
				foot.brawl, own.brawl = nil, nil
				foot.formation = "Column"
				t.expect(opening() > 0 and opening() < pinned).toBe(true)
				foot.formation = "Square"
				t.expect(opening()).toBe(0)
				foot.formation = "Line"
				thin(foot, 14)
				t.expect(opening() > 0).toBe(true)
				h.stamina = B.stamina.horse.aiChargeAbove - 1
				t.expect(opening()).toBe(0) -- it keeps wind to ride out again
				h.stamina = 100
				h.chargeStartedAt = 100 - C.horseBetween + 1
				t.expect(opening()).toBe(0) -- one charge at a time
			end
		)

		t.it("doesn't charge a square, nor one that will be formed before it gets there", function()
			local s = battle({ horse(1, 1, 0, 0, 0), regiment(2, 2, 0, 75, math.pi) }, {})
			local h, foot = get(s, 1), get(s, 2)
			foot.formation = "Column"
			foot.formingTo, foot.formingUntil = "Square", 101
			t.expect(HorsePlan.opening(h, foot, { h }, nil, 100, B)).toBe(0)
			foot.formingUntil = 106
			t.expect(HorsePlan.opening(h, foot, { h }, nil, 100, B) > 0).toBe(true)
		end)

		t.it("meets enemy horse that is after its foot, and leaves other horse alone", function()
			local s = battle({
				horse(1, 1, 0, 0, 0),
				horse(2, 2, 0, 100, math.pi),
				regiment(3, 1, -400, 0, 0),
			}, {})
			local h, e, own = get(s, 1), get(s, 2), get(s, 3)
			local friends = { h, own }
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B)).toBe(0)
			e.charge = { targetId = 3, phase = "Run", startedAt = 100, startX = 0, startZ = 0, runup = 0 }
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B) > 0).toBe(true)
			e.charge = nil
			-- At its own post, only when clearly the stronger (Dec 22: equal horse fought to 10 and 5 men).
			local post = { x = 0, z = 40, facing = 0 }
			t.expect(HorsePlan.opening(h, e, friends, post, 100, B)).toBe(0)
			thin(e, 20)
			t.expect(HorsePlan.opening(h, e, friends, post, 100, B) > 0).toBe(true)
			-- Not when badly outnumbered, even against horse after its foot.
			e.charge = { targetId = 3, phase = "Run", startedAt = 100, startX = 0, startZ = 0, runup = 0 }
			thin(h, 10)
			t.expect(HorsePlan.opening(h, e, friends, post, 100, B)).toBe(0)
		end)

		t.it("a handful of horse, or blown horse, leaves enemy horse alone", function()
			local s = battle({ horse(1, 1, 0, 0, 0), horse(2, 2, 0, 100, math.pi), regiment(3, 1, -100, 0, 0) }, {})
			local h, e, own = get(s, 1), get(s, 2), get(s, 3)
			e.charge = { targetId = 3, phase = "Run", startedAt = 100, startX = 0, startZ = 0, runup = 0 }
			t.expect(HorsePlan.opening(h, e, { h, own }, nil, 100, B) > 0).toBe(true)
			h.stamina = B.stamina.minRun - 1
			t.expect(HorsePlan.opening(h, e, { h, own }, nil, 100, B)).toBe(0)
			h.stamina = 100
			thin(h, C.horseRemnant)
			thin(e, C.horseRemnant)
			t.expect(HorsePlan.opening(h, e, { h, own }, nil, 100, B)).toBe(0)
		end)

		t.it("its place is close off its partner's open flank, a little back, never far", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				regiment(2, 1, -130, 0, 0),
				horse(3, 1, -300, -50, 0),
				regiment(4, 2, 0, 600, math.pi),
				regiment(6, 2, 60, 120, math.pi),
			}, {})
			local f, other, h, enemy, close = get(s, 1), get(s, 2), get(s, 3), get(s, 4), get(s, 6)
			-- The open side is away from the other foot, whichever side the horse is on now.
			local side = HorsePlan.openSide(f, 0, h, { f, other, h })
			local rx = RegimentSim.right(0)
			t.expect(side * rx > 0).toBe(true) -- (other stands at -x)
			local fx, fz = RegimentSim.center(f)
			local function fromEnd(slot: any): number
				return RegimentSim.distance(slot.x, slot.z, fx, fz) - Visibility.footprint(f).halfWidth
			end
			local far = HorsePlan.place(f, 0, side, { enemy }, C.horseClear)
			t.expect(fromEnd(far)).toBeLessThan(HorsePlan.BESIDE + HorsePlan.BACK[1] + 1)
			-- With the enemy close it goes back, but no farther than BACK[2].
			local near = HorsePlan.place(f, 0, side, { close }, C.horseClear)
			t.expect(near.z < far.z).toBe(true)
			t.expect(fromEnd(near)).toBeLessThan(HorsePlan.BESIDE + HorsePlan.BACK[2] + 1)
			t.expect(fz - near.z).toBeLessThan(HorsePlan.BACK[2] + 1)
		end)

		t.it("strikes only in its partner's fight", function()
			local s = battle(
				{ regiment(1, 1, 0, 0, 0), regiment(2, 2, 0, 150, math.pi), regiment(4, 2, 800, 0, 0) },
				{}
			)
			local f, close, away = get(s, 1), get(s, 2), get(s, 4)
			t.expect(HorsePlan.near(close, f)).toBe(true)
			t.expect(HorsePlan.near(away, f)).toBe(false)
			away.targetId = 1
			t.expect(HorsePlan.near(away, f)).toBe(true)
		end)

		t.it("runs to an empty node only near its partner, and leaves ours and the enemy's foot alone", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				horse(3, 1, 60, -40, 0),
				regiment(2, 2, 0, 900, math.pi),
				regiment(4, 2, 250, 120, math.pi),
			}, {})
			local f, h, enemy = get(s, 1), get(s, 3), get(s, 2)
			local function node(id: number, x: number, z: number): any
				return { id = id, x = x, z = z, held = false, banner = 0, up = 0 }
			end
			local near, far = node(1, 250, 0), node(2, 0, 500)
			s.hold = { nodes = { near, far }, points = { 0, 0 } }
			local x = HorsePlan.nodeFor(s, h, nil, { enemy }, f)
			t.expect(x).toBe(250)
			-- Ours already: no.
			near.held, near.banner, near.up = true, 1, 1
			t.expect(HorsePlan.nodeFor(s, h, nil, { enemy }, f)).toBe(nil)
			-- The pair's own node only within NODE; behind on points it reaches farther for another.
			near.held, near.banner, near.up = false, 0, 0
			near.x = HorsePlan.SIDE + 40
			t.expect(HorsePlan.nodeFor(s, h, nil, { enemy }, f)).toBe(nil)
			s.hold.points = { 10, 50 }
			t.expect(HorsePlan.nodeFor(s, h, nil, { enemy }, f)).toBe(near.x)
			-- Enemy foot at it: no.
			s.hold.points = { 0, 0 }
			near.x = 250
			local guard = get(s, 4)
			t.expect(HorsePlan.nodeFor(s, h, nil, { enemy }, f)).toBe(250)
			t.expect(HorsePlan.nodeFor(s, h, nil, { enemy, guard }, f)).toBe(nil)
		end)

		t.it("rides with the partner the caller gives it, not the nearest foot", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				regiment(3, 1, 400, 0, 0),
				horse(5, 1, 20, -100, 0),
				regiment(2, 2, 200, 700, math.pi),
			}, {})
			local p = AIPlanner.new(1, 1) :: any
			p.slots = {}
			p.partners = { [5] = 3 }
			HorsePlan.plan(p, s)
			local slot = p.slots[5]
			t.expect(RegimentSim.distance(slot.x, slot.z, 400, 0))
				.toBeLessThan(Visibility.footprint(get(s, 3)).halfWidth + 140)
			-- Without one it takes the nearest of its foot.
			local q = AIPlanner.new(1, 1) :: any
			q.slots = {}
			HorsePlan.plan(q, s)
			t.expect(RegimentSim.distance(q.slots[5].x, q.slots[5].z, 0, 0)).toBeLessThan(200)
		end)

		t.it("waits beside its foot, out of the enemy's muskets, while there is no opening", function()
			local s = battle({
				regiment(1, 1, 0, -60, 0, { holdFire = true }),
				regiment(2, 2, 0, 70, math.pi, { holdFire = true }),
				horse(3, 1, -90, -120, 0),
			}, { 1 })
			local h, foot, own = get(s, 3), get(s, 2), get(s, 1)
			-- (Nobody loses a man, so no flank is worth riding for.)
			own.stats = table.clone(own.stats)
			for _ = 1, 600 do
				own.reload = 10
				Battle.step(s)
				t.expect(h.charge == nil).toBe(true)
			end
			local d = RegimentSim.distance(h.x, h.z, foot.x, foot.z)
			t.expect(d).toBeGreaterThan(B.weapons.musket.effectiveRange)
			t.expect(RegimentSim.distance(h.x, h.z, own.x, own.z)).toBeLessThan(260)
		end)

		t.it("two horse regiments with their foot far apart don't seek each other out", function()
			local s = battle({
				horse(1, 1, 0, -150, 0),
				horse(2, 2, 0, 150, math.pi),
				regiment(3, 1, 0, -500, 0),
				regiment(4, 2, 0, 500, math.pi),
			}, { 1, 2 })
			for _ = 1, 200 do
				Battle.step(s)
				t.expect(get(s, 1).charge == nil and get(s, 2).charge == nil).toBe(true)
			end
		end)

		t.it("rides out of a fight after some seconds, clear of the enemy, and rests before the next", function()
			local s = battle({
				regiment(1, 1, 0, -200, 0, { holdFire = true }),
				regiment(2, 2, 0, 90, math.pi, { holdFire = true }),
				horse(3, 1, 0, 0, 0),
			}, { 1 })
			local h, foot = get(s, 3), get(s, 2)
			Battle.order(s, 3, { kind = "Charge", targetId = 2 })
			local fought, left, started = nil :: number?, nil :: number?, nil :: number?
			for _ = 1, 600 do
				Battle.step(s)
				if h.brawl and not fought then
					fought, started = s.time, h.chargeStartedAt
				elseif fought and not left and h.brawl == nil then
					left = s.time
				end
				if left and s.time > (left :: number) + 20 then
					break
				end
			end
			t.expect(left ~= nil).toBe(true)
			t.expect(h.strength > C.horseRemnant and foot.strength > 0).toBe(true)
			t.expect((left :: number) - (fought :: number)).toBeLessThan(B.ai.meleeHoldMax + 4)
			t.expect(RegimentSim.distance(h.x, h.z, foot.x, foot.z)).toBeGreaterThan(100)
			t.expect(h.chargeStartedAt).toBe(started) -- no second charge yet
		end)

		t.it("a charge and a fight leave horse short of wind, and it rests slower than foot", function()
			local own = B.stamina.horse
			local oneCharge = own.charge * C.cavalryRange / C.cavalrySpeed + own.fight * 8
			t.expect(100 - oneCharge).toBeLessThan(own.aiChargeAbove)
			t.expect(100 - oneCharge).toBeGreaterThan(B.stamina.minRun)
			t.expect(own.restGain).toBeLessThan(B.stamina.restGain)
			local s = battle({ horse(1, 1, 0, 0, 0), regiment(2, 1, 200, 0, 0) }, {})
			get(s, 1).stamina, get(s, 2).stamina = 0, 0
			for _ = 1, 100 do
				Battle.step(s)
			end
			t.expect(get(s, 1).stamina).toBeNear(own.restGain * 10, 1)
			t.expect(get(s, 2).stamina).toBeNear(B.stamina.restGain * 10, 1)
		end)

		t.it("horse ordered out of a fight turns and rides, it doesn't back away", function()
			local s = battle({ horse(1, 1, 0, 0, 0), regiment(2, 2, 0, 80, math.pi, { holdFire = true }) }, {})
			local h = get(s, 1)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			for _ = 1, 100 do
				Battle.step(s)
			end
			t.expect(h.brawl ~= nil).toBe(true)
			local fromX, fromZ = h.x, h.z
			local x, z, facing = HorsePlan.rideOut(s, h)
			Battle.order(s, 1, { kind = "Move", x = x, z = z, facing = facing })
			for _ = 1, 100 do
				Battle.step(s)
			end
			t.expect(h.brawl == nil).toBe(true)
			t.expect(RegimentSim.distance(fromX, fromZ, h.x, h.z)).toBeGreaterThan(70)
		end)
	end)
end
