--!strict
--[[
	Rigs: builds and poses one soldier for each of the three step-0 options (bible 8.1).

	A  Standard R6 Humanoid rig with Shirt and Pants. Humanoid state machine off, every state disabled
	   except None, anchored HumanoidRootPart; limbs hang off Motor6Ds and follow the root.
	B  The same R6 rig with an AnimationController (no Humanoid). Clothing would not show, so the
	   coat is part color only.
	C  7 anchored parts with no joints. Every part is moved by BulkMoveTo from cached offsets.

	Every option has a musket. Near soldiers get a march swing (Motor6D.Transform for A and B,
	offset math for C); far soldiers are moved but not posed.
]]

local Rigs = {}

export type Option = "A" | "B" | "C"
export type Look = { coat: Color3, trousers: Color3, skin: Color3 }
export type Soldier = {
	model: Model,
	-- A and B: parts[1] is the anchored root (the only part we move). C: all 7 parts, moved together.
	parts: { BasePart },
	-- A and B only: right shoulder, left shoulder, right hip, left hip.
	joints: { Motor6D },
}

-- Empty until task 0.6 picks free uniform assets (docs/decisions.md D9).
Rigs.SHIRT_TEMPLATE = ""
Rigs.PANTS_TEMPLATE = ""

-- Parts that move each frame per soldier (the bible's counted unit), musket included.
local MOVING_PARTS: { [Option]: number } = { A = 8, B = 8, C = 7 }
Rigs.MOVING_PARTS = MOVING_PARTS

local MUSKET_COLOR = Color3.fromRGB(92, 64, 40)

-- Standard R6 joint frames (position times one of three rotations).
local ROT_CENTER = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
local ROT_RIGHT = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
local ROT_LEFT = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)

type JointSpec = { name: string, part0: string, part1: string, c0: CFrame, c1: CFrame, posed: boolean }

-- Posed joints come in the order Rigs.queue expects: right shoulder, left shoulder, right hip, left hip.
local R6_JOINTS: { JointSpec } = {
	{
		name = "RootJoint",
		part0 = "HumanoidRootPart",
		part1 = "Torso",
		c0 = ROT_CENTER,
		c1 = ROT_CENTER,
		posed = false,
	},
	{
		name = "Neck",
		part0 = "Torso",
		part1 = "Head",
		c0 = CFrame.new(0, 1, 0) * ROT_CENTER,
		c1 = CFrame.new(0, -0.5, 0) * ROT_CENTER,
		posed = false,
	},
	{
		name = "Right Shoulder",
		part0 = "Torso",
		part1 = "Right Arm",
		c0 = CFrame.new(1, 0.5, 0) * ROT_RIGHT,
		c1 = CFrame.new(-0.5, 0.5, 0) * ROT_RIGHT,
		posed = true,
	},
	{
		name = "Left Shoulder",
		part0 = "Torso",
		part1 = "Left Arm",
		c0 = CFrame.new(-1, 0.5, 0) * ROT_LEFT,
		c1 = CFrame.new(0.5, 0.5, 0) * ROT_LEFT,
		posed = true,
	},
	{
		name = "Right Hip",
		part0 = "Torso",
		part1 = "Right Leg",
		c0 = CFrame.new(1, -1, 0) * ROT_RIGHT,
		c1 = CFrame.new(0.5, 1, 0) * ROT_RIGHT,
		posed = true,
	},
	{
		name = "Left Hip",
		part0 = "Torso",
		part1 = "Left Leg",
		c0 = CFrame.new(-1, -1, 0) * ROT_LEFT,
		c1 = CFrame.new(-0.5, 1, 0) * ROT_LEFT,
		posed = true,
	},
}

local function newPart(name: string, size: Vector3, color: Color3, anchored: boolean): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = anchored
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	return part
end

local function addHeadMesh(head: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
end

local function buildJointed(option: Option, look: Look, parent: Instance): Soldier
	local model = Instance.new("Model")
	model.Name = "Soldier" .. option

	local root = newPart("HumanoidRootPart", Vector3.new(2, 2, 1), look.coat, true)
	root.Transparency = 1
	local byName: { [string]: BasePart } = {
		HumanoidRootPart = root,
		Torso = newPart("Torso", Vector3.new(2, 2, 1), look.coat, false),
		Head = newPart("Head", Vector3.new(2, 1, 1), look.skin, false),
		["Right Arm"] = newPart("Right Arm", Vector3.new(1, 2, 1), look.coat, false),
		["Left Arm"] = newPart("Left Arm", Vector3.new(1, 2, 1), look.coat, false),
		["Right Leg"] = newPart("Right Leg", Vector3.new(1, 2, 1), look.trousers, false),
		["Left Leg"] = newPart("Left Leg", Vector3.new(1, 2, 1), look.trousers, false),
	}
	addHeadMesh(byName.Head)
	for _, part in byName do
		part.Parent = model
	end

	local joints: { Motor6D } = {}
	for _, spec in R6_JOINTS do
		local motor = Instance.new("Motor6D")
		motor.Name = spec.name
		motor.Part0 = byName[spec.part0]
		motor.Part1 = byName[spec.part1]
		motor.C0 = spec.c0
		motor.C1 = spec.c1
		motor.Parent = byName[spec.part0]
		if spec.posed then
			table.insert(joints, motor)
		end
	end

	local musket = newPart("Musket", Vector3.new(0.2, 0.2, 4.5), MUSKET_COLOR, false)
	musket.Parent = model
	local grip = Instance.new("Weld")
	grip.Part0 = byName["Right Arm"]
	grip.Part1 = musket
	grip.C0 = CFrame.new(0, -0.8, -1)
	grip.Parent = musket

	if option == "A" then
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
		local shirt = Instance.new("Shirt")
		shirt.ShirtTemplate = Rigs.SHIRT_TEMPLATE
		shirt.Parent = model
		local pants = Instance.new("Pants")
		pants.PantsTemplate = Rigs.PANTS_TEMPLATE
		pants.Parent = model
	else
		local controller = Instance.new("AnimationController")
		controller.Parent = model
		Instance.new("Animator").Parent = controller
	end

	model.PrimaryPart = root
	model.Parent = parent
	return { model = model, parts = { root }, joints = joints }
end

-- Option C: offsets from the soldier's torso-center CFrame, in build order.
local C_PARTS: { { name: string, size: Vector3, offset: CFrame, color: "coat" | "trousers" | "skin" | "musket" } } = {
	{ name = "Torso", size = Vector3.new(2, 2, 1), offset = CFrame.new(), color = "coat" },
	{ name = "Head", size = Vector3.new(2, 1, 1), offset = CFrame.new(0, 1.5, 0), color = "skin" },
	{ name = "Right Arm", size = Vector3.new(1, 2, 1), offset = CFrame.new(1.5, 0, 0), color = "coat" },
	{ name = "Left Arm", size = Vector3.new(1, 2, 1), offset = CFrame.new(-1.5, 0, 0), color = "coat" },
	{ name = "Right Leg", size = Vector3.new(1, 2, 1), offset = CFrame.new(0.5, -2, 0), color = "trousers" },
	{ name = "Left Leg", size = Vector3.new(1, 2, 1), offset = CFrame.new(-0.5, -2, 0), color = "trousers" },
	{ name = "Musket", size = Vector3.new(0.2, 0.2, 4.5), offset = CFrame.new(1.5, -0.8, -1), color = "musket" },
}

local function buildParts(look: Look, parent: Instance): Soldier
	local model = Instance.new("Model")
	model.Name = "SoldierC"
	local parts: { BasePart } = {}
	for _, spec in C_PARTS do
		local color = if spec.color == "musket"
			then MUSKET_COLOR
			elseif spec.color == "skin" then look.skin
			elseif spec.color == "trousers" then look.trousers
			else look.coat
		local part = newPart(spec.name, spec.size, color, true)
		if spec.name == "Head" then
			addHeadMesh(part)
		end
		part.Parent = model
		table.insert(parts, part)
	end
	model.Parent = parent
	return { model = model, parts = parts, joints = {} }
end

function Rigs.build(option: Option, look: Look, parent: Instance): Soldier
	if option == "C" then
		return buildParts(look, parent)
	end
	return buildJointed(option, look, parent)
end

-- Limb swing for option C: rotate about the shoulder or hip, which sits 1 stud above the limb center.
local function swingAbout(offset: CFrame, angle: number): CFrame
	return offset * CFrame.new(0, 1, 0) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -1, 0)
end

--[[
	Queues one soldier for this frame's BulkMoveTo. cf is the torso center in world space.
	swing is the march angle in radians for near soldiers, or nil for no pose change.
]]
function Rigs.queue(
	option: Option,
	soldier: Soldier,
	cf: CFrame,
	swing: number?,
	partsOut: { BasePart },
	cframesOut: { CFrame }
)
	if option ~= "C" then
		table.insert(partsOut, soldier.parts[1])
		table.insert(cframesOut, cf)
		if swing then
			local joints = soldier.joints
			joints[1].Transform = CFrame.Angles(0, 0, swing * 0.6)
			joints[2].Transform = CFrame.Angles(0, 0, swing * 0.6)
			joints[3].Transform = CFrame.Angles(0, 0, -swing)
			joints[4].Transform = CFrame.Angles(0, 0, -swing)
		end
		return
	end
	local parts = soldier.parts
	for i, spec in C_PARTS do
		local offset = spec.offset
		if swing and i >= 3 and i <= 6 then
			-- Right arm and left leg swing together, then the other pair.
			local sign = if i == 3 or i == 6 then 1 else -1
			local scale = if i <= 4 then 0.6 else 1
			offset = swingAbout(offset, swing * sign * scale)
		end
		table.insert(partsOut, parts[i])
		table.insert(cframesOut, cf * offset)
	end
end

function Rigs.destroy(soldier: Soldier)
	soldier.model:Destroy()
end

return Rigs
