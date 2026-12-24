--!strict
-- How much smoke, dust and shake is drawn (Render/VfxRules).
local TestKit = require("./lib/TestKit")
local VfxRules = require("../src/client/Render/VfxRules")

return function(t: TestKit.Kit)
	t.describe("Effect budgets", function()
		t.it("a phone draws half, and thin smoke is less and shorter on both", function()
			t.expect(VfxRules.smoke(false, false)).toBe(1)
			t.expect(VfxRules.smoke(true, false)).toBe(0.5)
			t.expect(VfxRules.smoke(false, true) < 0.5).toBe(true)
			t.expect(VfxRules.smoke(true, true) < VfxRules.smoke(true, false)).toBe(true)
			t.expect(VfxRules.smokeLife(false)).toBe(1)
			t.expect(VfxRules.smokeLife(true) < 1).toBe(true)
		end)

		t.it("a full line's volley fits the budget, and past it nothing more is born until it refills", function()
			for _, phone in { false, true } do
				local b = VfxRules.budget(phone)
				local man = math.ceil(4 * VfxRules.scale(phone)) + math.ceil(5 * VfxRules.smoke(phone, false))
				local got = 0
				for _ = 1, 40 do
					got += VfxRules.take(b, man)
				end
				t.expect(got).toBe(40 * man)
				for _ = 1, 1000 do
					VfxRules.take(b, 5)
				end
				t.expect(VfxRules.take(b, 5)).toBe(0)
				VfxRules.refill(b, 0.1)
				t.expect(VfxRules.take(b, 5)).toBe(5)
				VfxRules.refill(b, 100)
				t.expect(b.left).toBe(b.most)
			end
		end)

		t.it("hoof dust comes with speed: none at a walk, more at a gallop, less on a phone", function()
			t.expect(VfxRules.hoofEvery(3, false)).toBe(nil)
			local trot = VfxRules.hoofEvery(8, false) :: number
			local gallop = VfxRules.hoofEvery(30, false) :: number
			t.expect(gallop < trot).toBe(true)
			t.expect((VfxRules.hoofEvery(30, true) :: number) > gallop).toBe(true)
		end)

		t.it("a charge's dust lies evenly along its front", function()
			local puffs = VfxRules.impactPuffs(64, false)
			t.expect(#puffs).toBe(8)
			t.expect(puffs[1]).toBe(-28)
			t.expect(puffs[8]).toBe(28)
			t.expect(#VfxRules.impactPuffs(64, true)).toBe(4)
			t.expect(#VfxRules.impactPuffs(0, false)).toBe(2)
		end)

		t.it("the shake is small, only near, and over in half a second", function()
			t.expect(VfxRules.shake(400)).toBe(0)
			local full = VfxRules.shake(10)
			t.expect(full > 0 and full <= 0.5).toBe(true)
			for i = 0, 50 do
				local x, y = VfxRules.shakeAt(full, i / 50)
				t.expect(math.abs(x) <= full and math.abs(y) <= full).toBe(true)
			end
			t.expect((VfxRules.shakeAt(full, 0.5))).toBe(0)
		end)
	end)
end
