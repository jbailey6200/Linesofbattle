--!strict
-- Config/Arms in the look (Looks/LookRules): the slots, what each unit type may carry, what is open and new,
-- and that they stay looks: nothing in the battle reads them.
local fs = require("@lune/fs")

local Arms = require("../src/shared/Config/Arms")
local Catalog = require("../src/shared/Config/Catalog")
local LookRules = require("../src/shared/Looks/LookRules")
local TestKit = require("./lib/TestKit")

local UNITS = { "Line", "Light", "Cavalry" }

return function(t: TestKit.Kit)
	t.describe("Arms", function()
		t.it("every slot of every unit type starts with one open item, and has more to open", function()
			for _, unit in UNITS do
				for _, slot in Arms.slots(unit) do
					local list = Arms.list(unit, slot)
					t.expect(#list >= 2 and #list <= 8).toBe(true) -- (the window shows eight at once)
					t.expect(Arms.has(list[1], 0, {})).toBe(true)
					t.expect(Arms.default(unit)[slot]).toBe(list[1].id)
					for i = 2, #list do
						t.expect((list[i].stars ~= nil) ~= (list[i].price ~= nil)).toBe(true) -- earned or sold, never both
					end
				end
			end
		end)
		t.it("cavalry has pistols, no musket, and only cavalry has them", function()
			t.expect(table.find(Arms.slots("Cavalry"), "pistol") ~= nil).toBe(true)
			t.expect(table.find(Arms.slots("Line"), "pistol") == nil).toBe(true)
			t.expect(table.find(Arms.slots("Cavalry"), "musket") == nil).toBe(true)
		end)
		t.it("opens by stars, or bought, and an earned one is new until it has been looked at", function()
			local short = Arms.get("wpn_musket_short") :: Arms.Item
			t.expect(Arms.has(short, 3, {})).toBe(false)
			t.expect(Arms.has(short, 4, {})).toBe(true)
			t.expect(Arms.has(short, 0, { wpn_musket_short = true })).toBe(true) -- (testing: everything owned)
			local long = Arms.get("wpn_musket_long") :: Arms.Item
			t.expect(Arms.has(long, 20, {})).toBe(false)
			t.expect(Arms.has(long, 0, { wpn_musket_long = true })).toBe(true)
			t.expect(Arms.isNew(short, 3, {})).toBe(false)
			t.expect(Arms.isNew(short, 4, {})).toBe(true)
			t.expect(Arms.isNew(short, 4, { wpn_musket_short = true })).toBe(false)
			t.expect(Arms.isNew(Arms.get("wpn_musket_line") :: Arms.Item, 4, {})).toBe(false)
		end)
		t.it("each is a catalog item: sold for gold, or not for sale at all", function()
			for _, a in Arms.ITEMS do
				local item = Catalog.get(a.id) :: any
				t.expect(item.kind).toBe("arms")
				t.expect(item.shop).toBe(a.price ~= nil)
				t.expect(item.free).toBe(a.price == nil and a.stars == nil)
			end
		end)
		t.it("only looks: no battle code, number or server rule names one", function()
			for _, folder in { "src/shared/Sim", "src/server-storage" } do
				for _, name in fs.readDir(folder) do
					if fs.isFile(`{folder}/{name}`) then
						local text = fs.readFile(`{folder}/{name}`)
						t.expect(string.find(text, "require%([^)]*Arms")).toBe(nil)
						t.expect(string.find(text, "look.arms", 1, true)).toBe(nil)
					end
				end
			end
		end)
	end)

	t.describe("Arms in a look: the server's check", function()
		local function try(unit: string, arms: any, owned: any, stars: number?): (any, string?)
			local look: any = LookRules.default(unit)
			look.arms = arms
			return LookRules.validate(look, unit, owned, true, stars)
		end
		t.it("a look saved before there were arms gets the first of each slot", function()
			for _, unit in UNITS do
				local look = try(unit, nil, {})
				for _, slot in Arms.slots(unit) do
					t.expect(look.arms[slot]).toBe(Arms.default(unit)[slot])
				end
			end
		end)
		t.it("refuses what isn't owned or earned, and takes it once it is", function()
			t.expect(select(2, try("Line", { musket = "wpn_musket_long" }, {}))).toBe("notOwned")
			t.expect(try("Line", { musket = "wpn_musket_long" }, { wpn_musket_long = true }).arms.musket)
				.toBe("wpn_musket_long")
			t.expect(select(2, try("Cavalry", { blade = "lance_french" }, {}))).toBe("notOwned")
			t.expect(select(2, try("Cavalry", { blade = "lance_french" }, {}, 8))).toBe("notOwned")
			t.expect(try("Cavalry", { blade = "lance_french" }, {}, 9).arms.blade).toBe("lance_french")
			t.expect(try("Cavalry", { blade = "lance_french" }, { lance_french = true }).arms.blade)
				.toBe("lance_french")
		end)
		t.it("refuses another unit's weapon, the wrong slot, and rubbish; drops unknown slots", function()
			local all = {}
			for _, a in Arms.ITEMS do
				all[a.id] = true
			end
			t.expect(select(2, try("Line", { musket = "wpn_rifle" }, all))).toBe("arms")
			t.expect(select(2, try("Line", { musket = "side_bayonet" }, all))).toBe("arms")
			t.expect(select(2, try("Line", { musket = "hat_shako" }, all))).toBe("arms")
			t.expect(select(2, try("Line", { finish = 7 }, all))).toBe("arms")
			t.expect(select(2, try("Line", "all of them", all))).toBe("arms")
			t.expect(try("Line", { pistol = "pist_sea", cannon = "x" }, all).arms.pistol).toBe(nil)
		end)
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
