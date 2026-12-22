--!strict
-- Phone layout v3 (Dec 22, docs/ui/phone-small/SPEC.md).
local PhoneSmall = require("../src/client/UI/PhoneSmall")
local TestKit = require("./lib/TestKit")

local SIZES = { { 667, 375 }, { 844, 390 }, { 932, 430 }, { 1024, 768 } }

-- What else is on the screen: Roblox's buttons top left, the thumbstick (its ring plus the room a
-- thumb drags it), the score strip at 74% hanging from the top edge.
local function others(w: number, h: number)
	local stickR = if math.min(w, h) <= 500 then 60 else 80
	return {
		robloxTop = { x = 0, y = 0, w = 180, h = 48 },
		stick = { x = 40 + stickR, y = h - 30 - stickR, r = stickR + 30 },
		top = { x = (w - 304 * 0.74) / 2, y = 0, w = 304 * 0.74, h = 34 * 0.74 },
	}
end

local function circleRect(cx: number, cy: number, r: number, rect: any): boolean
	local nx = math.clamp(cx, rect.x, rect.x + rect.w)
	local ny = math.clamp(cy, rect.y, rect.y + rect.h)
	return (cx - nx) ^ 2 + (cy - ny) ^ 2 < r * r
end

return function(t: TestKit.Kit)
	t.describe("Phone layout v3", function()
		t.it("puts Fire, Jump, Position and Orders where the spec says at 844 x 390", function()
			local l = PhoneSmall.layout(844, 390)
			t.expect(l.fire.x).toBe(782)
			t.expect(l.fire.y).toBe(322)
			t.expect(l.fire.r).toBe(36)
			t.expect(l.jump.x).toBe(786)
			t.expect(l.jump.y).toBe(246)
			t.expect(l.position.x).toBe(722)
			t.expect(l.orders.x).toBe(708)
			t.expect(l.orders.y).toBe(328)
			local row = PhoneSmall.row(l, 4)
			t.expect(row[4].x).toBe(636)
			t.expect(row[1].x).toBe(462)
		end)

		for _, size in SIZES do
			local w, h = size[1], size[2]
			t.it(`keeps every hit area 44 px or more, apart and clear of the rest at {w} x {h}`, function()
				local l = PhoneSmall.layout(w, h)
				local o = others(w, h)
				for _, n in { 3, 4 } do
					local hits = PhoneSmall.hits(l, n)
					local list = {}
					for name, c in hits do
						table.insert(list, { name = name, c = c })
						t.expect(2 * c.r >= 44).toBe(true)
						t.expect(c.x - c.r >= 0 and c.x + c.r <= w and c.y - c.r >= 0 and c.y + c.r <= h).toBe(true)
						local dx, dy = c.x - o.stick.x, c.y - o.stick.y
						t.expect(math.sqrt(dx * dx + dy * dy) >= c.r + o.stick.r).toBe(true)
						t.expect(circleRect(c.x, c.y, c.r, o.robloxTop)).toBe(false)
						t.expect(circleRect(c.x, c.y, c.r, o.top)).toBe(false)
					end
					for i = 1, #list do
						for j = i + 1, #list do
							local a, b = list[i].c, list[j].c
							local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
							t.expect(d >= a.r + b.r).toBe(true)
						end
					end
				end
			end)
		end

		t.it("tightens the row to 50 px apart on a short phone", function()
			local row = PhoneSmall.row(PhoneSmall.layout(667, 375), 4)
			t.expect(row[2].x - row[1].x).toBe(50)
		end)

		t.it("opens the orders row, cycles the formation, and shows Cancel / Closer / Wider when placing", function()
			local v: any = {
				mode = "Orders",
				formation = "Line",
				following = false,
				marching = false,
				holdFire = false,
				chargeReady = true,
				inRange = true,
				fallBack = false,
			}
			t.expect(PhoneSmall.items(v, false)).toBe(nil)
			local items = PhoneSmall.items(v, true) :: any
			t.expect(#items).toBe(4)
			t.expect(items[2].id).toBe("Formation:Column")
			t.expect(items[2].label).toBe("Line")
			v.mode = "Position"
			local placing = PhoneSmall.items(v, false) :: any
			t.expect(placing[1].id).toBe("Cancel")
			v.mode = "Locked"
			v.fallBack = true
			local locked = PhoneSmall.items(v, true) :: any
			t.expect(locked[1].id).toBe("FallBack")
			t.expect(locked[4].dim).toBe(true)
		end)
	end)
end
