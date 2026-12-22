--!strict
-- The phone dial (Dec 22 design, docs/ui/phone-dial/SPEC.md).
local Dial = require("../src/client/UI/Dial")
local TestKit = require("./lib/TestKit")

-- What else is on a phone screen (safe-area px): Roblox's buttons top left, the thumbstick
-- bottom left (its ring at rest and the room a thumb drags it), the top strip of tickets and clock.
local function others(w: number, h: number)
	local stickR = if math.min(w, h) <= 500 then 60 else 80
	return {
		robloxTop = { x = 0, y = 0, w = 180, h = 48 },
		stick = { x = 40 + stickR, y = h - 30 - stickR, r = stickR + 30 },
		top = { x = (w - 304) / 2, y = 0, w = 304, h = 34 },
	}
end

local function circleRect(cx: number, cy: number, r: number, rect: any): boolean
	local nx = math.clamp(cx, rect.x, rect.x + rect.w)
	local ny = math.clamp(cy, rect.y, rect.y + rect.h)
	return (cx - nx) ^ 2 + (cy - ny) ^ 2 < r * r
end

local SIZES = { { 667, 375 }, { 844, 390 }, { 932, 430 }, { 1024, 768 } }

return function(t: TestKit.Kit)
	t.describe("Phone dial", function()
		t.it("sits at 96 / 64 px from the corner, radius 152, at 844 x 390", function()
			local l = Dial.layout(844, 390)
			t.expect(l.cx).toBeNear(748)
			t.expect(l.cy).toBeNear(326)
			t.expect(l.ro).toBeNear(152)
			t.expect(l.ri).toBeNear(52)
			t.expect(Dial.layout(667, 375).s).toBeNear(0.92)
			t.expect(Dial.layout(1024, 768).s).toBeNear(1.25)
		end)

		for _, size in SIZES do
			local w, h = size[1], size[2]
			t.it(`fits {w} x {h}: clear of the thumbstick, Roblox's buttons and the top strip`, function()
				local l = Dial.layout(w, h)
				local o = others(w, h)
				local d = math.sqrt((l.cx - o.stick.x) ^ 2 + (l.cy - o.stick.y) ^ 2)
				t.expect(d > l.ro + o.stick.r).toBe(true)
				t.expect(circleRect(l.cx, l.cy, l.ro, o.robloxTop)).toBe(false)
				t.expect(circleRect(l.cx, l.cy, l.ro, o.top)).toBe(false)
				-- Every segment's icon and label on the screen, and touch areas 44 px or more.
				for n = 3, 5 do
					for i = 1, n do
						local x, y = Dial.segmentCentre(l, i, n)
						t.expect(x > 20 and x < w - 20 and y > 20 and y < h - 20).toBe(true)
					end
					t.expect(Dial.segmentMinSide(l, n) >= 44).toBe(true)
				end
				local tab = Dial.menTab(l)
				t.expect(tab.x >= 0 and tab.y + tab.h <= h + 0.01).toBe(true)
				t.expect(circleRect(o.stick.x, o.stick.y, o.stick.r, tab)).toBe(false)
				local hint = Dial.hintLine(l)
				t.expect(hint.x >= 0 and hint.x + hint.w <= w).toBe(true)
			end)
		end

		for _, size in SIZES do
			local w, h = size[1], size[2]
			t.it(`keeps a Jump button and the weapon bar's room at {w} x {h}`, function()
				local l = Dial.layout(w, h)
				local o = others(w, h)
				local x, y, r = Dial.jump(l)
				t.expect(2 * r >= 44).toBe(true) -- a thumb-sized button
				t.expect(x + r <= w and y - r >= 0).toBe(true)
				t.expect(y + r < l.cy - l.ro).toBe(true) -- above the disc, not on it
				t.expect(circleRect(x, y, r, o.top)).toBe(false)
				local bar = Dial.weaponBar(l)
				t.expect(bar.x >= 0 and bar.y + bar.h <= h).toBe(true)
				t.expect(bar.x + bar.w <= Dial.menTab(l).x).toBe(true)
				t.expect(circleRect(o.stick.x, o.stick.y, o.stick.r, bar)).toBe(false) -- clear of the thumb
			end)
		end

		t.it("hits by angle and distance: heart, each segment, the disc between, and off the dial", function()
			local l = Dial.layout(844, 390)
			t.expect(Dial.hit(l, l.cx, l.cy, 5)).toBe("heart")
			for i = 1, 5 do
				local x, y = Dial.segmentCentre(l, i, 5)
				t.expect(Dial.hit(l, x, y, 5)).toBe(i)
			end
			-- Below the centre (270 degrees: outside the ring's arc) but on the disc.
			t.expect(Dial.hit(l, l.cx, l.cy + 80, 5)).toBe("disc")
			t.expect(Dial.hit(l, l.cx - 200, l.cy - 200, 5)).toBe(nil)
			-- Segment edges: just inside the rim at the arc's two ends.
			local function at(deg: number, r: number): (number, number)
				return l.cx + r * math.cos(math.rad(deg)), l.cy - r * math.sin(math.rad(deg))
			end
			local x1, y1 = at(202, 140)
			local x5, y5 = at(69, 140)
			t.expect(Dial.hit(l, x1, y1, 5)).toBe(1)
			t.expect(Dial.hit(l, x5, y5, 5)).toBe(5)
		end)

		t.it("shows the orders, Position's Cancel / Closer / Wider, the formation choice and the lock", function()
			local v: Dial.View = {
				mode = "Orders",
				formation = "Line",
				following = false,
				marching = false,
				holdFire = false,
				chargeReady = false,
				inRange = true,
				fallBack = false,
			}
			local ids = {}
			for _, it in Dial.items(v) do
				table.insert(ids, it.id)
			end
			t.expect(table.concat(ids, ",")).toBe("Position,Follow,Formation,HoldFire,Charge")
			t.expect(Dial.items(v)[5].dim).toBe(true) -- nothing in reach
			v.marching = true
			t.expect(Dial.items(v)[2].id).toBe("Halt")
			v.mode = "Position"
			t.expect(#Dial.items(v)).toBe(3)
			t.expect((Dial.heart(v, 1, 0))).toBe("Place")
			v.mode = "Formation"
			t.expect(Dial.items(v)[1].on).toBe(true)
			v.mode = "Locked"
			for _, it in Dial.items(v) do
				t.expect(it.dim).toBe(true)
			end
			local _, word = Dial.heart(v, 1, 0)
			t.expect(word).toBe("Engaged")
			v.fallBack = true
			t.expect(Dial.items(v)[1].id).toBe("FallBack")
			v.mode = "Orders"
			local action, loadWord, dim = Dial.heart(v, 0.4, 8.2)
			t.expect(action).toBe("None")
			t.expect(loadWord).toBe("9 s")
			t.expect(dim).toBe(true)
		end)
	end)
end
