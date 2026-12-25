--!strict
-- The Target buttons after Fire, Charge, Round or Canister (Dec 24, Jeremy: "a 'select' or
-- 'target' button over enemy units when you press the fire or charge button").
local TargetChoice = require("../src/client/Input/TargetChoice")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Target buttons (Dec 24)", function()
		t.it("lists the enemies in reach, nearest first", function()
			local ids = TargetChoice.inReach({
				{ id = 2, gap = 120 },
				{ id = 3, gap = 60 },
				{ id = 4, gap = 300 },
			}, 200)
			t.expect(#ids).toBe(2)
			t.expect(ids[1]).toBe(3)
			t.expect(ids[2]).toBe(2)
		end)

		t.it("none in reach: nothing; one: at him at once; more: buttons", function()
			local s = TargetChoice.new()
			t.expect(TargetChoice.press(s, "Fire", {}, 0).kind).toBe("none")
			local one = TargetChoice.press(s, "Charge", { 5 }, 0)
			t.expect(one.kind).toBe("act")
			t.expect(one.targetId).toBe(5)
			t.expect(TargetChoice.open(s, 0)).toBe(false)
			local more = TargetChoice.press(s, "Charge", { 5, 6 }, 0)
			t.expect(more.kind).toBe("choose")
			t.expect(TargetChoice.open(s, 1)).toBe(true)
		end)

		t.it("a tap on a button gives back the action, once", function()
			local s = TargetChoice.new()
			TargetChoice.press(s, "Round", { 5, 6 }, 0)
			t.expect(TargetChoice.pick(s, 9, 1)).toBe(nil) -- no button over him
			t.expect(TargetChoice.pick(s, 6, 1)).toBe("Round")
			t.expect(TargetChoice.pick(s, 5, 1)).toBe(nil)
		end)

		t.it("the same button again goes at the first listed; another button starts over", function()
			local s = TargetChoice.new()
			TargetChoice.press(s, "Fire", { 5, 6 }, 0)
			local again = TargetChoice.press(s, "Fire", { 5, 6 }, 1)
			t.expect(again.kind).toBe("act")
			t.expect(again.targetId).toBe(5)
			TargetChoice.press(s, "Fire", { 5, 6 }, 2)
			t.expect(TargetChoice.press(s, "Charge", { 5, 6 }, 3).kind).toBe("choose")
			t.expect(s.action).toBe("Charge")
		end)

		t.it("the buttons go after the window", function()
			local s = TargetChoice.new()
			TargetChoice.press(s, "Canister", { 5, 6 }, 0)
			t.expect(TargetChoice.open(s, TargetChoice.WINDOW + 0.1)).toBe(false)
			t.expect(TargetChoice.pick(s, 5, TargetChoice.WINDOW + 0.1)).toBe(nil)
			-- and a press after it chooses again rather than counting as "again"
			TargetChoice.press(s, "Canister", { 5, 6 }, 10)
			t.expect(TargetChoice.press(s, "Canister", { 5, 6 }, 10 + TargetChoice.WINDOW + 1).kind).toBe("choose")
		end)
	end)
end
