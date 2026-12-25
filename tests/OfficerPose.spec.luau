--!strict
local OfficerPose = require("../src/client/Render/OfficerPose")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Officer's point", function()
		t.it("throws the arm up, then points along it, and leaves nothing behind", function()
			local arm, up, weight = OfficerPose.angles(0.4)
			t.expect(arm).toBe(165)
			t.expect(up).toBe(-62) -- the blade along the arm at the top too, not lying back
			t.expect(weight).toBe(1)
			local at, wrist = OfficerPose.angles(1.5)
			t.expect(at).toBe(96)
			t.expect(wrist).toBe(-62)
			local _, _, before = OfficerPose.angles(0)
			t.expect(before).toBe(0)
			local _, _, after = OfficerPose.angles(OfficerPose.SECONDS - 0.001)
			t.expect(after).toBeLessThan(0.01)
		end)

		t.it(
			"carries the blade sloped back past the shoulder on foot (R15), upright at the shoulder mounted",
			function()
				-- The blade's angle up from straight down: the grip holds it 65 forward of the arm.
				local function blade(c: any): number
					return c.shoulder + c.elbow + 65 + c.hand
				end
				t.expect(blade(OfficerPose.CARRY.r15)).toBeGreaterThan(185) -- past upright, leaning back
				t.expect(blade(OfficerPose.CARRY.r15)).toBeLessThan(220)
				t.expect(blade(OfficerPose.CARRY.r6)).toBeGreaterThan(45)
				t.expect(blade(OfficerPose.CARRY.r6)).toBeLessThan(80)
				local up = OfficerPose.CARRY.mounted.shoulder + OfficerPose.CARRY.mounted.hand - 25 -- (R6: from level)
				t.expect(up > 90 and up < 120).toBe(true)
			end
		)
	end)
end
