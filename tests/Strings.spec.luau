--!strict
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Strings", function()
		t.it("fills placeholders", function()
			t.expect(Strings.format(Strings.Hud.RegimentLabel, { player = "Jeremy", role = "Line" }))
				.toBe("Jeremy's Line")
			t.expect(Strings.format(Strings.Match.NextBattleIn, { time = "0:42" })).toBe("Next battle in 0:42")
		end)

		t.it("leaves unknown placeholders visible", function()
			t.expect(Strings.format("{a} and {b}", { a = 1 })).toBe("1 and {b}")
		end)

		t.it("is frozen", function()
			t.expect(table.isfrozen(Strings)).toBe(true)
			t.expect(table.isfrozen(Strings.Hud)).toBe(true)
		end)
	end)
end
