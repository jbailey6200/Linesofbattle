--!strict
local Battle = require("../src/shared/Sim/Battle")
local Disorder = require("../src/shared/Sim/Disorder")
local Fixtures = require("./lib/Fixtures")
local Melee = require("../src/shared/Sim/Melee")
local OfficerRules = require("../src/shared/Net/OfficerRules")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

type Spec = RegimentSim.Spec

local function battle(specs: { Spec }, seed: number?): any
	return Battle.new({ seed = seed or 1, balance = B, regiments = specs })
end

-- Steps until `pred` holds (or `limit` ticks); returns the charge events seen.
local function run(state: any, ticks: number, pred: ((any) -> boolean)?): { [string]: number }
	local seen: { [string]: number } = {}
	for _ = 1, ticks do
		for _, e in Battle.step(state) do
			if e.kind == "Charge" then
				seen[e.what] = (seen[e.what] or 0) + 1
			end
		end
		if pred and pred(state) then
			break
		end
	end
	return seen
end

local function cavalryAt(z: number, facing: number?): Spec
	return { id = 1, side = 1, role = "Cavalry", strength = 40, x = 0, z = z, facing = facing or 0 }
end

local function lineAt(z: number, facing: number, extra: { [string]: any }?): Spec
	local s: { [string]: any } = { id = 2, side = 2, strength = 80, x = 0, z = z, facing = facing }
	for k, v in extra or {} do
		s[k] = v
	end
	return s :: any
end

local function losses(state: any, id: number): number
	local r = Battle.regiment(state, id) :: any
	return r.startingStrength - r.strength
end

return function(t: TestKit.Kit)
	t.describe("Cavalry charge (7B.10)", function()
		-- Charges and steps until the horse has gone in and `seconds` more have passed.
		local function goIn(facing: number, seed: number, seconds: number, extra: { [string]: any }?): any
			local e: { [string]: any } = { holdFire = true, strength = 40 }
			for k, v in extra or {} do
				e[k] = v
			end
			local s = battle({ cavalryAt(0), lineAt(90, facing, e) }, seed)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local seen = run(s, 60, function(st: any): boolean
				return (Battle.regiment(st, 1) :: any).brawl ~= nil
			end)
			t.expect(seen.impact).toBe(1)
			run(s, math.floor(seconds / B.tickSeconds))
			return s
		end

		t.it("goes in man to man, riding many down: a braced front less than a flank or rear", function()
			local function avg(facing: number): number
				local sum = 0
				for seed = 1, 20 do
					sum += losses(goIn(facing, seed, 3), 2)
				end
				return sum / 20
			end
			local front, rear = avg(math.pi), avg(0)
			t.expect(front).toBeGreaterThan(6) -- of 40
			t.expect(rear).toBeGreaterThan(front * 1.2)
			t.expect(rear).toBeLessThan(24)
		end)

		t.it("rides on through the line and wheels round to come again", function()
			local s = goIn(math.pi, 3, 0)
			local r = Battle.regiment(s, 1) :: any
			local line = Battle.regiment(s, 2) :: any
			local beyond, back = 0, 0
			local passed: { [number]: boolean } = {}
			for _ = 1, 80 do
				Battle.step(s)
				for slot, f in r.fighters or {} do
					if f.pos.z > 100 and not passed[slot] then
						passed[slot] = true
						beyond += 1
					elseif passed[slot] and math.cos(f.pos.yaw) < -0.5 then
						back += 1
						passed[slot] = nil
					end
				end
			end
			t.expect(line.brawl ~= nil or line.strength == 0).toBe(true)
			t.expect(beyond).toBeGreaterThan(8)
			t.expect(back).toBeGreaterThan(4)
		end)

		t.it("a wedge forces its way into a steady line better, and keeps its shape through a move", function()
			local BrawlSim = require("../src/shared/Sim/BrawlSim")
			local function chance(formation: string): number
				local s = battle({ cavalryAt(0), lineAt(90, math.pi, { strength = 40 }) })
				local horse, foot = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
				horse.formation = formation
				foot.braced = true
				horse.charge = { runup = 60 }
				return BrawlSim.impactChance(s, horse, foot, true)
			end
			t.expect(chance("Wedge")).toBeGreaterThan(chance("Line") * 1.2)
			local s = battle({ cavalryAt(0) })
			Battle.order(s, 1, { kind = "Formation", formation = "Wedge" })
			run(s, 70)
			t.expect((Battle.regiment(s, 1) :: any).formation).toBe("Wedge")
			Battle.order(s, 1, { kind = "Move", x = 0, z = 60, facing = 0, files = 12 })
			run(s, 80)
			t.expect((Battle.regiment(s, 1) :: any).formation).toBe("Wedge")
		end)

		t.it("shoulders men on foot aside: no horse ends up on top of a man or another horse", function()
			local s = goIn(math.pi, 5, 10)
			local ps: { any } = {}
			for id = 1, 2 do
				for _, f in (Battle.regiment(s, id) :: any).fighters or {} do
					table.insert(ps, f)
				end
			end
			local tight = 0
			for i = 1, #ps do
				for j = i + 1, #ps do
					local a, b = ps[i], ps[j]
					local d = RegimentSim.distance(a.pos.x, a.pos.z, b.pos.x, b.pos.z)
					if (a.mounted or b.mounted) and d < 1.6 then
						tight += 1
					end
				end
			end
			t.expect(tight).toBeLessThan(3)
		end)

		t.it("bounces off a square: volley and melee, disordered 8 s, back 40 studs", function()
			-- R7: a square is twice as wide (5-stud files); its front face 65 out keeps its centre where
			-- a front face 90 out had it.
			local s = battle({ cavalryAt(0), lineAt(65, math.pi, { formation = "Square" }) })
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local seen = run(s, 60, function(st: any): boolean
				return (Battle.regiment(st, 1) :: any).charge == nil and st.tick > 2
			end)
			t.expect(seen.bounce).toBe(1)
			t.expect(seen.impact).toBe(nil)
			local cav = Battle.regiment(s, 1) :: any
			t.expect(Disorder.active(cav, s.time + 7)).toBe(true)
			t.expect(cav.move ~= nil).toBe(true)
			t.expect(losses(s, 1)).toBeGreaterThan(0)
			t.expect(losses(s, 2)).toBeLessThan(4) -- the square barely suffers
		end)

		t.it("a square holding fire gives no volley as horse bounces off it (Jeremy Dec 23)", function()
			local function horseLost(hold: boolean): number
				local s = battle({ cavalryAt(0), lineAt(65, math.pi, { formation = "Square" }) })
				if hold then
					Battle.order(s, 2, { kind = "FireMode", holdFire = true })
				end
				Battle.order(s, 1, { kind = "Charge", targetId = 2 })
				local seen = run(s, 60, function(st: any): boolean
					return (Battle.regiment(st, 1) :: any).charge == nil and st.tick > 2
				end)
				t.expect(seen.bounce).toBe(1)
				return losses(s, 1)
			end
			local open, held = horseLost(false), horseLost(true)
			t.expect(held).toBeLessThan(open)
		end)

		t.it("needs 30 studs of run-up and a target in range", function()
			local close = battle({ cavalryAt(0), lineAt(20, math.pi) })
			Battle.order(close, 1, { kind = "Charge", targetId = 2 })
			t.expect(run(close, 2).refused).toBe(1)
			local far = battle({ cavalryAt(0), lineAt(200, math.pi) })
			Battle.order(far, 1, { kind = "Charge", targetId = 2 })
			t.expect(run(far, 2).refused).toBe(1)
		end)

		t.it("is countercharged by cavalry with room, unless auto-countercharge is off", function()
			local s = battle({
				cavalryAt(0),
				{ id = 2, side = 2, role = "Cavalry", strength = 40, x = 0, z = 100, facing = math.pi },
			})
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 1)
			t.expect((Battle.regiment(s, 2) :: any).charging).toBe(true)
			local off = battle({
				cavalryAt(0),
				{ id = 2, side = 2, role = "Cavalry", strength = 40, x = 0, z = 100, facing = math.pi },
			});
			(Battle.regiment(off, 2) :: any).autoCountercharge = false
			Battle.order(off, 1, { kind = "Charge", targetId = 2 })
			run(off, 1)
			t.expect((Battle.regiment(off, 2) :: any).charging).toBe(false)
		end)

		t.it("is recalled by Halt before it locks in", function()
			local h = battle({ cavalryAt(0), lineAt(90, math.pi, { holdFire = true }) })
			Battle.order(h, 1, { kind = "Charge", targetId = 2 })
			run(h, 3)
			Battle.order(h, 1, { kind = "Halt" })
			run(h, 1)
			t.expect((Battle.regiment(h, 1) :: any).charging).toBe(false)
		end)
	end)

	t.describe("Infantry charge (7B.10)", function()
		t.it("draws a point-blank volley at lock-in from a loaded target that isn't holding fire", function()
			local function lockIn(holdFire: boolean): (any, { [string]: number })
				local s = battle({
					{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0, holdFire = true } :: any,
					lineAt(50, math.pi),
				})
				local target = Battle.regiment(s, 2) :: any
				target.reload = 999 -- unloaded on the way in: no ordinary volley
				target.holdFire = holdFire
				Battle.order(s, 1, { kind = "Charge", targetId = 2 })
				run(s, 1)
				t.expect(losses(s, 1)).toBe(0) -- nothing at the start of the charge
				run(s, 40, function(st: any): boolean
					return (Battle.regiment(st, 1) :: any).z >= 50 - B.charge.infantryLock - 2
				end)
				target.reload = 0 -- loaded just before the gap closes
				return s, run(s, 3)
			end
			local open, seen = lockIn(false)
			t.expect(seen.locked).toBe(1)
			t.expect(losses(open, 1)).toBeGreaterThan(0)
			t.expect((Battle.regiment(open, 2) :: any).reload).toBeGreaterThan(0)
			local held = lockIn(true)
			t.expect(losses(held, 1)).toBe(0)
		end)

		t.it("runs at 18 studs/s inside 60, needs the target within 120 studs, falters 20 short if Shaken", function()
			local s = battle({ { id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 }, lineAt(55, math.pi) });
			(Battle.regiment(s, 2) :: any).holdFire = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 11)
			t.expect((Battle.regiment(s, 1) :: any).z).toBeNear(19.8, 1.5)
			local far = battle({ { id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 }, lineAt(130, math.pi) })
			Battle.order(far, 1, { kind = "Charge", targetId = 2 })
			t.expect(run(far, 2).refused).toBe(1)

			local f = battle({ { id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 }, lineAt(55, math.pi) });
			(Battle.regiment(f, 2) :: any).holdFire = true
			Battle.order(f, 1, { kind = "Charge", targetId = 2 })
			run(f, 2)
			local r = Battle.regiment(f, 1) :: any
			r.morale = 45
			r.moraleState = "Shaken"
			t.expect(run(f, 1).faltered).toBe(1)
			t.expect(r.move ~= nil).toBe(true)
		end)
	end)

	t.describe("Melee (7B.11)", function()
		t.it("trades engaged × melee × 0.012 every 0.5 s, ×1.5 on a flank, square ×0.25 against cavalry", function()
			local a = Fixtures.regiment(1, 1, 0, 0, 0)
			local b = Fixtures.regiment(2, 2, 0, 2, math.pi)
			t.expect(Melee.inContact(a, b, B)).toBe(true)
			local direct = Melee.engaged(a, b, B)
			t.expect(direct).toBe(38) -- the front rank less the two bearers in it (Dec 21)
			t.expect(Melee.expected(a, b, 0, B)).toBeNear(38 * 0.012)
			local flank = Fixtures.regiment(3, 2, 52, -2, -math.pi / 2)
			local fd, fw = Melee.engaged(flank, a, B)
			t.expect(fd).toBeGreaterThan(0)
			t.expect(Melee.expected(flank, a, 0, B)).toBeNear((fd + fw) * 1.5 * 0.012)
			local cav = Fixtures.regiment(4, 1, 0, 0, 0, { role = "Cavalry" })
			local sq = Fixtures.regiment(5, 2, 0, 2, math.pi, { formation = "Square" })
			local e = Melee.expected(cav, sq, 0, B)
			local d = Melee.engaged(cav, sq, B)
			t.expect(e).toBeNear((d + 0) * 0.8 * 0.012 * 0.25, 0.05)
			b.moraleState = "Broken"
			t.expect(Melee.expected(b, a, 0, B)).toBe(0)
		end)
	end)

	t.describe("Waypoints, Follow and routing (7B.18, 8.7, 7B.12)", function()
		t.it("queues up to 3 appended moves and walks them in order", function()
			local s = battle({ { id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 } })
			Battle.order(s, 1, { kind = "Move", x = 0, z = 20 })
			run(s, 1)
			for i = 1, 4 do
				Battle.order(s, 1, { kind = "Move", x = 10 * i, z = 20, append = true })
				run(s, 1)
			end
			local r = Battle.regiment(s, 1) :: any
			t.expect(#r.waypoints).toBe(3)
			run(s, 400, function(): boolean
				return r.move == nil and #r.waypoints == 0
			end)
			t.expect(r.x).toBeNear(30, 1)
			t.expect(r.z).toBeNear(20, 1)
		end)

		t.it("follows the officer's point and stops following on any move order", function()
			local s = battle({ { id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 } })
			Battle.order(s, 1, { kind = "Follow", on = true })
			Battle.setFollowPoint(s, 1, 40, 40)
			run(s, 200)
			local r = Battle.regiment(s, 1) :: any
			-- The officer stands at the rear (OfficerRules.commandPoint), so that spot reaches him,
			-- and the line keeps its facing (it drifts, no wheeling about).
			local cx, cz = OfficerRules.commandPoint(r)
			t.expect(RegimentSim.distance(cx, cz, 40, 40)).toBeLessThan(6)
			t.expect(r.facing).toBeNear(0, 0.01)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 0 })
			run(s, 1)
			t.expect(r.following).toBe(false)
		end)

		t.it("runs a broken regiment away from the enemy at 11 studs/s", function()
			local s = battle({
				{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
				lineAt(200, math.pi, { holdFire = true }),
			})
			local r = Battle.regiment(s, 1) :: any
			r.morale = 0
			r.moraleState = "Broken"
			r.lastUnderFireAt = 0
			run(s, 10)
			t.expect(r.z).toBeNear(-11, 1)
		end)
	end)

	t.describe("Lock distance (item 19)", function()
		local function infantry(z: number): Spec
			return { id = 1, side = 1, strength = 80, x = 0, z = z, facing = 0, holdFire = true } :: any
		end
		local function quiet(s: any)
			for _, r in s.regiments do
				r.holdFire = true
			end
		end

		t.it("misses an enemy that marches away at the order, stops and re-forms", function()
			local s = battle({ infantry(0), lineAt(115, 0) }) -- the target faces away
			quiet(s)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			Battle.order(s, 2, { kind = "Pace", run = true }) -- (at the walk it would be caught)
			Battle.order(s, 2, { kind = "Move", x = 0, z = 600, facing = 0 })
			local seen = run(s, 200, function(st: any): boolean
				return (Battle.regiment(st, 1) :: any).charge == nil
			end)
			local r = Battle.regiment(s, 1) :: any
			t.expect(seen.missed).toBe(1)
			t.expect(seen.locked).toBe(nil)
			t.expect(seen.impact).toBe(nil)
			t.expect(r.z <= B.charge.infantryMaxRunStuds + 1).toBe(true)
			t.expect(Disorder.active(r, s.time)).toBe(true)
			t.expect(r.lockedSince).toBe(nil)
		end)

		t.it("an enemy ordered away only as the charge breaks into the run is usually caught", function()
			local caught = 0
			for seed = 1, 10 do
				local s = battle({ infantry(0), lineAt(115, math.pi) }, seed)
				quiet(s)
				Battle.order(s, 1, { kind = "Charge", targetId = 2 })
				local ordered = false
				local seen = run(s, 300, function(st: any): boolean
					local r = Battle.regiment(st, 1) :: any
					local target = Battle.regiment(st, 2) :: any
					if not ordered and r.charge and target.z - r.z <= B.charge.infantryRunAt then
						ordered = true -- about 2 s before the lock
						Battle.order(st, 2, { kind = "Move", x = 0, z = 600, facing = 0 })
					end
					return r.charge == nil or r.lockedSince ~= nil
				end)
				if seen.locked then
					caught += 1
				end
			end
			t.expect(caught >= 7).toBe(true)
		end)

		t.it("inside the lock distance both are committed: the target stops and they fight", function()
			local s = battle({ infantry(0), lineAt(45, math.pi) })
			quiet(s)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 15) -- locked by now (45 - 30 = 15 studs at 14 studs/s)
			local target = Battle.regiment(s, 2) :: any
			t.expect(target.lockedSince ~= nil).toBe(true)
			-- Ordered away while locked and not yet fighting: the order waits.
			Battle.order(s, 2, { kind = "Move", x = 0, z = 200, facing = math.pi })
			run(s, 1)
			t.expect(target.move).toBe(nil)
			t.expect(target.heldOrder ~= nil).toBe(true)
			run(s, 40, function(st: any): boolean
				return (Battle.regiment(st, 1) :: any).brawl ~= nil
			end)
			-- Inside 20 studs both blocks dissolve into one brawl (Dec 22).
			local r = Battle.regiment(s, 1) :: any
			t.expect(r.brawl ~= nil and target.brawl == r.brawl).toBe(true)
		end)

		t.it("orders spammed while locked wait; falling back works after 3 s of fighting", function()
			local s = battle({ infantry(0), lineAt(40, math.pi) })
			quiet(s)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 60, function(st: any): boolean
				return st.inMelee[1] == true
			end)
			local r = Battle.regiment(s, 1) :: any
			local start = s.time
			local moved = false
			for i = 1, 25 do -- 2.5 s of fighting, an order every tick
				Battle.order(s, 1, if i % 2 == 0 then { kind = "Halt" } else { kind = "Move", x = 0, z = -100 })
				Battle.order(s, 1, { kind = "Formation", formation = "Column" })
				run(s, 1)
				moved = moved or r.withdrawing == true
			end
			t.expect(moved).toBe(false)
			t.expect(r.formingTo).toBe(nil)
			t.expect(r.charge ~= nil).toBe(true)
			run(s, math.ceil((start + B.charge.pullBackAfter - s.time) / B.tickSeconds) + 3)
			Battle.order(s, 1, { kind = "Move", x = 0, z = -100 })
			run(s, 1)
			-- Out of the brawl, its block re-formed where the men were, marching back.
			t.expect(r.brawl).toBe(nil)
			t.expect(r.move ~= nil).toBe(true)
			t.expect(r.charge).toBe(nil)
		end)

		t.it("two regiments charging one target: both lock, and it fires once", function()
			local s = battle({
				{ id = 1, side = 1, strength = 40, x = -50, z = 0, facing = 0, holdFire = true } :: any,
				{ id = 3, side = 1, strength = 40, x = 50, z = 0, facing = 0, holdFire = true } :: any,
				lineAt(45, math.pi),
			})
			local target = Battle.regiment(s, 2) :: any
			target.reload = 999
			target.holdFacing = true -- (turning, a 200-stud line swings one end into the nearer charger)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			Battle.order(s, 3, { kind = "Charge", targetId = 2 })
			local seen = run(s, 5)
			target.reload = 0
			for k, v in
				run(s, 40, function(st: any): boolean
					return st.inMelee[2] == true
				end)
			do
				seen[k] = (seen[k] or 0) + v
			end
			t.expect(seen.locked).toBe(2)
			local volleys = 0
			for _, side in { 1, 3 } do
				if losses(s, side) > 0 then
					volleys += 1
				end
			end
			t.expect(volleys).toBe(1)
		end)

		t.it("ends the lock when the target is wiped out, and gives the held order", function()
			local s = battle({ infantry(0), lineAt(40, math.pi) })
			quiet(s)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 30, function(st: any): boolean
				return (Battle.regiment(st, 1) :: any).lockedSince ~= nil
			end)
			Battle.order(s, 1, { kind = "Formation", formation = "Column" })
			run(s, 1)
			local r = Battle.regiment(s, 1) :: any
			t.expect(r.heldOrder ~= nil).toBe(true)
			local target = Battle.regiment(s, 2) :: any
			for i = 1, #target.alive do
				target.alive[i] = false
			end
			target.strength = 0
			target.moraleState = "Spent"
			run(s, 3)
			t.expect(r.lockedSince).toBe(nil)
			t.expect(r.heldOrder).toBe(nil)
			t.expect(r.formingTo).toBe("Column")
		end)

		t.it("the Charge button's check: too far, in reach, too close for horse", function()
			local s = battle({ infantry(0), lineAt(150, math.pi) })
			local Charge = require("../src/shared/Sim/Charge")
			local ok, why = Charge.check(s, Battle.regiment(s, 1) :: any, Battle.regiment(s, 2))
			t.expect(ok).toBe(false)
			t.expect(why).toBe("tooFar")
			local near = battle({ infantry(0), lineAt(110, math.pi) })
			t.expect((Charge.check(near, Battle.regiment(near, 1) :: any, Battle.regiment(near, 2)))).toBe(true)
			local horse = battle({ cavalryAt(0), lineAt(20, math.pi) })
			local _, whyH = Charge.check(horse, Battle.regiment(horse, 1) :: any, Battle.regiment(horse, 2))
			t.expect(whyH).toBe("tooClose")
		end)
	end)
end
