--!strict
-- Light infantry and the AI (Jeremy Dec 23: "maybe if we make the light infantry, which are susceptible
-- to cavalry and infantry charges but have a further range and spread out.. it'll give cav a Job?").
-- The light keeps its distance and falls back; the horse picks light in the open first, not covered
-- light, not steady line; line foot charges light that comes close; foot squares only for horse that
-- is really coming.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local AIPolicy = require("../src/shared/Sim/AIPolicy")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local HoldPlanner = require("../src/shared/Sim/HoldPlanner")
local HorsePlan = require("../src/shared/Sim/HorsePlan")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance
local L = (B.ai :: any).light
local H = HorsePlan.tune(B)

local function regiment(id: number, side: number, x: number, z: number, facing: number, extra: any?): any
	local out: any = { id = id, side = side, strength = 40, x = x, z = z, facing = facing, role = "Line" }
	for k, v in extra or {} do
		out[k] = v
	end
	return out
end

local function light(id: number, side: number, x: number, z: number, facing: number): any
	return regiment(id, side, x, z, facing, { role = "Light", weapon = "rifle" })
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

local function sides(s: any, side: number): ({ any }, { any })
	local own, foes = {}, {}
	for _, r in s.regiments do
		table.insert(if r.side == side then own else foes, r)
	end
	return own, foes
end

local function centre(r: any): (number, number)
	return RegimentSim.center(r)
end

local function apart(a: any, x: number, z: number): number
	local cx, cz = centre(a)
	return RegimentSim.distance(cx, cz, x, z)
end

return function(t: TestKit.Kit)
	t.describe("Light infantry keeps its distance and falls back (HoldPlanner.lightPlace)", function()
		t.it("has its numbers in Balance ai.light", function()
			t.expect(L.keepNear < L.keep and L.keep < L.keepFar).toBe(true)
			t.expect(L.stepBack < L.keepNear).toBe(true)
		end)

		t.it("stands and shoots 200-240 studs off enemy line foot", function()
			local s = battle({ light(1, 1, 0, 0, 0), regiment(2, 2, 0, 225, math.pi) })
			local own, foes = sides(s, 1)
			local slot, why = HoldPlanner.lightPlace(s, get(s, 1), own, foes, nil)
			t.expect(why).toBe("keep")
			local r = get(s, 1)
			t.expect(RegimentSim.distance((slot :: any).x, (slot :: any).z, r.x, r.z) < 1).toBe(true)
		end)

		t.it("closes to its keep distance from out of rifle reach, and goes with its pair from farther", function()
			local s = battle({ light(1, 1, 0, 0, 0), regiment(2, 2, 0, 300, math.pi) })
			local own, foes = sides(s, 1)
			local slot, why = HoldPlanner.lightPlace(s, get(s, 1), own, foes, nil)
			t.expect(why).toBe("close")
			local d = apart(get(s, 2), (slot :: any).x, (slot :: any).z)
			t.expect(math.abs(d - L.keep) < 15).toBe(true)
			local s2 = battle({ light(1, 1, 0, 0, 0), regiment(2, 2, 0, 500, math.pi) })
			local own2, foes2 = sides(s2, 1)
			local none, why2 = HoldPlanner.lightPlace(s2, get(s2, 1), own2, foes2, nil)
			t.expect(none).toBe(nil)
			t.expect(why2).toBe("none")
		end)

		t.it("steps back in one move toward its friends when formed foot comes within 120", function()
			local s = battle({
				light(1, 1, 0, 0, 0),
				regiment(3, 1, 160, -120, 0), -- our line foot, back on the right
				regiment(2, 2, 0, 100, math.pi),
			})
			local own, foes = sides(s, 1)
			local slot, why = HoldPlanner.lightPlace(s, get(s, 1), own, foes, nil)
			t.expect(why).toBe("back")
			local sl = slot :: any
			-- To about keep from the enemy, in one move ...
			t.expect(math.abs(apart(get(s, 2), sl.x, sl.z) - L.keep) < 20).toBe(true)
			-- ... and toward the friend, not straight back.
			local r = get(s, 1)
			t.expect(apart(get(s, 3), sl.x, sl.z) < apart(get(s, 3), r.x, r.z)).toBe(true)
			t.expect(sl.x > r.x + 20).toBe(true)
			-- Facing the enemy.
			t.expect(math.abs(RegimentSim.angleDiff(sl.facing, 0)) < math.rad(45)).toBe(true)
		end)

		t.it("doesn't step back from foot 150 off (no shuffling in its dead zone)", function()
			local s = battle({ light(1, 1, 0, 0, 0), regiment(2, 2, 0, 160, math.pi) })
			local own, foes = sides(s, 1)
			local _, why = HoldPlanner.lightPlace(s, get(s, 1), own, foes, nil)
			t.expect(why).toBe("keep")
		end)

		t.it("falls back behind the nearest friendly line foot when enemy horse rides at it", function()
			local s = battle({
				light(1, 1, 0, 0, 0),
				regiment(3, 1, -60, -100, 0),
				horse(2, 2, 0, 200, math.pi),
			})
			local e = get(s, 2)
			e.move = { x = 0, z = 10 }
			local own, foes = sides(s, 1)
			local slot, why = HoldPlanner.lightPlace(s, get(s, 1), own, foes, nil)
			t.expect(why).toBe("horse")
			local sl = slot :: any
			local fx, fz = centre(get(s, 3))
			-- Behind its friend, as seen from the horse.
			t.expect(apart(e, sl.x, sl.z) > apart(e, fx, fz)).toBe(true)
			t.expect(RegimentSim.distance(sl.x, sl.z, fx, fz) < L.behind + 30).toBe(true)
		end)

		t.it("falls back on its own horse when no line foot is near", function()
			local s = battle({
				light(1, 1, 0, 0, 0),
				horse(4, 1, 80, -60, 0),
				horse(2, 2, 0, 100, math.pi),
			})
			local own, foes = sides(s, 1)
			local slot, why = HoldPlanner.lightPlace(s, get(s, 1), own, foes, get(s, 4))
			t.expect(why).toBe("horse") -- (within horseAt: coming, whatever it is doing)
			local sl = slot :: any
			local hx, hz = centre(get(s, 4))
			t.expect(RegimentSim.distance(sl.x, sl.z, hx, hz) < L.behind + 30).toBe(true)
		end)

		t.it("a horse standing off 200 studs, not riding at it, doesn't move it", function()
			local s = battle({ light(1, 1, 0, 0, 0), regiment(3, 1, -60, -100, 0), horse(2, 2, 200, 100, math.pi) })
			local own, foes = sides(s, 1)
			local _, why = HoldPlanner.lightPlace(s, get(s, 1), own, foes, nil)
			t.expect(why).toBe("none")
		end)

		t.it("never charges and never forms square (AIPolicy)", function()
			local s = battle({ light(1, 1, 0, 0, 0), regiment(2, 2, 0, 60, math.pi, { strength = 5 }) })
			local r = get(s, 1)
			local ctx: any = {
				r = r,
				now = s.time,
				enemies = { get(s, 2) },
				friends = { r },
				inMelee = false,
				cavalryClearSince = -math.huge,
				balance = B,
				band = "Ahead",
			}
			t.expect((AIPolicy.score("Charge", ctx))).toBe(0)
			local s2 = battle({ light(1, 1, 0, 0, 0), horse(2, 2, 0, 60, math.pi) })
			local e = get(s2, 2)
			e.charge = { targetId = 1, phase = "Run", startedAt = 0, startX = 0, startZ = 60, runup = 0 }
			ctx.r, ctx.enemies = get(s2, 1), { e }
			t.expect(AIPolicy.underThreat(get(s2, 1), { e }, B) ~= nil).toBe(true)
			t.expect((AIPolicy.score("FormSquare", ctx))).toBe(0)
		end)
	end)

	t.describe("The horse's job: enemy light in the open first (HorsePlan)", function()
		t.it("rides at uncovered enemy light, at any band", function()
			local s = battle({ regiment(1, 1, 0, 0, 0), horse(3, 1, 150, 0, 0), light(2, 2, 150, 230, math.pi) })
			local h, e, own = get(s, 3), get(s, 2), get(s, 1)
			t.expect(HorsePlan.covered(h, e, { e }, B)).toBe(false)
			t.expect(HorsePlan.opening(h, e, { h, own }, nil, s.time, B, "Behind", { e }) > 1.2).toBe(true)
		end)

		t.it("leaves light covered by a formed line within lightCover, or with a line between", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				horse(3, 1, 150, 0, 0),
				light(2, 2, 150, 230, math.pi),
				regiment(4, 2, 20, 260, math.pi),
			})
			local h, e, own = get(s, 3), get(s, 2), get(s, 1)
			t.expect(HorsePlan.covered(h, e, { e, get(s, 4) }, B)).toBe(true)
			t.expect(HorsePlan.opening(h, e, { h, own }, nil, s.time, B, "Ahead", { e, get(s, 4) })).toBe(0)
			-- A line standing between the horse and the light covers it too.
			local s2 = battle({
				horse(3, 1, 150, 0, 0),
				light(2, 2, 150, 300, math.pi),
				regiment(4, 2, 150, 150, math.pi),
			})
			t.expect(HorsePlan.covered(get(s2, 3), get(s2, 2), { get(s2, 2), get(s2, 4) }, B)).toBe(true)
		end)

		t.it("doesn't ride at steady line foot that can square in time, firefight or not", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				horse(3, 1, 260, 150, -math.pi / 2),
				regiment(2, 2, 0, 150, math.pi),
			})
			local h, e, own = get(s, 3), get(s, 2), get(s, 1)
			own.targetId = e.id
			t.expect(H.engagedPrey).toBe(false)
			t.expect(HorsePlan.squaresInTime(h, e, s.time, B)).toBe(true)
			t.expect(HorsePlan.opening(h, e, { h, own }, nil, s.time, B, "Ahead", { e })).toBe(0)
		end)

		t.it("picks the light in the open over foot on the march", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				horse(3, 1, 100, 40, 0),
				light(2, 2, 200, 200, math.pi),
				regiment(4, 2, -120, 150, math.pi / 2, { formation = "Column" }),
			})
			local p: any = AIPlanner.new(1, 1)
			p.slots, p.partners = {}, { [3] = 1 }
			HorsePlan.plan(p, s)
			t.expect(p.horse[3].prey).toBe(2)
		end)

		t.it("stands between our light and enemy horse near it", function()
			local s = battle({ light(1, 1, 0, 0, 0), horse(3, 1, 120, -60, 0), horse(2, 2, 0, 250, math.pi) })
			local p: any = AIPlanner.new(1, 1)
			p.slots, p.partners = {}, { [3] = 1 }
			HorsePlan.plan(p, s)
			local m = p.horse[3]
			t.expect(m.why).toBe("guard")
			local sl = p.slots[3]
			-- Out from our light toward the enemy horse.
			t.expect(sl.z > 20).toBe(true)
			t.expect(math.abs(sl.x) < 30).toBe(true)
			-- ... and it meets the horse if it rides at our light.
			local e = get(s, 2)
			e.z = 180
			e.move = { x = 0, z = 10 }
			t.expect(HorsePlan.opening(get(s, 3), e, { get(s, 1), get(s, 3) }, nil, s.time, B, "Even") > 0).toBe(true)
		end)
	end)

	t.describe("Line foot and light; squares only for real horse (AIPolicy)", function()
		t.it("line charges enemy light within lightCharge (Even), not farther", function()
			local s = battle({ regiment(1, 1, 0, 0, 0), light(2, 2, 0, 130, math.pi) })
			t.expect(AIPolicy.footChargeScore(get(s, 1), get(s, 2), "Even", B) > 1).toBe(true)
			local s2 = battle({ regiment(1, 1, 0, 0, 0), light(2, 2, 0, 200, math.pi) })
			t.expect(AIPolicy.footChargeScore(get(s2, 1), get(s2, 2), "Even", B)).toBe(0)
			-- (and not a line of the same distance)
			local s3 = battle({ regiment(1, 1, 0, 0, 0), regiment(2, 2, 0, 130, math.pi) })
			t.expect(AIPolicy.footChargeScore(get(s3, 1), get(s3, 2), "Even", B)).toBe(0)
		end)

		t.it("squares for horse riding in to strike, not for horse riding to a place short of it", function()
			local s = battle({ regiment(1, 1, 0, 0, 0), horse(2, 2, 150, 100, -math.pi / 2) })
			local r, e = get(s, 1), get(s, 2)
			-- Riding at our flank, to a place 150 studs off it: no square.
			e.move = { x = 132, z = 88 }
			local far = RegimentSim.distance(e.move.x, e.move.z, 46, 0) -- (from our nearest man)
			t.expect(far > (B.ai :: any).squareDest).toBe(true)
			t.expect(AIPolicy.cavalryThreat(r, e, B)).toBe(false)
			-- Riding at it to strike, its ride ending close: square.
			e.move = { x = 30, z = 20 }
			t.expect(AIPolicy.cavalryThreat(r, e, B)).toBe(true)
		end)
	end)
end
