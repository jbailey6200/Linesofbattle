--!strict
-- The first battles' prompts (UI/Teach) and the small word helpers of the new screens.
local SideColors = require("../src/client/UI/SideColors")
local Strings = require("../src/shared/Strings")
local Teach = require("../src/client/UI/Teach")
local TestKit = require("./lib/TestKit")
local TimeWords = require("../src/client/UI/TimeWords")

local W: any = Strings.Teach

local function view(over: { [string]: any }?): any
	local v: any = {
		role = "Line",
		canOrder = true,
		loaded = true,
		inRange = false,
		chargeReady = false,
		tired = false,
		placing = false,
	}
	for k, x in over or {} do
		v[k] = x
	end
	return v
end

return function(t: TestKit.Kit)
	t.describe("First battles", function()
		t.it("teaches a player with less than three battles of experience", function()
			t.expect(Teach.isNew({ Line = { xp = 0 }, Light = { xp = 0 } })).toBe(true)
			t.expect(Teach.isNew({ Line = { xp = 380 }, Cavalry = { xp = 180 } })).toBe(true)
			t.expect(Teach.isNew({ Line = { xp = 500 }, Cavalry = { xp = 150 } })).toBe(false)
			t.expect(Teach.isNew(nil)).toBe(true)
		end)

		t.it("says the goal first, then one order at a time, each gone once done", function()
			local s = Teach.new(100)
			t.expect((Teach.line(s, view(), "goal", W, "pc", 101))).toBe("goal")
			t.expect((Teach.line(s, view(), "goal", W, "pc", 110))).toBe(W.Follow.pc)
			Teach.did(s, "Follow", 112)
			local words, good = Teach.line(s, view(), "goal", W, "pc", 112.5)
			t.expect(words).toBe(W.Done)
			t.expect(good).toBe(true)
			t.expect((Teach.line(s, view(), "goal", W, "pc", 114))).toBe("")
			t.expect((Teach.line(s, view(), "goal", W, "pc", 117))).toBe(W.Position.pc)
			Teach.did(s, "Position", 118)
			Teach.did(s, "Run", 118)
			Teach.did(s, "Eagle", 118)
			Teach.did(s, "Spyglass", 118)
			t.expect((Teach.line(s, view(), "goal", W, "pc", 130))).toBe("")
		end)

		t.it("puts Fire and Charge first when they matter", function()
			local s = Teach.new(0)
			t.expect((Teach.line(s, view({ inRange = true }), "", W, "touch", 20))).toBe(W.Fire.touch)
			t.expect((Teach.line(s, view({ inRange = true, chargeReady = true }), "", W, "touch", 21)))
				.toBe(W.Charge.touch)
			t.expect((Teach.line(s, view({ inRange = true, role = "Cavalry" }), "", W, "touch", 22)))
				.toBe(W.Follow.touch)
			t.expect((Teach.line(s, view({ inRange = true, loaded = false }), "", W, "touch", 23))).toBe(W.Follow.touch)
		end)

		t.it("gives up on a step for this battle, and keeps what was done for the next", function()
			local s = Teach.new(0)
			Teach.line(s, view(), "", W, "pc", 10)
			t.expect((Teach.line(s, view(), "", W, "pc", 10 + Teach.GIVE_UP))).toBe(W.Position.pc)
			Teach.did(s, "Position", 60)
			local after = Teach.new(1000, s.done)
			t.expect((Teach.line(after, view(), "", W, "pc", 1020))).toBe(W.Follow.pc)
			Teach.did(after, "Follow", 1021)
			t.expect((Teach.line(after, view(), "", W, "pc", 1030))).toBe(W.Run.pc)
		end)

		t.it("is quiet while a line is laid out, and never shows a step an input has no words for", function()
			local s = Teach.new(0, { Follow = true, Position = true, Run = true, Spyglass = true })
			t.expect((Teach.line(s, view(), "", W, "pad", 20))).toBe("")
			t.expect((Teach.line(s, view(), "", W, "touch", 20))).toBe(W.Eagle.touch)
			t.expect((Teach.line(s, view({ placing = true }), "", W, "touch", 21))).toBe("")
			for _, step in { "Follow", "Position", "Fire", "Charge", "Run", "Spyglass" } do
				for _, input in { "pc", "touch", "pad" } do
					t.expect(type(W[step][input])).toBe("string")
				end
			end
		end)
	end)

	t.describe("Side colours and times", function()
		t.it("turns side 1 orange and keeps side 2 blue", function()
			for _, kind in { "bar", "text", "map", "badge", "strong" } :: { any } do
				t.expect(SideColors.pick(true, kind, 1) ~= SideColors.pick(false, kind, 1)).toBe(true)
				t.expect(#SideColors.pick(true, kind, 2)).toBe(6)
				t.expect(SideColors.pick(true, kind, 0)).toBe("")
			end
		end)

		t.it("gives my own, my friends' and the enemy's plates colours of their own, either way", function()
			for _, orange in { true, false } do
				for side = 1, 2 do
					local own, friend = SideColors.plate(orange, "own", side), SideColors.plate(orange, "friend", side)
					t.expect(own ~= friend).toBe(true)
					for foe = 1, 2 do
						local his = SideColors.plate(orange, "foe", foe)
						t.expect(his ~= own and his ~= friend).toBe(true)
						t.expect(his).toBe(SideColors.pick(orange, "text", foe))
					end
				end
			end
		end)

		t.it("says a wait in its two biggest parts", function()
			t.expect(TimeWords.span(2 * 86400 + 4 * 3600 + 50, Strings.Time)).toBe("2 days 4 hours")
			t.expect(TimeWords.span(86400, Strings.Time)).toBe("1 day")
			t.expect(TimeWords.span(3700, Strings.Time)).toBe("1 hour")
			t.expect(TimeWords.span(20, Strings.Time)).toBe("1 minute")
			t.expect(TimeWords.clock(64.2)).toBe("1:05")
		end)
	end)
end
