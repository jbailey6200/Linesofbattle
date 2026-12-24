--!strict
--[[
	MapBuilder: puts a map's buildings, walls, hedges and flagpoles in the Workspace, as BuildingKit
	lists them, in a folder "Village". Nothing happens on a map without any.

	A building may instead come from a model: ServerStorage.Buildings.<kind><look> or <kind>, made
	ready beforehand (scripts out, anchored, front towards +z, scaled to the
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
		if spec.shape == "Ball" then
			-- (a Ball part is always round; this one may be flattened)
			local round = Instance.new("SpecialMesh")
			round.MeshType = Enum.MeshType.Sphere
			round.Parent = part
		end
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

-- One part from its BuildingKit spec (LobbyService builds the camp with it).
MapBuilder.part = make

local function readyMade(kind: string, look: number): Model?
	local folder = ServerStorage:FindFirstChild("Buildings")
	local model = folder and (folder:FindFirstChild(`{kind}{look}`) or folder:FindFirstChild(kind))
	return if model and model:IsA("Model") then model else nil
end

-- A pack's models for one kind of tree or plant: ServerStorage.Foliage.<kind>1, <kind>2 ... Each
-- stands on its pivot and is a standard size (tools/intake/foliage), so the map's `s` scales it.
local function packed(kind: string): { Model }
	local folder = ServerStorage:FindFirstChild("Foliage")
	local out: { Model } = {}
	local n = 1
	while folder do
		local model = folder:FindFirstChild(`{kind}{n}`)
		if not (model and model:IsA("Model")) then
			break
		end
		table.insert(out, model)
		n += 1
	end
	return out
end

local function pick(models: { Model }, x: number, z: number): Model
	return models[math.floor(math.abs(x * 7 + z * 13)) % #models + 1]
end

local function place(model: Model, x: number, ground: number, z: number, turn: number, s: number, parent: Instance)
	local copy = model:Clone()
	copy:ScaleTo(s)
	copy:PivotTo(CFrame.new(x, ground, z) * CFrame.Angles(0, turn, 0))
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	copy.Parent = parent
end

--[[
	A map's trees (kinds tree1, tree2, tree3 by their look) and what grows under them (map.FOLIAGE:
	bush, fern, grass, flowers, rock), from a pack's models where ServerStorage.Foliage has them and
	from BuildingKit's parts where it has not. Nothing here stops anybody: the battle keeps men off
	the trunks itself (Steer).
]]
function MapBuilder.plants(map: any)
	local trees = Instance.new("Folder")
	trees.Name = "Trees"
	trees.Parent = Workspace
	local foliage = Instance.new("Folder")
	foliage.Name = "Foliage"
	foliage.Parent = Workspace
	local models: { [string]: { Model } } = {}
	local made = 0
	local function put(
		kind: string,
		name: string,
		x: number,
		z: number,
		turn: number,
		s: number,
		parent: Instance,
		specs: () -> { BuildingKit.Part }
	)
		models[kind] = models[kind] or packed(kind)
		local ground = map.height(x, z)
		if #models[kind] > 0 then
			place(pick(models[kind], x, z), x, ground, z, turn, s, parent)
			made += 1
		else
			local model = Instance.new("Model")
			model.Name = name
			for _, spec in specs() do
				make(spec).Parent = model
				made += 1
			end
			model.Parent = parent
		end
		if made >= BATCH then
			made = 0
			task.wait()
		end
	end
	for n, t in map.TREES do
		put(`tree{t.look or 1}`, `Tree{n}`, t.x, t.z, (t.x * 0.37 + t.z * 0.61) % (math.pi * 2), t.s, trees, function()
			return BuildingKit.tree(t, map.height(t.x, t.z))
		end)
	end
	for _, p in map.FOLIAGE or {} do
		put(p.kind, p.kind, p.x, p.z, p.turn, p.s, foliage, function()
			return BuildingKit.plant(p, map.height(p.x, p.z))
		end)
	end
end

-- Takes down what plants and build put up, before another map's.
function MapBuilder.clear()
	for _, name in { "Trees", "Foliage", "Village" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			folder:Destroy()
		end
	end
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
	-- The deep water's edge stops an officer, as it stops his men.
	if map.BARRIERS then
		local function wall(x: number, z: number, w: number, d: number)
			local p = Instance.new("Part")
			p.Name = "WaterEdge"
			p.Anchored = true
			p.Transparency = 1
			p.CanQuery, p.CanTouch, p.CastShadow = false, false, false
			p.Size = Vector3.new(w, 40, d)
			p.CFrame = CFrame.new(x, 8, z)
			p.Parent = village
		end
		for _, b in map.BARRIERS.along do
			wall((b.x1 + b.x2) / 2, b.z, b.x2 - b.x1, 1)
			wall((b.x1 + b.x2) / 2, -b.z, b.x2 - b.x1, 1)
		end
		for _, b in map.BARRIERS.cross do
			wall(b.x, 0, 1, b.z * 2)
		end
	end
end

return MapBuilder
