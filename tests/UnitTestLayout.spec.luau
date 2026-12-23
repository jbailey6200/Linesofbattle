--!strict
-- The unit testing ground's panel keeps clear of the brass HUD on PC, tablet and phone screens.
local TestKit = require("./lib/TestKit")
local UnitTestLayout = require("../src/client/UI/UnitTestLayout")

local SCREENS = {
	{ 1920, 1080, false },
	{ 1366, 768, false },
	{ 1280, 720, false },
	{ 2560, 1440, false },
	{ 667, 375, true }, -- iPhone 8 landscape
	{ 568, 320, true }, -- iPhone SE (1st) landscape
	{ 844, 390, true }, -- iPhone 14 landscape (safe area)
	{ 740, 360, true }, -- small Android
	{ 1024, 768, true }, -- iPad
	{ 1180, 820, true },
}

local function overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return function(t: TestKit.Kit)
	t.describe("UnitTestLayout", function()
		for _, s in SCREENS do
			local w, h, touch = s[1], s[2], s[3]
			t.it(`keeps clear of the HUD and on screen at {w}x{h}{if touch then " touch" else ""}`, function()
				local l = UnitTestLayout.new(w, h, touch)
				for _, r in UnitTestLayout.hud(w, h, touch) do
					if r.w > 0 and r.h > 0 then
						t.expect(overlaps(l.toggle, r)).toBe(false)
						t.expect(overlaps(l.panel, r)).toBe(false)
					end
				end
				for _, r in { l.toggle, l.panel } do
					t.expect(r.x >= 0 and r.y >= 0).toBe(true)
					t.expect(r.x + r.w <= w and r.y + r.h <= h).toBe(true)
				end
				-- Room for a few rows at least (the rest scrolls); touch buttons 44 px.
				t.expect(l.panel.h >= 2 * l.row).toBe(true)
				if touch then
					t.expect(l.row >= 44).toBe(true)
					-- Clear of the thumbstick in the bottom left.
					t.expect(l.panel.y + l.panel.h <= h - 150).toBe(true)
				end
			end)
		end
	end)
end
