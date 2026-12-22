--!strict
--[[
	MapBuilder: puts a map's buildings, walls, hedges and flagpoles in the Workspace, as BuildingKit
	lists them, in a folder "Village". Nothing happens on a map without any.

	A building may instead come from a model: ServerStorage.Buildings.<kind><look> or <kind>, made
	ready beforehand (tools/intake/buildings.luau: scripts out, front towards +z, scaled to the
	footprint, its pivot on the ground in the middle). Without that model it is built from parts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local BuildingKit = require(ReplicatedStorage.Shared.Maps.BuildingKit)

local MapBuilder = {}

local BATCH = 400 -- parts made between two yields
local SHADOW = 3 -- studs: smaller things throw no shadow

local function make(spec: BuildingKit.Part): BasePart
	local p: BasePart
	if spec.shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local part = Instance.new("Part")
		part.Shape = if spec.shape == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
		p = part
	end
	local at, r, size = spec.at, spec.rot, spec.size
	p.Name = spec.name
	p.Anchored = true
	p.Size = Vector3.new(size[1], size[2], size[3])
	p.CFrame = CFrame.new(at[1], at[2], at[3], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
	p.Color = Color3.fromRGB(spec.color[1], spec.color[2], spec.color[3])
	p.Material = (Enum.Material :: any)[spec.material]
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = spec.solid
	p.CanTouch = false
	p.CastShadow = math.max(size[1], size[2], size[3]) >= SHADOW
	return p
end

local function readyMade(kind: string, look: number): Model?
	local folder = ServerStorage:FindFirstChild("Buildings")
	local model = folder and (folder:FindFirstChild(`{kind}{look}`) or folder:FindFirstChild(kind))
	return if model and model:IsA("Model") then model else nil
end

function MapBuilder.build(map: any)
	if map.BUILDINGS == nil then
		return
	end
	local village = Instance.new("Folder")
	village.Name = "Village"
	village.Parent = Workspace
	local made = 0
	local function put(name: string, specs: { BuildingKit.Part })
		local model = Instance.new("Model")
		model.Name = name
		for _, spec in specs do
			make(spec).Parent = model
		end
		model.Parent = village
		made += #specs
		if made >= BATCH then
			made = 0
			task.wait()
		end
	end
	for _, b in map.BUILDINGS do
		local ground = map.height(b.x, b.z)
		local model = readyMade(b.kind, b.look)
		if model then
			local copy = model:Clone()
			copy:PivotTo(CFrame.new(b.x, ground, b.z) * CFrame.Angles(0, b.yaw, 0))
			copy.Parent = village
		else
			put(b.kind, BuildingKit.building(b, ground))
		end
	end
	for name, specs in BuildingKit.rest(map) do
		put(name, specs)
	end
end

return MapBuilder
