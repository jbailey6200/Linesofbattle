--!strict
-- The camp's screen (UI/CampLayout).
local CampLayout = require("../src/client/UI/CampLayout")
local TestKit = require("./lib/TestKit")

local SCREENS: { { any } } = {
	{ 667, 375, true },
	{ 750, 369, true },
	{ 844, 390, true },
	{ 1024, 768, true },
	{ 1024, 768, false },
	{ 1366, 768, false },
	{ 1920, 1080, false },
}

local function overlap(a: any, b: any): boolean
	return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01
end

return function(t: TestKit.Kit)
	t.describe("Camp screen", function()
		t.it("keeps everything on the screen, off the others and off Roblox's corners", function()
			for _, s in SCREENS do
				local w, h, touch = s[1], s[2], s[3]
				for _, invite in { true, false } do
					local l = CampLayout.new(w, h, touch, 3, 4, invite)
					local fixed: { any } = { l.clock, l.under, l.gold, l.settings, l.march, l.result, l.notice }
					if l.invite then
						table.insert(fixed, l.invite)
					end
					for _, r in l.panels do
						table.insert(fixed, r)
					end
					if touch then
						table.insert(fixed, { x = 0, y = 0, w = 100, h = 44 }) -- Roblox's own buttons
						local jump = if h >= 600 then 210 else 90
						table.insert(fixed, { x = w - jump - 5, y = h - jump, w = jump - 20, h = jump - 20 })
					end
					local function check(all: { any })
						for i, a in all do
							t.expect(a.x >= 0 and a.y >= 0 and a.x + a.w <= w and a.y + a.h <= h).toBe(true)
							for j = i + 1, #all do
								t.expect(overlap(a, all[j])).toBe(false)
							end
						end
					end
					local voting, playing = table.clone(fixed), table.clone(fixed)
					for _, r in l.cards do
						table.insert(voting, r)
					end
					table.insert(playing, l.play)
					table.insert(playing, l.bars[1])
					table.insert(playing, l.bars[2])
					check(voting)
					check(playing)
				end
			end
		end)

		t.it("leaves the vote cards room for a map's name and its votes", function()
			for _, s in SCREENS do
				local l = CampLayout.new(s[1], s[2], s[3], 3, 4, true)
				t.expect(l.cards[1].w >= 105).toBe(true)
			end
		end)

		t.it("makes every button a thumb's size", function()
			for _, s in SCREENS do
				local l = CampLayout.new(s[1], s[2], s[3], 3, 4, true)
				for _, r in { l.play, l.march, l.settings, l.invite :: any, l.panels[1], l.cards[1] } do
					t.expect(r.w >= 44 and r.h >= 44).toBe(true)
				end
			end
		end)
	end)
end
