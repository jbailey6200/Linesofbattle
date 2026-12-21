--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local MatchRules = require("../src/shared/Sim/MatchRules")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function state(): any
	return Battle.new({
		seed = 1,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = 400, facing = math.pi },
		},
	})
end

return function(t: TestKit.Kit)
	t.describe("Match loop (10.1)", function()
		t.it("goes on while both sides can fight", function()
			local s = state()
			t.expect(MatchRules.outcome(s, MatchRules.newWatch())).toBe(nil)
		end)

		t.it("ends when a side's tickets run out", function()
			local s = state()
			s.tickets[2] = 0
			local o = MatchRules.outcome(s, MatchRules.newWatch()) :: any
			t.expect(o.winner).toBe(1)
			t.expect(o.reason).toBe("tickets")
		end)

		t.it("ends 10 s after every regiment of a side is broken, not before, and not if it rallies", function()
			local s = state()
			local watch = MatchRules.newWatch()
			local r2 = Battle.regiment(s, 2) :: any
			r2.moraleState = "Broken"
			s.time = 100
			t.expect(MatchRules.outcome(s, watch)).toBe(nil)
			s.time = 105
			t.expect(MatchRules.outcome(s, watch)).toBe(nil)
			r2.moraleState = "Shaken" -- rallied
			s.time = 108
			t.expect(MatchRules.outcome(s, watch)).toBe(nil)
			r2.moraleState = "Broken"
			s.time = 109
			t.expect(MatchRules.outcome(s, watch)).toBe(nil)
			s.time = 119
			local o = MatchRules.outcome(s, watch) :: any
			t.expect(o.winner).toBe(1)
			t.expect(o.reason).toBe("routed")
		end)

		t.it("in Deploy, regiments march to their spots but nobody fires, fights or is moved by the AI", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
				},
				ai = function(st: any)
					Battle.order(st, 2, { kind = "Move", x = 0, z = 20 }) -- an AI rushing in
				end,
			})
			s.deploying = true
			Battle.order(s, 1, { kind = "Move", x = 30, z = 0, facing = 0 })
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local volleys = 0
			for _ = 1, 100 do
				for _, e in Battle.step(s) do
					if e.kind == "Volley" or e.kind == "Charge" then
						volleys += 1
					end
				end
			end
			t.expect(volleys).toBe(0)
			t.expect((Battle.regiment(s, 1) :: any).x).toBeNear(30, 1)
			t.expect((Battle.regiment(s, 2) :: any).z).toBeNear(100) -- the AI was not run
			s.deploying = false
			for _ = 1, 30 do
				for _, e in Battle.step(s) do
					if e.kind == "Volley" then
						volleys += 1
					end
				end
			end
			t.expect(volleys).toBeGreaterThan(0)
		end)

		t.it("ends at the battle length on tickets, a draw when equal", function()
			local s = state()
			s.time = MatchRules.BATTLE_SECONDS
			local short = MatchRules.newWatch()
			short.battleSeconds = 60
			s.time = 60
			t.expect((MatchRules.outcome(s, short) :: any).reason).toBe("time")
			s.time = MatchRules.BATTLE_SECONDS
			t.expect((MatchRules.outcome(s, MatchRules.newWatch()) :: any).winner).toBe(0)
			s.tickets[1] -= 5
			local o = MatchRules.outcome(s, MatchRules.newWatch()) :: any
			t.expect(o.winner).toBe(2)
			t.expect(o.reason).toBe("time")
			t.expect(MatchRules.losses(s)[1]).toBe(0)
		end)
	end)
end
