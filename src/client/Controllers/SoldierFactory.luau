--!strict
--[[
	SoldierFactory (bible 9B.4, 8.1 option A): builds the soldier rigs and keeps them in a pool.
	Option A, the step-0 winner on PC so far: a standard R6 rig with a Humanoid whose state machine is
	off (every state disabled but None), an anchored HumanoidRootPart moved by CFrame, Shirt and Pants.
	Limbs hang off Motor6Ds; the renderer poses near soldiers through Motor6D.Transform.

	The pool is filled in batches of 100 rigs a frame, so building ~1,000 never stalls a phone, and rigs
	are re-coloured per regiment rather than cloned fresh each battle. Skin tone comes from the slot
	number, so every client draws the same men. Real uniforms (Shirt/Pants templates, hats, muskets
	from Assets) arrive with the customizer (9B); until then coats are part colours by side.
]]

local SoldierFactory = {}

export type Look = { coat: Color3, trousers: Color3, facings: Color3 }
export type Rig = {
	model: Model,
	root: BasePart,
	parts: { BasePart },
	joints: { Motor6D }, -- right shoulder, left shoulder, right hip, left hip
}

local BATCH = 100
local SKINS = {
	Color3.fromRGB(255, 220, 185),
	Color3.fromRGB(225, 175, 135),
	Color3.fromRGB(165, 115, 80),
	Color3.fromRGB(95, 65, 45),
}
local MUSKET_COLOR = Color3.fromRGB(92, 64, 40)
local SIDE_LOOKS: { Look } = {
	{
		coat = Color3.fromRGB(170, 35, 35),
		trousers = Color3.fromRGB(235, 232, 220),
		facings = Color3.fromRGB(30, 40, 90),
	},
	{
		coat = Color3.fromRGB(35, 55, 140),
		trousers = Color3.fromRGB(235, 232, 220),
		facings = Color3.fromRGB(200, 40, 40),
	},
}

local ROT_CENTER = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local ROT_RIGHT = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local ROT_LEFT = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
type JointSpec = { name: string, p0: string, p1: string, c0: CFrame, c1: CFrame, posed: boolean }
local JOINTS: { JointSpec } = {
	{ name = "RootJoint", p0 = "HumanoidRootPart", p1 = "Torso", c0 = ROT_CENTER, c1 = ROT_CENTER, posed = false },
	{
		name = "Neck",
		p0 = "Torso",
		p1 = "Head",
		c0 = CFrame.new(0, 1, 0) * ROT_CENTER,
		c1 = CFrame.new(0, -0.5, 0) * ROT_CENTER,
		posed = false,
	},
	{
		name = "Right Shoulder",
		p0 = "Torso",
		p1 = "Right Arm",
		c0 = CFrame.new(1, 0.5, 0) * ROT_RIGHT,
		c1 = CFrame.new(-0.5, 0.5, 0) * ROT_RIGHT,
		posed = true,
	},
	{
		name = "Left Shoulder",
		p0 = "Torso",
		p1 = "Left Arm",
		c0 = CFrame.new(-1, 0.5, 0) * ROT_LEFT,
		c1 = CFrame.new(0.5, 0.5, 0) * ROT_LEFT,
		posed = true,
	},
	{
		name = "Right Hip",
		p0 = "Torso",
		p1 = "Right Leg",
		c0 = CFrame.new(1, -1, 0) * ROT_RIGHT,
		c1 = CFrame.new(0.5, 1, 0) * ROT_RIGHT,
		posed = true,
	},
	{
		name = "Left Hip",
		p0 = "Torso",
		p1 = "Left Leg",
		c0 = CFrame.new(-1, -1, 0) * ROT_LEFT,
		c1 = CFrame.new(-0.5, 1, 0) * ROT_LEFT,
		posed = true,
	},
}

local pool: { Rig } = {}
local storage: Folder? = nil

local function newPart(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	return p
end

local function build(): Rig
	local model = Instance.new("Model")
	model.Name = "Soldier"
	local byName: { [string]: BasePart } = {
		HumanoidRootPart = newPart("HumanoidRootPart", Vector3.new(2, 2, 1)),
		Torso = newPart("Torso", Vector3.new(2, 2, 1)),
		Head = newPart("Head", Vector3.new(2, 1, 1)),
		["Right Arm"] = newPart("Right Arm", Vector3.new(1, 2, 1)),
		["Left Arm"] = newPart("Left Arm", Vector3.new(1, 2, 1)),
		["Right Leg"] = newPart("Right Leg", Vector3.new(1, 2, 1)),
		["Left Leg"] = newPart("Left Leg", Vector3.new(1, 2, 1)),
	}
	local root = byName.HumanoidRootPart
	root.Anchored = true
	root.Transparency = 1
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = byName.Head
	local parts: { BasePart } = {}
	for _, p in byName do
		p.Parent = model
		table.insert(parts, p)
	end
	local joints: { Motor6D } = {}
	for _, spec in JOINTS do
		local m = Instance.new("Motor6D")
		m.Name = spec.name
		m.Part0, m.Part1 = byName[spec.p0], byName[spec.p1]
		m.C0, m.C1 = spec.c0, spec.c1
		m.Parent = byName[spec.p0]
		if spec.posed then
			table.insert(joints, m)
		end
	end
	local musket = newPart("Musket", Vector3.new(0.2, 0.2, 4.5))
	musket.Color = MUSKET_COLOR
	local grip = Instance.new("Weld")
	grip.Part0, grip.Part1 = byName["Right Arm"], musket
	grip.C0 = CFrame.new(0, -0.8, -1)
	grip.Parent = musket
	musket.Parent = model
	table.insert(parts, musket)

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R6
	humanoid.EvaluateStateMachine = false
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	for _, state in Enum.HumanoidStateType:GetEnumItems() do
		if state ~= Enum.HumanoidStateType.None then
			humanoid:SetStateEnabled(state, false)
		end
	end
	humanoid.Parent = model
	Instance.new("Shirt").Parent = model
	Instance.new("Pants").Parent = model
	model.PrimaryPart = root
	return { model = model, root = root, parts = parts, joints = joints }
end

-- The default look for a side until the customizer (9B) sends real looks.
function SoldierFactory.sideLook(side: number): Look
	return SIDE_LOOKS[side] or SIDE_LOOKS[1]
end

-- Colours a rig for its regiment and slot (skin from the slot number, so all clients agree).
function SoldierFactory.dress(rig: Rig, look: Look, slot: number, bearer: boolean)
	local skin = SKINS[(slot - 1) % #SKINS + 1]
	for _, p in rig.parts do
		local name = p.Name
		if name == "Head" then
			p.Color = skin
		elseif name == "Torso" or name == "Right Arm" or name == "Left Arm" then
			p.Color = if bearer then look.facings else look.coat
		elseif name == "Right Leg" or name == "Left Leg" then
			p.Color = look.trousers
		end
	end
end

-- Grows the pool to `count` rigs, 100 per frame (yields). Rigs wait in a hidden folder.
function SoldierFactory.warm(count: number)
	if storage == nil then
		local f = Instance.new("Folder")
		f.Name = "SoldierPool"
		f.Parent = workspace
		storage = f
	end
	while #pool < count do
		for _ = 1, math.min(BATCH, count - #pool) do
			local rig = build()
			rig.model.Parent = storage
			rig.root.CFrame = CFrame.new(0, -500, 0)
			table.insert(pool, rig)
		end
		task.wait()
	end
end

function SoldierFactory.acquire(): Rig
	local rig = table.remove(pool)
	if rig then
		return rig
	end
	local fresh = build()
	fresh.model.Parent = storage or workspace
	return fresh
end

function SoldierFactory.release(rig: Rig)
	rig.root.CFrame = CFrame.new(0, -500, 0)
	for _, j in rig.joints do
		j.Transform = CFrame.identity
	end
	table.insert(pool, rig)
end

function SoldierFactory.pooled(): number
	return #pool
end

function SoldierFactory.init(_controllers: { [string]: any }) end

function SoldierFactory.start() end

return SoldierFactory
