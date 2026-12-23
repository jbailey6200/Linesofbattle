--!strict
-- Infantry, when fighting (docs/ai-decision-tree.md): what an AI foot regiment charges, shoots at
-- and how close it stands, by its pair's Odds band.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local AIPolicy = require("../src/shared/Sim/AIPolicy")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

-- (Balance ships chargeEvenShare 0 since Dec 23: an Even pair charges only guns and close flanks.
-- These specs test the share rule itself, so they run it at the old 0.2.)
local function withEvenShare(b: any): any
	local copy = table.clone(b)
	copy.ai = table.clone(b.ai)
	copy.ai.foot = table.clone(b.ai.foot)
	copy.ai.foot.chargeEvenShare = 0.2
	return copy
end
local B = withEvenShare(Fixtures.balance)

local function line(id: number, side: number, x: number, z: number, facing: number, extra: { [string]: any }?): any
	local s: { [string]: any } = { id = id, side = side, strength = 80, x = x, z = z, facing = facing }
	for k, v in extra or {} do
		s[k] = v
	end
	return s
end

-- The regiments of a battle with no generals, by id.
local function field(specs: { any }): (any, { [number]: any })
	local state = Battle.new({ seed = 1, balance = B, regiments = specs })
	local byId: { [number]: any } = {}
	for _, r in state.regiments do
		byId[r.id] = r
	end
	return state, byId
end

local function ctx(r: any, enemies: { any }, extra: { [string]: any }?): AIPolicy.Context
	local c: { [string]: any } = {
		r = r,
		now = 100,
		enemies = enemies,
		friends = {},
		inMelee = false,
		cavalryClearSince = -math.huge,
		balance = B,
	}
	for k, v in extra or {} do
		c[k] = v
	end
	return c :: any
end

local function run(state: any, seconds: number)
	for _ = 1, math.round(seconds / B.tickSeconds) do
		Battle.step(state)
	end
end

return function(t: TestKit.Kit)
	t.describe("AI infantry by band (docs/ai-decision-tree.md)", function()
		t.it("charges a weak regiment head-on: a little stronger one when Ahead than Even, never Behind", function()
			-- Our 80 men at z 0 facing +z; theirs 60 studs in front, facing us: one at Ahead's share of
			-- our men, one at Even's.
			local f = B.ai.foot
			t.expect(f.chargeAheadShare > f.chargeEvenShare).toBe(true)
			local _, r = field({
				line(1, 1, 0, 0, 0),
				line(2, 2, 0, 60, math.pi, { strength = math.floor(f.chargeAheadShare * 80) }),
				line(3, 2, 400, 60, math.pi, { strength = math.floor(f.chargeEvenShare * 80) }),
			})
			local half, weak = r[2], r[3]
			t.expect(AIPolicy.footChargeScore(r[1], half, "Ahead", B)).toBe(1)
			t.expect(AIPolicy.footChargeScore(r[1], half, "Even", B)).toBe(0)
			t.expect(AIPolicy.footChargeScore(r[1], half, nil, B)).toBe(0) -- no band: Even
			weak.x = 0
			t.expect(AIPolicy.footChargeScore(r[1], weak, "Even", B)).toBe(1)
			t.expect(AIPolicy.footChargeScore(r[1], weak, "Behind", B)).toBe(0)
			t.expect(AIPolicy.footChargeScore(r[1], weak, "Swamped", B)).toBe(0)
		end)

		t.it("charges a flank within 50 when Even or Ahead; guns within reach, but Behind only within 50", function()
			local _, r = field({
				line(1, 1, 0, 0, 0),
				line(2, 2, 0, 40, math.pi / 2, { strength = 80 }), -- side on, 40 studs off
				line(3, 2, 0, 100, math.pi, { role = "Artillery", guns = 2 }),
			})
			t.expect(AIPolicy.footChargeScore(r[1], r[2], "Even", B)).toBe(1.05)
			t.expect(AIPolicy.footChargeScore(r[1], r[2], "Ahead", B)).toBe(1.05)
			t.expect(AIPolicy.footChargeScore(r[1], r[2], "Behind", B)).toBe(0)
			local guns = r[3]
			t.expect(AIPolicy.footChargeScore(r[1], guns, "Even", B) > 1).toBe(true)
			t.expect(AIPolicy.footChargeScore(r[1], guns, "Behind", B)).toBe(0)
			guns.z = 30
			t.expect(AIPolicy.footChargeScore(r[1], guns, "Behind", B) > 0).toBe(true)
		end)

		t.it("never charges a square or horse, whatever the band", function()
			local _, r = field({
				line(1, 1, 0, 0, 0),
				line(2, 2, 0, 60, math.pi, { strength = 20, formation = "Square" }),
				line(3, 2, 0, 60, math.pi, { strength = 20, role = "Cavalry" }),
			})
			for _, band in { "Ahead", "Even", "Behind", "Swamped" } do
				t.expect(AIPolicy.footChargeScore(r[1], r[2], band :: any, B)).toBe(0)
				t.expect(AIPolicy.footChargeScore(r[1], r[3], band :: any, B)).toBe(0)
			end
		end)

		t.it("charges only with stamina 25 or more, 30 s after its last charge, and no square to shoot", function()
			local _, r = field({ line(1, 1, 0, 0, 0), line(2, 2, 0, 60, math.pi, { strength = 12 }) })
			local enemies = { r[2] }
			local s, target = AIPolicy.score("Charge", ctx(r[1], enemies, { band = "Even" }))
			t.expect(s).toBe(1)
			t.expect(target).toBe(r[2])
			t.expect((AIPolicy.score("Charge", ctx(r[1], enemies, { lastChargeAt = 80 })))).toBe(0)
			t.expect((AIPolicy.score("Charge", ctx(r[1], enemies, { lastChargeAt = 69 })))).toBe(1)
			r[1].stamina = 24
			t.expect((AIPolicy.score("Charge", ctx(r[1], enemies)))).toBe(0)
			r[1].stamina = 100
			-- An enemy square within musket range comes first (line 2): it fires at that instead.
			local _, q = field({
				line(1, 1, 0, 0, 0),
				line(2, 2, 0, 60, math.pi, { strength = 12 }),
				line(3, 2, 60, 40, math.pi, { formation = "Square" }), -- (its middle 50 studs behind)
			})
			t.expect((AIPolicy.score("Charge", ctx(q[1], { q[2], q[3] })))).toBe(0)
			local _, target2 = AIPolicy.score("EngageTarget", ctx(q[1], { q[2], q[3] }))
			t.expect(target2).toBe(q[3])
		end)

		t.it("takes turns with its partner: no charge within 30 s of the partner's", function()
			local _, r = field({
				line(1, 1, 0, 0, 0),
				line(5, 1, 120, 0, 0),
				line(2, 2, 0, 60, math.pi, { strength = 12 }),
			})
			local partner = r[5]
			t.expect((AIPolicy.score("Charge", ctx(r[1], { r[2] }, { partner = partner })))).toBe(1)
			partner.chargeStartedAt = 80
			t.expect((AIPolicy.score("Charge", ctx(r[1], { r[2] }, { partner = partner })))).toBe(0)
			partner.chargeStartedAt = 60
			t.expect((AIPolicy.score("Charge", ctx(r[1], { r[2] }, { partner = partner })))).toBe(1)
		end)

		t.it("shoots whoever shoots at it first, then the pair's target, then the nearest, weakest", function()
			local _, r = field({
				line(1, 1, 0, 0, 0),
				line(2, 2, 0, 100, math.pi), -- nearest
				line(3, 2, 60, 130, math.pi), -- the pair's target
				line(4, 2, -60, 140, math.pi), -- shooting at us
			})
			local enemies = { r[2], r[3], r[4] }
			t.expect((AIPolicy.bestTarget(ctx(r[1], enemies)))).toBe(r[2])
			t.expect((AIPolicy.bestTarget(ctx(r[1], enemies, { pairTarget = r[3] })))).toBe(r[3])
			r[4].targetId = 1
			t.expect((AIPolicy.bestTarget(ctx(r[1], enemies, { pairTarget = r[3] })))).toBe(r[4])
		end)

		t.it("keeps firing at what its partner charges until our men are 30 studs from it, then switches", function()
			local _, r = field({
				line(1, 1, 0, 0, 0),
				line(5, 1, 120, 0, 0), -- the partner
				line(2, 2, 0, 100, math.pi), -- nearest to us
				line(3, 2, 120, 130, math.pi), -- the one the partner charges
			})
			local partner = r[5]
			partner.charging, partner.chargeTargetId = true, 3
			local enemies = { r[2], r[3] }
			t.expect((AIPolicy.bestTarget(ctx(r[1], enemies, { partner = partner })))).toBe(r[3])
			partner.z = 105 -- its front within 30 of theirs
			t.expect((AIPolicy.bestTarget(ctx(r[1], enemies, { partner = partner })))).toBe(r[2])
		end)

		t.it("with you as the partner: charges when you charge, if its own band allows", function()
			local _, r = field({
				line(1, 1, 0, 0, 0),
				line(5, 1, 120, 0, 0),
				line(2, 2, 0, 80, math.pi), -- a full line: it would never charge this on its own
			})
			local you = r[5]
			local enemies = { r[2] }
			t.expect((AIPolicy.score("Charge", ctx(r[1], enemies, { partner = you, partnerIsPlayer = true })))).toBe(0)
			you.charging, you.chargeTargetId = true, 2
			local s, target = AIPolicy.score("Charge", ctx(r[1], enemies, { partner = you, partnerIsPlayer = true }))
			t.expect(s > 1).toBe(true)
			t.expect(target).toBe(r[2])
			local behind =
				AIPolicy.score("Charge", ctx(r[1], enemies, { partner = you, partnerIsPlayer = true, band = "Behind" }))
			t.expect(behind).toBe(0)
			-- An AI partner charging doesn't pull it in.
			t.expect((AIPolicy.score("Charge", ctx(r[1], enemies, { partner = you })))).toBe(0)
		end)

		t.it("stands 80 studs off when Ahead, the general's line when Even, 150 when Behind", function()
			t.expect(AIPolicy.standOff("Ahead", B)).toBe(80)
			t.expect(AIPolicy.standOff("Even", B)).toBe(nil)
			t.expect(AIPolicy.standOff(nil, B)).toBe(nil)
			t.expect(AIPolicy.standOff("Behind", B)).toBe(150)
			local function standsAt(band: AIPolicy.Band?): number
				local p = AIPlanner.new(2, 1)
				p.bands = if band then { [2] = band } else nil
				local state = Battle.new({
					seed = 1,
					balance = B,
					regiments = { line(1, 1, 0, 0, 0, { holdFire = true }), line(2, 2, 0, 400, math.pi) },
					ai = AIPlanner.hook({ p }),
				})
				run(state, 120)
				local a, b = Battle.regiment(state, 1) :: any, Battle.regiment(state, 2) :: any
				local ax, az = RegimentSim.center(a)
				return RegimentSim.distance(b.x, b.z, ax, az)
			end
			local ahead, even, behind = standsAt("Ahead"), standsAt(nil), standsAt("Behind")
			t.expect(ahead).toBeLessThan(95)
			t.expect(ahead).toBeGreaterThan(65)
			t.expect(even).toBeGreaterThan(100)
			t.expect(even).toBeLessThan(140)
			t.expect(behind).toBeGreaterThan(140)
			t.expect(behind).toBeLessThan(175)
		end)
	end)
end
