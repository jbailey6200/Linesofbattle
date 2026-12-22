--!strict
local PhoneLayout = require("../src/client/UI/PhoneLayout")
local TestKit = require("./lib/TestKit")

-- Landscape phones and tablets (safe-area sizes in pixels).
local SIZES = { { 667, 375 }, { 844, 390 }, { 932, 430 }, { 1180, 820 }, { 1024, 768 } }

return function(t: TestKit.Kit)
	t.describe("PhoneLayout (item 20)", function()
		for _, size in SIZES do
			local w, h = size[1], size[2]
			t.it(`{w}x{h}: nothing overlaps, nothing off screen, plates 56 px or more`, function()
				local l = PhoneLayout.compute(w, h)
				local rects = PhoneLayout.rects(l)
				local names = {}
				for name in rects do
					table.insert(names, name)
				end
				table.sort(names)
				for i, a in names do
					local ra = rects[a]
					assert(ra.x >= 0 and ra.y >= 0 and ra.x + ra.w <= w and ra.y + ra.h <= h, `{a} off screen`)
					for j = i + 1, #names do
						local b = names[j]
						-- The thumbstick's area is only the bottom-left zone: nothing else may sit in it.
						assert(not PhoneLayout.overlap(ra, rects[b]), `{a} overlaps {b}`)
					end
				end
				for id, s in l.plateSize do
					assert(s >= 56, `{id} is {s} px`)
				end
				t.expect(l.plateSize.Position > l.plateSize.Halt).toBe(true) -- Position the biggest
			end)
		end
	end)
end
