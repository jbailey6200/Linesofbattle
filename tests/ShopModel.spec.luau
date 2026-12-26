--!strict
-- What the shop's cards and buttons say and do (UI/Lobby/ShopModel).
local Economy = require("../src/shared/Config/Economy")
local Shop = require("../src/shared/Lobby/Shop")
local ShopModel = require("../src/client/UI/Lobby/ShopModel")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

local function who(over: { [string]: any }?): any
	local w: any = { gold = 2000, tester = false, readOnly = false, goldTab = false }
	for k, v in over or {} do
		w[k] = v
	end
	return w
end

return function(t: TestKit.Kit)
	t.describe("Shop words", function()
		t.it("buys on the second tap", function()
			local first = ShopModel.button(1500, nil, false, who(), Strings)
			t.expect(first.text).toBe("1,500 gold")
			t.expect(first.act).toBe("arm")
			local second = ShopModel.button(1500, nil, true, who(), Strings)
			t.expect(second.act).toBe("buy")
			t.expect(second.red).toBe(true)
			t.expect(ShopModel.button(1500, "owned", false, who(), Strings).act).toBe("none")
		end)

		t.it("leads to the Gold tab when the gold is short, only if there is one", function()
			t.expect(ShopModel.button(4000, "gold", true, who(), Strings).act).toBe("short")
			t.expect(ShopModel.short(4000, who(), Strings)).toBe("You need 2,000 more gold.")
			local rich = who({ goldTab = true })
			t.expect(ShopModel.button(4000, "gold", false, rich, Strings).act).toBe("short")
			t.expect(ShopModel.button(4000, "gold", true, rich, Strings).act).toBe("gold")
		end)

		t.it("shows a tester everything as free, and never Robux to him or before the save loads", function()
			local tester = who({ tester = true })
			t.expect(ShopModel.button(4000, "gold", false, tester, Strings).text).toBe("Free")
			t.expect(ShopModel.robux(12, 99, tester, Strings)).toBe(nil)
			t.expect(ShopModel.robux(12, 99, who({ readOnly = true }), Strings)).toBe(nil)
			t.expect(ShopModel.robux(0, 99, who(), Strings)).toBe(nil)
			local packs = { { productId = 7 } }
			t.expect(ShopModel.goldTab(packs, false, false)).toBe(true)
			t.expect(ShopModel.goldTab(packs, true, false)).toBe(false)
			t.expect(ShopModel.goldTab(packs, false, true)).toBe(false)
			t.expect(ShopModel.goldTab(Economy.GOLD_PACKS, false, false)).toBe(false) -- no products yet
			t.expect(#ShopModel.tabs(false, true)).toBe(8)
			t.expect(#ShopModel.tabs(true, true)).toBe(9)
		end)

		t.it("shows a failed price lookup as a button that tries again", function()
			t.expect((ShopModel.robux(12, "failed", who(), Strings) :: any).act).toBe("retry")
			t.expect((ShopModel.robux(12, "loading", who(), Strings) :: any).act).toBe("none")
			t.expect((ShopModel.robux(12, 1299, who(), Strings) :: any).text).toBe("R$ 1,299")
		end)

		t.it("counts what is owned of a set", function()
			local b = Economy.BUNDLES[6]
			local pieces, words = ShopModel.set(b, function(id: string)
				return id == b.items[1] or id == b.items[2]
			end, function(id: string)
				return id
			end, Strings)
			t.expect(#pieces).toBe(6)
			t.expect(pieces[1].owned and not pieces[3].owned).toBe(true)
			t.expect(words).toBe("You own 2 of 6")
			t.expect((Shop.bundlePrice({ gold = 0, owned = {} }, b.id))).toBe(b.price)
		end)

		t.it("counts free battles and the wait after a closed prompt", function()
			t.expect(ShopModel.trial({ unit_light = 3 }, "unit_light", false, Strings)).toBe("3 free battles")
			t.expect(ShopModel.trial({ unit_light = 1 }, "unit_light", false, Strings)).toBe("1 free battle")
			t.expect(ShopModel.trial({ unit_light = 3 }, "unit_light", true, Strings)).toBe(nil)
			t.expect(ShopModel.trial(nil, "unit_light", false, Strings)).toBe(nil)
			t.expect(ShopModel.cooldown(100, 118, 60)).toBe(42)
			t.expect(ShopModel.cooldown(nil, 118, 60)).toBe(0)
		end)

		t.it("a tab with three things or fewer fills its width and height, none over another", function()
			local l = ShopModel.LAYOUT
			for n = 1, 8 do
				local c = ShopModel.cell(n)
				local across = if n > 3 then 4 else math.max(n, 2)
				t.expect(c.w * across + 11 * (across - 1) <= l.body.w).toBe(true)
				t.expect(c.h <= l.body.h and c.button + l.button.h <= c.h).toBe(true)
				t.expect(c.name >= 8 + c.picture and c.small >= c.name + 20 and c.button >= c.small + 20).toBe(true)
			end
			t.expect(ShopModel.cell(2).picture > ShopModel.cell(8).picture).toBe(true)
		end)

		t.it("keeps its buttons and tabs a thumb's size on the smallest phone", function()
			local k = (375 - 8) / 420 -- LobbyPanels on a 667 x 375 screen
			local l = ShopModel.LAYOUT
			t.expect(l.tabs.h * k >= 44).toBe(true)
			t.expect(l.button.h * k >= 44).toBe(true)
			t.expect(l.button.y + l.button.h <= l.card.h).toBe(true)
			t.expect(l.body.y >= l.tabs.y + l.tabs.h and l.status.y >= l.body.y + l.body.h).toBe(true)
		end)
	end)
end
