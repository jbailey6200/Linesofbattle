--!strict
-- Config/Arms in the look (Looks/LookRules): the slots, what each unit type may carry, what is open and new.
local Arms = require("../src/shared/Config/Arms")
local Catalog = require("../src/shared/Config/Catalog")
local LookRules = require("../src/shared/Looks/LookRules")
local TestKit = require("./lib/TestKit")

local UNITS = { "Line", "Light", "Cavalry" }

return function(t: TestKit.Kit)
	t.describe("Arms", function()
		t.it("every slot has its issued weapon or may be empty, and more to find", function()
			for _, unit in UNITS do
				for _, slot in Arms.slots(unit) do
					local list = Arms.list(unit, slot)
					t.expect(#list >= 3).toBe(true)
					local first = Arms.default(unit)[slot]
					if Arms.MAY_BE_EMPTY[slot] then
						t.expect(first).toBe(nil)
					elseif slot == "finish" then
						t.expect(Arms.hasFinish(Arms.get(first) :: Arms.Item, 0, {})).toBe(true)
					else
						t.expect(Arms.issued(first, unit)).toBe(true)
					end
				end
			end
		end)
		t.it("line and light infantry share one list; horse has its own, but for the dragoon musket", function()
			for _, slot in { "musket", "blade" } do
				t.expect(Arms.list("Line", slot)).toEqual(Arms.list("Light", slot))
			end
			for _, a in Arms.ITEMS do
				local foot = table.find(a.units, "Line") ~= nil
				local horse = Arms.fits(a.id, a.slot, "Cavalry") or Arms.fits(a.id, "carbine", "Cavalry")
				if a.slot ~= "finish" then
					t.expect(foot and horse).toBe(a.id == "wpn_musket_light")
				end
			end
		end)
		t.it("cavalry has pistols, no musket, and only cavalry has them", function()
			t.expect(table.find(Arms.slots("Cavalry"), "pistol") ~= nil).toBe(true)
			t.expect(table.find(Arms.slots("Line"), "pistol") == nil).toBe(true)
			t.expect(table.find(Arms.slots("Cavalry"), "musket") == nil).toBe(true)
		end)
		t.it("a finish opens by stars or is bought, and an earned one is new until it has been looked at", function()
			local veteran, black = Arms.get("fin_veteran") :: Arms.Item, Arms.get("fin_black") :: Arms.Item
			t.expect(Arms.hasFinish(veteran, 13, {})).toBe(false)
			t.expect(Arms.hasFinish(veteran, 14, {})).toBe(true)
			t.expect(Arms.hasFinish(black, 20, {})).toBe(false)
			t.expect(Arms.hasFinish(black, 0, { fin_black = true })).toBe(true)
			t.expect(Arms.isNew(veteran, 13, {})).toBe(false)
			t.expect(Arms.isNew(veteran, 14, {})).toBe(true)
			t.expect(Arms.isNew(veteran, 14, { fin_veteran = true })).toBe(false)
		end)
		t.it("no weapon asks for stars or is sold by itself; a finish is one or the other", function()
			for _, a in Arms.ITEMS do
				local item = Catalog.get(a.id) :: any
				t.expect(item.kind).toBe("arms")
				t.expect(item.shop).toBe(a.price ~= nil)
				if Arms.isWeapon(a.id) then
					t.expect(a.price == nil and a.stars == nil and not item.free).toBe(true)
				else
					t.expect(item.free).toBe(a.price == nil and a.stars == nil)
				end
			end
		end)
	end)

	t.describe("Arms in a look: the server's check", function()
		local function try(
			unit: string,
			arms: any,
			owned: any,
			stars: number?,
			stock: any?,
			tiers: any?
		): (any, string?)
			local look: any = LookRules.default(unit)
			look.arms, look.tiers = arms, tiers
			return LookRules.validate(look, unit, owned, true, stars, stock)
		end
		local EVERY = { armoury = {}, looks = {}, all = true }
		t.it("a look saved before there were arms gets the first of each slot", function()
			for _, unit in UNITS do
				local look = try(unit, nil, {})
				for _, slot in Arms.slots(unit) do
					t.expect(look.arms[slot]).toBe(Arms.default(unit)[slot])
				end
			end
		end)
		t.it("refuses a weapon he has no copy of, in that tier, and takes it once he has", function()
			local stock = { armoury = { wpn_musket_long = { 0, 0, 1, 0 } }, looks = {} }
			local long = { musket = "wpn_musket_long" }
			t.expect(select(2, try("Line", long, {}))).toBe("noCopy")
			t.expect(select(2, try("Line", long, {}, 20, stock))).toBe("noCopy") -- (Standard: he has a Fine one)
			local look = try("Line", long, {}, 0, stock, { musket = 3 })
			t.expect(look.arms.musket).toBe("wpn_musket_long")
			t.expect(look.tiers.musket).toBe(3)
			t.expect(select(2, try("Line", { finish = "fin_black" }, {}))).toBe("notOwned")
			t.expect(select(2, try("Line", { finish = "fin_veteran" }, {}, 13))).toBe("notOwned")
			t.expect(try("Line", { finish = "fin_veteran" }, {}, 14).arms.finish).toBe("fin_veteran")
		end)
		t.it("an unseasoned regiment may carry the best there is, and line infantry a rifle", function()
			t.expect(try("Line", { musket = "wpn_rifle" }, {}, 0, EVERY, { musket = 4 }).tiers.musket).toBe(4)
		end)
		t.it(
			"refuses another unit's weapon, the wrong slot, a tier there isn't, and rubbish; drops unknown slots",
			function()
				t.expect(select(2, try("Line", { musket = "wpn_short_paget" }, {}, 0, EVERY))).toBe("arms")
				t.expect(select(2, try("Line", { musket = "side_bayonet" }, {}, 0, EVERY))).toBe("arms")
				t.expect(select(2, try("Line", { musket = "hat_shako" }, {}, 0, EVERY))).toBe("arms")
				t.expect(select(2, try("Line", { finish = 7 }, {}, 0, EVERY))).toBe("arms")
				t.expect(select(2, try("Line", "all of them", {}, 0, EVERY))).toBe("arms")
				t.expect(select(2, try("Line", { musket = "wpn_rifle" }, {}, 0, EVERY, { musket = 5 }))).toBe("arms")
				t.expect(try("Line", { pistol = "pist_sea", cannon = "x" }, {}, 0, EVERY).arms.pistol).toBe(nil)
				t.expect(try("Cavalry", { carbine = "wpn_musket_light" }, {}, 0, EVERY).arms.carbine)
					.toBe("wpn_musket_light")
				t.expect(try("Cavalry", {}, {}, 0, EVERY).arms.carbine).toBe(nil)
			end
		)
		t.it("a saved weapon that no longer exists costs the weapon, not the uniform", function()
			local look: any = LookRules.default("Line")
			look.dyes.coat = 5
			look.arms.musket = "wpn_gone"
			local mended = LookRules.repair(look, "Line")
			t.expect(mended.dyes.coat).toBe(5)
			t.expect(mended.arms.musket).toBe("wpn_musket_line")
		end)
	end)
end
