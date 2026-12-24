--!strict
--[[
	MapService (Jeremy Dec 21, the one-scene build): builds the ground of the place's map
	(Maps/Current: HillField, or Take and Hold's village) at server start, and another when the camp's vote
	changes the map (MapService.use).
	- Terrain from its height with WriteVoxels in 64 × 64-cell chunks (a yield between chunks),
	  grass with worn-earth patches and a track; grass blades on (Terrain.Decoration).
	- A few simple trees (trunk and leaf balls, built from parts: no store assets).
	- Daylight under a gray, clouded sky: Atmosphere haze, Clouds, soft shadows.
	Removes the old flat Ground part if the place still has one.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local ServerScriptService = game:GetService("ServerScriptService")
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Map = Current
local MapBuilder = require(ServerScriptService.Server.Util.MapBuilder)

local MapService = {}

local RES = 4
local Y_MIN = -12 -- terrain cells from here to the map's Y_MAX, or 24 (heights stay inside)
local CHUNK = 64
local SURFACE_LIFT = 2

-- A map's THEME colour ({ r, g, b }), or `other`.
local function rgb(c: any, other: Color3): Color3
	return if c then Color3.fromRGB(c[1], c[2], c[3]) else other
end

local function buildTerrain()
	local terrain = Workspace.Terrain
	pcall(function()
		(terrain :: any).Decoration = true -- grass blades
	end)
	local theme: any = Map.THEME or {}
	terrain:SetMaterialColor(Enum.Material.Grass, rgb(theme.grass, Color3.fromRGB(96, 128, 62)))
	terrain:SetMaterialColor(Enum.Material.Ground, rgb(theme.ground, Color3.fromRGB(104, 84, 62)))
	terrain:SetMaterialColor(Enum.Material.Snow, rgb(theme.snow, Color3.fromRGB(232, 238, 244)))
	terrain:SetMaterialColor(Enum.Material.Ice, rgb(theme.ice, Color3.fromRGB(160, 196, 216)))
	local cover: Enum.Material = (Enum.Material :: any)[theme.top or "Grass"]
	local cells = math.floor(Map.HALF * 2 / RES)
	local ny = ((Map.Y_MAX or 24) - Y_MIN) // RES
	-- (men stand on Map.height: a bridge's roadway; the terrain is the bed under it)
	local groundAt: (number, number) -> number = Map.ground or Map.height
	local water: number? = Map.WATER
	local inRiver: (x: number, z: number) -> boolean = Map.inRiver
	local surface: ((x: number, z: number) -> string?)? = Map.surface
	if water then
		terrain.WaterColor = Color3.fromRGB(62, 92, 98)
		terrain.WaterTransparency = 0.35
		terrain.WaterReflectance = 0.15
		terrain.WaterWaveSize = 0.05
		terrain.WaterWaveSpeed = 6
	end
	for ci = 0, cells - 1, CHUNK do
		for ck = 0, cells - 1, CHUNK do
			local nx = math.min(CHUNK, cells - ci)
			local nz = math.min(CHUNK, cells - ck)
			local materials, occupancy, liquid = {}, {}, {}
			for i = 1, nx do
				local mx, ox, lx = {}, {}, {}
				materials[i], occupancy[i], liquid[i] = mx, ox, lx
				local x = -Map.HALF + (ci + i - 0.5) * RES
				for j = 1, ny do
					mx[j], ox[j], lx[j] = {}, {}, {}
				end
				for k = 1, nz do
					local z = -Map.HALF + (ck + k - 0.5) * RES
					-- Smooth terrain draws its surface 2 studs above the written fill (measured with
					-- raycasts), so write 2 lower: the surface then sits on Map.height, where the
					-- soldiers, preview, smoke and officer are placed.
					local h = groundAt(x, z) - SURFACE_LIFT
					-- (Water draws its surface where it is written, unlike the ground: raycast in Studio,
					-- Dec 24. Written 2 lower like the ground, it lay under the fords' beds.)
					local wet = if water ~= nil and inRiver(x, z) then water else Y_MIN
					local other = if surface ~= nil then surface(x, z) else nil
					local top = if other ~= nil
						then (Enum.Material :: any)[other]
						elseif Map.dirt(x, z) > 0.5 then Enum.Material.Ground
						else cover
					for j = 1, ny do
						local bottom = Y_MIN + (j - 1) * RES
						local occ = math.clamp((h - bottom) / RES, 0, 1)
						mx[j][k] = if occ > 0
							then (if h - bottom < RES * 1.5 then top else Enum.Material.Ground)
							else Enum.Material.Air
						ox[j][k] = occ
						lx[j][k] = math.clamp((wet - bottom) / RES, 0, 1)
					end
				end
			end
			local lo = Vector3.new(-Map.HALF + ci * RES, Y_MIN, -Map.HALF + ck * RES)
			local region = Region3.new(lo, lo + Vector3.new(nx * RES, ny * RES, nz * RES)):ExpandToGrid(RES)
			-- (solid and liquid apart: a ford's bed and the water over it share a cell)
			terrain:WriteVoxelChannels(region, RES, {
				SolidMaterial = materials,
				SolidOccupancy = occupancy,
				LiquidOccupancy = liquid,
			})
			task.wait()
		end
	end
end

local function part(name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	return p
end

local function buildTrees()
	local folder = Instance.new("Folder")
	folder.Name = "Trees"
	for n, t in Map.TREES do
		local s = t.s
		local y = Map.height(t.x, t.z)
		local tree = Instance.new("Model")
		tree.Name = `Tree{n}`
		local trunk =
			part("Trunk", Vector3.new(2.2 * s, 16 * s, 2.2 * s), Color3.fromRGB(88, 66, 46), Enum.Material.Wood)
		trunk.CFrame = CFrame.new(t.x, y + 8 * s - 1, t.z)
		trunk.Parent = tree
		local leaves = Color3.fromRGB(58 + n % 3 * 6, 86 + n % 4 * 5, 44)
		for b, off in
			{ Vector3.new(0, 18, 0), Vector3.new(4, 15, 2), Vector3.new(-3.5, 15.5, -2.5), Vector3.new(1, 21, -1) }
		do
			local r = (if b == 1 then 13 else 9) * s
			local ball = part("Leaves", Vector3.new(r, r, r), leaves, Enum.Material.Grass, Enum.PartType.Ball)
			ball.CFrame = CFrame.new(t.x + off.X * s, y + off.Y * s, t.z + off.Z * s)
			ball.Parent = tree
		end
		tree.Parent = folder
	end
	folder.Parent = Workspace
end

local function buildEdgeWalls()
	local half = Map.HALF - 4
	for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local wall = Instance.new("Part")
		wall.Name = "EdgeWall"
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CanTouch = false
		wall.CastShadow = false
		local along = Map.HALF * 2
		wall.Size = if side[1] ~= 0 then Vector3.new(2, 200, along) else Vector3.new(along, 200, 2)
		wall.CFrame = CFrame.new(side[1] * half, 80, side[2] * half)
		wall.Parent = Workspace
	end
end

-- The plain day. A map's own light (THEME) is put on by each client when he takes the field
-- (CampController), for the camp has its own.
local function setLighting()
	Lighting.ClockTime = 14.2
	Lighting.Brightness = 2.2
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 132, 140)
	Lighting.GlobalShadows = true
	pcall(function()
		Lighting.ShadowSoftness = 0.6
	end)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.36
	atmosphere.Offset = 0.15
	atmosphere.Haze = 2.2
	atmosphere.Glare = 0.2
	atmosphere.Color = Color3.fromRGB(196, 202, 210)
	atmosphere.Decay = Color3.fromRGB(120, 126, 136)
	atmosphere.Parent = Lighting
	local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.78
	clouds.Density = 0.6
	clouds.Color = Color3.fromRGB(214, 216, 220)
	clouds.Parent = Workspace.Terrain
end

-- One genuine Roblox R6 character (default HumanoidDescription) that clients copy for every soldier
-- (SoldierFactory): scripts and accessories stripped, placed in ReplicatedStorage.
--[[
	The soldiers' body (Jeremy Dec 21): Roblox's classic block R15 with the standard head and face,
	which fits the pack uniforms (SoldierFactory.fitUniform). Built once here and cloned by every
	client; scripts and accessories are stripped.
]]
local function buildSoldierTemplate()
	local ok, model = pcall(function()
		-- Roblox's classic block R15 (no body package, body type 0): its limbs are close to the R6
		-- boxes the pack uniforms were made for, with elbows, knees and the standard head and face.
		local description = Instance.new("HumanoidDescription")
		description.BodyTypeScale = 0
		description.ProportionScale = 0
		return game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if not ok or model == nil then
		warn(`[MapService] no soldier template: {model}`)
		return
	end
	local rig = model :: Model
	for _, d in rig:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Accessory") then
			d:Destroy()
		end
	end
	--[[
		New R15 bodies come with AnimationConstraint joints (the Avatar Joint Upgrade), which the
		physics solver drives every frame. 160 soldiers moved by CFrame must stay rigid assemblies, so
		each joint becomes the classic Motor6D at the same attachment frames (a saved Motor6D rig,
		which Roblox leaves alone); the Animator plays on Motor6Ds as it always has.
	]]
	for _, d in rig:GetDescendants() do
		if d:IsA("AnimationConstraint") then
			local a0, a1 = d.Attachment0, d.Attachment1
			local p0 = a0 and a0.Parent
			local p1 = a1 and a1.Parent
			if a0 and a1 and p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				local motor = Instance.new("Motor6D")
				motor.Name = d.Name
				motor.Part0, motor.Part1 = p0, p1
				motor.C0, motor.C1 = a0.CFrame, a1.CFrame
				motor.Parent = p1
			end
		end
	end
	for _, d in rig:GetDescendants() do
		if d:IsA("AnimationConstraint") or d:IsA("BallSocketConstraint") or d:IsA("NoCollisionConstraint") then
			d:Destroy()
		end
	end
	-- The head sits 0.15 higher so the uniform's collar shows under the chin.
	local head = rig:FindFirstChild("Head")
	local neck = head and head:FindFirstChild("Neck")
	if neck and neck:IsA("Motor6D") then
		neck.C1 = neck.C1 * CFrame.new(0, -0.15, 0)
	end
	rig.Name = "SoldierTemplate"
	rig.Parent = ReplicatedStorage
end

function MapService.init(_services: { [string]: any }) end

-- Collision groups: fallen soldiers ("Bodies", client ragdolls) lie on the ground but never push
-- the officers or each other.
local function collisionGroups()
	local PhysicsService = game:GetService("PhysicsService")
	for _, name in { "Bodies", "Officers", "Soldiers" } do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	PhysicsService:CollisionGroupSetCollidable("Bodies", "Officers", false)
	PhysicsService:CollisionGroupSetCollidable("Bodies", "Bodies", false)
	-- Standing soldiers (item 21): drawn on clients and moved by CFrame; they collide with nothing,
	-- so the officer is never lifted onto the ranks.
	for _, other in { "Default", "Officers", "Bodies", "Soldiers" } do
		PhysicsService:CollisionGroupSetCollidable("Soldiers", other, false)
	end
end

-- The map's trees, houses and ground. Yields; TerrainReady says when it is done.
local building = false
local function buildMap()
	building = true
	Workspace:SetAttribute("TerrainReady", false)
	MapBuilder.clear()
	if Map.FOLIAGE then
		task.spawn(MapBuilder.plants, Map) -- trees of three kinds, bushes, grass (a pack's models or parts)
	else
		buildTrees()
	end
	MapBuilder.build(Map) -- its houses, hedges, bridges and flagpoles, if it has any
	buildTerrain()
	building = false
	Workspace:SetAttribute("TerrainReady", true) -- OfficerService waits for this to spawn officers
end

-- Changes the battlefield to the map of this name, between battles. Yields until its ground is there;
-- returns at once if it is already.
function MapService.use(name: string)
	while building do
		task.wait()
	end
	if Current.use(name) then
		for id = 1, 5 do
			Workspace:SetAttribute(`Node{id}`, nil) -- the other map's
		end
		Workspace:SetAttribute("BattleMap", name) -- the clients change with it
		buildMap()
	end
end

function MapService.start()
	collisionGroups()
	task.spawn(buildSoldierTemplate)
	setLighting()
	-- The flat Ground part becomes a solid floor well below the terrain (never removed, so nobody
	-- can fall out of the world), and invisible walls stop walkers at the map's edge.
	local floor = Workspace:FindFirstChild("Ground")
	if floor and floor:IsA("BasePart") then
		floor.CFrame = CFrame.new(0, Y_MIN - 6, 0)
		floor.Size = Vector3.new(Map.HALF * 2 + 40, 4, Map.HALF * 2 + 40)
	end
	buildEdgeWalls()
	task.spawn(buildMap)
end

return MapService
