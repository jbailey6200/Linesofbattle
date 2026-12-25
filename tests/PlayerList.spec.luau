--!strict
-- The player list (Tab) and officers' ranks (Jeremy, Dec 25).
local BattleEnd = require("../src/shared/Lobby/BattleEnd")
local KillTally = require("../src/shared/Lobby/KillTally")
local Model = require("../src/shared/Lobby/PlayerListModel")
local Profile = require("../src/shared/Lobby/Profile")
local Ranks = require("../src/shared/Lobby/Ranks")
local ResultsModel = require("../src/client/UI/ResultsModel")
local Roll = require("../src/shared/Lobby/Roll")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Ranks", function()
		t.it("start at lieutenant and only climb", function()
			t.expect(Ranks.get(Ranks.of(0)).name).toBe("Lieutenant")
			t.expect(Ranks.get(Ranks.of(599)).name).toBe("Lieutenant")
			t.expect(Ranks.get(Ranks.of(600)).name).toBe("Captain")
			t.expect(Ranks.get(Ranks.of(1e9)).name).toBe("Field Marshal")
			for i = 2, #Ranks.LIST do
				t.expect(Ranks.LIST[i].xp > Ranks.LIST[i - 1].xp).toBe(true)
			end
		end)

		t.it("count every regiment's experience, and a battle that crosses the line says so", function()
			local data = Profile.default(1798000000)
			data.regiments.Line.xp, data.regiments.Cavalry.xp = 300, 290
			t.expect(Ranks.total(data.regiments)).toBe(590)
			local function battle(key: string): BattleEnd.Result
				return BattleEnd.settle(data, {
					key = key,
					now = 1798000000,
					weekId = 2970,
					today = 20810,
					share = 1,
					seconds = 800,
					kills = 20,
					won = false,
					commanded = "Line",
				}) :: BattleEnd.Result
			end
			local pay = battle("a")
			t.expect(pay.result.promoted).toBe("Captain")
			t.expect(battle("b").result.promoted).toBe(nil)
			local v = ResultsModel.view(pay, {}, tostring, nil, Strings)
			t.expect(string.find(v.starWords, "Promoted to Captain!", 1, true) ~= nil).toBe(true)
			t.expect(ResultsModel.layout(v).star ~= nil).toBe(true)
		end)
	end)

	t.describe("Player list", function()
		t.it("a line comes back as it was written, and rubbish is no line", function()
			local l = { unit = "Artillery", kills = 12, lost = 3, userId = -1 }
			t.expect(Roll.read(Roll.write(l))).toEqual(l)
			t.expect(Roll.read("Line,1,2")).toBe(nil)
			t.expect(Roll.read(nil)).toBe(nil)
		end)

		t.it("a bot's kills and losses are its own, not the player's who had the regiment before", function()
			local tally = KillTally.new()
			local r = { id = 3, side = 1, killed = 0 }
			KillTally.step(tally, { r }, { [3] = 77 })
			r.killed = 5
			KillTally.step(tally, { r }, { [3] = 77 })
			r.killed = 9
			local state = { regiments = { r }, events = { { kind = "Death", regiment = 3, cause = "volley", by = 2 } } }
			KillTally.step(tally, { r }, { [3] = Roll.botKey(3) }, state)
			t.expect(tally.kills[77]).toBe(5)
			t.expect(tally.kills[Roll.botKey(3)]).toBe(4)
			t.expect(tally.lost[Roll.botKey(3)]).toBe(1)
			t.expect(tally.lost[77]).toBe(nil)
		end)

		local people = {
			{ userId = 7, name = "Jeremy", rank = 2 },
			{ userId = 8, name = "Sam", rank = 1 },
		}
		local lines: { [number]: Roll.Line } = {
			[1] = { unit = "Line", kills = 4, lost = 6, userId = 8 },
			[3] = { unit = "Light", kills = 9, lost = 1, userId = 0 },
			[2] = { unit = "Cavalry", kills = 7, lost = 5, userId = 7 },
			[4] = { unit = "Artillery", kills = 0, lost = 0, userId = 0 },
		}

		t.it("my side first, most kills on top, bots too, with totals", function()
			local v = Model.view(lines, people, 7, 700, Strings)
			t.expect(v.battle).toBe(true)
			t.expect(v.columns[1].side).toBe(2)
			local mine, theirs = v.columns[1], v.columns[2]
			t.expect(mine.rows[1].name).toBe("Jeremy")
			t.expect(mine.rows[1].me).toBe(true)
			t.expect(mine.rows[1].rank).toBe("Captain")
			t.expect(mine.rows[2].bot).toBe(true)
			t.expect(theirs.rows[1].kills).toBe(9)
			t.expect(theirs.rows[2].name).toBe("Sam")
			t.expect(theirs.kills).toBe(13)
			t.expect(theirs.lost).toBe(7)
			t.expect(v.own).toBe("Captain. 1,300 more experience to Major.")
		end)

		t.it("in camp it lists the players and their ranks, highest first", function()
			local v = Model.view({}, people, 8, 0, Strings)
			t.expect(v.battle).toBe(false)
			t.expect(v.columns[1].rows[1].name).toBe("Jeremy")
			t.expect(v.columns[2].rows[1].me).toBe(true)
		end)

		t.it("fits a phone with five a side, and no part lies over the next", function()
			local five: { [number]: Roll.Line } = {}
			for id = 1, 10 do
				five[id] = { unit = "Line", kills = 0, lost = 0, userId = 0 }
			end
			local h = Model.height(Model.view(five, people, 7, 0, Strings))
			local k = Model.scale(667, 317, h) -- a small phone under the top bar
			t.expect(k * Model.W <= 667 and k * h <= 317).toBe(true)
			t.expect(k > 0.85).toBe(true) -- 13 px words stay over 11
			local P = Model.PARTS
			local _, w = Model.column(1)
			t.expect(P.name.x + P.name.w <= P.unit.x).toBe(true)
			t.expect(P.unit.x + P.unit.w <= P.kills.x).toBe(true)
			t.expect(P.kills.x + P.kills.w <= P.lost.x).toBe(true)
			t.expect(P.lost.x + P.lost.w <= w).toBe(true)
		end)
	end)
end
