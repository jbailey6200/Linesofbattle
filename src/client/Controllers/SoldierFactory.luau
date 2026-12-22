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

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoldierFactory = {}

--[[
	Uniform and hat (first pass, before the customizer): the free EddieOff1c1al uniforms are 3D mesh
	pieces on each limb, not classic Shirt/Pants templates (docs/asset-intake-results.md), so a coat is
	a set of pieces welded to the rig's limbs, its main colour re-tinted to the side's coat colour.
	Hats weld at the head's HatAttachment. Detail costs parts (about 17 pieces a coat), so the
	renderer will limit it to near soldiers once the phone numbers are in; for now every rig wears it.
]]
SoldierFactory.DETAIL = true
-- Drawn soldiers are a little smaller than a Roblox character, so files 2.5 studs apart (the Sim's
-- spacing) show clear gaps between the men instead of a wall of bodies (Jeremy Dec 21).
SoldierFactory.SCALE = 1
local SIDE_HATS = { "hat_shako_stovepipe", "hat_shako_stovepipe" } -- line infantry: shakos (Jeremy Dec 21)
local BEARER_HAT = "hat_bicorne_athwart"
-- Coat cuts from the uniform packs (docs/asset-intake-results.md). Until the customizer (9B) picks
-- one per regiment, each side wears its own cut so the two read apart at a glance.
SoldierFactory.COATS = table.freeze({ "coat_borodino_line", "coat_austrian_line", "coat_swiss_line", "coat_grenadier" })
local SIDE_COATS = { "coat_borodino_line", "coat_austrian_line" }

export type Look = { coat: Color3, trousers: Color3, facings: Color3 }
export type Rig = {
	model: Model,
	root: BasePart,
	parts: { BasePart },
	joints: { Motor6D }, -- right shoulder, left shoulder, right hip, left hip, musket grip
	flagJoints: { Motor6D }, -- a bearer's flag cloth, in segments the renderer waves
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

local function asset(folder: string, name: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local f = assets and assets:FindFirstChild(folder)
	local m = f and f:FindFirstChild(name)
	return if m and m:IsA("Model") then m else nil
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
	local face = Instance.new("Decal")
	face.Name = "face"
	face.Face = Enum.NormalId.Front
	face.Texture = "rbxasset://textures/face.png" -- the classic Roblox face
	face.Parent = byName.Head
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
	-- The musket: the asset intake's flintlock (wpn_musket_early, its stock and barrel meshes only, 2
	-- parts a man), or a plain stick if the asset is missing. Either way its muzzle is the -Z end and
	-- it hangs on its own joint at the right hand (posed with the arms, 8.3): at Transform = identity
	-- it is shouldered, muzzle up, along a hanging arm.
	local source = asset("Weapons", "wpn_musket_early")
	local body = source and source:FindFirstChild("Body") :: BasePart?
	local metal = source and source:FindFirstChild("Metal") :: BasePart?
	local gripAt = body and body:FindFirstChild("RightGripAttachment") :: Attachment?
	local musket: BasePart
	local muzzleZ: number
	local gripC1: CFrame
	if body and gripAt then
		musket = body:Clone()
		for _, c in musket:GetChildren() do
			c:Destroy()
		end
		musket.Name = "Musket"
		musket.Anchored = false
		musket.CanCollide, musket.CanTouch, musket.CanQuery, musket.Massless = false, false, false, true
		gripC1 = gripAt.CFrame
		muzzleZ = -body.Size.Z / 2
		if metal then
			local m = metal:Clone()
			for _, c in m:GetChildren() do
				c:Destroy()
			end
			m.Name = "MusketMetal"
			m.Anchored = false
			m.CanCollide, m.CanTouch, m.CanQuery, m.Massless = false, false, false, true
			local hold = Instance.new("Weld")
			hold.Part0, hold.Part1 = musket, m
			hold.C0 = body.CFrame:ToObjectSpace(metal.CFrame)
			hold.Parent = m
			m.Parent = model
			table.insert(parts, m)
			muzzleZ = math.min(muzzleZ, (body.CFrame:ToObjectSpace(metal.CFrame)).Position.Z - metal.Size.Z / 2)
		end
	else
		musket = newPart("Musket", Vector3.new(0.2, 0.2, 4.5))
		musket.Color = MUSKET_COLOR
		gripC1 = CFrame.new(0, 0, 1.2)
		muzzleZ = -2.25
	end
	local grip = Instance.new("Motor6D")
	grip.Name = "Musket Grip"
	grip.Part0, grip.Part1 = byName["Right Arm"], musket
	grip.C0 = CFrame.new(0, -1, -0.55) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi, 0)
	grip.C1 = gripC1
	grip.Parent = byName["Right Arm"]
	table.insert(joints, grip)
	musket.Parent = model
	table.insert(parts, musket)
	-- A fixed bayonet past the muzzle.
	local bayonet = newPart("Bayonet", Vector3.new(0.08, 0.08, 1.5))
	bayonet.Color = Color3.fromRGB(190, 194, 200)
	bayonet.Material = Enum.Material.Metal
	local fix = Instance.new("Weld")
	fix.Part0, fix.Part1 = musket, bayonet
	fix.C0 = CFrame.new(0, 0.12, muzzleZ - 0.7)
	fix.Parent = bayonet
	bayonet.Parent = model
	table.insert(parts, bayonet)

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
	return { model = model, root = root, parts = parts, joints = joints, flagJoints = {} }
end

-- The default look for a side until the customizer (9B) sends real looks.
function SoldierFactory.sideLook(side: number): Look
	return SIDE_LOOKS[side] or SIDE_LOOKS[1]
end

-- Colours a rig for its regiment and slot (skin from the slot number, so all clients agree).

local function weld(part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame)
	local w = Instance.new("Weld")
	w.Name = "DetailWeld"
	w.Part0, w.Part1 = part0, part1
	w.C0, w.C1 = c0, c1
	w.Parent = part1
end

-- The coat colour of a template: the most common colour among its torso pieces.
local function mainColour(template: Model): Color3?
	local torso = template:FindFirstChild("Torso")
	if torso == nil then
		return nil
	end
	local counts: { [string]: { c: Color3, n: number } } = {}
	for _, p in torso:GetChildren() do
		if p:IsA("BasePart") then
			local key = p.BrickColor.Name
			counts[key] = counts[key] or { c = p.Color, n = 0 }
			counts[key].n += 1
		end
	end
	local best: { c: Color3, n: number }? = nil
	for _, v in counts do
		if best == nil or v.n > best.n then
			best = v
		end
	end
	return if best then best.c else nil
end

local function clearDetail(rig: Rig)
	local d = rig.model:FindFirstChild("Detail")
	if d then
		d:Destroy()
	end
end

-- Coat pieces and a hat on a rig (replaces any it already wears).
function SoldierFactory.attachDetail(rig: Rig, look: Look, hatName: string, coatName: string?)
	clearDetail(rig)
	local holder = Instance.new("Model")
	holder.Name = "Detail"
	holder.Parent = rig.model
	local byName: { [string]: BasePart } = {}
	for _, p in rig.parts do
		byName[p.Name] = p
	end
	local coat = asset("Coats", coatName or SIDE_COATS[1])
	if coat then
		local main = mainColour(coat)
		for _, limb in coat:GetChildren() do
			-- Only the coat's body (lapels, turnbacks, buttons): the arm and leg pieces bulked the man
			-- into a box, so arms and legs stay the plain Roblox body in the coat colour.
			local target = if limb.Name == "Torso" then byName[limb.Name] else nil
			if target then
				for _, piece in limb:GetChildren() do
					if piece:IsA("BasePart") then
						local p = piece:Clone()
						if main and p.BrickColor.Name == BrickColor.new(main).Name then
							p.Color = look.coat
						end
						p.Parent = holder
						weld(target, p, piece.CFrame, CFrame.identity)
					end
				end
			end
		end
	end
	local hat = asset("Hats", hatName)
	local head = byName.Head
	if hat and head then
		local h = hat:Clone()
		local handle = h.PrimaryPart
		local att = handle and handle:FindFirstChild("HatAttachment") :: Attachment?
		if handle and att then
			for _, part in h:GetChildren() do
				part.Parent = holder
			end
			weld(head, handle, CFrame.new(0, 0.85, 0), att.CFrame) -- sits above the brow: the face shows
		end
		h:Destroy()
	end
end

--[[
	Faces (Jeremy Dec 21): every man keeps the classic Roblox face, and most wear a moustache from a
	small set (handlebar, walrus, thin, with sideburns, or clean-shaven) in one of a few hair colours.
	Picked from the slot with a different stride than the skin tone, so the two never repeat in step
	along the line and every client sees the same men. One to three tiny parts per man, on the head's
	front below the hat brim.
]]
local HAIR = {
	Color3.fromRGB(40, 28, 20),
	Color3.fromRGB(78, 52, 32),
	Color3.fromRGB(120, 84, 48),
	Color3.fromRGB(160, 118, 66),
	Color3.fromRGB(110, 104, 98),
	Color3.fromRGB(150, 64, 36),
}
type Piece = { size: Vector3, at: Vector3 }
-- Free Creator Store moustaches (scripts: none; logged in docs/asset-candidates.md), drawn as a
-- SpecialMesh on one small part placed by the asset's FaceCenterAttachment, tinted per man.
type MeshStyle = { mesh: string, texture: string, attach: Vector3 }
local MESH_LARGE: MeshStyle = { -- "Large Mustache" by TheCactusOverlord (15372617280)
	mesh = "rbxassetid://15372482767",
	texture = "rbxassetid://15372482823",
	attach = Vector3.new(0.011, 0.109, 0.599),
}
local MESH_FANCY: MeshStyle = { -- "Mustache" by The_ChickenMan08 (15059784032)
	mesh = "rbxassetid://15059729581",
	texture = "",
	attach = Vector3.new(-0.015, 0.059, -0.624),
}
type Style = { pieces: { Piece }, mesh: MeshStyle? }
local MOUSTACHES: { Style } = {
	{ pieces = {} }, -- clean-shaven
	{ pieces = {}, mesh = MESH_LARGE }, -- big walrus
	{ pieces = { { size = Vector3.new(0.7, 0.12, 0.08), at = Vector3.new(0, -0.18, -0.6) } } }, -- thin
	{ pieces = {}, mesh = MESH_FANCY }, -- curled
	{ -- with sideburns (no free piece fitted: simple parts)
		pieces = {
			{ size = Vector3.new(0.7, 0.16, 0.08), at = Vector3.new(0, -0.18, -0.6) },
			{ size = Vector3.new(0.12, 0.5, 0.3), at = Vector3.new(0.58, 0.05, -0.3) },
			{ size = Vector3.new(0.12, 0.5, 0.3), at = Vector3.new(-0.58, 0.05, -0.3) },
		},
	},
	{ pieces = {} }, -- clean-shaven
	{ pieces = {}, mesh = MESH_LARGE },
}

local function attachMoustache(rig: Rig, slot: number)
	local holder = rig.model:FindFirstChild("Detail")
	local head = rig.model:FindFirstChild("Head") :: BasePart?
	if holder == nil or head == nil then
		return
	end
	local style = MOUSTACHES[(slot * 5 + 3) % #MOUSTACHES + 1]
	local hair = HAIR[(slot * 7 + 2) % #HAIR + 1]
	for _, piece in style.pieces do
		local p = newPart("Moustache", piece.size)
		p.Color = hair
		p.CastShadow = false
		p.Parent = holder
		weld(head, p, CFrame.new(piece.at), CFrame.identity)
	end
	local m = style.mesh
	if m then
		local p = newPart("Moustache", Vector3.new(1, 1, 1))
		p.Color = hair
		p.CastShadow = false
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = m.mesh
		mesh.TextureId = m.texture
		mesh.VertexColor = Vector3.new(hair.R, hair.G, hair.B) * 2.2 -- tint a textured one too
		mesh.Parent = p
		p.Parent = holder
		weld(head, p, CFrame.new(-m.attach), CFrame.identity)
	end
end

-- A bearer's flag: a tall pole at his right shoulder and a large cloth in three hinged segments in
-- the side's colour with a pale stripe (waved by RegimentView). Lives in Detail, so a re-dress clears it.
local function attachFlag(rig: Rig, look: Look)
	table.clear(rig.flagJoints)
	local holder = rig.model:FindFirstChild("Detail")
	local torso = rig.model:FindFirstChild("Torso") :: BasePart?
	if holder == nil or torso == nil then
		return
	end
	local pole = newPart("FlagPole", Vector3.new(0.25, 13, 0.25))
	pole.Color = Color3.fromRGB(70, 52, 36)
	pole.Parent = holder
	weld(torso, pole, CFrame.new(1.25, 3.5, -0.2), CFrame.identity)
	local finial = newPart("FlagFinial", Vector3.new(0.5, 0.7, 0.5))
	finial.Color = Color3.fromRGB(212, 178, 92)
	finial.Material = Enum.Material.Metal
	finial.Parent = holder
	weld(pole, finial, CFrame.new(0, 6.85, 0), CFrame.identity)
	local prev: BasePart = pole
	local prevOffset = CFrame.new(0, 4.9, 0)
	local segment = 1.5
	for k = 1, 3 do
		local cloth = newPart("FlagCloth", Vector3.new(segment, 2.9, 0.06))
		cloth.Color = if k == 2 then look.coat:Lerp(Color3.new(1, 1, 1), 0.75) else look.coat
		cloth.Material = Enum.Material.SmoothPlastic
		cloth.Parent = holder
		local hinge = Instance.new("Motor6D")
		hinge.Name = `FlagHinge{k}`
		hinge.Part0, hinge.Part1 = prev, cloth
		hinge.C0 = prevOffset
		hinge.C1 = CFrame.new(-segment / 2, 0, 0)
		hinge.Parent = cloth
		table.insert(rig.flagJoints, hinge)
		prev, prevOffset = cloth, CFrame.new(segment / 2, 0, 0)
	end
end

function SoldierFactory.dress(rig: Rig, look: Look, slot: number, bearer: boolean, side: number?)
	rig.model:ScaleTo(1) -- dress at full size, then shrink everything together
	local skin = SKINS[(slot - 1) % #SKINS + 1]
	for _, p in rig.parts do
		local name = p.Name
		if name == "Head" then
			p.Color = skin
		elseif name == "Torso" or name == "Right Arm" or name == "Left Arm" then
			p.Color = look.coat
		elseif name == "Right Leg" or name == "Left Leg" then
			p.Color = look.trousers
		end
	end
	if SoldierFactory.DETAIL then
		SoldierFactory.attachDetail(
			rig,
			look,
			if bearer then BEARER_HAT else SIDE_HATS[side or 1] or SIDE_HATS[1],
			SIDE_COATS[side or 1] or SIDE_COATS[1]
		)
	end
	if bearer then
		attachFlag(rig, look)
	else
		table.clear(rig.flagJoints)
	end
	attachMoustache(rig, slot)
	rig.model:ScaleTo(SoldierFactory.SCALE)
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
