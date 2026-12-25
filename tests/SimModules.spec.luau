--!strict
--[[
	Sim modules must run unchanged in Lune and in Roblox (bible 4.2b, 12.4):
	- siblings are required by relative string path ("./Name"), which both runtimes resolve the same way
	- no Roblox globals or instance paths
	- no init.luau files (Roblox and Lune resolve "./" differently inside them)
]]
local fs = require("@lune/fs")

local Formations = require("../src/shared/Sim/Formations")
local Vec2 = require("../src/shared/Sim/Vec2")
local TestKit = require("./lib/TestKit")

local SIM_DIR = "src/shared/Sim"
local FORBIDDEN: { string } =
	{ "game:", "game%.", "script%.", "script:", "workspace", "Instance%.", "Vector3", "CFrame", "task%." }

local function stripComments(source: string): string
	source = string.gsub(source, "%-%-%[%[.-%]%]", "")
	source = string.gsub(source, "%-%-[^\n]*", "")
	return source
end

return function(t: TestKit.Kit)
	t.describe("Sim modules", function()
		t.it("load a module that requires a sibling (Formations -> ./Vec2)", function()
			local positions = Formations.layout("Line", 40, Formations.fullMask(80))
			t.expect(Vec2.distance(positions[1], positions[2])).toBeNear(Formations.FILE_SPACING)
		end)

		local files: { string } = {}
		for _, name in fs.readDir(SIM_DIR) do
			if string.sub(name, -5) == ".luau" then
				table.insert(files, name)
			end
		end
		table.sort(files)

		t.it("has no init.luau", function()
			t.expect(table.find(files, "init.luau")).toBe(nil)
		end)

		t.it("requires only siblings by ./ string path", function()
			for _, name in files do
				local source = stripComments(fs.readFile(SIM_DIR .. "/" .. name))
				for arg in string.gmatch(source, "require%s*(%b())") do
					local path = string.match(arg, '^%(%s*"(%./[%w_]+)"%s*%)$')
					-- (The guns' names and real figures are Config's, shared with the camp's panels.)
					if string.match(arg, '^%("%.%./Config/Gun[%w_]+"%)$') then
						continue
					end
					assert(path, `{name}: require{arg} must be require("./Sibling")`)
					assert(fs.isFile(SIM_DIR .. "/" .. string.sub(path, 3) .. ".luau"), `{name}: {path} not found`)
				end
			end
		end)

		t.it("uses no Roblox APIs", function()
			for _, name in files do
				local source = stripComments(fs.readFile(SIM_DIR .. "/" .. name))
				for _, pattern in FORBIDDEN do
					assert(not string.find(source, pattern), `{name}: uses {pattern}`)
				end
			end
		end)
	end)
end
