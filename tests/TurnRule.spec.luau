--!strict
local TestKit = require("./lib/TestKit")
local TurnRule = require("../src/client/Render/TurnRule")

local function seconds(want: number, mounted: boolean): number
	local yaw, t = 0, 0
	while math.abs(want - yaw) > math.rad(3) and t < 10 do
		yaw = TurnRule.step(yaw, want, 1 / 60, mounted)
		t += 1 / 60
	end
	return t
end

return function(t: TestKit.Kit)
	t.describe("TurnRule (the player's officer)", function()
		t.it("a half turn takes about a second on foot, longer on a horse", function()
			local foot, horse = seconds(math.rad(179), false), seconds(math.rad(179), true)
			t.expect(foot > 0.8 and foot < 1.2).toBe(true)
			t.expect(horse > foot and horse < 1.6).toBe(true)
		end)

		t.it("goes the short way round and never past", function()
			t.expect(TurnRule.step(math.rad(170), math.rad(-170), 1 / 60, false) > math.rad(170)).toBe(true)
			t.expect(TurnRule.step(0, 0.1, 10, false)).toBeNear(0.1, 1e-9)
		end)
	end)
end
