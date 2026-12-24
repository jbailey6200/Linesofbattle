--!strict
local BattleEnd = require("../src/shared/Lobby/BattleEnd")
local Profile = require("../src/shared/Lobby/Profile")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Battle end (ProgressionService.matchEnded's path)", function()
		local function input(key: string): BattleEnd.Input
			return {
				key = key,
				now = 1798000000,
				weekId = 2970,
				share = 0.5,
				kills = 7,
				pointsHeld = 2,
				won = true,
				commanded = "Line",
			}
		end

		t.it("pays, counts kills and adds experience once, not twice, for one battle", function()
			local data = Profile.default(1798000000)
			local xp0 = data.regiments.Line.xp
			local kills0 = data.kills.total
			local first = BattleEnd.settle(data, input("job:1"))
			t.expect(first ~= nil).toBe(true)
			local paid = first :: BattleEnd.Result
			t.expect(paid.gold > 0).toBe(true)
			t.expect(paid.kills).toBe(7)
			t.expect(paid.xp > 0).toBe(true)
			t.expect(paid.unit).toBe("Line")
			t.expect(data.kills.total).toBe(kills0 + 7)
			t.expect(data.regiments.Line.xp).toBe(xp0 + paid.xp)
			-- The same battle again (a second matchEnded, or a rejoin): nothing more.
			local again = BattleEnd.settle(data, input("job:1"))
			t.expect(again).toBe(nil)
			t.expect(data.kills.total).toBe(kills0 + 7)
			t.expect(data.regiments.Line.xp).toBe(xp0 + paid.xp)
		end)

		t.it("pays the next battle", function()
			local data = Profile.default(1798000000)
			BattleEnd.settle(data, input("job:1"))
			local second = BattleEnd.settle(data, input("job:2"))
			t.expect(second ~= nil).toBe(true)
			t.expect(data.kills.total).toBe(14)
		end)

		t.it("credits the profile's unit when the commanded one isn't a unit", function()
			local data = Profile.default(1798000000)
			local i = input("job:3")
			i.commanded = "Nonsense"
			local paid = BattleEnd.settle(data, i) :: BattleEnd.Result
			t.expect(paid.unit).toBe(data.unit)
		end)
	end)
end
