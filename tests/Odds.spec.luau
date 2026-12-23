--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Odds = require("../src/shared/Sim/Odds")
local StatTiers = require("../src/shared/Config/StatTiers")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance
local O = (B :: any).ai.odds

local function battle(specs: { any }, humans: { number }?): any
	local s = Battle.new({ seed = 1, balance = B, regiments = specs, statTiers = StatTiers })
	if humans then
		s.isHuman = function(id: number): boolean
			return table.find(humans, id) ~= nil
		end
	end
	return s
end

local function foot(id: number, side: number, x: number, z: number, extra: { [string]: any }?): any
	local spec: { [string]: any } = { id = id, side = side, strength = 40, x = x, z = z, facing = 0 }
	for k, v in extra or {} do
		spec[k] = v
	end
	return spec
end

return function(t: TestKit.Kit)
	t.describe("Odds (docs/ai-decision-tree.md, Step 1)", function()
		t.it("the worked example: two tier 1 regiments of 40 v a tier 3 one a person leads: 80 / 58, Even", function()
			local s = battle({
				foot(1, 1, 0, 0),
				foot(2, 1, 40, 0),
				foot(3, 2, 20, 150, { tier = 3 }),
			}, { 3 })
			local ratio, band, ours, theirs = Odds.compute(s, { Battle.regiment(s, 1), Battle.regiment(s, 2) }, 1)
			t.expect(ours).toBeNear(80)
			t.expect(theirs).toBeNear(40 * 1.2 * 1.2)
			t.expect(ratio).toBeNear(80 / 57.6)
			t.expect(band).toBe("Even")
		end)

		t.it("bands at their edges", function()
			t.expect(Odds.band(1.5)).toBe("Ahead")
			t.expect(Odds.band(1.49)).toBe("Even")
			t.expect(Odds.band(0.75)).toBe("Even")
			t.expect(Odds.band(0.74)).toBe("Behind")
			t.expect(Odds.band(0.5)).toBe("Behind")
			t.expect(Odds.band(0.49)).toBe("Swamped")
			t.expect(Odds.band(math.huge)).toBe("Ahead")
		end)

		t.it("blown, column and marching, square against foot", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 0, 100) })
			local r = Battle.regiment(s, 1)
			local e = Battle.regiment(s, 2)
			t.expect(Odds.power(r, s, { e })).toBeNear(40)
			r.stamina = 20
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.blown)
			r.stamina = 100
			r.formation = "Column"
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.column)
			r.formation = "Line"
			r.marching = true
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.column)
			r.marching = false
			r.formation = "Square"
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.square)
			e.role = "Cavalry"
			t.expect(Odds.power(r, s, { e })).toBeNear(40) -- square is no weakness against horse
		end)

		t.it("horse counts x1.5 unless the enemy foot is in square", function()
			local s = battle({ foot(1, 1, 0, 0, { role = "Cavalry" }), foot(2, 2, 0, 100) })
			local h = Battle.regiment(s, 1)
			local e = Battle.regiment(s, 2)
			t.expect(Odds.power(h, s, { e })).toBeNear(40 * O.horse)
			e.formation = "Square"
			t.expect(Odds.power(h, s, { e })).toBeNear(40)
		end)

		t.it("a streak: kills over twice losses in 2 minutes counts x1.4; older kills drop out", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 0, 100) }, { 1 })
			local r = Battle.regiment(s, 1)
			local e = Battle.regiment(s, 2)
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.person)
			s.time = 10
			Odds.record(s, r, e, 4)
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.person) -- 4 kills: under the minimum
			Odds.record(s, r, e, 3)
			Odds.record(s, e, r, 3)
			t.expect(select(1, Odds.recent(r, s))).toBe(7)
			t.expect(select(2, Odds.recent(r, s))).toBe(3)
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.streak) -- 7 > 2 x 3
			Odds.record(s, e, r, 1)
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.person) -- 7 is not over 2 x 4
			s.time = 10 + O.streakSeconds + 10
			t.expect(select(1, Odds.recent(r, s))).toBe(0)
			Odds.record(s, r, e, 5)
			t.expect(Odds.power(r, s, { e })).toBeNear(40 * O.streak)
		end)

		t.it("a volley's kills land in the tally", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 0, 60, { facing = math.pi }) })
			for _ = 1, math.round(30 / B.tickSeconds) do
				Battle.step(s)
			end
			local k1, l1 = Odds.recent(Battle.regiment(s, 1), s)
			local k2, l2 = Odds.recent(Battle.regiment(s, 2), s)
			t.expect(k1 + k2).toBeGreaterThan(0)
			t.expect(k1).toBe(l2)
			t.expect(k2).toBe(l1)
		end)

		t.it("with nobody near: Ahead", function()
			local s = battle({ foot(1, 1, 0, 0), foot(2, 2, 0, 1000) })
			local ratio, band, ours, theirs = Odds.compute(s, { Battle.regiment(s, 1) }, 1)
			t.expect(ratio).toBe(math.huge)
			t.expect(band).toBe("Ahead")
			t.expect(ours).toBeNear(40)
			t.expect(theirs).toBe(0)
		end)
	end)
end
