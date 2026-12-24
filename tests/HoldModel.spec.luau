--!strict
-- Take and Hold on the client (docs/take-and-hold.md): what the badges, the words and the respawn
-- panel say, and where they stand.
local BrassLayout = require("../src/client/UI/BrassLayout")
local HoldModel = require("../src/client/UI/HoldModel")
local Millfield = require("../src/shared/Maps/Millfield")
local Rivercross = require("../src/shared/Maps/Rivercross")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

local W = (Strings :: any).Hold

local function overlap(a: any, b: any): boolean
	return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01
end

local function node(raw: string): HoldModel.Node
	return HoldModel.parse(raw) :: HoldModel.Node
end

return function(t: TestKit.Kit)
	HoldModel.use(Millfield)
	t.describe("Take and Hold on the client", function()
		t.it("reads a node, and turns down what isn't one", function()
			local n = node("1,2,0.50,-0.100,0,1")
			t.expect(n.holder).toBe(1)
			t.expect(n.banner).toBe(2)
			t.expect(n.up).toBe(0.5)
			t.expect(n.contested).toBe(false)
			t.expect(n.open).toBe(true)
			for _, bad in { false, "", "1,2", "1,2,x,0,0,0" } :: { any } do
				t.expect(HoldModel.parse(bad) == nil).toBe(true)
			end
			t.expect(HoldModel.parse(nil) == nil).toBe(true)
		end)

		t.it("glides between updates and stops at the ends", function()
			local n = node("0,1,0.50,0.100,0,0")
			t.expect(math.abs(HoldModel.upAt(n, 0.5) - 0.55) < 1e-9).toBe(true)
			t.expect(HoldModel.upAt(n, 60)).toBe(1)
			t.expect(HoldModel.upAt(node("2,2,0.50,-0.100,0,0"), 60)).toBe(0)
		end)

		t.it("says what the leader gains, on the leader's plate", function()
			local a = HoldModel.under(4, 2, 5, 240, false, W)
			t.expect(a[1]).toBe("+2 every 5 s")
			t.expect(a[2]).toBe("first to 240")
			local b = HoldModel.under(1, 2, 5, 240, true, W)
			t.expect(b[1]).toBe("to 240")
			t.expect(b[2]).toBe("+1")
			t.expect(HoldModel.under(3, 3, 5, 240, false, W)[1]).toBe("even")
		end)

		t.it("says what happens where my regiment stands", function()
			t.expect(HoldModel.status(node("0,1,0.60,0.100,0,0"), 1, W)).toBe("Raising your banner  4 s")
			t.expect(HoldModel.status(node("2,2,0.60,-0.100,0,0"), 1, W)).toBe("Lowering their banner  6 s")
			t.expect(HoldModel.status(node("2,2,0.60,0.000,1,0"), 1, W)).toBe(W.Contested)
			t.expect(HoldModel.status(node("1,1,1.00,0.000,0,1"), 1, W)).toBe(W.Held)
			t.expect(HoldModel.status(node("0,0,0.00,0.000,0,0"), 1, W) == nil).toBe(true)
			t.expect(HoldModel.nodeAt(Millfield.NODES, -300, 20, 60)).toBe(2)
			t.expect(HoldModel.nodeAt(Millfield.NODES, 200, 200, 60) == nil).toBe(true)
		end)

		t.it("offers the camp always, and only our nodes with no enemy near", function()
			local list = HoldModel.choices({ "Town square" }, {
				[1] = node("1,1,1.00,0.000,0,1"),
				[2] = node("2,2,1.00,0.000,0,1"),
				[3] = node("1,1,1.00,0.000,0,0"),
			}, 1, W)
			t.expect(#list).toBe(6)
			local open: { [number]: boolean } = {}
			for _, c in list do
				open[c.id] = c.open
			end
			t.expect(open[0]).toBe(true)
			t.expect(open[1]).toBe(true)
			t.expect(open[2]).toBe(false)
			t.expect(open[3]).toBe(false)
			t.expect(open[4]).toBe(false)
			t.expect(list[4].name).toBe("Town square")
			t.expect(list[3].note).toBe(W.EnemyNear)
		end)

		t.it("has a badge and an icon for every node of the map", function()
			for _, map in { Rivercross, Millfield } :: { any } do
				HoldModel.use(map)
				t.expect(#HoldModel.ROW).toBe(#map.NODES)
				for _, n in map.NODES do
					t.expect(table.find(HoldModel.ROW, n.id) ~= nil).toBe(true)
					t.expect(HoldModel.ICON[n.id] ~= nil).toBe(true)
				end
			end
		end)

		t.it("fits every screen: nothing over the ribbons, the map or my count", function()
			local screens: { any } = {
				{ 667, 375, true },
				{ 844, 390, true },
				{ 932, 430, true },
				{ 1024, 768, true },
				{ 1280, 720, false },
				{ 1920, 1080, false },
				{ 2560, 1440, false },
			}
			for _, map in { Rivercross, Millfield } :: { any } do
				HoldModel.use(map)
				for _, s in screens do
					local l = BrassLayout.new(s[1], s[2], s[3], 7)
					local at = HoldModel.layout(l, s[1], s[2])
					local fixed = { l.clock, l.counts[1], l.counts[2], l.men, l.map }
					for _, b in at.badges do
						t.expect(b.w >= 22).toBe(true)
						for _, f in fixed do
							t.expect(overlap(b, f)).toBe(false)
						end
						t.expect(overlap(b, at.status)).toBe(false)
					end
					t.expect(at.panel.x >= 0 and at.panel.y > at.status.y + at.status.h).toBe(true)
					t.expect(at.panel.y + at.panel.h <= s[2]).toBe(true)
					if s[3] then
						-- Roblox's thumbstick and jump button: the panel keeps clear of them, as the plates do.
						local tablet = math.min(s[1], s[2]) >= 600
						local stick = { x = 0, y = s[2] - 160, w = if tablet then 200 else 150, h = 160 }
						local jump = { x = s[1] - (if tablet then 184 else 106), y = s[2] - 160, w = 184, h = 160 }
						t.expect(overlap(at.panel, stick)).toBe(false)
						t.expect(overlap(at.panel, jump)).toBe(false)
					end
					for k, c in at.cards do
						t.expect(c.w >= 44 and c.h >= 44).toBe(true)
						t.expect(c.x >= at.panel.x and c.x + c.w <= at.panel.x + at.panel.w).toBe(true)
						t.expect(overlap(c, at.sub)).toBe(false)
						if k > 1 then
							t.expect(overlap(c, at.cards[k - 1])).toBe(false)
						end
					end
				end
			end
		end)
	end)
end
