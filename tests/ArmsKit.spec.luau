--!strict
-- Config/ArmsKit (made by tools/arms/make_config.py) against Config/Arms: every weapon, extra and finish has
-- its mesh or picture entry, and what is uploaded is uploaded whole. Read as text: it needs Vector3.
local fs = require("@lune/fs")

local Arms = require("../src/shared/Config/Arms")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("ArmsKit", function()
		local text = fs.readFile("src/shared/Config/ArmsKit.luau")
		t.it("has an entry for every item and finish of Config/Arms", function()
			for _, item in Arms.ITEMS do
				local pattern = if item.slot == "finish" then `\t{item.id} = "` else `\t{item.id} = \{`
				if string.find(text, pattern, 1, true) == nil then
					error(`{item.id} is missing: run tools/arms/make_config.py build`)
				end
			end
		end)
		t.it("no mesh is live without the finishes' pictures", function()
			if string.find(text, 'mesh = "rbxassetid://', 1, true) then
				t.expect(string.find(text, 'fin_%w+ = ""') == nil).toBe(true)
			end
		end)
	end)
end
