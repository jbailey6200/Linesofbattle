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
					t.expect(Arms.has(list[1], 0, {})).toBe(true)
					for i = 2, #list do
						-- Earned or sold, never both; sold for both gold and Robux.
						t.expect((list[i].stars ~= nil) ~= (list[i].price ~= nil)).toBe(true)
						t.expect((list[i].price ~= nil) == (list[i].robux ~= nil)).toBe(true)
					end
				end
			end
		end)
		t.it(
			"everything sold or better gives something up, or is only a look; gold bought for it costs more",
			function()
				for _, item in Arms.ITEMS do
					if item.price then
						t.expect(item.price / 15 > (item.robux or 0)).toBe(true)
					end
					if
						item.slot ~= "finish"
						and item.slot ~= "pistol"
						and (item.price or (item.slot ~= "extra" and item.stars))
					then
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
			end
		)
		t.it("cavalry has pistols, no musket, and only cavalry has them", function()
			t.expect(table.find(Arms.slots("Cavalry"), "pistol") ~= nil).toBe(true)
			t.expect(table.find(Arms.slots("Line"), "pistol") == nil).toBe(true)
			t.expect(table.find(Arms.slots("Cavalry"), "musket") == nil).toBe(true)
		end)
		t.it("opens by stars, or bought, and an earned one is new until it has been looked at", function()
			local short = Arms.get("wpn_musket_short") :: Arms.Item
			t.expect(Arms.has(short, 3, {})).toBe(false)
			t.expect(Arms.has(short, 4, {})).toBe(true)
			local long = Arms.get("wpn_musket_long") :: Arms.Item
			t.expect(Arms.has(long, 20, {})).toBe(false)
			t.expect(Arms.has(long, 0, { wpn_musket_long = true })).toBe(true)
			t.expect(Arms.isNew(short, 3, {}, {})).toBe(false)
			t.expect(Arms.isNew(short, 4, {}, {})).toBe(true)
			t.expect(Arms.isNew(short, 4, {}, { wpn_musket_short = true })).toBe(false)
			t.expect(Arms.isNew(Arms.get("wpn_musket_line") :: Arms.Item, 4, {}, {})).toBe(false)
		end)
	end)
end
