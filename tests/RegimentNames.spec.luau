--!strict
-- What regiments are called, and whose they are (Jeremy, Dec 26: "it is showing 16 line instead of 16th").
local PlayerListModel = require("../src/shared/Lobby/PlayerListModel")
local RegimentNames = require("../src/shared/Lobby/RegimentNames")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Regiment names", function()
		t.it("number every regiment in words, past the tenth too", function()
			for id, words in
				{
					[1] = "1st Line",
					[2] = "2nd Line",
					[3] = "3rd Line",
					[11] = "11th Line",
					[12] = "12th Line",
					[13] = "13th Line",
					[16] = "16th Line",
					[21] = "21st Line",
					[112] = "112th Line",
				}
			do
				t.expect(RegimentNames.plain(id, "Line", nil, Strings)).toBe(words)
			end
			t.expect(RegimentNames.plain(14, "Cavalry", nil, Strings)).toBe("14th Horse")
			t.expect(RegimentNames.plain(7, nil, "nowhere", Strings)).toBe("7th Line")
		end)

		t.it("take the name a campaign battle gives them, in the player list as well", function()
			t.expect(RegimentNames.plain(5, "Light", "valley_road/bridge", Strings)).toBe("Hale's Regiment")
			t.expect(RegimentNames.plain(3, "Line", "valley_road/bridge", Strings)).toBe("Ward's Regiment")
			t.expect(RegimentNames.plain(3, "Line", "valley_road/rearguard", Strings)).toBe("Ward's Regiment")
			t.expect(RegimentNames.plain(16, "Line", "valley_road/bridge", Strings)).toBe("16th Line")
			local lines: any = {
				[5] = { unit = "Light", userId = 0, kills = 1, lost = 0 },
				[16] = { unit = "Line", userId = 0, kills = 0, lost = 0 },
			}
			local v = PlayerListModel.view(lines, {}, 1, 0, Strings, "valley_road/bridge")
			t.expect(v.columns[1].rows[1].name).toBe("Hale's Regiment")
			t.expect(v.columns[2].rows[1].name).toBe("16th Line")
		end)

		t.it("know mine from a friend's and an enemy's; nobody's while I watch", function()
			t.expect(RegimentNames.whose(3, 1, { 1, 3 }, 1)).toBe("own")
			t.expect(RegimentNames.whose(5, 1, { 1, 3 }, 1)).toBe("friend")
			t.expect(RegimentNames.whose(2, 2, { 1 }, 1)).toBe("foe")
			t.expect(RegimentNames.whose(1, 1, { 2 }, 2)).toBe("foe")
			t.expect(RegimentNames.whose(5, 1, {}, nil)).toBe("none")
		end)
	end)
end
