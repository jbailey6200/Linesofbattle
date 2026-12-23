--!strict
-- The cavalry list of the AI decision tree (docs/ai-decision-tree.md, Dec 23): what the horse may
-- charge by its pair's Odds band, the counter-charge or square when enemy horse comes at its
-- partner, resting, riding out toward its partner.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local HorsePlan = require("../src/shared/Sim/HorsePlan")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance
local H = HorsePlan.tune(B)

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

-- Leaves `left` men of r alive.
local function thin(r: any, left: number)
	local slot = 1
	while r.strength > left and slot <= r.startingStrength do
		RegimentSim.kill(r, slot)
		slot += 1
	end
end

local BANDS = { "Ahead", "Even", "Behind", "Swamped" }

return function(t: TestKit.Kit)
	t.describe("The cavalry list (AI decision tree)", function()
		t.it("has its numbers in Balance ai.horse", function()
			t.expect(B.ai.horse ~= nil).toBe(true)
			for k, v in HorsePlan.DEFAULTS do
				if type(v) == "number" then
					t.expect((B.ai.horse :: any)[k]).toBe(v)
				end
			end
		end)

		t.it("reads its pair's band from the planner: its own, else its partner's, else Even", function()
			local p: any = { side = 1, slots = {} }
			local r: any = { id = 5 }
			t.expect(HorsePlan.band(p, r, 1)).toBe("Even")
			p.bands = { [1] = "Behind" }
			t.expect(HorsePlan.band(p, r, 1)).toBe("Behind")
			p.bands[5] = "Ahead"
			t.expect(HorsePlan.band(p, r, 1)).toBe("Ahead")
		end)

		t.it("a flank of worn foot: at 70% when Ahead, 60% when Even, never Behind or Swamped", function()
			-- The horse at (0, 0) is off the flank of foot at (0, 75) facing +x.
			local s = battle({ horse(1, 1, 0, 0, 0), regiment(2, 2, 0, 75, math.pi / 2) })
			local h, e = get(s, 1), get(s, 2)
			local function o(band: string?): number
				return HorsePlan.opening(h, e, { h }, nil, 100, B, band)
			end
			for _, band in BANDS do
				t.expect(o(band)).toBe(0) -- fresh, nobody firing at it
			end
			thin(e, 26) -- 65%
			t.expect(o("Ahead") > 0).toBe(true)
			t.expect(o("Even")).toBe(0)
			thin(e, 22) -- 55%
			t.expect(o("Ahead") > 0).toBe(true)
			t.expect(o("Even") > 0).toBe(true)
			t.expect(o("Behind")).toBe(0)
			t.expect(o("Swamped")).toBe(0)
			t.expect(o(nil) > 0).toBe(true) -- no band: Even
		end)

		t.it("head-on only foot down to half its men, and only when Ahead or Even", function()
			local s = battle({ horse(1, 1, 0, 0, 0), regiment(2, 2, 0, 75, math.pi) })
			local h, e = get(s, 1), get(s, 2)
			local function o(band: string): number
				return HorsePlan.opening(h, e, { h }, nil, 100, B, band)
			end
			thin(e, 16)
			for _, band in BANDS do
				t.expect(o(band)).toBe(0) -- a formed line facing us
			end
			thin(e, math.floor(H.headOnShare * h.strength))
			t.expect(o("Ahead") > 0).toBe(true)
			t.expect(o("Even") > 0).toBe(true)
			t.expect(o("Behind")).toBe(0)
		end)

		t.it("the 'always' openings at any band: guns, foot in a brawl with ours, a column close", function()
			local s = battle({
				horse(1, 1, 0, 0, 0),
				regiment(2, 2, 0, 75, math.pi),
				regiment(3, 1, 200, 0, 0),
				regiment(4, 2, 0, 75, math.pi, { role = "Artillery" }),
			})
			local h, e, own, guns = get(s, 1), get(s, 2), get(s, 3), get(s, 4)
			for _, band in BANDS do
				t.expect(HorsePlan.opening(h, guns, { h, own }, nil, 100, B, band) > 0).toBe(true)
				e.brawl, own.brawl = 3, 3
				t.expect(HorsePlan.opening(h, e, { h, own }, nil, 100, B, band) > 0).toBe(true)
				e.brawl, own.brawl = nil, nil
				e.formation = "Column"
				t.expect(HorsePlan.opening(h, e, { h, own }, nil, 100, B, band) > 0).toBe(true)
				e.formation = "Line"
			end
			-- A column beyond colDistance is not an opening when Behind.
			e.formation = "Column"
			e.z = H.colDistance + 60
			t.expect(HorsePlan.opening(h, e, { h, own }, nil, 100, B, "Behind")).toBe(0)
		end)

		t.it("pin and hit: the flank of a fresh line our foot's fire holds, within 120, Ahead or Even", function()
			-- Enemy foot at (0, 75) facing +x; our foot 110 off its front, shooting at it.
			local s = battle({
				horse(1, 1, 0, 0, 0),
				regiment(2, 2, 0, 75, math.pi / 2),
				regiment(3, 1, 110, 75, -math.pi / 2),
			})
			local h, e, own = get(s, 1), get(s, 2), get(s, 3)
			local friends = { h, own }
			own.targetId = e.id
			own.holdFire = false
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B, "Ahead") > 0).toBe(true)
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B, "Even") > 0).toBe(true)
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B, "Behind")).toBe(0)
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B, "Swamped")).toBe(0)
			-- Not when our foot isn't firing at it ...
			own.holdFire = true
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B, "Ahead")).toBe(0)
			own.holdFire = false
			-- ... nor from farther than pinnedWithin.
			h.z = -(H.pinnedWithin + 40)
			t.expect(HorsePlan.opening(h, e, friends, nil, 100, B, "Ahead")).toBe(0)
		end)

		t.it("never a square nor a fresh line facing it, whatever the band", function()
			local s = battle({ horse(1, 1, 0, 0, 0), regiment(2, 2, 0, 75, math.pi) })
			local h, e = get(s, 1), get(s, 2)
			for _, band in BANDS do
				t.expect(HorsePlan.opening(h, e, { h }, nil, 100, B, band)).toBe(0)
			end
			thin(e, 10)
			e.formation = "Square"
			for _, band in BANDS do
				t.expect(HorsePlan.opening(h, e, { h }, nil, 100, B, band)).toBe(0)
			end
		end)

		t.it("counter-charges horse after its partner with 60% of its men; else the partner squares", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				horse(3, 1, -150, -60, 0),
				regiment(2, 2, 0, 900, math.pi),
				regiment(4, 2, 0, 900, math.pi, { role = "Cavalry", strength = 40 }),
			})
			local f, h, e = get(s, 1), get(s, 3), get(s, 4)
			e.x, e.z = 0, 140
			e.charge = { targetId = 1, phase = "Run", startedAt = 50, startX = 0, startZ = 140, runup = 0 }
			local p: any = AIPlanner.new(1, 1)
			p.slots = {}
			p.partners = { [3] = 1 }
			-- 30 men against 40: 75%, it meets it.
			t.expect(HorsePlan.opening(h, e, { f, h }, nil, 100, B) > 0).toBe(true)
			HorsePlan.plan(p, s)
			t.expect(p.guardSquare[f.id]).toBe(false)
			-- 20 against 40: too few. It leaves it, and the partner forms square.
			thin(h, 20)
			t.expect(HorsePlan.opening(h, e, { f, h }, nil, 100, B)).toBe(0)
			HorsePlan.plan(p, s)
			t.expect(p.guardSquare[f.id]).toBe(true)
			-- Short of wind counts as too few.
			local q: any = AIPlanner.new(1, 1)
			q.slots = {}
			q.partners = { [3] = 1 }
			thin(e, 25)
			h.stamina = H.restBelow - 5
			t.expect(HorsePlan.opening(h, e, { f, h }, nil, 100, B)).toBe(0)
			HorsePlan.plan(q, s)
			t.expect(q.guardSquare[f.id]).toBe(true)
			-- No enemy horse after it: no word.
			e.charge = nil
			e.z = 900
			HorsePlan.plan(q, s)
			t.expect(q.guardSquare[f.id]).toBe(nil)
		end)

		t.it("short of wind it rests farther back behind its partner, until back to restUntil", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				horse(3, 1, 120, -40, 0),
				regiment(2, 2, 0, 400, math.pi),
			})
			local h = get(s, 3)
			local p: any = AIPlanner.new(1, 1)
			p.slots = {}
			p.partners = { [3] = 1 }
			HorsePlan.plan(p, s)
			local fresh = p.slots[3]
			h.stamina = H.restBelow - 1
			HorsePlan.plan(p, s)
			t.expect(p.horse[3].resting).toBe(true)
			t.expect(p.slots[3].z < fresh.z - 30).toBe(true)
			h.stamina = H.restUntil - 1
			HorsePlan.plan(p, s)
			t.expect(p.horse[3].resting).toBe(true)
			h.stamina = H.restUntil
			HorsePlan.plan(p, s)
			t.expect(p.horse[3].resting).toBe(false)
		end)

		t.it("waits off its partner's open flank and doesn't run to a node on its own", function()
			local s = battle({
				regiment(1, 1, 0, 0, 0),
				horse(3, 1, 60, -40, 0),
				regiment(2, 2, 0, 900, math.pi),
			})
			s.hold = { nodes = { { id = 1, x = 200, z = 0, held = false, banner = 0, up = 0 } }, points = { 0, 50 } }
			local p: any = AIPlanner.new(1, 1)
			p.slots = {}
			p.partners = { [3] = 1 }
			HorsePlan.plan(p, s)
			local slot = p.slots[3]
			t.expect(RegimentSim.distance(slot.x, slot.z, 200, 0)).toBeGreaterThan(50)
			t.expect(RegimentSim.distance(slot.x, slot.z, 0, 0)).toBeLessThan(200)
		end)

		t.it("rides out of a fight toward its partner, not the nearest foot", function()
			local s = battle({
				horse(1, 1, 0, 0, 0),
				regiment(2, 2, 0, 40, math.pi, { holdFire = true }),
				regiment(3, 1, -150, -100, 0),
				regiment(4, 1, 300, -100, 0),
			})
			local h = get(s, 1)
			local nx = HorsePlan.rideOut(s, h)
			local wx, wz = HorsePlan.rideOut(s, h, 4)
			t.expect(nx < 0).toBe(true)
			t.expect(wx > 0).toBe(true)
			t.expect(RegimentSim.distance(0, 0, wx, wz)).toBeNear(H.rideOut, 15)
		end)
	end)
end
