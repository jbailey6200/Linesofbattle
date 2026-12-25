--!strict
-- The card at the end of a battle (UI/ResultsModel).
local ResultsModel = require("../src/client/UI/ResultsModel")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

local S: any = Strings
local function name(side: number): string
	return S.Lobby.Sides[side] or ""
end

local FULL: any = {
	gold = 372,
	kills = 64,
	xp = 214,
	unit = "Line",
	result = {
		won = true,
		draw = false,
		mode = "TakeAndHold",
		seconds = 860,
		reason = "points",
		kills = 64,
		lost = 31,
		bestVolley = 9,
		pointsTaken = 2,
		starsEarned = 1,
		xp = 214,
		xpNext = 86,
		unit = "Line",
		lines = {
			{ name = "Finishing the battle", gold = 98 },
			{ name = "Enemy brought down", gold = 64 },
			{ name = "Points held", gold = 50 },
			{ name = "Victory", gold = 60 },
			{ name = "First win today", gold = 100 },
		},
	},
}

local function overlap(a: any, b: any): boolean
	return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01
end

return function(t: TestKit.Kit)
	t.describe("Results card", function()
		t.it("says who won and why, my share, the pay and the star", function()
			local v = ResultsModel.view(FULL, { winner = 2, side = 2 }, name, 200, Strings)
			t.expect(v.title).toBe("Victory")
			t.expect(v.reason).toBe("Blue won on points")
			t.expect(v.mode).toBe("Take and Hold, 14:20")
			t.expect(#v.rows).toBe(4)
			t.expect(v.rows[3].value).toBe("9")
			t.expect(#v.pay).toBe(5)
			t.expect(v.total).toBe("+372")
			t.expect((v.xp :: any).share).toBeNear(0.57, 0.001)
			t.expect(v.starWords).toBe("Star earned")
		end)

		t.it("names the loser from the loser's side, a draw, and time with a side ahead", function()
			local lost = table.clone(FULL.result)
			lost.won, lost.reason, lost.starsEarned = false, "tickets", 0
			local v = ResultsModel.view({ result = lost }, { side = 1 }, name, nil, Strings)
			t.expect(v.title).toBe("Defeat")
			t.expect(v.reason).toBe("Red lost too many men")
			t.expect(v.starWords).toBe("")
			lost.reason = "time"
			t.expect(ResultsModel.view({ result = lost }, { side = 1 }, name, nil, Strings).reason)
				.toBe("Time ran out with Blue ahead")
			lost.draw = true
			local d = ResultsModel.view({ result = lost }, { winner = 0, side = 1 }, name, nil, Strings)
			t.expect(d.title).toBe("Draw")
			t.expect(d.reason).toBe("Time ran out")
		end)

		t.it("still works with nothing but the old payload, or nothing at all", function()
			local old = {
				gold = 160,
				kills = 12,
				xp = 90,
				lines = { { reason = "finish", amount = 100 }, { reason = "win", amount = 60 } },
			}
			local v = ResultsModel.view(old, { winner = 1, side = 1, mode = "Standard" }, name, nil, Strings)
			t.expect(v.title).toBe("Victory")
			t.expect(v.mode).toBe("Deathmatch")
			t.expect(#v.rows).toBe(1)
			t.expect(v.pay[1].name).toBe("Finishing the battle")
			t.expect(v.total).toBe("+160")
			local none = ResultsModel.view(nil, {}, name, nil, Strings)
			t.expect(none.title).toBe("Battle over")
			t.expect(none.noPay).toBe(true)
			ResultsModel.layout(none)
		end)

		t.it("says when there is gold for a pack, unless a star needs the room", function()
			local pay = table.clone(FULL)
			pay.result = table.clone(FULL.result)
			pay.result.starsEarned = 0
			local v = ResultsModel.view(pay, { winner = 2, side = 2 }, name, 200, Strings, true)
			t.expect(ResultsModel.layout(v).packs ~= nil).toBe(true)
			t.expect(ResultsModel.layout(ResultsModel.view(pay, {}, name, 200, Strings, false)).packs).toBe(nil)
			t.expect(ResultsModel.layout(ResultsModel.view(FULL, {}, name, 200, Strings, true)).packs).toBe(nil)
		end)

		t.it("keeps every part on the card and off the others, star or not", function()
			for _, stars in { 0, 1, 3 } do
				local pay = table.clone(FULL)
				pay.result = table.clone(FULL.result)
				pay.result.starsEarned = stars
				local v = ResultsModel.view(pay, { winner = 2, side = 2 }, name, 200, Strings, true)
				local l: any = ResultsModel.layout(v)
				local all: { any } = {}
				for _, r in l do
					if r.x then
						table.insert(all, r)
					else
						for _, q in r do
							table.insert(all, q)
						end
					end
				end
				for i, a in all do
					t.expect(a.x >= 24 and a.y >= 6).toBe(true)
					t.expect(a.x + a.w <= ResultsModel.W - 24 and a.y + a.h <= ResultsModel.H - 16).toBe(true)
					for j = i + 1, #all do
						t.expect(overlap(a, all[j])).toBe(false)
					end
				end
				-- A thumb's size on a 390 px tall phone (scaled to 361 px of it).
				t.expect(l.close.h * 361 / ResultsModel.H >= 44).toBe(true)
			end
		end)
	end)
end
