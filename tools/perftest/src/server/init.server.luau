--!strict
--[[
	Step-0 performance test, server (bible 8.1): builds the test field once.
	A flat 1,600 x 1,200 stud map with 5,000 anchored prop parts (trees, fences, houses, rocks) placed
	with the seeded Rng, keeping the battle lanes in the middle clear. The map is the bible's part
	budget (Part 1.2), so the soldiers are measured on top of a full map, not an empty baseplate.

	Terrain regions and the camp region (task 0.2's memory test) come in a later pass (docs/decisions.md D9).
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rng = require(ReplicatedStorage.Sim.Rng)

local MAP_X, MAP_Z = 1600, 1200
local PROP_PARTS = 5000
local CLEAR_X, CLEAR_Z = 560, 300 -- half-sizes of the empty battle area

local rng = Rng.new(8100)
local map = Instance.new("Folder")
map.Name = "PerfMap"

local partCount = 0

local function part(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = map
	partCount += 1
	return p
end

local function wedge(size: Vector3, cf: CFrame, color: Color3)
	local w = Instance.new("WedgePart")
	w.Name = "Roof"
	w.Anchored = true
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = Enum.Material.Slate
	w.Parent = map
	partCount += 1
end

local function randomSpot(): (number, number)
	while true do
		local x = rng:range(-MAP_X / 2 + 10, MAP_X / 2 - 10)
		local z = rng:range(-MAP_Z / 2 + 10, MAP_Z / 2 - 10)
		if math.abs(x) > CLEAR_X or math.abs(z) > CLEAR_Z then
			return x, z
		end
	end
end

local function tree(x: number, z: number)
	local height = rng:range(10, 18)
	part(
		"Trunk",
		Vector3.new(height, 1.6, 1.6),
		CFrame.new(x, height / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(95, 70, 45),
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	local crown = rng:range(9, 14)
	part(
		"Crown",
		Vector3.new(crown, crown, crown),
		CFrame.new(x, height + crown * 0.25, z),
		Color3.fromRGB(60, 110 + rng:int(0, 30), 50),
		Enum.Material.Grass,
		Enum.PartType.Ball
	)
end

local function fence(x: number, z: number)
	local yaw = CFrame.Angles(0, rng:range(0, math.pi), 0)
	local origin = CFrame.new(x, 0, z) * yaw
	local wood = Color3.fromRGB(120, 95, 65)
	part("Post", Vector3.new(0.6, 4, 0.6), origin * CFrame.new(-6, 2, 0), wood, Enum.Material.Wood)
	part("Post", Vector3.new(0.6, 4, 0.6), origin * CFrame.new(6, 2, 0), wood, Enum.Material.Wood)
	part("Rail", Vector3.new(12, 0.5, 0.3), origin * CFrame.new(0, 3, 0), wood, Enum.Material.Wood)
end

local function house(x: number, z: number)
	local origin = CFrame.new(x, 0, z) * CFrame.Angles(0, rng:int(0, 3) * math.pi / 2, 0)
	local w, d, h = rng:range(16, 26), rng:range(12, 18), rng:range(10, 14)
	part(
		"Walls",
		Vector3.new(w, h, d),
		origin * CFrame.new(0, h / 2, 0),
		Color3.fromRGB(215, 205, 180),
		Enum.Material.Brick
	)
	local roofColor = Color3.fromRGB(110, 60, 45)
	wedge(Vector3.new(w, 6, d / 2), origin * CFrame.new(0, h + 3, d / 4) * CFrame.Angles(0, math.pi, 0), roofColor)
	wedge(Vector3.new(w, 6, d / 2), origin * CFrame.new(0, h + 3, -d / 4), roofColor)
	part(
		"Door",
		Vector3.new(3, 6, 0.4),
		origin * CFrame.new(0, 3, -d / 2 - 0.2),
		Color3.fromRGB(80, 55, 35),
		Enum.Material.Wood
	)
end

local function rock(x: number, z: number)
	local s = rng:range(2, 6)
	part(
		"Rock",
		Vector3.new(s * 1.4, s, s),
		CFrame.new(x, s / 3, z) * CFrame.Angles(0, rng:range(0, math.pi), rng:range(-0.3, 0.3)),
		Color3.fromRGB(120, 120, 115),
		Enum.Material.Rock
	)
end

local ground =
	part("Ground", Vector3.new(MAP_X, 4, MAP_Z), CFrame.new(0, -2, 0), Color3.fromRGB(95, 140, 70), Enum.Material.Grass)
ground.Locked = true

while partCount < PROP_PARTS do
	local left = PROP_PARTS - partCount
	local x, z = randomSpot()
	local roll = rng:next()
	if left >= 4 and roll < 0.08 then
		house(x, z)
	elseif left >= 3 and roll < 0.35 then
		fence(x, z)
	elseif left >= 2 and roll < 0.85 then
		tree(x, z)
	else
		rock(x, z)
	end
end

map.Parent = workspace

Lighting.ClockTime = 14
Lighting.Brightness = 2
Lighting.GlobalShadows = true

print(`[PerfTest] map built: {partCount} static parts`)
