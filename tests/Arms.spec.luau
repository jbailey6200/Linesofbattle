--!strict
-- Config/Arms: the slots, what each unit type can carry, what is open and what is new.
local Arms = require("../src/shared/Config/Arms")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Arms", function()
		t.it("every slot of every unit type starts with one open item, and has more to open", function()
			for _, unit in { "Line", "Light", "Cavalry" } do
				for _, slot in Arms.slots(unit) do
					local list = Arms.list(unit, slot)
					t.expect(#list >= 2).toBe(true)
					t.expect(list[1].stars == nil).toBe(true)
					for i = 2, #list do
						t.expect(list[i].stars ~= nil and list[i].price ~= nil).toBe(true)
					end
				end
			end
		end)
		t.it("every other musket and blade gives something up", function()
			for _, item in Arms.ITEMS do
				if item.slot ~= "extra" and item.stars then
					local good, bad = 0, 0
					for _, c in item.changes do
						if c.good then
							good += 1
						else
							bad += 1
						end
					end
					t.expect(good > 0 and bad > 0).toBe(true)
				end
			end
		end)
		t.it("cavalry has no musket", function()
			t.expect(table.find(Arms.slots("Cavalry"), "musket") == nil).toBe(true)
		end)
		t.it("opens by stars or by gold, and is new until it has been looked at", function()
			local short = Arms.get("wpn_musket_short") :: Arms.Item
			t.expect(Arms.has(short, 3, {})).toBe(false)
			t.expect(Arms.has(short, 4, {})).toBe(true)
			t.expect(Arms.has(short, 0, { wpn_musket_short = true })).toBe(true)
			t.expect(Arms.isNew(short, 3, {}, {})).toBe(false)
			t.expect(Arms.isNew(short, 4, {}, {})).toBe(true)
			t.expect(Arms.isNew(short, 4, {}, { wpn_musket_short = true })).toBe(false)
			t.expect(Arms.isNew(Arms.get("wpn_musket_line") :: Arms.Item, 4, {}, {})).toBe(false)
		end)
	end)
end
