--!strict
--[[
	horse_coats (cavalry, Dec 22): gives every MeshPart of the pack's horse_basic a SurfaceAppearance
	whose ColorMap is the part's own texture, so a game script can tint the coat with
	SurfaceAppearance.Color (a part's Color doesn't tint a MeshPart texture, and ColorMap can't be
	set at run time). Idempotent. lune run tools/assets/horse_coats
]]
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local PATH = "src/replicated-assets/Assets/Horses/horse_basic.rbxm"
local model = roblox.deserializeModel(fs.readFile(PATH))
local added = 0
for _, root in model do
	for _, p in root:GetDescendants() do
		if p:IsA("MeshPart") and (p :: any).TextureID ~= "" and p:FindFirstChildOfClass("SurfaceAppearance") == nil then
			local sa = roblox.Instance.new("SurfaceAppearance")
			sa.Name = "Coat";
			(sa :: any).ColorMap = (p :: any).TextureID
			sa.Parent = p
			added += 1
		end
	end
end
fs.writeFile(PATH, roblox.serializeModel(model))
print("SurfaceAppearances added:", added)
