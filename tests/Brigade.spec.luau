--!strict
-- Several regiments under one player (a campaign battle): who commands which, and the buttons' places.
local BrassLayout = require("../src/client/UI/BrassLayout")
local Brigade = require("../src/shared/Campaign/Brigade")
local BrigadeLayout = require("../src/client/UI/BrigadeLayout")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Brigade", function()
		t.it("orders go to the first until he picks another of his own", function()
			local c = Brigade.new()
			Brigade.give(c, "me", { 1, 3 })
			t.expect(Brigade.active(c, "me")).toBe(1)
			t.expect(Brigade.select(c, "me", 3)).toBe(true)
			t.expect(Brigade.active(c, "me")).toBe(3)
		end)
		t.it("nobody picks a regiment that isn't his, whatever he sends", function()
			local c = Brigade.new()
			Brigade.give(c, "me", { 1, 3 })
			Brigade.give(c, "you", { 5 })
			for _, bad in { 5, 2, 1.5, 0 / 0, "3", {}, true } :: { any } do
				t.expect(Brigade.select(c, "me", bad)).toBe(false)
			end
			t.expect(Brigade.select(c, "me", nil)).toBe(false)
			t.expect(Brigade.select(c, "stranger", 1)).toBe(false)
			t.expect(Brigade.active(c, "me")).toBe(1)
			t.expect(Brigade.active(c, "stranger") == nil).toBe(true)
		end)
		t.it("owns every one of them, active or not, until they are taken away", function()
			local c = Brigade.new()
			Brigade.give(c, "me", { 1, 3 })
			t.expect(Brigade.ownerOf(c, 1)).toBe("me")
			t.expect(Brigade.ownerOf(c, 3)).toBe("me")
			t.expect(Brigade.ownerOf(c, 5) == nil).toBe(true)
			Brigade.give(c, "me", {})
			t.expect(Brigade.ownerOf(c, 1) == nil).toBe(true)
			t.expect(#Brigade.ids(c, "me")).toBe(0)
		end)
		t.it("the attribute: only with several, there and back", function()
			t.expect(Brigade.write({}) == nil).toBe(true)
			t.expect(Brigade.write({ 1 }) == nil).toBe(true)
			t.expect(table.concat(Brigade.read(Brigade.write({ 1, 3 })), " ")).toBe("1 3")
			t.expect(#Brigade.read(nil)).toBe(0)
		end)
		t.it("the gamepad's button goes round them", function()
			t.expect(Brigade.after({ 1, 3 }, 1)).toBe(3)
			t.expect(Brigade.after({ 1, 3 }, 3)).toBe(1)
			t.expect(Brigade.after({}, 1) == nil).toBe(true)
		end)
	end)

	t.describe("BrigadeLayout", function()
		local function apart(a: any, b: any): boolean
			return a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
		end
		t.it("four buttons: big enough for a finger, clear of each other, the plate and the orders", function()
			for _, screen in
				{
					{ 844, 390, true },
					{ 667, 375, true },
					{ 1180, 820, true },
					{ 1920, 1080, false },
					{ 1280, 720, false },
				} :: { any }
			do
				local w, h, touch = screen[1], screen[2], screen[3]
				local k = BrigadeLayout.scale(h, touch)
				local rects = BrigadeLayout.rects(h, touch, 4)
				local hud = BrassLayout.new(w, h, touch, 8)
				for i, r in rects do
					t.expect(r.h >= 44 and r.w >= 44).toBe(true)
					t.expect(r.y >= (56 + 78) * k).toBe(true) -- under the campaign's plate
					t.expect(r.y + r.h <= h * 0.66).toBe(true) -- over the thumbstick
					for j = i + 1, #rects do
						t.expect(apart(r, rects[j])).toBe(true)
					end
					for _, p in hud.plates do
						t.expect(apart(r, p)).toBe(true)
					end
					t.expect(apart(r, hud.map) and apart(r, hud.men) and apart(r, hud.ribbons[1])).toBe(true)
				end
			end
		end)
		t.it("says its men, or why it can't be ordered", function()
			local s = (Strings :: any).Brigade
			t.expect((BrigadeLayout.status(28, "Steady", nil, s))).toBe("28 men")
			t.expect((BrigadeLayout.status(0, "Spent", 11.2, s))).toBe("Back in 12 s")
			t.expect((BrigadeLayout.status(9, "Broken", nil, s))).toBe("Running")
			t.expect(select(2, BrigadeLayout.status(28, "Steady", nil, s))).toBe(false)
			t.expect(select(2, BrigadeLayout.status(9, "Broken", nil, s))).toBe(true)
		end)
	end)
end
