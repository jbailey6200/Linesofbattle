--!strict
-- What the Arms tab says of a weapon (Lobby/ArmsModel).
local ArmsModel = require("../src/shared/Lobby/ArmsModel")
local LookRules = require("../src/shared/Looks/LookRules")
local TestKit = require("./lib/TestKit")

local function state(unit: string, over: { [string]: any }?): any
	local look = LookRules.default(unit)
	local s: any = {
		unit = unit,
		worn = look.arms,
		tiers = {},
		saved = table.clone(look.arms),
		savedTiers = {},
		stock = { armoury = {}, looks = { [unit] = look } },
	}
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

local function bar(card: any, name: string): any
	for _, b in card.bars do
		if b.name == name then
			return b
		end
	end
	return nil
end

return function(t: TestKit.Kit)
	t.describe("Arms tab", function()
		t.it("his own weapons come first, and a carbine may be none", function()
			local stock = { armoury = { wpn_rifle_long = { 1, 0, 0, 0 } }, looks = {} }
			local list = ArmsModel.list("Line", "musket", stock)
			t.expect(#list).toBe(14)
			t.expect({ list[1], list[2] }).toEqual({ "wpn_musket_line", "wpn_rifle_long" })
			t.expect(ArmsModel.list("Cavalry", "carbine", stock)[1]).toBe(ArmsModel.NONE)
		end)

		t.it("a tile says what he has, in words", function()
			local s = state("Line")
			t.expect(ArmsModel.tile(s, "musket", "wpn_musket_line").words).toBe("In use: Standard")
			t.expect(ArmsModel.tile(s, "musket", "wpn_rifle_long").words).toBe("From packs")
			s.stock.armoury.wpn_rifle_long = { 2, 0, 1, 0 }
			t.expect(ArmsModel.tile(s, "musket", "wpn_rifle_long").words).toBe("Yours: Fine, 3 in all")
			s.worn = { musket = "wpn_rifle_long" }
			s.tiers = { musket = 1 }
			t.expect(ArmsModel.tile(s, "musket", "wpn_rifle_long").words).toBe("Trying: Cracked")
			local horse = state("Cavalry")
			t.expect(ArmsModel.tile(horse, "carbine", ArmsModel.NONE).words).toBe("In use")
		end)

		t.it("the only copy with another regiment is said to be there", function()
			local light = LookRules.default("Light")
			light.arms.musket, light.tiers.musket = "wpn_rifle_long", 2
			local s = state("Line", { worn = { musket = "wpn_rifle_long" }, tiers = { musket = 2 } })
			s.stock = { armoury = { wpn_rifle_long = { 0, 1, 0, 0 } }, looks = { Light = light } }
			t.expect((ArmsModel.card(s, "musket") :: any).user).toBe("Light infantry")
			t.expect(ArmsModel.best(s.stock, "Line", "wpn_rifle_long")).toBe(nil)
			s.worn = {}
			t.expect(ArmsModel.tile(s, "musket", "wpn_rifle_long").words).toBe("In use elsewhere")
		end)

		t.it("the bars show the trade against what is carried now", function()
			local s = state("Line")
			t.expect(bar(ArmsModel.card(s, "musket"), "Accuracy").delta).toBe(nil) -- it is what he carries
			s.worn = { musket = "wpn_rifle_long" }
			local card = ArmsModel.card(s, "musket") :: any
			t.expect(bar(card, "Accuracy").delta).toBe(38)
			t.expect(bar(card, "Power").delta).toBe(-72)
			t.expect(card.note).toBe("Takes no bayonet")
			t.expect(card.load).toBe("Patched rifle, loads in 50.0 s")
			s.reload = 0.95
			t.expect((ArmsModel.card(s, "musket") :: any).load).toBe("Patched rifle, loads in 47.5 s")
		end)

		t.it("offers Combine for two of a kind, and Sell for a spare only", function()
			local look = LookRules.default("Line")
			look.arms.musket, look.tiers.musket = "wpn_rifle_long", 3
			local s =
				state("Line", { worn = look.arms, tiers = look.tiers, saved = look.arms, savedTiers = look.tiers })
			s.stock = { armoury = { wpn_rifle_long = { 0, 0, 1, 0 } }, looks = { Line = look } }
			local one = ArmsModel.card(s, "musket") :: any
			t.expect(one.combine == nil and one.sell == nil).toBe(true)
			s.stock.armoury.wpn_rifle_long[3] = 2
			local two = ArmsModel.card(s, "musket") :: any
			t.expect(two.combine.text).toBe("Combine 2 to Masterwork")
			t.expect(two.sell.text).toBe("Sell for 240")
			t.expect(two.tiers[3].count).toBe("x2")
			t.expect(two.tiers[4].count).toBe("None")
		end)
	end)
end
