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

local ArmsKit = require(script.Parent.Parent.Render.ArmsKit)
local AnimConfig = require(script.Parent.Parent.Render.Anim.AnimConfig)
ReplicatedStorage:WaitForChild("Shared", 10)
local Arms = require(ReplicatedStorage.Shared.Config.Arms)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local FlagEmblems = require(ReplicatedStorage.Shared.Config.FlagEmblems)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local People = require(ReplicatedStorage.Shared.Config.People)
local HandClips = require(script.Parent.Parent.Render.Anim.HandClips)
local KeyClips = require(script.Parent.Parent.Render.Anim.KeyClips)
local UIConfig = require(script.Parent.Parent.UI.UIConfig)
local UniformAssets = require(ReplicatedStorage.Shared.Config.UniformAssets)
local UniformKit = require(script.Parent.Parent.Render.UniformKit)

local SoldierFactory = {}

--[[
	Uniform and hat (first pass, before the customizer): the free EddieOff1c1al uniforms are 3D mesh
	pieces on each limb, not classic Shirt/Pants templates (docs/asset-intake-results.md), so a coat is
	a set of pieces welded to the rig's limbs, its main colour re-tinted to the side's coat colour.
	Hats weld at the head's HatAttachment. Detail costs parts (about 17 pieces a coat), so the
	renderer will limit it to near soldiers once the phone numbers are in; for now every rig wears it.
]]
SoldierFactory.DETAIL = true
-- The painted, dyeable uniform test (Dec 23, tools/uniforms): foot soldiers wear one Shirt and one
-- Pants picture over body parts in their colours and keep only the shako's six pieces, about 28
-- parts a man instead of 73. Off by default; build/lines-uniform.rbxl turns it on (Workspace
-- attribute FlatUniforms). Uploaded private for the test (Jeremy's yes, Dec 23).
SoldierFactory.FLAT = false
-- The new uniform set (UIConfig.NEW_UNIFORMS, read again in start from the Workspace attribute
-- NewUniforms): every man on the R15 body, on foot or mounted, wears a coat cut's pictures and
-- Render/UniformKit pieces.
SoldierFactory.NEW = UIConfig.NEW_UNIFORMS
SoldierFactory.BOTS_LIGHTER = UIConfig.BOTS_LIGHTER
SoldierFactory.FLAT_SHIRT = "rbxassetid://119807124804028" -- tools/uniforms/out/shirt-line-infantry.png
SoldierFactory.FLAT_PANTS = "rbxassetid://95123242625281" -- tools/uniforms/out/pants-line-infantry.png
-- coat, facings, trousers, hat felt, hat trim and cords, plume (render_sample.py LOOKS[1] and [2]).
SoldierFactory.FLAT_LOOKS = {
	{ { 176, 34, 38 }, { 38, 88, 60 }, { 206, 206, 204 }, { 34, 34, 37 }, { 236, 234, 226 }, { 38, 88, 56 } },
	{ { 44, 60, 122 }, { 190, 38, 42 }, { 232, 230, 222 }, { 34, 34, 37 }, { 200, 40, 44 }, { 200, 40, 44 } },
}
-- Light infantry (Dec 23): the same uniform in dark rifle green, plume to match, so a light regiment
-- is told apart at a glance; facings and trim keep the side's colour (red army red, blue army blue).
SoldierFactory.FLAT_LIGHT_LOOKS = {
	{ { 36, 66, 44 }, { 176, 34, 38 }, { 62, 64, 60 }, { 26, 28, 27 }, { 176, 34, 38 }, { 30, 74, 40 } },
	{ { 36, 66, 44 }, { 44, 60, 122 }, { 62, 64, 60 }, { 26, 28, 27 }, { 60, 80, 150 }, { 30, 74, 40 } },
}
SoldierFactory.BEARER_ARM = 0.6 -- radians a bearer's right arm is raised forward to hold the pole
-- Drawn soldiers are a little smaller than a Roblox character, so files 2.5 studs apart (the Sim's
-- spacing) show clear gaps between the men instead of a wall of bodies (Jeremy Dec 21).
SoldierFactory.SCALE = 1
local SIDE_HATS = { "hat_shako_stovepipe", "hat_shako_stovepipe" } -- line infantry: shakos (Jeremy Dec 21)
local BEARER_HAT = "hat_bicorne_athwart"
-- Coat cuts from the uniform packs (docs/asset-intake-results.md). Until the customizer (9B) picks
-- one per regiment, each side wears its own cut so the two read apart at a glance.
SoldierFactory.COATS = table.freeze({ "coat_borodino_line", "coat_austrian_line", "coat_swiss_line", "coat_grenadier" })
local SIDE_COATS = { "coat_borodino_line", "coat_austrian_line" }
-- Cuts whose body already carries white crossbelts: no code-built belts on top of them.
local COAT_HAS_BELTS = { coat_swiss_line = true, coat_grenadier = true, coat_austrian_line = true }
-- R4 part budget: at most this many coat pieces (the biggest; buttons and tiny trim go), and the
-- shako's two tiniest bits (the battalion dot and the raised chinstrap) are left off.
local COAT_PIECES = 6
local COAT_PIECES_R15 = 2 -- R15 has more body parts of its own (about 30 a man in all)
local HAT_SKIP = { BattalionDot = true, ChinstrapUp = true }

export type Look = { coat: Color3, trousers: Color3, facings: Color3 }
-- A player's own look (docs/lobby-panels.md "Unit designer"), from a saved Looks/LookRules look by
-- SoldierFactory.custom: the uniform's cut and dyes, a hat,
-- and the regiment's flag. Worn the same in battle, in the designer's preview and outside the tent.
export type Flag = { pattern: string, colours: { Color3 }, emblem: string, emblemColour: Color3 }
export type Custom = {
	coat: Color3,
	facings: Color3,
	trousers: Color3,
	felt: Color3,
	trim: Color3,
	plume: Color3,
	hatAsset: string?, -- Assets/Hats model in place of the shako
	plumed: boolean, -- the hat keeps the shako's plume
	flag: Flag,
	-- The new uniform set: the coat cut (Config/UniformAssets.coats), the Config/UniformKit
	-- items worn (hat, skirts, extras) and a colour per look slot (Catalog.SLOTS).
	cut: string?,
	kit: { string },
	colours: { [string]: Color3 },
	arms: ArmsKit.Carried?, -- what his regiment carries (Config/Arms ids); nil: his unit's first of each
	face: People.Face?, -- a character's own (Config/People); nil: the slot's
}
export type Rig = {
	model: Model,
	root: BasePart,
	parts: { BasePart },
	-- R6: right shoulder, left shoulder, right hip, left hip, musket grip.
	-- R15: right shoulder, left shoulder, musket grip (the legs belong to the Animator).
	joints: { Motor6D },
	flagJoints: { Motor6D }, -- a bearer's flag cloth, in segments the renderer waves
	r15: boolean, -- the default Roblox R15 body (else the R6 fallback)
	elbows: { Motor6D }, -- R15: right elbow, right wrist, left elbow, left wrist
	tracks: { [string]: AnimationTrack }, -- R15: Roblox's own idle, walk and run
	mounted: boolean?, -- cavalry: on a horse (musket stowed, sabre out)
	sabreGrip: Motor6D?, -- cavalry: the sabre's (or lance's) joint from the right hand
	pistolGrip: Motor6D?, -- a pistol's joint from the right hand (SoldierFactory.sidearm)
	hand: HandClips.Hand?, -- on foot with an infantry sabre: drawing it or sheathing it
	sling: ArmsKit.Sling?, -- his musket on its way to his back
	disarmed: boolean?, -- serving a gun: his musket put by
	sidearm: string?, -- the pistol in his hand (Config/ArmsKit id), his other weapon stowed
	oldGrip: CFrame, -- the grip on the old musket, which the clips were made for (ArmsKit)
	rodBase: CFrame?, -- turns a place on the old musket into one on the musket he carries now
	carried: ArmsKit.Carried?,
	gait: string, -- the track playing ("" none)
	arms: { rs: number, ls: number, m: number, busy: boolean }?, -- this frame's arm pose (R15)
	rest: number?, -- frames left to put his joints back to standing after his tracks stop (R15)
	clip: any?, -- round 3: the clip he plays (SoldierFactory.playClip), its blend and motors
}

local BATCH = 100
local SKINS = {
	Color3.fromRGB(234, 192, 158), -- natural tones only: no chalk white (Dec 21)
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

-- The body: a copy of the genuine Roblox R6 character the server builds once from a default
-- HumanoidDescription (ReplicatedStorage.SoldierTemplate, MapService), or, if it isn't there, the
-- same standard R6 assembled here (same parts, sizes, joints and head).
local function body(): (Model, { [string]: BasePart }, { Motor6D })
	local template = ReplicatedStorage:FindFirstChild("SoldierTemplate")
	if template and template:IsA("Model") then
		local model = template:Clone()
		model.Name = "Soldier"
		local byName: { [string]: BasePart } = {}
		for _, d in model:GetChildren() do
			if d:IsA("BasePart") then
				d.CanCollide, d.CanTouch, d.CanQuery, d.Massless = false, false, false, true
				d.Anchored = false
				byName[d.Name] = d
			elseif not d:IsA("Humanoid") and not d:IsA("Shirt") and not d:IsA("Pants") then
				d:Destroy() -- scripts, accessories, body colours (we colour per man)
			end
		end
		local root = byName.HumanoidRootPart
		local head: BasePart? = byName.Head
		if root and byName.UpperTorso and head then
			-- The default R15 body: keep its own face decal (the standard Roblox face).
			root.Anchored = true
			root.Transparency = 1
			local found: { [string]: Motor6D } = {}
			for _, d in model:GetDescendants() do
				if d:IsA("Motor6D") then
					found[d.Name] = d
				end
			end
			local joints: { Motor6D } = {}
			for _, name in { "RightShoulder", "LeftShoulder" } do
				local j = found[name]
				if j then
					table.insert(joints, j)
				end
			end
			if #joints == 2 and byName.RightHand then
				return model, byName, joints
			end
		end
		if root and byName.Torso and head then
			root.Anchored = true
			root.Transparency = 1
			local found: { [string]: Motor6D } = {}
			for _, d in model:GetDescendants() do
				if d:IsA("Motor6D") then
					found[d.Name] = d
				end
			end
			local joints: { Motor6D } = {}
			for _, name in { "Right Shoulder", "Left Shoulder", "Right Hip", "Left Hip" } do
				local j = found[name]
				if j then
					table.insert(joints, j)
				end
			end
			if #joints == 4 then
				if head:FindFirstChildOfClass("Decal") == nil then
					local face = Instance.new("Decal")
					face.Name = "face"
					face.Texture = "rbxasset://textures/face.png"
					face.Parent = head
				end
				return model, byName, joints
			end
		end
		model:Destroy()
	end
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
	for _, p in byName do
		p.Parent = model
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
	return model, byName, joints
end

--[[
	Roblox's own R15 animations (the ones the default Animate script plays). Always these, never the local
	player's own (Jeremy Dec 24: "it looks like everyone lost their walking and running animation"): a
	mounted officer is an R6 body, whose walk doesn't move these legs, and an avatar may wear a silly one.
]]
local ANIMS: { [string]: string } =
	{ idle = "rbxassetid://507766388", walk = "rbxassetid://913402848", run = "rbxassetid://913376220" }
SoldierFactory.ANIM_SPEED = { walk = 8, run = 16 } :: { [string]: number } -- studs/s each cycle covers at speed 1 (tuned in play)

local function build(): Rig
	local model, byName, joints = body()
	local r15 = byName.UpperTorso ~= nil
	local root = byName.HumanoidRootPart
	local parts: { BasePart } = {}
	for _, p in byName do
		table.insert(parts, p)
	end
	-- The musket: the asset intake's flintlock (wpn_musket_early, its stock and barrel meshes only, 2
	-- parts a man), or a plain stick if the asset is missing. Either way its muzzle is the -Z end and
	-- it hangs on its own joint at the right hand (posed with the arms, 8.3): at Transform = identity
	-- it is shouldered, muzzle up, along a hanging arm.
	local source = asset("Weapons", "wpn_musket_early")
	local stock = source and source:FindFirstChild("Body") :: BasePart?
	local metal = source and source:FindFirstChild("Metal") :: BasePart?
	local gripAt = stock and stock:FindFirstChild("RightGripAttachment") :: Attachment?
	local tip = source and source:FindFirstChild("g") :: BasePart? -- the small part at the muzzle
	local musket: BasePart
	local muzzle: Vector3? = nil -- the muzzle point in the stock's space, when the asset gives it
	local muzzleZ: number
	local gripC1: CFrame
	if stock and gripAt then
		musket = stock:Clone()
		for _, c in musket:GetChildren() do
			c:Destroy()
		end
		musket.Name = "Musket"
		musket.Anchored = false
		musket.CanCollide, musket.CanTouch, musket.CanQuery, musket.Massless = false, false, false, true
		gripC1 = gripAt.CFrame
		muzzleZ = -stock.Size.Z / 2
		if tip then
			muzzle = stock.CFrame:ToObjectSpace(tip.CFrame).Position
		end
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
			hold.C0 = stock.CFrame:ToObjectSpace(metal.CFrame)
			hold.Parent = m
			m.Parent = model
			table.insert(parts, m)
			muzzleZ = math.min(muzzleZ, (stock.CFrame:ToObjectSpace(metal.CFrame)).Position.Z - metal.Size.Z / 2)
		end
	else
		musket = newPart("Musket", Vector3.new(0.2, 0.2, 4.5))
		musket.Color = MUSKET_COLOR
		gripC1 = CFrame.new(0, 0, 1.2)
		muzzleZ = -2.25
	end
	-- Round 3 animations (KeyClips): the musket at the clips' scale (0.82, so a man can load it),
	-- with its metal, grip point and muzzle scaled alike.
	local mscale = if r15 then KeyClips.MUSKET_SCALE else 1
	if mscale ~= 1 then
		musket.Size *= mscale
		gripC1 = CFrame.new(gripC1.Position * mscale) * gripC1.Rotation
		muzzleZ *= mscale
		if muzzle then
			muzzle *= mscale
		end
		local m = model:FindFirstChild("MusketMetal") :: BasePart?
		if m then
			m.Size *= mscale
			local hold = m:FindFirstChildOfClass("Weld")
			if hold then
				hold.C0 = CFrame.new(hold.C0.Position * mscale) * hold.C0.Rotation
			end
		end
	end
	local grip = Instance.new("Motor6D")
	grip.Name = "Musket Grip"
	-- In the right hand (R15) or at the end of the right arm (R6), the musket along the arm.
	local hand = if r15 then byName.RightHand else byName["Right Arm"]
	local gripY = if r15 then 0 else -1
	grip.Part0, grip.Part1 = hand, musket
	-- R15: through the middle of the fist; R6: at the front of the arm's end.
	grip.C0 = CFrame.new(0, gripY, if r15 then 0 else -0.55)
		* CFrame.Angles(-math.pi / 2, 0, 0)
		* CFrame.Angles(0, math.pi, 0)
	grip.C1 = gripC1
	grip.Parent = hand
	table.insert(joints, grip)
	musket.Parent = model
	table.insert(parts, musket)
	-- A fixed bayonet past the muzzle.
	local bayonet = newPart("Bayonet", Vector3.new(0.08, 0.08, 1.5 * mscale))
	bayonet.Color = Color3.fromRGB(190, 194, 200)
	bayonet.Material = Enum.Material.Metal
	local fix = Instance.new("Weld")
	fix.Part0, fix.Part1 = musket, bayonet
	-- On the end of the barrel: from the asset's muzzle point, else the stick's end.
	local at = if muzzle
		then muzzle + Vector3.new(0, -0.06, -0.7 * mscale)
		else Vector3.new(0, 0.12, muzzleZ - 0.7 * mscale)
	fix.C0 = CFrame.new(at)
	fix.Parent = bayonet
	bayonet.Parent = model
	table.insert(parts, bayonet)
	if r15 then
		-- The ramrod (shown only while a clip has it out) and a paper cartridge in the right hand.
		local rod = newPart("Ramrod", Vector3.new(0.05, 0.05, KeyClips.ROD_LENGTH))
		rod.Color = Color3.fromRGB(150, 154, 160)
		rod.Material = Enum.Material.Metal
		rod.Transparency = 1
		local rodWeld = Instance.new("Weld")
		rodWeld.Name = "RamrodWeld"
		rodWeld.Part0, rodWeld.Part1 = musket, rod
		rodWeld.Parent = rod
		rod.Parent = model
		local cart = newPart("Cartridge", Vector3.new(0.14, 0.14, 0.38))
		cart.Color = Color3.fromRGB(236, 228, 206)
		cart.Transparency = 1
		local cartWeld = Instance.new("Weld")
		cartWeld.Part0, cartWeld.Part1 = hand, cart
		cartWeld.C0 = CFrame.new(0, -0.2, -0.1)
		cartWeld.Parent = cart
		cart.Parent = model
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid") or Instance.new("Humanoid")
	humanoid.RigType = if r15 then Enum.HumanoidRigType.R15 else Enum.HumanoidRigType.R6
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
	if model:FindFirstChildOfClass("Shirt") == nil then
		Instance.new("Shirt").Parent = model
	end
	if model:FindFirstChildOfClass("Pants") == nil then
		Instance.new("Pants").Parent = model
	end
	model.PrimaryPart = root
	local elbows: { Motor6D } = {}
	local tracks: { [string]: AnimationTrack } = {}
	if r15 then
		for _, name in { "RightElbow", "RightWrist", "LeftElbow", "LeftWrist" } do
			local j = model:FindFirstChild(name, true)
			if j and j:IsA("Motor6D") then
				table.insert(elbows, j)
			end
		end
		local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = humanoid
		-- Tracks load on first use (SoldierFactory.gait): an Animator can only load once the rig
		-- is in the game, and a new rig isn't yet.
	end
	return {
		model = model,
		root = root,
		parts = parts,
		joints = joints,
		flagJoints = {},
		r15 = r15,
		elbows = elbows,
		tracks = tracks,
		gait = "",
		arms = nil,
		oldGrip = gripC1,
	}
end

-- Plays one of the man's Roblox animations ("idle", "walk", "run", or "" for none) at `rate`.
local function loadTracks(rig: Rig)
	local humanoid = rig.model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator == nil or not rig.model:IsDescendantOf(game) then
		return
	end
	for name, id in ANIMS do
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		local ok, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if ok and track then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Core
			rig.tracks[name] = track
		end
	end
end

local resting: { Rig } = {} -- men whose joints go back to standing (gait "", applyArms)
function SoldierFactory.gait(rig: Rig, name: string, rate: number)
	if not rig.r15 then
		return
	end
	if name ~= "" and next(rig.tracks) == nil then
		loadTracks(rig)
	end
	if rig.gait ~= name then
		local old = rig.tracks[rig.gait]
		if old then
			old:Stop(if name == "" then 0 else 0.2)
		end
		if name == "" then
			-- No animation for him now (too far, hidden, dead): his joints go back to standing (feet
			-- together, arms down) instead of keeping the last frame mid-stride. The Animator still
			-- writes that last frame on its next step after a Stop, so this is done after it, in
			-- the PreSimulation pass, for a few frames (resting below).
			if rig.rest == nil then
				table.insert(resting, rig)
			end
			rig.rest = 3
		end
		local new = rig.tracks[name]
		if new then
			new:Play(0.2)
		end
		rig.gait = name
	end
	local track = rig.tracks[name]
	if track then
		track:AdjustSpeed(rate)
	end
end

--[[
	The musket arms over Roblox's animations (R15). The renderer sets rig.arms each frame for the men
	it poses; this writes them after the Animator has written its frame (PreSimulation, as Roblox's
	own Animator example does), so the shouldered, aimed or firing musket wins over the walk's arm
	swing while the legs keep the walk. Angles are the Poses ones: rs and -ls swing the arms forward.
]]
--[[
	Round 3 (KeyClips, AnimConfig): a near man plays a clip. playClip samples it at u, blends from
	whatever he showed before over AnimConfig.BLEND seconds, and queues the joints; they are written
	in the PreSimulation pass (applyArms), after the Animator, so a marching man's walk keeps his
	legs while the clip drives the body above (upperOnly). The motors are looked up once per rig.
	clipOff hides the ramrod and cartridge and lets the old poses take over again.
]]
local LEG_JOINTS: { [string]: boolean } = {
	Root = true,
	RightHip = true,
	RightKnee = true,
	RightAnkle = true,
	LeftHip = true,
	LeftKnee = true,
	LeftAnkle = true,
}
-- Shoulder arms on the march: the left arm swings with Roblox's walk (only the musket arm is held).
local FREE_ON_MARCH: { [string]: boolean } = { LeftShoulder = true, LeftElbow = true, LeftWrist = true }
local RIDER_LEGS: { [string]: CFrame } = {
	RightHip = CFrame.fromAxisAngle(Vector3.new(0.95, 0, 0.37).Unit, math.rad(38)),
	LeftHip = CFrame.fromAxisAngle(Vector3.new(0.95, 0, -0.37).Unit, math.rad(38)),
	RightKnee = CFrame.Angles(math.rad(-46), 0, 0),
	LeftKnee = CFrame.Angles(math.rad(-46), 0, 0),
	RightAnkle = CFrame.Angles(math.rad(10), 0, 0),
	LeftAnkle = CFrame.Angles(math.rad(10), 0, 0),
}
local clipped: { Rig } = {}
local sampled: { CFrame } = {}

local function clipMotors(rig: Rig): { Motor6D? }
	local state = rig.clip
	if state and state.motors then
		return state.motors
	end
	local motors: { Motor6D? } = {}
	for j, jointName in KeyClips.JOINTS do
		local m = rig.model:FindFirstChild(jointName, true)
		motors[j] = if m and m:IsA("Motor6D") then m else nil
	end
	return motors
end

-- What a rider plays for one of the sabre's clips: the same with a lance, if that is what he carries.
function SoldierFactory.riderClip(rig: Rig, name: string): string
	local blade = rig.carried and rig.carried.blade
	if blade and string.sub(blade, 1, 6) == "lance_" and string.sub(name, 1, 5) == "ride_" then
		return "lance_" .. string.sub(name, 6)
	end
	return name
end

-- The joint a one-handed clip moves.
local function handGrip(rig: Rig, name: string): Motor6D?
	if KeyClips.isHand(name) then
		local grip = ArmsKit.hand(rig.model)
		return if grip and grip.Enabled then grip else nil
	end
	return if KeyClips.isPistol(name) then rig.pistolGrip else rig.sabreGrip
end

-- The rig's clip player, made the first time it plays one.
local function clipState(rig: Rig): any
	local state = rig.clip
	if state == nil then
		state = {
			motors = clipMotors(rig),
			name = "",
			changedAt = -math.huge,
			from = {},
			out = {},
			rod = rig.model:FindFirstChild("Ramrod"),
			cart = rig.model:FindFirstChild("Cartridge"),
			queued = false,
			sabreFrom = CFrame.identity,
		}
		rig.clip = state
	end
	return state
end

-- An infantry sabre drawn or put back, blending from where it and his musket are.
local function drawHand(rig: Rig, out: boolean, now: number)
	local from, sling = ArmsKit.draw(rig.model, out)
	rig.sling = sling
	if from then
		local state = clipState(rig)
		for j, m in state.motors do
			state.from[j] = if m then m.Transform else CFrame.identity
		end
		state.sabreFrom = from
		state.changedAt = now
	end
end

--[[
	The clip a man on foot plays in place of `name`: if he wears an infantry sabre, its own for a charge and
	hand to hand, and drawing it before and sheathing it after (HandClips).
]]
function SoldierFactory.handClip(rig: Rig, name: string, u: number, now: number): (string, number)
	local grip = ArmsKit.hand(rig.model)
	if grip == nil then
		return name, u
	end
	local hand = rig.hand or HandClips.new()
	rig.hand = hand
	local clip, at, out = HandClips.clip(hand, name, u, now)
	if out ~= grip.Enabled then
		if out then
			clipState(rig).name = clip -- (drawHand sets the blend)
		end
		drawHand(rig, out, now)
	end
	return clip, at
end

function SoldierFactory.playClip(rig: Rig, name: string, u: number, now: number, upperOnly: boolean)
	local state = clipState(rig)
	if state.name ~= name then
		-- Blend from what he shows now (the old pose, or the last clip).
		for j, m in state.motors do
			state.from[j] = if m then m.Transform else CFrame.identity
		end
		local held = handGrip(rig, name)
		state.sabreFrom = if held then held.Transform else CFrame.identity
		state.name = name
		state.changedAt = now
	end
	local rod, cart = KeyClips.sample(name, u, sampled)
	if KeyClips.isRide(name) then
		-- The rider's legs (Dec 22): thigh down and a little forward round the barrel, the lower leg
		-- hanging down the horse's side, heel under the hip, toe forward (the clips' own legs stick
		-- the boot out ahead).
		for j, jointName in KeyClips.JOINTS do
			local leg = RIDER_LEGS[jointName]
			if leg then
				sampled[j] = leg
			end
		end
	end
	local k = math.clamp((now - state.changedAt) / AnimConfig.BLEND, 0, 1)
	local sling = rig.sling
	if sling then
		sling.weld.C0 = sling.from:Lerp(sling.to, k)
		if k >= 1 then
			rig.sling = nil
		end
	end
	local oneHanded = KeyClips.isOneHanded(name)
	local last = #KeyClips.JOINTS
	for j, jointName in KeyClips.JOINTS do
		if oneHanded and j == last then
			-- These clips' last slot is the sabre's, lance's or pistol's grip (the musket is stowed).
			local sabre = handGrip(rig, name)
			if sabre then
				sabre.Transform = if k >= 1 then sampled[j] else state.sabreFrom:Lerp(sampled[j], k)
			end
			state.out[j] = nil
		elseif
			(j == last and rig.mounted)
			or (upperOnly and (LEG_JOINTS[jointName] or (name == "shoulder" and FREE_ON_MARCH[jointName])))
		then
			state.out[j] = nil
		else
			local from: CFrame = state.from[j] or CFrame.identity
			state.out[j] = if k >= 1 then sampled[j] else from:Lerp(sampled[j], k)
		end
	end
	local rodPart = state.rod :: BasePart?
	if rodPart then
		local weld = rodPart:FindFirstChild("RamrodWeld") :: Weld?
		if rod and weld then
			weld.C0 = (rig.rodBase or CFrame.identity) * CFrame.lookAt(rod.centre, rod.centre + rod.axis)
			rodPart.Transparency = 0
		else
			rodPart.Transparency = 1
		end
	end
	local cartPart = state.cart :: BasePart?
	if cartPart then
		cartPart.Transparency = if cart then 0 else 1
	end
	if not state.queued then
		state.queued = true
		table.insert(clipped, rig)
	end
end

--[[
	A gunner's drill (GunClips): the joints as they are to be, in KeyClips.JOINTS order without the
	musket's, blended in from what he showed before. Written after the Animator like the clips.
]]
function SoldierFactory.playJoints(rig: Rig, joints: { CFrame }, now: number)
	local state = clipState(rig)
	if state.name ~= "gun" then
		SoldierFactory.clipOff(rig) -- no ramrod or cartridge
		for j, m in state.motors do
			state.from[j] = if m then m.Transform else CFrame.identity
		end
		state.name = "gun"
		state.changedAt = now
	end
	local k = math.clamp((now - state.changedAt) / AnimConfig.BLEND, 0, 1)
	for j = 1, #KeyClips.JOINTS do
		local to = joints[j]
		local from: CFrame = state.from[j] or CFrame.identity
		state.out[j] = if to == nil then nil elseif k >= 1 then to else from:Lerp(to, k)
	end
	if not state.queued then
		state.queued = true
		table.insert(clipped, rig)
	end
end

-- His musket put by (a man serving a gun), or back in his hands.
function SoldierFactory.disarm(rig: Rig, on: boolean)
	if (rig.disarmed == true) == on then
		return
	end
	rig.disarmed = on
	for _, name in { "Musket", "MusketMetal", "Bayonet" } do
		local p = rig.model:FindFirstChild(name) :: BasePart?
		if p then
			p.Transparency = if on then 1 else 0
		end
	end
end

-- His joints back to standing over the next frames (applyArms), whatever pose a clip left his legs in.
function SoldierFactory.stand(rig: Rig)
	if rig.rest == nil then
		table.insert(resting, rig)
	end
	rig.rest = 3
end

function SoldierFactory.clipOff(rig: Rig)
	local state = rig.clip
	if state == nil or state.name == "" then
		return
	end
	if KeyClips.isScene(state.name) then
		SoldierFactory.stand(rig) -- (a lunge, a fall)
	end
	state.name = ""
	if rig.hand then
		rig.hand = nil -- too far to be seen drawing: the sabre goes straight back
		drawHand(rig, false, 0)
	end
	if state.rod then
		(state.rod :: BasePart).Transparency = 1
	end
	if state.cart then
		(state.cart :: BasePart).Transparency = 1
	end
end

-- Kept for tools and the test scene: one frame of a clip, written at once.
function SoldierFactory.applyClip(rig: Rig, name: string, u: number)
	-- No blend for a single frame: play once to set up, mark the change long past, play again.
	SoldierFactory.playClip(rig, name, u, os.clock(), false)
	local state = rig.clip
	state.changedAt = -math.huge
	SoldierFactory.playClip(rig, name, u, os.clock(), false)
	for j, m in state.motors do
		local cf = state.out[j]
		if m and cf then
			m.Transform = cf
		end
	end
end

local posed: { Rig } = {}
function SoldierFactory.pose(rig: Rig, rs: number, ls: number, m: number, busy: boolean)
	if rig.arms == nil then
		table.insert(posed, rig)
	end
	rig.arms = { rs = rs, ls = ls, m = m, busy = busy }
end

local function applyArms()
	for k = #resting, 1, -1 do
		local rig = resting[k]
		local left = rig.rest or 0
		if rig.gait == "" and left > 0 then
			for _, d in rig.model:GetDescendants() do
				if d:IsA("Motor6D") and d.Name ~= "Musket Grip" and not string.find(d.Name, "FlagHinge") then
					d.Transform = CFrame.identity
				end
			end
			rig.rest = left - 1
		else
			rig.rest = nil
			table.remove(resting, k)
		end
	end
	for _, rig in posed do
		local a = rig.arms
		if a then
			rig.joints[1].Transform = CFrame.Angles(a.rs, 0, 0)
			rig.joints[2].Transform = CFrame.Angles(-a.ls, 0, 0)
			local grip = rig.joints[3]
			if grip then
				grip.Transform = CFrame.Angles(a.m, 0, 0)
			end
			-- The right arm holds the musket straight; the left bends with the walk unless aiming.
			for k = 1, math.min(2, #rig.elbows) do
				rig.elbows[k].Transform = CFrame.identity
			end
			if a.busy then
				for k = 3, #rig.elbows do
					rig.elbows[k].Transform = CFrame.identity
				end
			end
		end
		rig.arms = nil
	end
	table.clear(posed)
	-- Round 3 clips, after the Animator and the musket arms.
	for _, rig in clipped do
		local state = rig.clip
		state.queued = false
		if state.name ~= "" then
			for j, m in state.motors do
				local cf = state.out[j]
				if m and cf then
					m.Transform = cf
				end
			end
		end
	end
	table.clear(clipped)
end

local function dyeColour(n: number?, fallback: Color3): Color3
	local d = if n then Palette.get(n) else nil
	return if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else fallback
end

-- A saved look (Looks/LookRules, as the server sends it in the roster) as colours and pieces. A look
-- that doesn't pass LookRules.clean (an old or broken one) gives the unit's default.
function SoldierFactory.custom(raw: any, unit: string): Custom
	local look = LookRules.clean(raw, unit) or LookRules.default(unit)
	local hat = Catalog.get(look.hat)
	local d = look.dyes
	local base = Color3.fromRGB(236, 234, 226)
	local f = look.flag
	local coat = Catalog.get(look.coat)
	local kit: { string } = {}
	for _, item in LookRules.worn(look) do
		if item.kind == "coat" then
			if item.skirts then
				table.insert(kit, item.skirts)
			end
		elseif item.kit and UniformKit.has(item.kit) then
			table.insert(kit, item.kit)
		end
	end
	local colours: { [string]: Color3 } = {}
	for _, slot in LookRules.slots(look) do
		colours[slot] = dyeColour(d[slot] or LookRules.SLOT_DEFAULTS[slot], base)
	end
	return {
		cut = if coat then coat.kit else nil,
		kit = kit,
		colours = colours,
		coat = dyeColour(d.coat, Color3.fromRGB(176, 34, 38)),
		facings = dyeColour(d.facings, Color3.fromRGB(38, 88, 60)),
		trousers = dyeColour(d.trousers, base),
		felt = dyeColour(d.hat, Color3.fromRGB(34, 34, 37)),
		trim = base,
		plume = dyeColour(d.plume, Color3.fromRGB(38, 88, 56)),
		hatAsset = if hat then hat.asset else nil,
		plumed = d.plume ~= nil,
		flag = {
			pattern = f.pattern,
			colours = { dyeColour(f.colours[1], base), dyeColour(f.colours[2], base), dyeColour(f.colours[3], base) },
			emblem = f.emblem,
			emblemColour = dyeColour(f.emblemColour, base),
		},
		arms = (if unit == "Artillery" then Arms.default("Line") else look.arms) :: any, -- (the guns' guards: muskets)
	}
end

-- The bots' dress in the new uniform set (LookRules.sideLook), made once per side and unit type.
local botCustoms: { [string]: Custom } = {}
function SoldierFactory.botCustom(side: number, unit: string): Custom?
	local key = `{unit}{side}`
	if botCustoms[key] == nil then
		local look = LookRules.sideLook(side, unit)
		if look == nil then
			return nil
		end
		if SoldierFactory.BOTS_LIGHTER then
			look.extras = { "kit_belts" } -- hat and belts only
		end
		botCustoms[key] = SoldierFactory.custom(look, unit)
	end
	return botCustoms[key]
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

-- A maul in his hands (light infantry at its stakes), its handle where the clip has the musket's axis (tools/anim/field.py).
local MAUL_AXIS = CFrame.new(-0.254, 0.082, 3.08 * 0.82) -- the butt's end, in the old musket's space
function SoldierFactory.maul(rig: Rig, on: boolean)
	local musket = rig.model:FindFirstChild("Musket") :: BasePart?
	local handle = if musket then musket:FindFirstChild("Maul") :: BasePart? else nil
	if musket == nil or (handle == nil and not on) then
		return
	end
	if handle == nil then
		handle = newPart("Maul", Vector3.new(0.17, 0.17, 3.2))
		local h = handle :: BasePart
		h.Color, h.Material = Color3.fromRGB(122, 90, 58), Enum.Material.Wood
		local head = newPart("MaulHead", Vector3.new(1.05, 0.62, 0.62))
		head.Shape = Enum.PartType.Cylinder
		head.Color, head.Material = Color3.fromRGB(94, 68, 44), Enum.Material.Wood
		weld(musket, h, (rig.rodBase or CFrame.identity) * MAUL_AXIS * CFrame.new(0, 0, -1.6), CFrame.identity)
		-- (The head lies across the handle, struck with its end.)
		weld(h, head, CFrame.new(0, 0, -1.6) * CFrame.Angles(0, 0, math.pi / 2), CFrame.identity)
		h.Parent, head.Parent = musket, musket -- (it goes with the musket when he is armed anew)
	end
	local shown = if on then 0 else 1
	for _, name in { "Maul", "MaulHead" } do
		local p = musket:FindFirstChild(name) :: BasePart?
		if p and p.Transparency ~= shown then
			p.Transparency = shown
		end
	end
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

--[[
	The pack uniform on the R15 block body (Jeremy Dec 21: "use the free packs, rig them the same
	way"). Each side wears one whole figure from a pack (Assets/Uniforms), in its maker's colours:
	coat, belts, pack, blanket, hat and plume, nothing recoloured and none of our own boxes. The
	figure is an R6 character with its pieces welded to its limbs; on the R15 block body:
	- the torso (UpperTorso over LowerTorso) is exactly the R6 torso box, so torso pieces go on
	  unscaled where the maker put them;
	- an arm or leg is a chain (upper, lower, hand or foot) a little longer than the R6 limb: each
	  piece goes on the part(s) it covers, cut to that part's share, so elbows and knees bend with
	  the cloth; pieces above the shoulder or hip go on the top part unscaled;
	- the head gear goes on the head (raised 0.15 in the template so the collar shows).
]]
SoldierFactory.SIDE_UNIFORMS = { "uniform_red_swiss", "uniform_borodino_bearskin" }
local LIMB_CHAINS: { [string]: { names: { string }, split: number } } = {
	["Left Arm"] = { names = { "LeftUpperArm", "LeftLowerArm", "LeftHand" }, split = -0.85 },
	["Right Arm"] = { names = { "RightUpperArm", "RightLowerArm", "RightHand" }, split = -0.85 },
	["Left Leg"] = { names = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }, split = -0.7 },
	["Right Leg"] = { names = { "RightUpperLeg", "RightLowerLeg", "RightFoot" }, split = -0.7 },
}

local function wearPiece(part: BasePart, piece: BasePart, holder: Instance, c0: CFrame, size: Vector3?): BasePart
	local copy = piece:Clone()
	for _, c in copy:GetChildren() do
		if c:IsA("JointInstance") or c:IsA("WeldConstraint") then
			c:Destroy()
		end
	end
	copy.Anchored = false
	copy.CanCollide, copy.CanTouch, copy.CanQuery, copy.Massless = false, false, false, true
	if size then
		copy.Size = size
	end
	copy.Parent = holder
	local w = Instance.new("Weld")
	w.Name = "DetailWeld"
	w.Part0, w.Part1, w.C0 = part, copy, c0
	w.Parent = copy
	return copy
end

--[[
	Room between the layers of a sleeve (Dec 22: arms flickered). R15's upper and lower arm overlap at
	the elbow, and the pack's cloth sat 0.01 to 0.03 studs apart there and under the cuffs and
	epaulettes: too little for the depth buffer from 40 studs. So the upper sleeve is a little wider
	than the lower, and the short pieces worn over a sleeve wider still. Across the limb only.
]]
local LAYER_UPPER, LAYER_OVER = 1.04, 1.075
local OVER_LENGTH = 0.6 -- studs along the limb: shorter than this is a cuff or an epaulette
local function widen(size: Vector3, rel: CFrame, by: number): Vector3
	local axis = rel.Rotation:VectorToObjectSpace(Vector3.new(0, 1, 0)) -- the limb, as the piece sees it
	return Vector3.new(
		size.X * (1 + (by - 1) * (1 - math.abs(axis.X))),
		size.Y * (1 + (by - 1) * (1 - math.abs(axis.Y))),
		size.Z * (1 + (by - 1) * (1 - math.abs(axis.Z)))
	)
end

-- How tall a piece is along its limb (it may be turned).
local function alongLimb(rel: CFrame, size: Vector3): number
	local r = rel.Rotation
	return math.abs(r:VectorToWorldSpace(Vector3.new(0, 1, 0)).Y) * size.Y
		+ math.abs(r:VectorToWorldSpace(Vector3.new(1, 0, 0)).Y) * size.X
		+ math.abs(r:VectorToWorldSpace(Vector3.new(0, 0, 1)).Y) * size.Z
end

local function fitUniform(rig: Rig, figure: Model, holder: Instance)
	local model = rig.model
	local upperTorso = model:FindFirstChild("UpperTorso") :: BasePart?
	local lowerTorso = model:FindFirstChild("LowerTorso") :: BasePart?
	local torso = figure:FindFirstChild("Torso") :: BasePart?
	if upperTorso and lowerTorso and torso then
		local drop = CFrame.new(0, -lowerTorso.Size.Y / 2, 0)
		for _, piece in torso:GetDescendants() do
			if piece:IsA("BasePart") then
				wearPiece(upperTorso, piece, holder, drop * torso.CFrame:ToObjectSpace(piece.CFrame))
			end
		end
	end
	for limbName, chain in LIMB_CHAINS do
		local limb = figure:FindFirstChild(limbName) :: BasePart?
		local parts: { BasePart } = {}
		for _, n in chain.names do
			local p = model:FindFirstChild(n) :: BasePart?
			if p then
				table.insert(parts, p)
			end
		end
		if limb and #parts == #chain.names then
			local lengths: { number } = {}
			local total = 0
			for _, p in parts do
				table.insert(lengths, p.Size.Y)
				total += p.Size.Y
			end
			local upper = total - lengths[#lengths]
			local split = chain.split
			local function down(y: number): number
				if y >= split then
					return (1 - y) / (1 - split) * upper
				end
				return upper + (split - y) / (split + 1) * lengths[#lengths]
			end
			for _, piece in limb:GetDescendants() do
				if piece:IsA("BasePart") then
					local rel = limb.CFrame:ToObjectSpace(piece.CFrame)
					local pos = rel.Position
					local h = alongLimb(rel, piece.Size)
					if pos.Y > 0.95 or pos.Y + h / 2 > 1.15 then
						wearPiece(
							parts[1],
							piece,
							holder,
							CFrame.new(0, lengths[1] / 2 - 1, 0) * rel,
							if h < OVER_LENGTH then widen(piece.Size, rel, LAYER_OVER) else nil
						)
					else
						local d0, d1 = down(math.min(1, pos.Y + h / 2)), down(math.max(-1, pos.Y - h / 2))
						local start = 0
						for k, part in parts do
							local s0, s1 = start, start + lengths[k]
							start = s1
							local o0, o1 = math.max(d0, s0), math.min(d1, s1)
							local share = o1 - o0
							if share > 0.04 and (share >= 0.5 * (s1 - s0) or share >= 0.5 * (d1 - d0)) then
								local sy = share / math.max(h, 1e-3)
								local axis = rel.Rotation:VectorToObjectSpace(Vector3.new(0, 1, 0))
								local size = Vector3.new(
									piece.Size.X * (1 + (sy - 1) * math.abs(axis.X)),
									piece.Size.Y * (1 + (sy - 1) * math.abs(axis.Y)),
									piece.Size.Z * (1 + (sy - 1) * math.abs(axis.Z))
								)
								if h < OVER_LENGTH then
									size = widen(size, rel, LAYER_OVER)
								elseif k == 1 then
									size = widen(size, rel, LAYER_UPPER)
								end
								local y = (s0 + s1) / 2 - (o0 + o1) / 2
								wearPiece(part, piece, holder, CFrame.new(pos.X, y, pos.Z) * rel.Rotation, size)
							end
						end
					end
				end
			end
			for _, p in parts do
				p.Color = limb.Color -- the body under the cloth in the figure's own colour
			end
		end
	end
	local head = model:FindFirstChild("Head") :: BasePart?
	local figureHead = figure:FindFirstChild("Head") :: BasePart?
	if head and figureHead then
		for _, piece in figureHead:GetDescendants() do
			if piece:IsA("BasePart") then
				wearPiece(head, piece, holder, CFrame.new(0, 0.1, 0) * figureHead.CFrame:ToObjectSpace(piece.CFrame))
			end
		end
	end
	if upperTorso and lowerTorso and torso then
		upperTorso.Color, lowerTorso.Color = torso.Color, torso.Color
	end
end

-- The body part the uniform hangs on, and where the R6-shaped pieces' centre sits on it: R6 has one
-- 2-stud Torso; R15 splits it into UpperTorso over LowerTorso, so their middle is a little lower.
local function torsoOf(rig: Rig): (BasePart?, CFrame)
	local upper = rig.model:FindFirstChild("UpperTorso") :: BasePart?
	if upper then
		local lower = rig.model:FindFirstChild("LowerTorso") :: BasePart?
		local drop = if lower then lower.Size.Y / 2 else 0.2
		return upper, CFrame.new(0, -drop, 0)
	end
	return rig.model:FindFirstChild("Torso") :: BasePart?, CFrame.identity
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
	rig.model:SetAttribute("Coat", coatName or SIDE_COATS[1])
	local byName: { [string]: BasePart } = {}
	for _, p in rig.parts do
		byName[p.Name] = p
	end
	if rig.r15 then
		-- The whole pack figure for this side, hat and all, in its maker's colours (fitUniform).
		local figure = asset("Uniforms", coatName or SoldierFactory.SIDE_UNIFORMS[1])
		if figure then
			fitUniform(rig, figure, holder)
		end
		return
	end
	local coat = asset("Coats", coatName or SIDE_COATS[1])
	if coat then
		local main = mainColour(coat)
		for _, limb in coat:GetChildren() do
			-- R6: only the coat's body (lapels, turnbacks, buttons): the arm and leg pieces bulked the
			-- man into a box, so arms and legs stay the plain Roblox body in the coat colour.
			local target, shift = nil, CFrame.identity
			if limb.Name == "Torso" then
				target, shift = torsoOf(rig)
			end
			if target then
				local pieces: { BasePart } = {}
				for _, piece in limb:GetChildren() do
					if piece:IsA("BasePart") then
						table.insert(pieces, piece)
					end
				end
				local function area(p: BasePart): number
					local s = { p.Size.X, p.Size.Y, p.Size.Z }
					table.sort(s)
					return s[2] * s[3]
				end
				table.sort(pieces, function(a, b)
					return area(a) > area(b)
				end)
				for i, piece in pieces do
					if i <= (if rig.r15 then COAT_PIECES_R15 else COAT_PIECES) then
						local p = piece:Clone()
						if main and p.BrickColor.Name == BrickColor.new(main).Name then
							p.Color = look.coat
						end
						p.Parent = holder
						weld(target, p, shift * piece.CFrame, CFrame.identity)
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
				if HAT_SKIP[part.Name] then
					part:Destroy()
				else
					part.Parent = holder
				end
			end
			-- Each hat sits on the head its own way: the shako high and tipped back so the eyes and
			-- moustache show; the bearers' bicorne low on the brow (its attachment sits higher in it).
			local place = if hatName == BEARER_HAT
				then CFrame.new(0, 0.5, 0) * CFrame.Angles(0, math.pi / 2, 0) -- worn straight, points fore and aft
				else CFrame.new(0, 1.12, 0.08) * CFrame.Angles(math.rad(-9), 0, 0)
			weld(head, handle, place, att.CFrame)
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
-- Dark enough to read on every skin tone (a light blond vanished on the face, Dec 21).
local HAIR = {
	Color3.fromRGB(28, 20, 14),
	Color3.fromRGB(52, 34, 22),
	Color3.fromRGB(74, 48, 28),
	Color3.fromRGB(40, 36, 34),
	Color3.fromRGB(90, 40, 22),
	Color3.fromRGB(60, 44, 30),
}
type Piece = { size: Vector3, at: Vector3 }
-- Free Creator Store moustaches (scripts: none; logged in docs/asset-candidates.md), drawn as a
-- SpecialMesh on one small part placed by the asset's FaceCenterAttachment, tinted per man.
type MeshStyle = { mesh: string, texture: string, attach: Vector3, turn: boolean?, scale: number? }
local MESH_LARGE: MeshStyle = { -- "Large Mustache" by TheCactusOverlord (15372617280)
	mesh = "rbxassetid://15372482767",
	texture = "rbxassetid://15372482823",
	attach = Vector3.new(0.011, 0.109, 0.599),
	turn = true, -- this mesh is built facing +Z: turned half round so it sits on the face (-Z)
	scale = 0.72, -- it was oversized on the block head (Dec 21)
}
local MESH_FANCY: MeshStyle = { -- "Mustache" by The_ChickenMan08 (15059784032)
	mesh = "rbxassetid://15059729581",
	texture = "",
	attach = Vector3.new(-0.015, 0.059, -0.624),
}
type Style = { pieces: { Piece }, mesh: MeshStyle? }
local MOUSTACHES: { Style } = {
	-- Every man has one (Jeremy Dec 22): no clean-shaven style in the mix.
	{ pieces = {}, mesh = MESH_LARGE }, -- big walrus
	{ pieces = {}, mesh = MESH_FANCY }, -- curled
	{ pieces = {}, mesh = MESH_LARGE },
	{ pieces = {}, mesh = MESH_FANCY },
}

-- A character's hair at the sides and the back of his head: x, y, z from its middle, and the size.
local HAIR_AT = {
	{ Vector3.new(0.6, 0.17, 0.12), Vector3.new(0.09, 0.62, 0.86) },
	{ Vector3.new(-0.6, 0.17, 0.12), Vector3.new(0.09, 0.62, 0.86) },
	{ Vector3.new(0.605, -0.12, -0.3), Vector3.new(0.09, 0.42, 0.2) },
	{ Vector3.new(-0.605, -0.12, -0.3), Vector3.new(0.09, 0.42, 0.2) },
	{ Vector3.new(0, 0.12, 0.6), Vector3.new(1.2, 0.72, 0.1) },
}

local function attachMoustache(rig: Rig, slot: number, face: People.Face?)
	local holder = rig.model:FindFirstChild("Detail")
	local head = rig.model:FindFirstChild("Head") :: BasePart?
	if holder == nil or head == nil then
		return
	end
	local style = MOUSTACHES[(slot * 5 + 3) % #MOUSTACHES + 1]
	local hair = HAIR[(slot * 7 + 2) % #HAIR + 1]
	if face then
		hair = Color3.fromRGB(face.hair[1], face.hair[2], face.hair[3])
		style = {
			pieces = {},
			mesh = if face.moustache == "large"
				then MESH_LARGE
				elseif face.moustache == "curled" then MESH_FANCY
				else nil,
		}
		for _, h in if face.hairy then HAIR_AT else {} do
			local p = newPart("Hair", h[2])
			p.Color = hair
			p.CastShadow = false
			p.Material = Enum.Material.Fabric
			p.Parent = holder
			weld(head, p, CFrame.new(h[1]), CFrame.identity)
		end
	end
	-- R15 (Jeremy Dec 21): the standard Roblox face stays, with the moustache over it. The R6
	-- fallback keeps the drawn steady face: two eyes and a straight mouth on the clean-shaven.
	local r15 = rig.r15
	local smile = head:FindFirstChild("face")
	if smile and not r15 then
		smile:Destroy()
	end
	local ink = Color3.fromRGB(28, 24, 22)
	for _, side in (if r15 then {} else { -1, 1 }) :: { number } do
		local eye = newPart("Eye", Vector3.new(0.13, 0.17, 0.05))
		eye.Color = ink
		eye.CastShadow = false
		eye.Parent = holder
		weld(head, eye, CFrame.new(side * 0.24, 0.08, -0.6), CFrame.identity)
		-- No brow parts (R4 part budget): under the shako brim they didn't read past a few studs.
	end
	if #style.pieces == 0 and style.mesh == nil and not r15 then
		local mouth = newPart("Mouth", Vector3.new(0.34, 0.05, 0.05))
		mouth.Color = ink
		mouth.CastShadow = false
		mouth.Parent = holder
		weld(head, mouth, CFrame.new(0, -0.22, -0.6), CFrame.identity)
	end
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
		mesh.Scale = Vector3.one * (m.scale or 1)
		mesh.Parent = p
		p.Material = Enum.Material.Fabric -- matte, not glossy
		p.Reflectance = 0
		p.Parent = holder
		-- Always on the face side (-Z): the curled one used to be welded at +0.62, behind the head
		-- (Jeremy saw it, Dec 21). `turn` only says which way the mesh itself is built.
		local at = CFrame.new(-m.attach.X, -m.attach.Y, -math.abs(m.attach.Z))
		local place = if m.turn then at * CFrame.Angles(0, math.pi, 0) else at
		weld(head, p, place, CFrame.identity)
	end
end

-- Skin-coloured hands with facing-coloured cuffs, dark shoes under the trousers (R6 limbs are one
-- colour), and the uniform's pipeclay crossbelts and a facing-coloured collar (R4, bible 8.2).
-- Each belt is one band through the torso, so it crosses on the chest and on the back alike.
local SHOES = Color3.fromRGB(34, 28, 24)
local PIPECLAY = Color3.fromRGB(232, 226, 210)
local function attachHandsAndShoes(rig: Rig, skin: Color3, look: Look)
	local holder = rig.model:FindFirstChild("Detail")
	if holder == nil then
		return
	end
	if rig.r15 then
		-- The pack uniform has its own belts, collar and cuffs: only bare hands and dark shoes here.
		for _, name in { "RightHand", "LeftHand" } do
			local p = rig.model:FindFirstChild(name) :: BasePart?
			if p then
				p.Color = skin
			end
		end
		for _, name in { "RightFoot", "LeftFoot" } do
			local p = rig.model:FindFirstChild(name) :: BasePart?
			if p then
				p.Color = SHOES
			end
		end
		return
	end
	local torso, shift = torsoOf(rig)
	local coatName = rig.model:GetAttribute("Coat")
	if torso and not COAT_HAS_BELTS[coatName :: any] then
		for _, side in { -1, 1 } do
			local belt = newPart("Crossbelt", Vector3.new(0.2, 2.1, 1.48)) -- as deep as the thickest coat cut, so it shows over it
			belt.Color = PIPECLAY
			belt.Parent = holder
			weld(torso, belt, shift * CFrame.Angles(0, 0, side * math.rad(45)), CFrame.identity)
		end
	end
	if torso and not rig.r15 then
		-- A stand-up collar round the top of the coat, under the chin (R15 wears the pack's own).
		local collar = if rig.r15
			then newPart("Collar", Vector3.new(1.0, 0.24, torso.Size.Z + 0.08))
			else newPart("Collar", Vector3.new(1.3, 0.22, 1.36))
		collar.Color = look.facings
		collar.Parent = holder
		local at = if rig.r15 then CFrame.new(0, torso.Size.Y / 2 - 0.06, 0) else shift * CFrame.new(0, 0.9, 0)
		weld(torso, collar, at, CFrame.identity)
	end
	if rig.r15 then
		-- R15 has its own hands and feet: skin-coloured hands, dark shoes, and a facing-coloured cuff
		-- at the end of each forearm (so it bends with the elbow).
		for _, name in { "RightHand", "LeftHand" } do
			local p = rig.model:FindFirstChild(name) :: BasePart?
			if p then
				p.Color = skin
			end
		end
		for _, name in { "RightFoot", "LeftFoot" } do
			local p = rig.model:FindFirstChild(name) :: BasePart?
			if p then
				p.Color = SHOES
			end
		end
		return -- cuffs and collar come with the pack uniform
	end
	for _, name in { "Right Arm", "Left Arm" } do
		local arm = rig.model:FindFirstChild(name) :: BasePart?
		if arm then
			local hand = newPart("Hand", Vector3.new(1.04, 0.36, 1.04))
			hand.Color = skin
			hand.Parent = holder
			weld(arm, hand, CFrame.new(0, -0.84, 0), CFrame.identity)
			local cuff = newPart("Cuff", Vector3.new(1.06, 0.24, 1.06))
			cuff.Color = look.facings
			cuff.Parent = holder
			weld(arm, cuff, CFrame.new(0, -0.56, 0), CFrame.identity)
		end
	end
	for _, name in { "Right Leg", "Left Leg" } do
		local leg = rig.model:FindFirstChild(name) :: BasePart?
		if leg then
			local shoe = newPart("Shoe", Vector3.new(1.04, 0.3, 1.16))
			shoe.Color = SHOES
			shoe.Parent = holder
			weld(leg, shoe, CFrame.new(0, -0.86, -0.06), CFrame.identity)
		end
	end
end

-- A bearer's flag: a pole at his right shoulder and a cloth in three hinged segments, waved by
-- RegimentView: a facing-colour band at the pole, the field in the coat colour, a gold border and
-- gold crossed muskets. Our own design: no disc, ring, star, crescent or cross, nothing that reads
-- as a real nation's flag at a distance. Lives in Detail, so a re-dress clears it.
local GOLD = Color3.fromRGB(212, 178, 92)
-- A flat piece laid over a flag segment, a little thicker than the cloth so it shows on both faces.
local function overlay(holder: Instance, cloth: BasePart, size: Vector3, at: CFrame, colour: Color3, name: string)
	local p = newPart(name, size)
	p.Color = colour
	p.Parent = holder
	weld(cloth, p, at, CFrame.identity)
	return p
end

-- The field pattern of a flag recipe on its three segments (Config/Catalog "pat_"), segment 1 at the pole.
local SALTIRE = math.atan(1.95 / 3)
local function drawPattern(holder: Instance, cloths: { BasePart }, flag: Flag)
	local c = flag.colours
	for k, cloth in cloths do
		cloth.Color = c[1]
		if flag.pattern == "pat_hoist" and k == 1 then
			cloth.Color = c[2]
		elseif flag.pattern == "pat_pales" then
			cloth.Color = c[k]
		elseif flag.pattern == "pat_bands" then
			overlay(holder, cloth, Vector3.new(1, 0.65, 0.06), CFrame.new(0, 0, 0), c[2], "FlagPattern")
			overlay(holder, cloth, Vector3.new(1, 0.65, 0.06), CFrame.new(0, -0.65, 0), c[3], "FlagPattern")
		elseif flag.pattern == "pat_cross" then
			overlay(holder, cloth, Vector3.new(1, 0.4, 0.06), CFrame.identity, c[2], "FlagPattern")
			if k == 2 then
				overlay(holder, cloth, Vector3.new(0.4, 1.95, 0.06), CFrame.identity, c[2], "FlagPattern")
			end
		elseif flag.pattern == "pat_canton" and k == 1 then
			overlay(holder, cloth, Vector3.new(1, 0.975, 0.06), CFrame.new(0, 0.4875, 0), c[2], "FlagPattern")
		elseif flag.pattern == "pat_saltire" then
			local x = k - 2 -- the segment's middle from the flag's middle
			local len = 1 / math.cos(SALTIRE)
			for _, dir in { -1, 1 } do
				local y = dir * x * math.tan(SALTIRE)
				local at = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, dir * SALTIRE)
				overlay(holder, cloth, Vector3.new(len, 0.3, 0.06), at, c[2], "FlagPattern")
			end
		end
	end
end

-- A picture emblem (Config/FlagEmblems): one clear piece per segment it covers, each showing its own
-- strip of the sheet's cell on both faces, so it bends with the cloth. Read rightly from either side.
local function drawPicture(holder: Instance, cloths: { BasePart }, cell: { number }, colour: Color3)
	local s = FlagEmblems.SIZE
	for k, cloth in cloths do
		local middle = k - 2 -- the segment's middle from the flag's middle
		local from, to = math.max(middle - 0.5, -s / 2), math.min(middle + 0.5, s / 2)
		if to > from then
			local at = CFrame.new((from + to) / 2 - middle, 0, 0)
			local strip = overlay(holder, cloth, Vector3.new(to - from, s, 0.09), at, colour, "FlagEmblem")
			strip.Transparency = 1
			for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
				-- How far into the cell this strip starts, from its left as seen on this face.
				local start = if face == Enum.NormalId.Back then from + s / 2 else s / 2 - to
				local t = Instance.new("Texture")
				t.Face = face
				t.Texture = FlagEmblems.SHEET
				t.Color3 = colour
				t.StudsPerTileU = s * FlagEmblems.ACROSS
				t.StudsPerTileV = s * FlagEmblems.ACROSS
				t.OffsetStudsU = cell[1] * s + start
				t.OffsetStudsV = cell[2] * s
				t.Parent = strip
			end
		end
	end
end

-- The emblem in the middle of the flag (segment 2), built from parts (Config/Catalog "emb_").
local function drawEmblem(holder: Instance, cloth: BasePart, id: string, colour: Color3)
	if id == "emb_muskets" or id == "emb_swords" then
		local swords = id == "emb_swords"
		for _, side in { -1, 1 } do
			local tilt = CFrame.Angles(0, 0, side * math.rad(32))
			local width = if swords then 0.06 else 0.09
			overlay(
				holder,
				cloth,
				Vector3.new(width, 1.45, 0.08),
				CFrame.new(0.3 * side, 0, 0) * tilt,
				colour,
				"FlagEmblem"
			)
			local grip = overlay(
				holder,
				cloth,
				if swords then Vector3.new(0.3, 0.07, 0.09) else Vector3.new(0.2, 0.36, 0.09),
				CFrame.new(0.3 * side, 0, 0) * tilt * CFrame.new(0, if swords then -0.5 else -0.62, 0),
				if swords then colour else Color3.fromRGB(70, 46, 28),
				"FlagEmblem"
			)
			grip.Name = "FlagEmblem"
		end
	elseif id == "emb_diamond" then
		overlay(holder, cloth, Vector3.new(0.62, 0.62, 0.08), CFrame.Angles(0, 0, math.rad(45)), colour, "FlagEmblem")
	elseif id == "emb_roundel" then
		local disc = overlay(
			holder,
			cloth,
			Vector3.new(0.08, 0.85, 0.85),
			CFrame.Angles(0, math.pi / 2, 0),
			colour,
			"FlagEmblem"
		)
		disc.Shape = Enum.PartType.Cylinder
	end
end

local function attachFlag(rig: Rig, look: Look, recipe: Flag?)
	table.clear(rig.flagJoints)
	local holder = rig.model:FindFirstChild("Detail")
	local torso, shift = torsoOf(rig)
	if holder == nil or torso == nil then
		return
	end
	local pole = newPart("FlagPole", Vector3.new(0.16, 11, 0.16))
	pole.Color = Color3.fromRGB(70, 52, 36)
	pole.Parent = holder
	local hand = rig.model:FindFirstChild("RightHand") :: BasePart?
	if rig.r15 and hand then
		-- Held upright in the right hand: the arm is raised BEARER_ARM forward (RegimentView), so
		-- the pole is turned back by as much to stand straight, gripped a third of the way up.
		weld(
			hand,
			pole,
			CFrame.new(0, -hand.Size.Y / 4, 0) * CFrame.Angles(-SoldierFactory.BEARER_ARM, 0, 0) * CFrame.new(0, 2, 0),
			CFrame.identity
		)
	else
		weld(torso, pole, shift * CFrame.new(1.25, 2.6, -0.2), CFrame.identity)
	end
	local finial = newPart("FlagFinial", Vector3.new(0.34, 0.5, 0.34))
	finial.Color = Color3.fromRGB(212, 178, 92)
	finial.Material = Enum.Material.Metal
	finial.Parent = holder
	weld(pole, finial, CFrame.new(0, 5.75, 0), CFrame.identity)
	local prev: BasePart = pole
	local prevOffset = CFrame.new(0, 4.4, 0)
	local segment = 1.0
	local cloths: { BasePart } = {}
	for k = 1, 3 do
		local cloth = newPart("FlagCloth", Vector3.new(segment, 1.95, 0.05))
		-- A band in the facing colour at the pole, then the field in the coat colour.
		cloth.Color = if k == 1 then look.facings else look.coat
		cloth.Material = Enum.Material.SmoothPlastic
		cloth.Parent = holder
		local hinge = Instance.new("Motor6D")
		hinge.Name = `FlagHinge{k}`
		hinge.Part0, hinge.Part1 = prev, cloth
		hinge.C0 = prevOffset
		hinge.C1 = CFrame.new(-segment / 2, 0, 0)
		hinge.Parent = cloth
		table.insert(rig.flagJoints, hinge)
		-- Gold border along the top and bottom edge of every segment.
		for _, y in { 0.93, -0.93 } do
			local edge = newPart("FlagBorder", Vector3.new(segment, 0.1, 0.07))
			edge.Color = GOLD
			edge.Parent = holder
			weld(cloth, edge, CFrame.new(0, y, 0), CFrame.identity)
		end
		table.insert(cloths, cloth)
		if k == 2 and recipe == nil then
			-- Crossed muskets in gold: two long barrels with a dark stock at the lower end each.
			for _, side in { -1, 1 } do
				local barrel = newPart("FlagEmblem", Vector3.new(0.09, 1.45, 0.08))
				barrel.Color = GOLD
				barrel.Parent = holder
				local tilt = CFrame.Angles(0, 0, side * math.rad(32))
				weld(cloth, barrel, CFrame.new(0.3 * side, 0, 0) * tilt, CFrame.identity)
				local stock = newPart("FlagEmblem", Vector3.new(0.2, 0.36, 0.09))
				stock.Color = Color3.fromRGB(70, 46, 28)
				stock.Parent = holder
				weld(cloth, stock, CFrame.new(0.3 * side, 0, 0) * tilt * CFrame.new(0, -0.62, 0), CFrame.identity)
			end
		end
		prev, prevOffset = cloth, CFrame.new(segment / 2, 0, 0)
	end
	if recipe then
		drawPattern(holder, cloths, recipe)
		local cell = FlagEmblems.cell(recipe.emblem)
		if cell then
			drawPicture(holder, cloths, cell, recipe.emblemColour)
		else
			drawEmblem(holder, cloths[2], recipe.emblem, recipe.emblemColour)
		end
	end
end

--[[
	The body under the pack uniform (Jeremy Dec 21: flashing sleeves, skin at the hip, white lines on
	the boots). Pack pieces sit only about 0.01 off the limb box, and trousers and boots about 0.01
	off each other, so the surfaces fought ("z-fighting") and flickered. After the uniform is on:
	- each body part under cloth is made 0.1 thinner (width and depth, not length, so the joints
	  don't move and no gap opens at a bent elbow) and takes the colour of the cloth over it, so no
	  skin shows where a leg swings or a shoulder lifts; the torso takes its collar's colour;
	- where two pieces on one part are nearly the same size, the inner one (the smaller original)
	  is pulled 0.04 further in, so the outer one (boots over trousers) wins cleanly;
	- the hands take this man's own skin colour from his head.
]]
local function settleCloth(rig: Rig)
	local model = rig.model
	local detail = model:FindFirstChild("Detail")
	if detail == nil then
		return
	end
	local onPart: { [BasePart]: { BasePart } } = {}
	for _, piece in detail:GetChildren() do
		local w = piece:FindFirstChildOfClass("Weld")
		-- Only pieces worn on the body itself (not the flag's border on its cloth, say).
		if piece:IsA("BasePart") and w and w.Part0 and (w.Part0 :: Instance).Parent == model then
			local part = w.Part0 :: BasePart
			onPart[part] = onPart[part] or {}
			table.insert(onPart[part], piece)
		end
	end
	local head = model:FindFirstChild("Head") :: BasePart?
	for part, pieces in onPart do
		if part.Name ~= "Head" and not string.find(part.Name, "Hand") then
			-- Colour: the biggest piece on it; for the torso the collar (the highest piece near the
			-- middle front to back, not the blanket roll on the pack).
			local best, bestScore = nil :: BasePart?, -math.huge
			for _, p in pieces do
				local w = p:FindFirstChildOfClass("Weld") :: Weld
				local at = w.C0.Position
				local score = if part.Name == "UpperTorso"
					then (if math.abs(at.Z) < 0.3 then at.Y else -math.huge)
					else p.Size.X * p.Size.Y * p.Size.Z
				if score > bestScore then
					best, bestScore = p, score
				end
			end
			if best then
				part.Color = best.Color
			end
			-- From the part's own size, so a pooled rig dressed again doesn't shrink twice.
			local base = part:GetAttribute("BaseSize")
			if typeof(base) ~= "Vector3" then
				base = part.Size
				part:SetAttribute("BaseSize", base)
			end
			local was = base :: Vector3
			part.Size = Vector3.new(math.max(0.2, was.X - 0.1), was.Y, math.max(0.2, was.Z - 0.1))
			-- Thigh pieces stop 0.3 short of the knee: when the knee bends their bottom edge would
			-- swing into the boot and show as a white line through the boot's top fold. The thigh
			-- below them takes the boot colour (set after this loop), so the boot reads taller.
			if string.find(part.Name, "UpperLeg") then
				for _, p in pieces do
					local w = p:FindFirstChildOfClass("Weld") :: Weld
					local bottom = w.C0.Y - p.Size.Y / 2
					if bottom < -part.Size.Y / 2 + 0.05 and p.Size.Y > 0.3 then
						p.Size -= Vector3.new(0, 0.3, 0)
						w.C0 += Vector3.new(0, 0.15, 0)
					end
				end
			end
			-- A piece wholly inside another on the same part (trousers inside the boot) is hidden:
			-- it can only show as slivers through the outer mesh's folds.
			for _, inner in pieces do
				for _, outer in pieces do
					if inner ~= outer and inner.Transparency < 1 and outer.Transparency < 1 then
						local wi = inner:FindFirstChildOfClass("Weld") :: Weld
						local wo = outer:FindFirstChildOfClass("Weld") :: Weld
						local di, dout = wi.C0.Position, wo.C0.Position
						if
							outer.Size.X > inner.Size.X
							and outer.Size.Z > inner.Size.Z
							and outer.Size.Y >= inner.Size.Y - 0.02
							and math.abs(di.Y - dout.Y) < 0.03
							and math.abs(di.X - dout.X) < 0.03
							and math.abs(di.Z - dout.Z) < 0.03
						then
							inner.Transparency = 1
						end
					end
				end
			end
			-- Layers of nearly the same size: the smaller one goes 0.04 further in.
			for i, a in pieces do
				for j, b in pieces do
					if i < j then
						local inner = if a.Size.X * a.Size.Z <= b.Size.X * b.Size.Z then a else b
						local outer = if inner == a then b else a
						if
							math.abs(inner.Size.X - outer.Size.X) < 0.04
							and math.abs(inner.Size.Z - outer.Size.Z) < 0.04
						then
							inner.Size = Vector3.new(inner.Size.X - 0.04, inner.Size.Y, inner.Size.Z - 0.04)
						end
					end
				end
			end
		end
	end
	-- At a bent knee the thigh's own bottom shows: it takes the colour of the outermost piece at
	-- the top of the shin (the boot on the red coat, the coat tail on the blue). Lower pieces
	-- under that one stop 0.1 short of the knee, so their top edge doesn't show either.
	for _, side in { "Right", "Left" } do
		local thigh = model:FindFirstChild(side .. "UpperLeg") :: BasePart?
		local shin = model:FindFirstChild(side .. "LowerLeg") :: BasePart?
		if thigh and shin and onPart[shin] then
			local top = -math.huge
			local tops: { [BasePart]: number } = {}
			for _, p in onPart[shin] do
				if p.Transparency < 1 then
					local w = p:FindFirstChildOfClass("Weld") :: Weld
					tops[p] = w.C0.Y + p.Size.Y / 2
					top = math.max(top, tops[p])
				end
			end
			local outer, area = nil :: BasePart?, -1
			for p, t in tops do
				if t > top - 0.03 and p.Size.X * p.Size.Z > area then
					outer, area = p, p.Size.X * p.Size.Z
				end
			end
			if outer then
				thigh.Color = outer.Color
				for p, t in tops do
					if p ~= outer and t > top - 0.03 and p.Size.Y > 0.3 then
						local w = p:FindFirstChildOfClass("Weld") :: Weld
						p.Size -= Vector3.new(0, 0.1, 0)
						w.C0 -= Vector3.new(0, 0.05, 0)
					end
				end
			end
		end
	end
	-- The lower torso shows between coat and trousers: the coat's own colour (its biggest piece).
	local upper = model:FindFirstChild("UpperTorso") :: BasePart?
	local lower = model:FindFirstChild("LowerTorso") :: BasePart?
	if upper and lower and onPart[upper] then
		local biggest, size = nil :: BasePart?, -1
		for _, p in onPart[upper] do
			local v = p.Size.X * p.Size.Y * p.Size.Z
			if v > size then
				biggest, size = p, v
			end
		end
		if biggest then
			lower.Color = biggest.Color
		end
	end
	--[[
		Hands and feet: the block body's own hand and foot meshes ignore a colour set here (in play
		they kept drawing in the arm's and leg's colour, whatever Color said). So they are hidden and
		stood in for by plain parts of the same size: a skin-coloured fist the colour of his face, and
		a shoe the colour of the boot above it.
	]]
	local function standIn(part: BasePart, name: string, color: Color3)
		part.Transparency = 1
		local old = model:FindFirstChild(name, true)
		if old and old:IsA("BasePart") then
			old:Destroy()
		end
		local p = newPart(name, part.Size - Vector3.new(0.04, 0, 0.04))
		p.Color = color
		p.CastShadow = false
		p.Parent = detail
		local w = Instance.new("Weld")
		w.Name = "DetailWeld"
		w.Part0, w.Part1 = part, p
		w.Parent = p
	end
	for _, side in { "Right", "Left" } do
		local hand = model:FindFirstChild(side .. "Hand") :: BasePart?
		if hand and head then
			standIn(hand, side .. "Fist", head.Color)
		end
		local foot = model:FindFirstChild(side .. "Foot") :: BasePart?
		local shin = model:FindFirstChild(side .. "LowerLeg") :: BasePart?
		if foot and shin then
			standIn(foot, side .. "Shoe", if onPart[foot] then foot.Color else Color3.fromRGB(28, 24, 22))
		end
	end
end

-- The shako's body and trim in uniform_red_swiss, by mesh (the flat look wears this hat on both
-- sides, dyed per side: the bearskin figure's pieces aren't the dyeable ones, Dec 23 "missing hats").
local HAT_FELT = "10919724697"
local HAT_TRIM = "10919728199"
local HAT_KEEP: { [string]: boolean } = { Plume = true, Chords = true, Plate = true, Moustache = true }

-- A hat from Assets/Hats on the head of an R15 rig, its main colour dyed (the designer's hat dye).
local function wearHat(rig: Rig, name: string, felt: Color3)
	local hat = asset("Hats", name)
	local head = rig.model:FindFirstChild("Head") :: BasePart?
	local holder = rig.model:FindFirstChild("Detail")
	if hat == nil or head == nil or holder == nil then
		return
	end
	local h = hat:Clone()
	local handle = h.PrimaryPart
	local att = handle and handle:FindFirstChild("HatAttachment") :: Attachment?
	if handle == nil or att == nil then
		h:Destroy()
		return
	end
	local main = mainColour(h)
	local counts: { [string]: number } = {}
	for _, part in h:GetDescendants() do
		if part:IsA("BasePart") then
			counts[part.BrickColor.Name] = (counts[part.BrickColor.Name] or 0) + 1
		end
	end
	if main == nil then
		local best: any, n = nil, 0
		for colourName, c in counts do
			if c > n then
				best, n = colourName, c
			end
		end
		main = if best then (BrickColor.new :: any)(best).Color else nil
	end
	local mainName = if main then BrickColor.new(main :: Color3).Name else nil
	for _, part in h:GetChildren() do
		if part:IsA("BasePart") then
			if mainName and part.BrickColor.Name == mainName then
				part.Color = felt
			end
			part.Parent = holder
		end
	end
	local place = if name == BEARER_HAT
		then CFrame.new(0, 0.5, 0) * CFrame.Angles(0, math.pi / 2, 0)
		else CFrame.new(0, 0.6, 0) -- the head's own HatAttachment height, as Roblox wears hats
	weld(head, handle, place, att.CFrame)
	h:Destroy()
end

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- The flat test uniform: strip the pack uniform's pieces but the shako's six, dye the body and hat,
-- and put the two pictures on (tools/uniforms/README.md).
local function flatten(rig: Rig, side: number?, light: boolean?, custom: Custom?)
	local looks = if light then SoldierFactory.FLAT_LIGHT_LOOKS else SoldierFactory.FLAT_LOOKS
	local scheme = looks[side or 1] or looks[1]
	local coat, facings, trousers = rgb(scheme[1]), rgb(scheme[2]), rgb(scheme[3])
	local felt, trim, plume = rgb(scheme[4]), rgb(scheme[5]), rgb(scheme[6])
	-- Another hat in place of the shako: the shako's pieces go (the moustache stays).
	local noShako = false
	if custom then
		coat, facings, trousers = custom.coat, custom.facings, custom.trousers
		felt, trim, plume = custom.felt, custom.trim, custom.plume
		noShako = custom.hatAsset ~= nil
	end
	local detail = rig.model:FindFirstChild("Detail")
	for _, p in if detail then detail:GetDescendants() else {} do
		if p:IsA("BasePart") then
			local w = p:FindFirstChildWhichIsA("JointInstance")
			local onHead = w ~= nil
				and (
					((w :: any).Part0 and (w :: any).Part0.Name == "Head")
					or ((w :: any).Part1 and (w :: any).Part1.Name == "Head")
				)
			local mesh = if p:IsA("MeshPart") then p.MeshId else ""
			local keep = false
			if string.sub(p.Name, 1, 4) == "Flag" or p.Name == "Moustache" then
				keep = true -- a bearer's pole and colours; a moustache
			elseif noShako or (custom and not custom.plumed and p.Name == "Plume") then
				keep = false
			elseif onHead and HAT_KEEP[p.Name] then
				keep = true
				if p.Name == "Plume" then
					p.Color = plume
				elseif p.Name == "Chords" then
					p.Color = trim
				end
			elseif onHead and string.find(mesh, HAT_FELT, 1, true) then
				keep, p.Color = true, felt
			elseif onHead and string.find(mesh, HAT_TRIM, 1, true) then
				keep, p.Color = true, trim
			end
			if not keep then
				p:Destroy()
			end
		end
	end
	for _, p in rig.parts do
		local n = p.Name
		if string.find(n, "Torso") or string.find(n, "UpperArm") or string.find(n, "LowerArm") then
			p.Color = coat
		elseif string.find(n, "Leg") or string.find(n, "Foot") then
			p.Color = trousers
		end
		local isBody = string.find(n, "Torso")
			or string.find(n, "Arm")
			or string.find(n, "Leg")
			or string.find(n, "Foot")
			or string.find(n, "Hand")
			or n == "Head"
		if isBody then
			p.Transparency = 0 -- (the pack uniform hid some of the real body behind its pieces)
		end
	end
	local shirt = rig.model:FindFirstChildOfClass("Shirt")
	local pants = rig.model:FindFirstChildOfClass("Pants")
	if shirt then
		shirt.ShirtTemplate, shirt.Color3 = SoldierFactory.FLAT_SHIRT, facings
	end
	if pants then
		pants.PantsTemplate, pants.Color3 = SoldierFactory.FLAT_PANTS, Color3.new(1, 1, 1)
	end
	if custom and custom.hatAsset then
		wearHat(rig, custom.hatAsset, felt)
	end
end

-- The new uniform set on an R15 soldier (tools/uniforms/README.md "Dressing one R15 block man"):
-- coat on the torso and arms, trousers on the legs and feet, the coat cut's two pictures (facings =
-- Shirt.Color3, Pants white), and the hat, skirts and kit pieces (Render/UniformKit).
local function wearKit(rig: Rig, custom: Custom, light: boolean)
	local colours = custom.colours
	local coat = colours.coat or custom.coat
	local trousers = colours.trousers or custom.trousers
	for _, p in rig.parts do
		local n = p.Name
		if string.find(n, "Torso") or string.find(n, "UpperArm") or string.find(n, "LowerArm") then
			p.Color = coat
		elseif string.find(n, "Leg") or string.find(n, "Foot") then
			p.Color = trousers
		end
		if
			string.find(n, "Torso")
			or string.find(n, "Arm")
			or string.find(n, "Leg")
			or string.find(n, "Foot")
			or string.find(n, "Hand")
			or n == "Head"
		then
			p.Transparency = 0
		end
	end
	local bodyColors = rig.model:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		bodyColors:Destroy() -- it would paint over the part colours
	end
	local cut = (UniformAssets.coats :: any)[custom.cut or "line-infantry"] or UniformAssets.coats["line-infantry"]
	local shirt = rig.model:FindFirstChildOfClass("Shirt")
	local pants = rig.model:FindFirstChildOfClass("Pants")
	if shirt then
		shirt.ShirtTemplate, shirt.Color3 = `rbxassetid://{cut.shirt}`, colours.facings or custom.facings
	end
	if pants then
		pants.PantsTemplate, pants.Color3 = `rbxassetid://{cut.pants}`, Color3.new(1, 1, 1)
	end
	UniformKit.wear(rig.model, { items = custom.kit, colours = colours, light = light })
end

-- flat: a man on foot, with a musket (and the old flat test uniform, if SoldierFactory.FLAT is on); a rider: false.
function SoldierFactory.dress(
	rig: Rig,
	look: Look,
	slot: number,
	bearer: boolean,
	side: number?,
	flat: boolean?,
	light: boolean?,
	custom: Custom?,
	arms: ArmsKit.Carried? -- what his regiment carries in this battle; nil: his look's, or his unit's first
)
	rig.model:ScaleTo(1) -- dress at full size, then shrink everything together
	-- The new uniform set: every man on the R15 body, a bot regiment in its side's dress.
	local kitCustom: Custom? = nil
	local bot = false
	if SoldierFactory.NEW and rig.r15 then
		kitCustom = custom
		if kitCustom == nil then
			kitCustom =
				SoldierFactory.botCustom(side or 1, if not flat then "Cavalry" elseif light then "Light" else "Line")
			bot = true
		end
	end
	if kitCustom == nil then
		UniformKit.clear(rig.model) -- (a pooled rig may have worn it)
	end
	rig.model:SetAttribute("Knapsack", kitCustom ~= nil and table.find(kitCustom.kit, "knapsack") ~= nil)
	rig.model:SetAttribute("LongCoat", kitCustom ~= nil and table.find(kitCustom.kit, "greatcoat") ~= nil)
	if custom then
		-- The player's own look: his coat, facings and trousers on the body parts as well.
		look = { coat = custom.coat, trousers = custom.trousers, facings = custom.facings }
	end
	-- A pooled rig may have worn the flat uniform before: no pictures unless it is worn again.
	local oldShirt = rig.model:FindFirstChildOfClass("Shirt")
	local oldPants = rig.model:FindFirstChildOfClass("Pants")
	if oldShirt then
		oldShirt.ShirtTemplate, oldShirt.Color3 = "", Color3.new(1, 1, 1)
	end
	if oldPants then
		oldPants.PantsTemplate, oldPants.Color3 = "", Color3.new(1, 1, 1)
	end
	local face = if custom then custom.face else nil
	local skin = if face
		then Color3.fromRGB(face.skin[1], face.skin[2], face.skin[3])
		else SKINS[(slot - 1) % #SKINS + 1]
	for _, p in rig.parts do
		local name = p.Name
		if name == "Head" then
			p.Color = skin
		elseif
			name == "Torso"
			or name == "Right Arm"
			or name == "Left Arm"
			or name == "UpperTorso"
			or name == "LowerTorso"
			or string.find(name, "UpperArm") ~= nil
			or string.find(name, "LowerArm") ~= nil
		then
			p.Color = look.coat
		elseif
			name == "Right Leg"
			or name == "Left Leg"
			or string.find(name, "UpperLeg") ~= nil
			or string.find(name, "LowerLeg") ~= nil
		then
			p.Color = look.trousers
		end
	end
	if kitCustom then
		-- No pack uniform under it: an empty Detail for the moustache and a bearer's flag.
		clearDetail(rig)
		local holder = Instance.new("Model")
		holder.Name = "Detail"
		holder.Parent = rig.model
	elseif SoldierFactory.DETAIL then
		if rig.r15 then
			-- Bearers wear the same uniform and hat as their side (Dec 21).
			local uniforms = SoldierFactory.SIDE_UNIFORMS
			-- The flat look dyes the shako figure's hat for either side.
			local figure = if flat and (SoldierFactory.FLAT or custom ~= nil)
				then uniforms[1]
				else uniforms[side or 1] or uniforms[1]
			SoldierFactory.attachDetail(rig, look, "", figure)
		else
			SoldierFactory.attachDetail(
				rig,
				look,
				if bearer then BEARER_HAT else SIDE_HATS[side or 1] or SIDE_HATS[1],
				SIDE_COATS[side or 1] or SIDE_COATS[1]
			)
		end
	end
	-- His look's arms, and over them what the battle itself hands out (the unit testing ground).
	local carried: ArmsKit.Carried? = custom and custom.arms
	if arms and carried then
		local both = table.clone(carried :: any)
		for kind, id in arms :: any do
			both[kind] = id
		end
		carried = both
	else
		carried = arms or carried
	end
	rig.carried = carried
	rig.hand, rig.sling = nil, nil
	if bearer or not flat then
		ArmsKit.unhand(rig.model)
	end
	if rig.mounted and rig.r15 and rig.sabreGrip then
		ArmsKit.sabre(rig.model, rig.sabreGrip :: Motor6D, carried or {}) -- (dressed again in the saddle)
	end
	if rig.r15 then
		local grip = rig.model:FindFirstChild("Musket Grip", true)
		if grip and grip:IsA("Motor6D") and flat then
			local his: ArmsKit.Carried = carried or { musket = if light then "wpn_rifle" else "wpn_musket_line" }
			if bearer then
				his = { musket = his.musket, finish = his.finish } :: ArmsKit.Carried -- (he holds the pole: no sabre)
			end
			ArmsKit.musket(rig.model, grip, rig.oldGrip, his, function(base: CFrame)
				rig.rodBase = base
				for i = #rig.parts, 1, -1 do -- (the old musket is gone)
					if rig.parts[i].Parent == nil then
						table.remove(rig.parts, i)
					end
				end
			end)
		end
	end
	-- A bearer carries the colours and no musket (Jeremy Dec 21).
	rig.model:SetAttribute("Bearer", bearer)
	for _, name in { "Musket", "MusketMetal", "Bayonet" } do
		local p = rig.model:FindFirstChild(name) :: BasePart?
		if p then
			p.Transparency = if bearer or rig.mounted then 1 else 0
		end
	end
	if bearer then
		attachFlag(rig, look, if custom then custom.flag else nil)
	else
		table.clear(rig.flagJoints)
	end
	attachMoustache(rig, slot, face)
	attachHandsAndShoes(rig, skin, look)
	if kitCustom then
		wearKit(rig, kitCustom, bot and SoldierFactory.BOTS_LIGHTER)
	elseif rig.r15 then
		settleCloth(rig)
		-- The flat uniform: in the test build (FLAT), and always for a player's own look on foot (its
		-- dyes only show on it; Config/Economy, docs/lobby-panels.md "Unit designer").
		if flat and (SoldierFactory.FLAT or custom ~= nil) then
			flatten(rig, side, light, custom)
		end
	end
	rig.model:ScaleTo(SoldierFactory.SCALE)
	SoldierFactory.noCollide(rig.model)
end

--[[
	Item 21 ("you climb your own men"): a soldier's Humanoid turns CanCollide back on for its torso
	and head, so the officer walked up onto the ranks. Every part of a drawn man goes in the
	"Soldiers" collision group, which collides with nothing (MapService), and nothing of his can be
	hit by a ray (so the camera doesn't zoom in on him) or touched.
]]
function SoldierFactory.noCollide(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = "Soldiers"
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
end

-- Grows the pool to `count` rigs, 100 per frame (yields). Rigs wait in a hidden folder.
function SoldierFactory.warm(count: number)
	-- Wait for the server's template (it loads the body parts from Roblox, which can take a while);
	-- rigs built before it arrived are R6 stand-ins and are thrown away once it is here.
	ReplicatedStorage:WaitForChild("SoldierTemplate", 30)
	if ReplicatedStorage:FindFirstChild("SoldierTemplate") then
		for i = #pool, 1, -1 do
			if not pool[i].r15 then
				pool[i].model:Destroy()
				table.remove(pool, i)
			end
		end
	end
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

local SABRE_STEEL = Color3.fromRGB(196, 200, 206)

-- Something in the rider's hand that may stay there: the arm he carries, or the old sabre until its mesh is
-- there. Not the lance of the man who had this rig before, nor a sabre that fell out of the world with a body.
local function hasSabre(rig: Rig): boolean
	local held = if rig.sabreGrip then (rig.sabreGrip :: Motor6D).Part1 else nil
	if held == nil or held.Parent == nil then
		return false
	end
	local arm = held:GetAttribute("Arm")
	local wants = (rig.carried and rig.carried.blade) or "side_sabre"
	return arm == nil or arm == wants or ArmsKit.ready(wants)
end

-- The old sabre on his "Sabre Grip" joint: ArmsKit.sabre puts the one he carries in its place.
local function oldSabre(rig: Rig)
	if rig.sabreGrip then
		(rig.sabreGrip :: Motor6D):Destroy()
		rig.sabreGrip = nil
	end
	for _, p in rig.model:GetChildren() do
		if p:IsA("BasePart") and string.sub(p.Name, 1, 5) == "Sabre" then
			p:Destroy()
		end
	end
	local hand = rig.model:FindFirstChild("RightHand", true) :: BasePart?
	-- The pack's cavalry sabre (wpn_sabre_cavalry: grip at its root, blade along -Z, edge down);
	-- the plain two-part sabre below if the asset is missing.
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	local weapons = assets and assets:FindFirstChild("Weapons")
	local model = weapons and weapons:FindFirstChild("wpn_sabre_cavalry")
	if hand and model and model:IsA("Model") and model.PrimaryPart then
		local sabre = model:Clone()
		local grip = Instance.new("Motor6D")
		grip.Name = "Sabre Grip"
		grip.Part0, grip.Part1 = hand, sabre.PrimaryPart
		grip.C0, grip.C1 = CFrame.identity, CFrame.identity
		grip.Parent = hand
		local root = sabre.PrimaryPart :: BasePart
		-- Each piece's place on the grip, taken from the template before anything moves.
		local offsets: { [BasePart]: CFrame } = {}
		for _, d in sabre:GetChildren() do
			if d:IsA("BasePart") then
				offsets[d] = root.CFrame:ToObjectSpace(d.CFrame)
			end
		end
		for _, d in sabre:GetChildren() do
			if d:IsA("BasePart") then
				for _, c in d:GetChildren() do
					if c:IsA("WeldConstraint") then
						c:Destroy() -- (their links don't survive the file: weld each piece to the grip here)
					end
				end
				if d ~= root then
					local w = Instance.new("Weld")
					w.Part0, w.Part1 = root, d
					w.C0 = offsets[d]
					w.Parent = d
				end
				d.Name = if d == root then "SabreGrip" else "Sabre_" .. d.Name
				d.CanCollide, d.CanTouch, d.CanQuery, d.Massless = false, false, false, true
				d.CastShadow = false
				d.Parent = rig.model
			end
		end
		sabre:Destroy()
		rig.sabreGrip = grip
		hand = nil -- done
	end
	if hand then
		local blade = Instance.new("Part")
		blade.Name = "Sabre"
		blade.Size = Vector3.new(0.07, 0.22, 2.7)
		blade.Color = SABRE_STEEL
		blade.Material = Enum.Material.Metal
		blade.CanCollide, blade.CanTouch, blade.CanQuery, blade.Massless = false, false, false, true
		blade.CastShadow = false
		local guard = Instance.new("Part")
		guard.Name = "SabreGuard"
		guard.Size = Vector3.new(0.12, 0.42, 0.5)
		guard.Color = Color3.fromRGB(170, 140, 70)
		guard.Material = Enum.Material.Metal
		guard.CanCollide, guard.CanTouch, guard.CanQuery, guard.Massless = false, false, false, true
		local gw = Instance.new("Weld")
		gw.Part0, gw.Part1 = blade, guard
		gw.C0 = CFrame.new(0, -0.05, 1.3) -- at the hilt end
		gw.Parent = guard
		local grip = Instance.new("Motor6D")
		grip.Name = "Sabre Grip"
		grip.Part0, grip.Part1 = hand, blade
		grip.C0 = CFrame.identity
		grip.C1 = CFrame.new(0, 0, 1.45) -- the grip is the hilt: the blade runs out along -Z
		grip.Parent = hand
		blade.Parent = rig.model
		guard.Parent = rig.model
		rig.sabreGrip = grip
	end
end

--[[
	Mounting (cavalry step 3): a rider stows his musket and carries a sabre on its own joint from the
	right hand ("Sabre Grip", C0 = C1 at the grip, blade along -Z), as the mounted clips expect.
]]
function SoldierFactory.mount(rig: Rig, on: boolean)
	if rig.mounted == on then
		local held = if on and rig.sabreGrip then (rig.sabreGrip :: Motor6D).Part1 else nil
		if not on or (held and held.Parent) then
			return -- (a sabre lost with his last body is made again)
		end
	end
	rig.mounted = on
	for _, name in { "Musket", "MusketMetal", "Bayonet", "Ramrod", "Cartridge" } do
		local p = rig.model:FindFirstChild(name) :: BasePart?
		if p then
			p.Transparency = if on then 1 else (if name == "Ramrod" or name == "Cartridge" then 1 else 0)
		end
	end
	if on and not hasSabre(rig) then
		oldSabre(rig)
	end
	local sabreGrip = rig.sabreGrip
	if on and sabreGrip and rig.r15 then
		ArmsKit.sabre(rig.model, sabreGrip :: Motor6D, rig.carried or {})
	end
	for _, p in rig.model:GetChildren() do
		if
			p:IsA("BasePart")
			and (
				p.Name == "Sabre"
				or p.Name == "SabreGuard"
				or p.Name == "BeltPistol"
				or string.sub(p.Name, 1, 6) == "Sabre_"
			)
		then
			p.Transparency = if on then 0 else 1
		end
	end
end

--[[
	A pistol in his right hand (Dec 24), for the pistol clips (PistolKeys), or nil to put it away: his
	musket or sabre is hidden meanwhile. False if the pistol's mesh isn't there yet.
]]
function SoldierFactory.sidearm(rig: Rig, id: string?): boolean
	if rig.sidearm == id then
		return true
	end
	local grip = rig.pistolGrip
	if id then
		if grip == nil then
			local hand = rig.model:FindFirstChild("RightHand", true)
			if not (hand and hand:IsA("BasePart")) then
				return false
			end
			local made = Instance.new("Motor6D")
			made.Name = "Pistol Grip"
			made.Part0 = hand
			made.Parent = hand
			rig.pistolGrip = made
			grip = made
		end
		if not ArmsKit.pistol(rig.model, grip :: Motor6D, id, rig.carried and rig.carried.finish) then
			return false
		end
	else
		local held = rig.model:FindFirstChild("Pistol")
		if held then
			held:Destroy()
		end
	end
	rig.sidearm = id
	for _, p in rig.model:GetChildren() do
		if p:IsA("BasePart") then
			local n = p.Name
			local foot = n == "Musket" or n == "MusketMetal" or n == "Bayonet"
			local horse = n == "Sabre" or n == "SabreGuard" or n == "BeltPistol" or string.sub(n, 1, 6) == "Sabre_"
			if foot or horse then
				p.Transparency = if id == nil and foot == not rig.mounted then 0 else 1
			end
		end
	end
	return true
end

function SoldierFactory.release(rig: Rig)
	rig.hand, rig.sling = nil, nil
	ArmsKit.draw(rig.model, false)
	SoldierFactory.disarm(rig, false)
	SoldierFactory.maul(rig, false)
	SoldierFactory.sidearm(rig, nil)
	SoldierFactory.mount(rig, false)
	SoldierFactory.gait(rig, "", 1)
	SoldierFactory.clipOff(rig)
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

function SoldierFactory.start()
	SoldierFactory.FLAT = workspace:GetAttribute("FlatUniforms") == true
	local newAttr = workspace:GetAttribute("NewUniforms")
	if type(newAttr) == "boolean" then
		SoldierFactory.NEW = newAttr
	end
	local lighter = workspace:GetAttribute("BotsLighter")
	if type(lighter) == "boolean" then
		SoldierFactory.BOTS_LIGHTER = lighter
	end
	if SoldierFactory.NEW then
		UniformKit.preload()
	end
	ArmsKit.preload()
	game:GetService("RunService").PreSimulation:Connect(applyArms)
end

return SoldierFactory
