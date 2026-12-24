--!strict
-- Regressions from the Dec 21 code audit (tools/audit-dec21 on branch audit-dec21): one spec per fix.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local Disorder = require("../src/shared/Sim/Disorder")
local InputMachine = require("../src/client/Input/InputMachine")
local Interpolation = require("../src/shared/Net/Interpolation")
local Melee = require("../src/shared/Sim/Melee")
local SnapshotBuilder = require("../src/shared/Net/SnapshotBuilder")
local SnapshotCodec = require("../src/shared/Net/SnapshotCodec")
local Morale = require("../src/shared/Sim/Morale")
local Fixtures = require("./lib/Fixtures")
local OfficerRules = require("../src/shared/Net/OfficerRules")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Formations = require("../src/shared/Sim/Formations")
local Grid = require("../src/shared/Sim/Grid")
local HillField = require("../src/shared/Maps/HillField")
local Visibility = require("../src/shared/Sim/Visibility")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function battle(specs: { any }, seed: number?): any
	return Battle.new({ seed = seed or 1, balance = B, regiments = specs })
end

local function cavalry(id: number, side: number, x: number, z: number, facing: number): any
	return { id = id, side = side, role = "Cavalry", strength = 30, x = x, z = z, facing = facing }
end

local function line(id: number, side: number, x: number, z: number, facing: number): any
	return { id = id, side = side, strength = 80, x = x, z = z, facing = facing }
end

-- Steps `ticks` ticks, calling `each(i, state)` before each one; returns charge events by kind.
local function run(state: any, ticks: number, each: ((number, any) -> ())?): { [string]: number }
	local seen: { [string]: number } = {}
	for i = 1, ticks do
		if each then
			each(i, state)
		end
		for _, e in Battle.step(state) do
			if e.kind == "Charge" then
				seen[e.what] = (seen[e.what] or 0) + 1
			end
		end
	end
	return seen
end

return function(t: TestKit.Kit)
	t.describe("Audit fixes, Dec 21", function()
		t.it("1. repeated charge orders don't re-run the impact or the run limit", function()
			local once, spammed = 0, 0
			for seed = 1, 10 do
				for _, spam in { false, true } do
					-- 50 studs off the line's end: reach and run-up are measured to the nearest man (item 19).
					local s = battle({ cavalry(1, 1, -150, -2, math.pi / 2), line(2, 2, 0, 0, 0) }, seed)
					s.regiments[2].holdFire = true
					Battle.order(s, 1, { kind = "Charge", targetId = 2 })
					local seen = run(s, 90, function(i: number, st: any)
						if spam and i % 3 == 0 then
							Battle.order(st, 1, { kind = "Charge", targetId = 2 })
						end
					end)
					t.expect(seen.impact).toBe(1)
					local lost = 80 - s.regiments[2].strength
					if spam then
						spammed += lost
					else
						once += lost
					end
				end
			end
			t.expect(spammed).toBe(once)
		end)

		t.it("1. a charge that misses ends after the run limit even when the order is repeated", function()
			local s = battle({ cavalry(1, 1, 0, 0, 0), line(2, 2, 0, 110, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local charging = 0
			run(s, 300, function(i: number, st: any)
				if i % 10 == 0 then
					Battle.order(st, 1, { kind = "Charge", targetId = 2 })
				end
				-- keep the target running away so the charge never connects
				st.regiments[2].z += 3
				if st.regiments[1].charge ~= nil then
					charging += 1
				end
			end)
			-- At most a 4 s run per 10 s cooldown over 30 s: 3 runs, about 12 s.
			t.expect(charging * B.tickSeconds).toBeLessThan(13)
		end)
		t.it("2. a charger that breaks on the way drops its charge and never lands it", function()
			local s = battle({ cavalry(1, 1, 0, 0, 0), line(2, 2, 0, 60, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 6)
			t.expect(s.regiments[1].charge ~= nil).toBe(true)
			s.regiments[1].morale = 10
			local seen = run(s, 40)
			t.expect(s.regiments[1].moraleState).toBe("Broken")
			t.expect(s.regiments[1].charge).toBe(nil)
			t.expect(seen.impact).toBe(nil)
			t.expect(s.regiments[2].strength).toBe(80)
		end)
		t.it("4. the client's battle clock follows the server after a hitch instead of running ahead", function()
			-- Snapshots every 0.1 s of battle time; the server loses 0.7 s at battle time 10.
			local offset: number? = nil
			local localNow = 0
			for k = 1, 100 do
				localNow += 0.1
				offset = Interpolation.clockOffset(offset, localNow, k * 0.1)
			end
			t.expect(localNow - (offset :: number)).toBeNear(10, 0.01)
			localNow += 0.7 -- the hitch: wall time passes, battle time doesn't
			for k = 101, 160 do
				localNow += 0.1
				offset = Interpolation.clockOffset(offset, localNow, k * 0.1)
			end
			-- Drawn time is back with the server's clock (16.0), not 0.7 s ahead of it.
			t.expect(localNow - (offset :: number)).toBeNear(16, 0.05)
			-- And one late packet doesn't drag the clock back by much.
			local before = offset :: number
			offset = Interpolation.clockOffset(offset, localNow + 0.3, 16.0)
			t.expect((offset :: number) - before).toBeLessThan(0.05)
		end)
		t.it("5. a move order doesn't walk through an enemy line: the regiment stops and fights", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 40, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Move", x = 0, z = 120, facing = 0 })
			run(s, 200)
			t.expect(s.regiments[1].z).toBeLessThan(40)
		end)

		t.it("5. leaving melee by order costs a free strike, 10 morale and disorder", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 40, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Move", x = 0, z = 120, facing = 0 })
			for _ = 1, 200 do -- until they touch (left so for 3 s they would go hand to hand: Clash)
				if not s.inMelee[1] then
					run(s, 1)
				end
			end
			t.expect(s.inMelee[1]).toBe(true)
			local r = s.regiments[1]
			local morale, strength = r.morale, r.strength
			Battle.order(s, 1, { kind = "Move", x = 0, z = -100, facing = math.pi })
			run(s, 1)
			t.expect(morale - r.morale).toBeGreaterThan(9.9)
			t.expect(r.disorderedUntil).toBeGreaterThan(s.time)
			t.expect(strength - r.strength).toBeGreaterThan(-1) -- the free strike may kill none at small odds
			run(s, 250) -- it wheels about first, then marches off
			t.expect(s.inMelee[1]).toBe(nil) -- and it does get away
			t.expect(r.z).toBeLessThan(30)
		end)
		t.it("6. forming square takes 6 s, disordered, and too late against horse 10 studs out", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			Battle.order(s, 1, { kind = "Formation", formation = "Square" })
			run(s, 1)
			local r = s.regiments[1]
			t.expect(r.formation).toBe("Line")
			t.expect(r.disorderedUntil).toBeGreaterThan(s.time + 5)
			run(s, 58)
			t.expect(r.formation).toBe("Line")
			run(s, 2)
			t.expect(r.formation).toBe("Square")
			-- Square -> Line takes 5 s.
			Battle.order(s, 1, { kind = "Formation", formation = "Line" })
			run(s, 49)
			t.expect(r.formation).toBe("Square")
			run(s, 2)
			t.expect(r.formation).toBe("Line")

			local c = battle({ cavalry(1, 1, 0, 0, 0), line(2, 2, 0, 110, math.pi) })
			c.regiments[2].holdFire = true
			Battle.order(c, 1, { kind = "Charge", targetId = 2 })
			local ordered = false
			local seen = run(c, 60, function(_i: number, st: any)
				local h = st.regiments[1]
				if not ordered and h.charge and 110 - h.z < 10 then
					Battle.order(st, 2, { kind = "Formation", formation = "Square" })
					ordered = true
				end
			end)
			t.expect(seen.bounce).toBe(nil)
			t.expect(seen.impact).toBe(1)
		end)

		t.it("6. a charging regiment can't change formation mid-charge", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 55, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 1)
			Battle.order(s, 1, { kind = "Formation", formation = "Square" })
			run(s, 20)
			t.expect(s.regiments[1].formation).toBe("Line")
			t.expect(s.regiments[1].formingTo).toBe(nil)
		end)
		t.it("7. neither infantry nor guns fire into a melee their own side is fighting", function()
			local s = battle({
				line(1, 1, 0, 0, 0),
				line(2, 2, 0, 2, math.pi),
				line(3, 1, -130, 2, math.pi / 2),
				{ id = 4, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = -250, facing = 0 },
			})
			s.regiments[3].assignedTargetId = 2
			local intoMelee = 0
			for _ = 1, 400 do
				for _, e in Battle.step(s) do
					local shot = e.kind == "Volley" or e.kind == "RoundShot" or e.kind == "Canister"
					if shot and (e :: any).to == 2 and s.inMelee[2] and s.meleeSides[2][1] then
						intoMelee += 1
					end
				end
			end
			t.expect(intoMelee).toBe(0)
		end)
		t.it("8. a spent regiment costs its tickets once and no longer pins the enemy in melee", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 2, math.pi), line(3, 2, 0, 120, math.pi) })
			local r2 = s.regiments[2]
			r2.breaks = 2
			r2.morale = 5
			s.regiments[3].holdFire = true
			run(s, 1)
			t.expect(r2.moraleState).toBe("Spent")
			local afterSpent = s.tickets[2]
			t.expect(afterSpent).toBe(500 - 40)
			local volleys = 0
			for _ = 1, 1200 do
				for _, e in Battle.step(s) do
					if e.kind == "Volley" and (e :: any).from == 1 then
						volleys += 1
					end
				end
			end
			t.expect(s.inMelee[1]).toBe(nil)
			t.expect(r2.strength).toBe(80) -- nobody kills the spent men
			-- Every ticket lost since is a man of regiment 3, the one still fighting (and, if it went
			-- Spent in its turn, half its survivors once, 7.6).
			local r3 = s.regiments[3]
			local spentHalf = if r3.spentCounted then math.ceil(r3.strength / 2) else 0
			t.expect(afterSpent - s.tickets[2]).toBe(80 - r3.strength + spentHalf)
			t.expect(volleys).toBeGreaterThan(5)
		end)

		t.it("9. a regiment hit in the flank or rear fights back only with men facing, no wrap", function()
			local function exchange(ax: number, az: number, af: number): (number, number)
				local s = battle({ line(1, 1, ax, az, af), line(2, 2, 0, 0, 0) })
				local a, b = s.regiments[1], s.regiments[2]
				return Melee.expected(a, b, 99, B), Melee.expected(b, a, 99, B)
			end
			local frontA, frontB = exchange(0, 3, math.pi)
			t.expect(frontA).toBeNear(frontB, 1e-9)
			-- R7: the target is ~200 wide (its left end at -97.5) with ranks 4 apart (third rank at -8).
			local flankA, flankB = exchange(-103, -2, math.pi / 2)
			t.expect(flankA).toBeGreaterThan(flankB * 10)
			local rearA, rearB = exchange(0, -12, 0)
			t.expect(rearA).toBeGreaterThan(0.5)
			t.expect(rearB).toBe(0)
		end)
		t.it("10. one volley never costs more than the 30 morale cap, disordered or not", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 30, 0) })
			local r = s.regiments[2]
			Disorder.set(r, 0, 5)
			local loss = Morale.fireLoss(r, 1, { kills = 20, band = "Rear" }, 0, B)
			t.expect(loss).toBe(B.clamps.volleyMoraleMax)
		end)

		t.it("15. a fire command doesn't survive a rout", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 190, math.pi) })
			s.regiments[1].holdFire = true
			s.regiments[2].holdFire = true
			run(s, 60)
			Battle.order(s, 1, { kind = "FireNow" })
			run(s, 1)
			t.expect(s.regiments[1].commandFireAt ~= nil).toBe(true)
			s.regiments[1].morale = 5
			run(s, 2)
			t.expect(s.regiments[1].moraleState).toBe("Broken")
			t.expect(s.regiments[1].commandFireAt).toBe(nil)
		end)
		t.it("11. the AI opens fire with a regiment a player left on Hold fire", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 300, math.pi) })
			s.ai = AIPlanner.hook({ AIPlanner.new(1, 1), AIPlanner.new(2, 1) })
			s.regiments[1].holdFire = true
			local volleys = 0
			for _ = 1, 3000 do
				for _, e in Battle.step(s) do
					if e.kind == "Volley" and (e :: any).from == 1 then
						volleys += 1
					end
				end
			end
			t.expect(s.regiments[1].holdFire).toBe(false)
			t.expect(volleys).toBeGreaterThan(5)
		end)
		t.it("12. a 4th waypoint after earlier ones finished is queued, not a wipe of the route", function()
			local m = InputMachine.new(1)
			local s = battle({ line(1, 1, 0, 0, 0) })
			local r = s.regiments[1]
			local function drag(z: number, now: number)
				InputMachine.pointerDown(
					m,
					{ x = 0, y = 0 },
					{ x = r.x, z = r.z },
					{ kind = "own", regimentId = 1 },
					now
				)
				InputMachine.pointerMove(m, { x = 50, y = 0 }, { x = 0, z = z })
				for _, i in InputMachine.pointerUp(m, { x = 0, z = z }, { kind = "ground" }, true, now + 0.5) do
					if (i :: any).order then
						Battle.order(s, 1, (i :: any).order)
					end
				end
				run(s, 1)
			end
			drag(30, 1)
			drag(60, 2)
			drag(90, 3)
			-- Walk until the first point is done (two still queued), then add a 4th.
			for _ = 1, 600 do
				if r.move and r.move.z > 50 then
					break
				end
				run(s, 1)
			end
			t.expect(r.move.z).toBeNear(60, 1)
			drag(120, 20)
			t.expect(r.move.z).toBeNear(60, 1) -- still on its route
			t.expect(#r.waypoints).toBe(2)
			t.expect(r.waypoints[2].z).toBeNear(120, 1)
		end)
		t.it("13. guns fire at their Target order's regiment, not the nearest", function()
			local s = battle({
				{ id = 1, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = 0, facing = 0 },
				line(2, 2, -60, 200, math.pi),
				line(3, 2, 60, 260, math.pi),
			})
			for _, r in s.regiments do
				r.holdFire = r.id ~= 1
			end
			Battle.order(s, 1, { kind = "Target", targetId = 3 })
			local at: { [number]: number } = {}
			for _ = 1, 600 do
				for _, e in Battle.step(s) do
					if e.kind == "RoundShot" then
						local to = (e :: any).to
						at[to] = (at[to] or 0) + 1
					end
				end
			end
			t.expect(at[3] or 0).toBeGreaterThan(5)
			t.expect(at[2] or 0).toBe(0)
		end)
		t.it("14. a move across a river with no ford is dropped, not walked straight through the water", function()
			local g = Grid.new(40, 40, 10, -200, -200)
			for i = 0, 39 do
				Grid.setCell(g, i, 20, "river")
			end
			local s = Battle.new({
				seed = 1,
				balance = B,
				grid = g,
				regiments = { line(1, 1, 0, -60, 0), line(2, 2, 0, 1900, 0) },
			} :: any)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 100 })
			local wet = 0
			for _ = 1, 300 do
				Battle.step(s)
				local r = s.regiments[1]
				if Grid.terrainAt(g, r.x, r.z) == "river" then
					wet += 1
				end
			end
			t.expect(wet).toBe(0)
			t.expect(s.regiments[1].move).toBe(nil)
		end)
		t.it("G3a. a volley at cavalry uses its own hits-taken (×0.7 since Dec 22), not a line's", function()
			local s = battle({ line(1, 1, 0, 0, 0), cavalry(2, 2, 0, 100, math.pi), line(3, 2, 0, 100, math.pi) })
			local shooter = s.regiments[1]
			local horse = Combat.volley(shooter, s.regiments[2], s.rng, B)
			local foot = Combat.volley(shooter, s.regiments[3], s.rng, B)
			t.expect(horse.p / foot.p).toBeNear(B.volley.formationTaken.Cavalry, 0.05)
		end)
		t.it("G3b. a charge's reaction volley and a square's volley send a Volley and leave smoke", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 50, math.pi) })
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local volleys = 0
			for _, e in Battle.step(s) do
				if e.kind == "Volley" and (e :: any).from == 2 then
					volleys += 1
				end
			end
			t.expect(volleys).toBe(1)
			t.expect(#s.clouds).toBeGreaterThan(0)

			-- R7: a square is ~100 across now; a front face 65 out keeps its centre within the horse's reach.
			local q = battle({ cavalry(1, 1, 0, 0, 0), line(2, 2, 0, 65, math.pi) })
			q.regiments[2].formation = "Square"
			q.regiments[2].files = 19
			q.regiments[2].holdFire = false -- (a square holding fire gives none since Dec 23: Charge.spec)
			Battle.order(q, 1, { kind = "Charge", targetId = 2 })
			local squareVolley = false
			for _ = 1, 60 do
				for _, e in Battle.step(q) do
					if e.kind == "Volley" and (e :: any).from == 2 then
						squareVolley = true
					end
				end
			end
			t.expect(squareVolley).toBe(true)
		end)

		t.it("G3b. a column's smoke is as wide as its 8 files, not a whole line", function()
			local s = battle({ line(1, 1, 0, 0, 0, nil), line(2, 2, 0, 100, math.pi) })
			local r = s.regiments[1]
			r.formation = "Column"
			r.files = 8
			for _ = 1, 100 do
				Battle.step(s)
				if #s.clouds > 0 then
					break
				end
			end
			t.expect(#s.clouds).toBeGreaterThan(0)
			t.expect(s.clouds[1].halfWidth * 2).toBeLessThan(8 * Formations.FILE_SPACING + 0.01)
		end)
		t.it("G3g. snapshots carry Follow and Hold facing, so the bar shows the server's state", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			local opts = { battleId = 1, originX = -1600, originZ = -1600 }
			local F = SnapshotCodec.FLAGS
			local function flags(): number
				local snap = SnapshotCodec.decode(SnapshotCodec.encode(SnapshotBuilder.snapshot(s, opts)), 1, false)
				return (snap :: any).regiments[1].flags
			end
			t.expect(bit32.band(flags(), F.following)).toBe(0)
			Battle.order(s, 1, { kind = "Follow", on = true })
			Battle.order(s, 1, { kind = "HoldFacing", on = true })
			run(s, 1)
			t.expect(bit32.band(flags(), F.following) ~= 0).toBe(true)
			t.expect(bit32.band(flags(), F.holdFacing) ~= 0).toBe(true)
			Battle.order(s, 1, { kind = "Halt" }) -- the server ends Follow on its own: the flag follows
			run(s, 1)
			t.expect(bit32.band(flags(), F.following)).toBe(0)
		end)
		t.it("item 6. Follow: an officer who runs off behind the line is followed facing him, not backwards", function()
			local s = battle({ line(1, 1, 0, 0, 0) }) -- facing +Z
			local r = s.regiments[1]
			Battle.order(s, 1, { kind = "Follow", on = true })
			run(s, 1)
			-- He runs 80 studs to the rear.
			run(s, 80, function() -- (8 s: the word of command, then about at 30°/s; Dec 23 weight)
				Battle.setFollowPoint(s, 1, 0, -80)
			end)
			t.expect(r.followMarching).toBe(true)
			t.expect(math.abs(math.deg(RegimentSim.angleDiff(r.facing, math.pi)))).toBeLessThan(5)
			run(s, 300, function()
				Battle.setFollowPoint(s, 1, 0, -80)
			end)
			-- Caught up, still facing the way it marched, with him at his post behind the ranks.
			local cx, cz = OfficerRules.commandPoint(r)
			t.expect(RegimentSim.distance(cx, cz, 0, -80)).toBeLessThan(6)
			t.expect(math.abs(math.deg(RegimentSim.angleDiff(r.facing, math.pi)))).toBeLessThan(5)
		end)

		t.it("item 6. Follow: a few studs behind, it still steps back keeping its facing", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			local r = s.regiments[1]
			Battle.order(s, 1, { kind = "Follow", on = true })
			run(s, 100, function()
				Battle.setFollowPoint(s, 1, 0, -19)
			end)
			t.expect(r.followMarching).toBe(nil)
			t.expect(math.abs(math.deg(RegimentSim.angleDiff(r.facing, 0)))).toBeLessThan(1)
			t.expect(r.z).toBeLessThan(-5)
		end)

		t.it("5b. a second move toward the far side of the enemy doesn't walk through it", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 40, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Move", x = 0, z = 120, facing = 0 })
			for _ = 1, 200 do -- until they touch (left so for 3 s they would go hand to hand: Clash)
				if not s.inMelee[1] then
					run(s, 1)
				end
			end
			t.expect(s.inMelee[1]).toBe(true)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 120, facing = 0 })
			run(s, 1)
			t.expect(s.regiments[1].withdrawing).toBe(nil) -- not a withdrawal: no penalty, no pass
			run(s, 25)
			t.expect(s.regiments[1].z).toBeLessThan(40)
		end)

		t.it("5b. a Shift-drag out of melee (first waypoint) is a withdrawal and pays for it", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 40, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Move", x = 0, z = 120, facing = 0 })
			run(s, 200)
			local r = s.regiments[1]
			local morale = r.morale
			Battle.order(s, 1, { kind = "Move", x = 0, z = -100, facing = math.pi, append = true })
			run(s, 1)
			t.expect(morale - r.morale).toBeGreaterThan(9.9)
		end)

		t.it("6b. no charge while changing formation, and a break cancels the change", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 50, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Formation", formation = "Square" })
			run(s, 10)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 60)
			t.expect(s.regiments[1].charge).toBe(nil)
			t.expect(s.regiments[1].formation).toBe("Square")

			local b = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 300, math.pi) })
			Battle.order(b, 1, { kind = "Formation", formation = "Square" })
			run(b, 10)
			b.regiments[1].morale = 0
			run(b, 80)
			t.expect(b.regiments[1].moraleState).toBe("Broken")
			t.expect(b.regiments[1].formation).toBe("Line")
			t.expect(b.regiments[1].formingTo).toBe(nil)
		end)
		t.it(
			"drag order: the width dragged out is the width taken, and the men stand where the preview showed",
			function()
				local s = battle({ line(1, 1, 0, 0, 0) })
				Battle.order(s, 1, { kind = "Move", x = 0, z = 30, facing = 0, files = 20 })
				run(s, 100)
				local r = s.regiments[1]
				t.expect(r.files).toBe(20)
				t.expect(r.formation).toBe("Line")
				-- The preview's slots: the same layout at the ordered centre and facing.
				local layout = Formations.layout("Line", 20, r.alive)
				local world = RegimentSim.worldPositions(r)
				for i, p in layout do
					local wx, wz = RegimentSim.toWorld(r, p.x, p.z)
					t.expect(world[i].x).toBeNear(wx, 1e-6)
					t.expect(world[i].z).toBeNear(wz, 1e-6)
				end
				t.expect(math.ceil(80 / r.files)).toBe(4) -- 20 files is 4 ranks
			end
		)

		t.it("about-face: no wheel; the block stays where it stood, the rear rank becomes the front", function()
			local s = battle({ line(1, 1, 0, 0, 0) })
			local r = s.regiments[1]
			local before = RegimentSim.worldPositions(r)
			local function bounds(ps: { [number]: any }): (number, number)
				local lo, hi = math.huge, -math.huge
				-- The soldiers of the ordinary files (the two colour files are a rank deeper since the
				-- bearers took their front spots, Dec 21).
				local function colourFile(p: any): boolean
					for b = 81, 82 do
						local c = ps[b]
						if
							c
							and math.abs((p.x - c.x) * math.cos(r.facing) - (p.z - c.z) * math.sin(r.facing)) < 0.5
						then
							return true
						end
					end
					return false
				end
				for i = 1, 80 do
					local p = ps[i]
					if p and not colourFile(p) then
						lo, hi = math.min(lo, p.z), math.max(hi, p.z)
					end
				end
				return lo, hi
			end
			local lo0, hi0 = bounds(before)
			Battle.order(s, 1, { kind = "Move", x = r.x, z = r.z - 2.5, facing = math.pi })
			run(s, 1)
			t.expect(math.deg(r.facing) % 360).toBeNear(180, 1e-6) -- turned at once, no wheel
			local lo1, hi1 = bounds(RegimentSim.worldPositions(r))
			t.expect(lo1).toBeNear(lo0, 0.6)
			t.expect(hi1).toBeNear(hi0, 0.6)
		end)
		t.it("a player's dragged facing holds: no turning back toward the enemy 10 s later", function()
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 120, math.pi) })
			s.regiments[2].holdFire = true
			-- Face away from the enemy, as a player's order does (OrderRules sets keepFacing).
			Battle.order(s, 1, { kind = "Move", x = 0, z = 0, facing = math.pi, keepFacing = true })
			run(s, 300) -- 30 s
			t.expect(math.deg(s.regiments[1].facing) % 360).toBeNear(180, 1)
			-- An AI-style order without keepFacing still lets auto-face turn it after 10 s.
			local a = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 120, math.pi) })
			a.regiments[2].holdFire = true
			Battle.order(a, 1, { kind = "Move", x = 0, z = 0, facing = math.pi })
			run(a, 300)
			t.expect(math.abs(math.deg(a.regiments[1].facing) % 360 - 180) > 30).toBe(true)
		end)
		t.it("R8: the hill scene's rules use the drawn hill's heights", function()
			local cells = math.floor(HillField.HALF * 2 / 10)
			local grid = Grid.new(cells, cells, 10, -HillField.HALF, -HillField.HALF)
			Grid.setHeights(grid, HillField.height)
			local s = Battle.new({ seed = 1, balance = B, regiments = { line(1, 1, 0, -110, 0) }, grid = grid })
			for _, at in { { 0, -150 }, { 0, -110 }, { 40, -130 }, { 0, 110 } } do
				t.expect(Visibility.ground(s, at[1], at[2])).toBeNear(HillField.height(at[1], at[2]), 0.6)
			end
			t.expect(Visibility.ground(s, 0, -150) - Visibility.ground(s, 0, 110) > 8).toBe(true)
		end)
		t.it(
			"closing gaps: a dragged two-deep line keeps two ranks and narrows as men fall; a square shrinks",
			function()
				local s = battle({ line(1, 1, 0, 0, 0) })
				local r = s.regiments[1]
				Battle.order(s, 1, { kind = "Move", x = 0, z = 0, files = 40, keepFacing = true })
				run(s, 1)
				t.expect(RegimentSim.liveFiles(r)).toBe(40)
				for i = 1, 20 do
					RegimentSim.kill(r, i * 4)
				end
				t.expect(RegimentSim.liveFiles(r)).toBe(30)
				local layout = RegimentSim.layout(r)
				local deepest = 0
				for i = 1, 80 do
					local p = layout[i]
					if p then
						deepest = math.max(deepest, p.z)
					end
				end
				t.expect(deepest <= Formations.RANK_SPACING * 2 + 1e-6).toBe(true)
				-- A hollow square of 40 is smaller than one of 80.
				local full = Formations.squareLayout(Formations.fullMask(80))
				local mask = Formations.fullMask(80)
				for i = 1, 40 do
					mask[i] = false
				end
				local half = Formations.squareLayout(mask)
				local function span(ps: { [number]: any }): number
					local lo, hi = math.huge, -math.huge
					for i = 1, 80 do
						if ps[i] then
							lo, hi = math.min(lo, ps[i].x), math.max(hi, ps[i].x)
						end
					end
					return hi - lo
				end
				t.expect(span(half) < span(full) * 0.7).toBe(true)
			end
		)
	end)
end
