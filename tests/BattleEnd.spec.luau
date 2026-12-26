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
				today = 20810,
				share = 0.5,
				seconds = 450,
				kills = 7,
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

		t.it("under two minutes commanded: no gold, no experience, but his kills count", function()
			local data = Profile.default(1798000000)
			local i = input("job:4")
			i.seconds, i.share = 60, 0.07
			local paid = BattleEnd.settle(data, i) :: BattleEnd.Result
			t.expect(paid.gold).toBe(0)
			t.expect(paid.xp).toBe(0)
			t.expect(#paid.lines).toBe(0)
			t.expect(data.kills.total).toBe(7)
			t.expect(BattleEnd.firstWinOpen(data, 20810)).toBe(true) -- and today's first win stays open
		end)

		t.it("the first win of a UTC day pays its extra once, and again the next day", function()
			local data = Profile.default(1798000000)
			local function won(key: string, day: number): boolean
				local i = input(key)
				i.today = day
				for _, l in (BattleEnd.settle(data, i) :: BattleEnd.Result).lines do
					if l.reason == "firstWin" then
						return true
					end
				end
				return false
			end
			local lost = input("a")
			lost.won = false
			BattleEnd.settle(data, lost)
			t.expect(BattleEnd.firstWinOpen(data, 20810)).toBe(true)
			t.expect(won("b", 20810)).toBe(true)
			t.expect(BattleEnd.firstWinOpen(data, 20810)).toBe(false)
			t.expect(won("c", 20810)).toBe(false)
			t.expect(won("d", 20811)).toBe(true)
		end)

		t.it("says what the result screen shows, stars earned included", function()
			local data = Profile.default(1798000000)
			local i = input("job:5")
			i.share, i.seconds, i.kills = 1, 900, 20
			i.mode, i.battleSeconds, i.reason = "TakeAndHold", 900, "points"
			i.lost, i.bestVolley, i.pointsTaken = 12, 5, 2
			local r = (BattleEnd.settle(data, i) :: BattleEnd.Result).result
			t.expect(r.won and not r.draw).toBe(true)
			t.expect(r.mode).toBe("TakeAndHold")
			t.expect(r.seconds).toBe(900)
			t.expect(r.reason).toBe("points")
			t.expect(r.kills).toBe(20)
			t.expect(r.lost).toBe(12)
			t.expect(r.bestVolley).toBe(5)
			t.expect(r.pointsTaken).toBe(2)
			t.expect(r.xp).toBe(20 * 1.5 + 2 * 10 + 20 + 30 + 50)
			t.expect(r.starsEarned).toBe(1) -- 100 for the first
			t.expect(r.xpNext).toBe(60) -- 50 of the second's 110
			t.expect(r.lines[1].name).toBe("Enemies down")
			t.expect(r.lines[1].gold).toBe(30)
		end)

		t.it("a campaign battle pays but leaves the kills boards alone", function()
			local data = Profile.default(1798000000)
			local i = input("job:6")
			i.kills, i.offBoards = 25, true
			local before = data.kills.total
			t.expect(BattleEnd.settle(data, i) ~= nil).toBe(true)
			t.expect(data.kills.total).toBe(before)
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
