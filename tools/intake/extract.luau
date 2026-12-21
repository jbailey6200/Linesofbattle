--!strict
--[[
	Writes every cleaned asset in a saved intake place to its own .rbxm under src/replicated-assets/Assets.
	Needs Lune 0.11+ (it reads current Studio place files).

	lune run tools/intake/extract <intake.rbxl> [destination folder]

	The intake place holds the cleaned assets in ServerStorage.IntakeOut (tools/intake/README.md step 3).
	The folder comes from the name prefix: horse_ -> Horses, wpn_ -> Weapons, hat_ -> Hats,
	coat_ -> Coats, anything else -> Props. A file with a script in it is refused.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local FOLDERS: { { prefix: string, folder: string } } = {
	{ prefix = "horse_", folder = "Horses" },
	{ prefix = "wpn_", folder = "Weapons" },
	{ prefix = "hat_", folder = "Hats" },
	{ prefix = "coat_", folder = "Coats" },
}

local placePath = process.args[1]
local destination = process.args[2] or "src/replicated-assets/Assets"
assert(placePath, "usage: lune run tools/intake/extract <intake.rbxl> [destination]")

local game = roblox.deserializePlace(fs.readFile(placePath))
local out = game:GetService("ServerStorage"):FindFirstChild("IntakeOut")
assert(out, "the place has no ServerStorage.IntakeOut folder")

for _, asset in out:GetChildren() do
	local folder = "Props"
	for _, rule in FOLDERS do
		if string.sub(asset.Name, 1, #rule.prefix) == rule.prefix then
			folder = rule.folder
		end
	end
	local scripts = 0
	for _, d in asset:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			scripts += 1
		end
	end
	if scripts > 0 then
		print(`REFUSED {asset.Name}: {scripts} scripts left in it`)
		process.exit(1)
	end
	local dir = `{destination}/{folder}`
	fs.writeDir(dir)
	local path = `{dir}/{asset.Name}.rbxm`
	fs.writeFile(path, roblox.serializeModel({ asset }))
	print(`wrote {path} ({#asset:GetDescendants()} instances)`)
end
