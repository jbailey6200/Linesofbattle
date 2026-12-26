--!strict
--[[
	SceneCast: what a campaign battle has on its field besides its regiments (Config/SceneCasts): the army's
	column on the road, the mist, its own light, and in a scene regiments on the march, men at some work, single
	men and riders, birds. Drawn on this client alone. The Sim knows of none of it.
	  begin(battle, gone)  the battle is on (CampaignController), `gone` seconds of it over; stop() at its end
	  at(scene, t)    a scene has the view, t seconds in (UI/Film); at(nil) when it hasn't
	  step(dt)        every frame
	Everyone walks by the game's own bodies and clips (SoldierFactory, Horses), from its pools. A phone has one
	stretch of the column, and half the mist.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Column = require(ReplicatedStorage.Shared.Campaign.Column)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Palette = require(ReplicatedStorage.Shared.Config.Palette)
local People = require(ReplicatedStorage.Shared.Config.People)
local SceneCasts = require(ReplicatedStorage.Shared.Config.SceneCasts)
local SoldierFactory = require(script.Parent.Parent.Controllers.SoldierFactory)
local SoldierRenderer = require(script.Parent.Parent.Controllers.SoldierRenderer)
local FieldClips = require(script.Parent.Anim.FieldClips)
local Horses = require(script.Parent.Horses)
local KeyClips = require(script.Parent.Anim.KeyClips)
local SceneLight = require(script.Parent.SceneLight)

local SceneCast = {}

SceneCast.SEEN = 520 -- studs from the camera past which nobody of it is drawn
SceneCast.APART = 480 -- studs between two stretches of the column
local HIDDEN = CFrame.new(0, -500, 0)
local TORSO_Y = 3 * SoldierFactory.SCALE
local RIDER_UP = CFrame.new(0, 1.05, 0) -- (RegimentView)
local CART_WALK = 8 -- SoldierFactory.ANIM_SPEED.walk

type Flame = { emitters: { ParticleEmitter }, light: PointLight?, bright: number, seed: number }
type Man = {
	rig: any,
	props: { Instance },
	clip: string,
	seed: number,
	shown: boolean,
	bare: boolean,
	torch: Flame?,
}
type Wagon = {
	model: Model,
	root: BasePart,
	wheels: { Weld },
	horses: { any },
	men: { { man: Man, at: CFrame } },
	rolled: number,
}
type Unit = { spec: any, stretch: number, man: Man?, wagon: Wagon?, horse: any?, shown: boolean }
type Bird = { body: BasePart, wings: { BasePart } }

local battle: any = nil
local column: { spec: any, path: Column.Path, units: { Unit } }? = nil
local since = 0 -- seconds of battle
local scene: string? = nil
local sceneAt = 0
local cast: { { spec: any, man: Man, horse: any?, path: Column.Path? } } = {}
local flocks: { { spec: any, birds: { Bird } } } = {}
local mists: { { e: ParticleEmitter, rate: number } } = {}
local flames: { Flame } = {}
local folder: Folder? = nil
local acting: { [number]: boolean } = {}
local lightAt = -math.huge
local parts: { BasePart } = {}
local cframes: { CFrame } = {}

local function phone(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function dye(n: number): Color3
	local d = Palette.get(n)
	return if d then Color3.fromRGB(d.rgb[1], d.rgb[2], d.rgb[3]) else Color3.new(1, 1, 1)
end

local function piece(parent: Instance, name: string, size: Vector3, colour: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = colour
	p.Material = material
	p.CanCollide, p.CanTouch, p.CanQuery, p.Massless = false, false, false, true
	p.Parent = parent
	return p
end

local function hang(on: BasePart, p: BasePart, at: CFrame): Weld
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0 = on, p, at
	w.Parent = p
	return w
end

-- ── Fire ─────────────────────────────────────────────────────────────────────────────────────

-- Flames from a part, its smoke, and its light on what stands near; big = 1 for a watch fire.
local function flame(on: BasePart, big: number, range: number): Flame
	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Flame"
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Rate = 14 + 16 * big
	fire.Lifetime = NumberRange.new(0.35 + 0.25 * big, 0.6 + 0.4 * big)
	fire.Speed = NumberRange.new(2 + 2 * big, 3.5 + 3 * big)
	fire.SpreadAngle = Vector2.new(9, 9)
	fire.Rotation = NumberRange.new(0, 360)
	fire.RotSpeed = NumberRange.new(-60, 60)
	fire.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9 + 1.5 * big),
		NumberSequenceKeypoint.new(1, 0.2 + 0.4 * big),
	})
	fire.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 172, 74), Color3.fromRGB(232, 74, 24))
	fire.LightEmission = 1
	fire.LightInfluence = 0
	fire.Parent = on
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "FireSmoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Rate = 2 + 2 * big
	smoke.Lifetime = NumberRange.new(2 + 2 * big, 3 + 4 * big)
	smoke.Speed = NumberRange.new(2.5, 4)
	smoke.SpreadAngle = Vector2.new(8, 8)
	smoke.Acceleration = Vector3.new(0.5, 0.3, 0)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7 + big),
		NumberSequenceKeypoint.new(1, 3 + 5 * big),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if big >= 1 then 0.82 else 0.92),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Color = ColorSequence.new(Color3.fromRGB(84, 78, 78))
	smoke.Parent = on
	local light: PointLight? = nil
	if not phone() or big >= 1 then
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 158, 74)
		l.Range = range
		l.Brightness = 1.6 + big
		l.Shadows = false
		l.Parent = on
		light = l
	end
	local f: Flame = { emitters = { fire, smoke }, light = light, bright = 1.6 + big, seed = #flames * 1.7 }
	table.insert(flames, f)
	return f
end

local function burn(f: Flame, on: boolean)
	for _, e in f.emitters do
		e.Enabled = on
	end
	if f.light then
		f.light.Enabled = on
	end
end

-- (the light of a fire is never still)
local function flicker(now: number)
	for _, f in flames do
		if f.light then
			local t = now * 7 + f.seed
			f.light.Brightness = f.bright
				* (0.86 + 0.09 * math.sin(t) + 0.07 * math.sin(t * 2.3 + 1) + 0.05 * math.sin(t * 4.1))
		end
	end
end

-- A watch fire: logs leaning together over embers.
local function watchFire(spec: any)
	local at = CFrame.new(spec[1], Current.height(spec[1], spec[2]), spec[2])
	for i = 0, 5 do
		local a = i * math.pi / 3
		local log =
			piece(folder :: any, "Log", Vector3.new(0.5, 0.5, 3), Color3.fromRGB(58, 42, 32), Enum.Material.Wood)
		log.Anchored = true
		log.CFrame = at * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.8, 0.95) * CFrame.Angles(0.62, 0, 0)
	end
	local embers =
		piece(folder :: any, "Embers", Vector3.new(1.7, 0.5, 1.7), Color3.fromRGB(255, 118, 40), Enum.Material.Neon)
	embers.Anchored = true
	embers.CastShadow = false
	embers.CFrame = at * CFrame.new(0, 0.45, 0)
	flame(embers, 1, 34)
end

-- ── Men ──────────────────────────────────────────────────────────────────────────────────────

local CLOTH, LINEN = Enum.Material.Fabric, Color3.fromRGB(226, 220, 204)

local function props(rig: any, look: any, bundle: number?): { Instance }
	local out: { Instance } = {}
	local model = rig.model
	local function on(name: string, size: Vector3, colour: Color3, at: CFrame, round: boolean?): Part?
		local limb = model:FindFirstChild(name)
		if not (limb and limb:IsA("BasePart")) then
			return nil
		end
		local p = piece(model, "Cast", size, colour, CLOTH)
		p.CastShadow = false
		if round then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = p
		end
		hang(limb, p, at)
		table.insert(out, p)
		return p
	end
	if look.bandage then
		on("Head", Vector3.new(1.27, 0.34, 1.27), LINEN, CFrame.new(0, 0.33, 0) * CFrame.Angles(0, 0, 0.12))
		on("Head", Vector3.new(1.23, 0.24, 1.23), LINEN, CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, -0.3))
	end
	if look.hatless and not look.shawl then
		on("Head", Vector3.new(1.25, 0.34, 1.26), Color3.fromRGB(64, 42, 28), CFrame.new(0, 0.5, 0.04))
	end
	if look.skirt then
		local c = dye(look.skirt)
		on("LowerTorso", Vector3.new(2.08, 0.95, 1.2), c, CFrame.new(0, -0.35, 0))
		on("LowerTorso", Vector3.new(2.3, 1.15, 1.7), c, CFrame.new(0, -1.2, 0.02))
		on("LowerTorso", Vector3.new(1.3, 1.5, 0.1), LINEN, CFrame.new(0, -0.85, -0.86) * CFrame.Angles(-0.08, 0, 0))
	end
	if look.shawl then
		local c = dye(look.shawl)
		on("Head", Vector3.new(1.62, 1.6, 1.5), c, CFrame.new(0, 0.1, 0.2), true)
		on("Head", Vector3.new(1.0, 0.2, 0.16), Color3.fromRGB(64, 42, 28), CFrame.new(0, 0.47, -0.56))
		on("UpperTorso", Vector3.new(2.06, 0.5, 1.08), c, CFrame.new(0, 0.62, 0))
	end
	if look.drum then
		local at = CFrame.new(-0.1, -0.92, -1.02) * CFrame.Angles(0.18, 0, math.rad(90) - 0.1)
		local shell = on("UpperTorso", Vector3.new(1.3, 1.36, 1.36), dye(look.drum), at)
		if shell then
			shell.Shape = Enum.PartType.Cylinder
			for _, k in { -1, 1 } do
				local rim = on("UpperTorso", Vector3.new(0.14, 1.46, 1.46), dye(1), at * CFrame.new(k * 0.62, 0, 0))
				if rim then
					rim.Shape = Enum.PartType.Cylinder
				end
			end
			local skin = on("UpperTorso", Vector3.new(0.04, 1.3, 1.3), LINEN, at * CFrame.new(0.7, 0, 0))
			if skin then
				skin.Shape = Enum.PartType.Cylinder
			end
		end
		for _, side in { "Right", "Left" } do
			on(
				side .. "Hand",
				Vector3.new(0.09, 0.09, 1.1),
				Color3.fromRGB(92, 60, 36),
				CFrame.new(0, -0.1, -0.7) * CFrame.Angles(-0.25, if side == "Right" then 0.25 else -0.25, 0)
			)
		end
	end
	if bundle then
		on("UpperTorso", Vector3.new(1.5, 1.1, 1.1), dye(bundle), CFrame.new(0, -0.35, -1.12), true)
		on("UpperTorso", Vector3.new(0.5, 0.45, 0.5), dye(bundle), CFrame.new(0.1, 0.18, -1.12), true)
	end
	return out
end

local count = 0
local function man(who: string, clip: string?, bundle: number?, bare: boolean?, torch: boolean?): Man
	count += 1
	local person = People.LIST[who]
	local look = if person then { look = person.look } else SceneCasts.LOOKS[who]
	local rig = SoldierFactory.acquire()
	local custom = SoldierFactory.custom(look.look, "Line")
	if look.hatless then
		for i = #custom.kit, 1, -1 do
			if custom.kit[i] == "field-cap" then
				table.remove(custom.kit, i)
			end
		end
	end
	custom.face = if person then person.face else nil
	SoldierFactory.dress(rig, SoldierFactory.sideLook(1), count * 3 + 1, false, 1, true, false, custom)
	local free = bare ~= false and clip ~= "shoulder"
	if free then
		SoldierFactory.disarm(rig, true)
	end
	rig.root.CFrame = HIDDEN
	local made = props(rig, look, bundle or look.bundle)
	local lit: Flame? = nil
	local chest = rig.model:FindFirstChild("UpperTorso")
	if torch and chest and chest:IsA("BasePart") then
		-- (upright through his raised right hand: the clip "lead")
		local stick =
			piece(rig.model, "Cast", Vector3.new(0.26, 0.26, 3), Color3.fromRGB(88, 62, 40), Enum.Material.Wood)
		hang(chest, stick, CFrame.new(1.38, 1.3, -1.3) * CFrame.Angles(math.pi / 2 - 0.14, 0, 0))
		local head =
			piece(rig.model, "Cast", Vector3.new(0.34, 0.34, 0.5), Color3.fromRGB(255, 190, 96), Enum.Material.Neon)
		head.CastShadow = false
		hang(stick, head, CFrame.new(0, 0, -1.65))
		table.insert(made, stick)
		table.insert(made, head)
		lit = flame(head, 0.55, 24)
	end
	return {
		rig = rig,
		props = made,
		torch = lit,
		clip = clip or "",
		seed = count * 0.618 % 1,
		shown = false,
		bare = free,
	}
end

local function dismiss(m: Man)
	local lit = table.find(flames, m.torch :: any)
	if lit then
		table.remove(flames, lit)
	end
	for _, p in m.props do
		p:Destroy()
	end
	SoldierFactory.release(m.rig)
end

local function park(m: Man)
	if m.shown then
		m.shown = false
		if m.torch then
			burn(m.torch, false)
		end
		SoldierFactory.gait(m.rig, "", 1)
		SoldierFactory.clipOff(m.rig)
		table.insert(parts, m.rig.root)
		table.insert(cframes, HIDDEN)
	end
end

-- One frame of him: his root there, his legs at `speed`, his clip over them.
local function show(m: Man, root: CFrame, speed: number, now: number)
	if m.torch and not m.shown then
		burn(m.torch, true)
	end
	m.shown = true
	local rig = m.rig
	SoldierFactory.disarm(rig, m.bare)
	local walks = speed > 0.3 and m.clip ~= "limp"
	SoldierFactory.gait(rig, if walks then "walk" else "", if walks then speed / CART_WALK else 1)
	if m.clip == "" then
		SoldierFactory.clipOff(rig)
	elseif m.clip == "shoulder" then
		SoldierFactory.playClip(rig, "shoulder", 0, now, walks)
	else
		local u = (now / KeyClips.seconds(m.clip) + m.seed) % 1
		SoldierFactory.playClip(rig, m.clip, u, now, walks)
	end
	table.insert(parts, rig.root)
	table.insert(cframes, root)
end

local function standing(x: number, z: number, yaw: number): CFrame
	return CFrame.new(x, TORSO_Y + Current.height(x, z), z) * CFrame.Angles(0, yaw + math.pi, 0)
end

-- ── Wagons ───────────────────────────────────────────────────────────────────────────────────

local OAK, PINE, IRON = Color3.fromRGB(96, 70, 46), Color3.fromRGB(134, 104, 70), Color3.fromRGB(52, 48, 46)
local CANVAS = Color3.fromRGB(208, 198, 172)
local WHEEL_Y, FRONT, REAR, HALF = 2.05, -3.6, 3.5, 2.75
local TEAM = 9.4 -- studs from the wagon's middle to its horses'

local function wheel(model: Model, root: BasePart, x: number, z: number): Weld
	local rim = piece(model, "Wheel", Vector3.new(0.34, 4.1, 4.1), OAK, Enum.Material.Wood)
	rim.Shape = Enum.PartType.Cylinder
	local w = hang(root, rim, CFrame.new(x, WHEEL_Y, z))
	w.Name = "Wheel"
	-- (the rim is a disc: its hub and the light between the spokes are laid on it)
	for _, side in { -1, 1 } do
		local dark = piece(model, "Wheel", Vector3.new(0.04, 3.4, 3.4), Color3.fromRGB(38, 34, 28), Enum.Material.Wood)
		dark.Shape = Enum.PartType.Cylinder
		dark.CastShadow = false
		hang(rim, dark, CFrame.new(side * 0.17, 0, 0))
		for k = 0, 3 do
			local spoke = piece(model, "Wheel", Vector3.new(0.06, 3.5, 0.26), PINE, Enum.Material.Wood)
			spoke.CastShadow = false
			hang(rim, spoke, CFrame.new(side * 0.2, 0, 0) * CFrame.Angles(k * math.pi / 4, 0, 0))
		end
		local hub = piece(model, "Wheel", Vector3.new(0.3, 0.8, 0.8), IRON, Enum.Material.Wood)
		hub.Shape = Enum.PartType.Cylinder
		hang(rim, hub, CFrame.new(side * 0.26, 0, 0))
	end
	return w
end

local function wagon(spec: any): Wagon
	local model = Instance.new("Model")
	model.Name = "Wagon"
	local root = piece(model, "Root", Vector3.new(1, 1, 1), OAK, Enum.Material.Wood)
	root.Anchored = true
	root.Transparency = 1
	root.CFrame = HIDDEN
	model.PrimaryPart = root
	local wood = Enum.Material.WoodPlanks
	local function put(name: string, size: Vector3, colour: Color3, at: CFrame, material: Enum.Material?): Part
		local p = piece(model, name, size, colour, material or wood)
		hang(root, p, at)
		return p
	end
	put("Bed", Vector3.new(4.6, 0.4, 11), OAK, CFrame.new(0, 2.7, 0))
	for _, k in { -1, 1 } do
		put("Side", Vector3.new(0.25, 1.5, 11), PINE, CFrame.new(k * 2.35, 3.55, 0) * CFrame.Angles(0, 0, -k * 0.12))
		put("Rail", Vector3.new(0.34, 0.24, 11.3), OAK, CFrame.new(k * 2.46, 4.35, 0))
	end
	put("End", Vector3.new(4.6, 1.4, 0.25), PINE, CFrame.new(0, 3.5, 5.5))
	put("Front", Vector3.new(4.6, 1.2, 0.25), PINE, CFrame.new(0, 3.4, -5.4))
	put("Seat", Vector3.new(4.4, 0.25, 1.2), OAK, CFrame.new(0, 4.5, -4.8))
	put("Axle", Vector3.new(5.4, 0.35, 0.35), IRON, CFrame.new(0, WHEEL_Y, FRONT))
	put("Axle", Vector3.new(5.4, 0.35, 0.35), IRON, CFrame.new(0, WHEEL_Y, REAR))
	put("Pole", Vector3.new(0.3, 0.3, 11), OAK, CFrame.new(0, 2.5, -10.6) * CFrame.Angles(0.06, 0, 0))
	put("Bar", Vector3.new(5, 0.24, 0.3), OAK, CFrame.new(0, 2.5, -6.2))
	if spec.load == "canvas" then
		-- Three flats of a tilt over hoops, and its dark mouth behind.
		local cloth = Enum.Material.Fabric
		for _, k in { -1, 1 } do
			put("Tilt", Vector3.new(0.14, 2.6, 9.6), CANVAS, CFrame.new(k * 2.36, 5.5, 0.6), cloth)
			put(
				"Tilt",
				Vector3.new(0.14, 2.5, 9.6),
				CANVAS,
				CFrame.new(k * 1.32, 7.35, 0.6) * CFrame.Angles(0, 0, k * math.rad(57)),
				cloth
			)
		end
		put("Tilt", Vector3.new(0.9, 0.14, 9.6), CANVAS, CFrame.new(0, 8.02, 0.6), cloth)
		put("Mouth", Vector3.new(4.4, 3, 0.1), Color3.fromRGB(62, 54, 44), CFrame.new(0, 5.6, 5.1), cloth)
		put("Mouth", Vector3.new(4.4, 3, 0.1), Color3.fromRGB(62, 54, 44), CFrame.new(0, 5.6, -3.9), cloth)
	elseif spec.load == "barrels" then
		for i, at in { { -1.1, -2.6 }, { 1.1, -2.3 }, { -1, 0.2 }, { 1.15, 0.5 }, { -0.1, 3 } } do
			local b = put(
				"Barrel",
				Vector3.new(2.5, 1.9, 1.9),
				if i % 2 == 0 then PINE else Color3.fromRGB(116, 82, 52),
				CFrame.new(at[1], 4.15, at[2]) * CFrame.Angles(0, 0, math.pi / 2)
			)
			b.Shape = Enum.PartType.Cylinder
			for _, h in { -0.7, 0.7 } do
				local hoop = put(
					"Hoop",
					Vector3.new(0.16, 1.98, 1.98),
					IRON,
					CFrame.new(at[1], 4.15 + h, at[2]) * CFrame.Angles(0, 0, math.pi / 2)
				)
				hoop.Shape = Enum.PartType.Cylinder
				hoop.CastShadow = false
			end
		end
	elseif spec.load == "crates" then
		put("Crate", Vector3.new(2, 1.6, 2.4), PINE, CFrame.new(-1, 3.7, -1.8))
		put("Crate", Vector3.new(2, 1.3, 2), OAK, CFrame.new(1.1, 3.55, -1.4) * CFrame.Angles(0, 0.2, 0))
		put("Crate", Vector3.new(1.8, 1.4, 2), PINE, CFrame.new(-0.7, 5.2, -1.6) * CFrame.Angles(0, -0.25, 0))
		put("Trunk", Vector3.new(2.6, 1.5, 1.6), Color3.fromRGB(104, 58, 40), CFrame.new(0.4, 3.65, 1.4))
		put("Bed", Vector3.new(3.6, 0.6, 2.6), LINEN, CFrame.new(-0.2, 3.3, 3.8) * CFrame.Angles(0.12, 0.1, 0), CLOTH)
		put("Table", Vector3.new(2.6, 0.2, 3), OAK, CFrame.new(1.3, 5.1, 2.9) * CFrame.Angles(0, 0, 1.1))
	else -- the hurt lie on straw
		put("Straw", Vector3.new(4.3, 0.5, 9.8), Color3.fromRGB(190, 164, 96), CFrame.new(0, 3.05, 0.4), CLOTH)
	end
	local w: Wagon = {
		model = model,
		root = root,
		wheels = {
			wheel(model, root, HALF, FRONT),
			wheel(model, root, -HALF, FRONT),
			wheel(model, root, HALF, REAR),
			wheel(model, root, -HALF, REAR),
		},
		horses = {},
		men = {},
		rolled = 0,
	}
	for k = 1, 2 do
		local h = Horses.acquire(90 + count, k, Color3.fromRGB(92, 62, 40), Color3.fromRGB(70, 48, 32))
		if h then
			table.insert(w.horses, h)
		end
	end
	if spec.driver then
		table.insert(w.men, { man = man(spec.driver, "sit"), at = CFrame.new(-0.9, 6.35, -4.7) })
	end
	for i, who in spec.ride or {} do
		table.insert(w.men, {
			man = man(who, "sit_hurt"),
			at = CFrame.new(if i % 2 == 1 then -0.95 else 1, 4.95, i * 3 - 3.4)
				* CFrame.Angles(0, if i % 2 == 1 then math.pi * 0.86 else math.pi * 1.1, 0),
		})
	end
	model.Parent = folder
	return w
end

local function stepWagon(w: Wagon, path: Column.Path, d: number, speed: number, dt: number, now: number)
	local fx, fz = Column.at(path, d + 4, 0)
	local bx, bz = Column.at(path, d - 4, 0)
	local fy, by = Current.height(fx, fz), Current.height(bx, bz)
	local root = CFrame.lookAt(Vector3.new(bx, by, bz), Vector3.new(fx, fy, fz)) * CFrame.new(0, 0, -4)
	w.rolled += speed * dt
	-- (a farm wagon on a bad road: it rocks a little)
	root *= CFrame.Angles(0, 0, 0.012 * math.sin(w.rolled * 1.1) + 0.008 * math.sin(w.rolled * 2.7))
	table.insert(parts, w.root)
	table.insert(cframes, root)
	for i, weld in w.wheels do
		local x, z = if i % 2 == 1 then HALF else -HALF, if i <= 2 then FRONT else REAR
		weld.C0 = CFrame.new(x, WHEEL_Y, z) * CFrame.Angles(-w.rolled / WHEEL_Y, 0, 0)
	end
	for k, h in w.horses do
		local x, z, yaw = Column.at(path, d + TEAM, if k == 1 then 1.7 else -1.7)
		Horses.animate(h, speed, dt, k * 3)
		table.insert(parts, h.root)
		table.insert(cframes, Horses.stand(h, x, z, yaw))
	end
	for _, m in w.men do
		show(m.man, root * m.at, 0, now)
	end
end

local function hideWagon(w: Wagon)
	table.insert(parts, w.root)
	table.insert(cframes, HIDDEN)
	for _, h in w.horses do
		table.insert(parts, h.root)
		table.insert(cframes, HIDDEN)
	end
	for _, m in w.men do
		park(m.man)
	end
end

-- ── The column ───────────────────────────────────────────────────────────────────────────────

local function raise(spec: any)
	local units: { Unit } = {}
	for stretch = 0, if phone() then 0 else 1 do
		for _, u in spec.units do
			local unit: Unit = { spec = u, stretch = stretch, man = nil, wagon = nil, horse = nil, shown = false }
			if u.kind == "wagon" then
				unit.wagon = wagon(u)
			else
				unit.man = man(u.who, u.clip, u.bundle, u.bare, u.torch)
				if u.kind == "led" then
					unit.horse = Horses.acquire(97, stretch, Color3.fromRGB(96, 74, 50), Color3.fromRGB(60, 44, 30))
				end
			end
			table.insert(units, unit)
		end
	end
	column = { spec = spec, path = Column.path(spec.path), units = units }
end

local function stepColumn(dt: number, now: number, eye: Vector3)
	local c = column
	if c == nil then
		return
	end
	for i, unit in c.units do
		local d = Column.along(
			c.spec,
			c.path,
			(i - 1) % #c.spec.units + 1,
			since - unit.stretch * SceneCast.APART / c.spec.speed
		)
		local seen = false
		if d then
			local x, z, yaw = Column.at(c.path, d, unit.spec.side)
			seen = (x - eye.X) ^ 2 + (z - eye.Z) ^ 2 < SceneCast.SEEN ^ 2
			if seen then
				local speed = c.spec.speed * (unit.spec.pace or 1)
				if unit.wagon then
					stepWagon(unit.wagon, c.path, d, speed, dt, now)
				elseif unit.man then
					show(unit.man, standing(x, z, yaw), speed, now)
				end
				local h = unit.horse
				if h then
					local hx, hz, hy = Column.at(c.path, d - 5.4, (unit.spec.side or 0) + 1.7)
					Horses.animate(h, speed, dt, 5)
					table.insert(parts, h.root)
					table.insert(cframes, Horses.stand(h, hx, hz, hy))
				end
			end
		end
		if unit.shown and not seen then
			if unit.wagon then
				hideWagon(unit.wagon)
			elseif unit.man then
				park(unit.man)
			end
			if unit.horse then
				table.insert(parts, unit.horse.root)
				table.insert(cframes, HIDDEN)
			end
		end
		unit.shown = seen
	end
end

-- ── Mist ─────────────────────────────────────────────────────────────────────────────────────

local function layMist(spec: any)
	local c = spec.colour or { 236, 222, 206 }
	local k = if phone() then 0.5 else 1
	for _, m in ipairs(spec) do
		local p = piece(folder :: any, "Mist", Vector3.new(m.w, 1, m.d), LINEN, CLOTH)
		p.Anchored = true
		p.Transparency = 1
		p.CFrame = CFrame.new(m.x, (Current.WATER or Current.height(m.x, m.z)) + m.up, m.z)
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Rate = m.rate * k
		e.Lifetime = NumberRange.new(11, 16)
		e.Speed = NumberRange.new(0.1, 0.4)
		e.Acceleration = Vector3.new(0.06, 0.02, 0)
		e.RotSpeed = NumberRange.new(-3, 3)
		e.Rotation = NumberRange.new(0, 360)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 24), NumberSequenceKeypoint.new(1, 40) })
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.8),
			NumberSequenceKeypoint.new(0.7, 0.82),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Color = ColorSequence.new(Color3.fromRGB(c[1], c[2], c[3]))
		e.LightInfluence = 0.6
		e.Parent = p
		table.insert(mists, { e = e, rate = m.rate * k })
	end
end

-- ── Birds ────────────────────────────────────────────────────────────────────────────────────

local function flock(spec: any): { spec: any, birds: { Bird } }
	local birds: { Bird } = {}
	local dark = Color3.fromRGB(44, 42, 46)
	for _ = 1, if phone() then spec.n // 2 else spec.n do
		local made: { BasePart } = {}
		for _, size in { Vector3.new(0.24, 0.2, 1), Vector3.new(1.1, 0.05, 0.45), Vector3.new(1.1, 0.05, 0.45) } do
			local p = piece(folder :: any, "Bird", size, dark, Enum.Material.SmoothPlastic)
			p.Anchored = true
			p.CastShadow = false
			p.CFrame = HIDDEN
			table.insert(made, p)
		end
		table.insert(birds, { body = made[1], wings = { made[2], made[3] } })
	end
	return { spec = spec, birds = birds }
end

local function stepFlock(f: { spec: any, birds: { Bird } })
	local s = f.spec
	local a, b = s.from, s.to
	for i, bird in f.birds do
		local r1, r2, r3 = i * 0.618 % 1, i * 0.377 % 1, i * 0.754 % 1
		local t = sceneAt - s.at - r1 * 1.6
		local at = HIDDEN
		if t > 0 and t < s.seconds then
			local u = t / s.seconds
			local go = 0.35 * u + 0.65 * u * u -- (slow off the water)
			local ground = Current.height(a[1], a[3])
			local function where(v: number): Vector3
				local spread = 4 + 16 * v
				return Vector3.new(
					a[1] + (b[1] - a[1]) * v + (r2 - 0.5) * 2 * spread,
					ground + a[2] + (b[2] - a[2]) * v ^ 0.8 + (r3 - 0.5) * spread,
					a[3] + (b[3] - a[3]) * v + (r1 - 0.5) * 2 * spread
				)
			end
			local here = where(go)
			at = CFrame.lookAt(here, where(go + 0.02))
			local flap = 0.75 * math.sin(t * (15 + 4 * r2) + i)
			for k, wing in bird.wings do
				local side = if k == 1 then 1 else -1
				table.insert(parts, wing)
				table.insert(cframes, at * CFrame.Angles(0, 0, side * flap) * CFrame.new(side * 0.6, 0, 0))
			end
		else
			for _, wing in bird.wings do
				table.insert(parts, wing)
				table.insert(cframes, HIDDEN)
			end
		end
		table.insert(parts, bird.body)
		table.insert(cframes, at)
	end
end

-- ── A scene ──────────────────────────────────────────────────────────────────────────────────

local lastPoses: { [number]: any } = {}

-- Regiments on the march, wherever the Sim has them; and where everyone is, for those who go with a regiment.
local function staged(poses: { [number]: any }, info: any): { [number]: any }
	local spec = scene and battle.scenes[scene]
	lastPoses = poses
	if not (spec and spec.marches) then
		return poses
	end
	local out = table.clone(poses)
	for _, m in spec.marches do
		local pose = poses[m.id]
		if pose and sceneAt >= m.from and sceneAt < m.till then
			local p = table.clone(pose)
			local gone = m.speed * (sceneAt - m.at)
			p.x = m.x + math.sin(pose.facing) * gone - info.originX
			p.z = m.z + math.cos(pose.facing) * gone - info.originZ
			p.speed, p.targetId = m.speed, 0
			out[m.id] = p
		end
	end
	lastPoses = out
	return out
end

local function clearScene()
	for _, c in cast do
		if c.horse then
			SoldierFactory.mount(c.man.rig, false)
			Horses.release(c.horse)
		end
		dismiss(c.man)
	end
	table.clear(cast)
	for _, f in flocks do
		for _, b in f.birds do
			b.body:Destroy()
			for _, w in b.wings do
				w:Destroy()
			end
		end
	end
	table.clear(flocks)
	for id in acting do
		local view = SoldierRenderer.view(id)
		if view then
			view.act, view.dip = nil, nil
		end
	end
	table.clear(acting)
	SoldierRenderer.staged = nil
end

local function setScene(spec: any)
	for _, c in spec.cast or {} do
		local made: any = { spec = c, man = man(c.who, c.clip, c.bundle, c.bare, c.torch), horse = nil, path = nil }
		if c.path then
			made.path = Column.path(c.path)
		end
		if c.kind == "rider" then
			made.horse = Horses.acquire(95, c.horse or 7, Color3.fromRGB(44, 60, 122), Color3.fromRGB(222, 182, 52))
			SoldierFactory.disarm(made.man.rig, false)
			SoldierFactory.mount(made.man.rig, true)
		end
		table.insert(cast, made)
	end
	for _, b in spec.birds or {} do
		table.insert(flocks, flock(b))
	end
	for _, a in spec.acts or {} do
		local view = SoldierRenderer.view(a.id)
		if view == nil then
			continue
		end
		acting[a.id] = true
		if a.cheer then
			view.act = function(slot: number): (string?, number)
				return FieldClips.cheer(sceneAt - a.from, slot)
			end
		elseif a.lower then
			view.dip = function(slot: number): number
				local u = math.clamp((sceneAt - a.from - slot % 2 * 0.4) / (a.to - a.from), 0, 1)
				return 0.95 * u * u * (3 - 2 * u) -- (radians: a salute; 1.25 is the ground)
			end
		elseif a.raise then
			view.dip = function(slot: number): number
				local u = math.clamp((sceneAt - a.from - slot % 2 * 0.35) / (a.to - a.from), 0, 1)
				if sceneAt < a.down then
					return 0
				end
				return 1.25 * (1 - u) ^ 2 * (1 + 0.12 * math.sin(u * 9))
			end
		else
			local long = KeyClips.seconds(a.clip)
			view.act = function(slot: number): (string?, number)
				local t = sceneAt - a.from - (slot * 0.618 % 1) * (a.to - a.from)
				if t < 0 or t > long then
					return nil, 0
				end
				return a.clip, t / long
			end
		end
	end
	SoldierRenderer.staged = staged
end

local function stepCast(dt: number, now: number)
	for _, c in cast do
		local s = c.spec
		local x, z, yaw, speed = s.x or 0, s.z or 0, s.yaw or 0, 0
		local lost = false -- he goes with a regiment that isn't there any more
		if s.with then
			local view = SoldierRenderer.view(s.with)
			local pose = lastPoses[s.with]
			if view and pose then
				yaw, speed = pose.facing, pose.speed
				local fx, fz = math.sin(yaw), math.cos(yaw)
				x = view.lastX + fx * s.ahead - fz * s.right
				z = view.lastZ + fz * s.ahead + fx * s.right
			else
				lost = true
			end
		elseif c.path then
			local d = math.max(0, (sceneAt - (s.at or 0)) * s.speed)
			x, z, yaw = Column.at(c.path, math.min(d, c.path.long), 0)
			speed = if d > 0 and d < c.path.long then s.speed else 0
		end
		local m = c.man
		if lost or (s.from and sceneAt < s.from) or (s.till and sceneAt > s.till) then
			park(m)
			if c.horse then
				table.insert(parts, c.horse.root)
				table.insert(cframes, HIDDEN)
			end
		elseif c.horse then
			local h = c.horse
			Horses.animate(h, speed, dt, 2)
			local hc = Horses.stand(h, x, z, yaw)
			table.insert(parts, h.root)
			table.insert(cframes, hc)
			local clip, u = Horses.riderClip(h, now, 1)
			m.shown = true
			SoldierFactory.playClip(m.rig, SoldierFactory.riderClip(m.rig, clip), math.clamp(u, 0, 1), now, false)
			table.insert(parts, m.rig.root)
			table.insert(cframes, Horses.seat(h, hc) * RIDER_UP)
		else
			show(m, standing(x, z, yaw), speed, now)
		end
	end
end

-- ── Out ──────────────────────────────────────────────────────────────────────────────────────

function SceneCast.begin(key: string, gone: number?)
	SceneCast.stop()
	local spec = SceneCasts.get(key)
	if spec == nil then
		return
	end
	battle, since, lightAt = spec, gone or 0, -math.huge
	local f = Instance.new("Folder")
	f.Name = "SceneCast"
	f.Parent = workspace
	folder = f
	if spec.column then
		raise(spec.column)
	end
	if spec.mist then
		layMist(spec.mist)
	end
	for _, at in spec.fires or {} do
		watchFire(at)
	end
end

function SceneCast.stop()
	if battle == nil then
		return
	end
	SceneCast.at(nil, 0)
	local gone: { Unit } = if column then column.units else {}
	for _, unit in gone do
		local w = unit.wagon
		if w then
			for _, h in w.horses do
				Horses.release(h)
			end
			for _, m in w.men do
				dismiss(m.man)
			end
		end
		if unit.man then
			dismiss(unit.man)
		end
		if unit.horse then
			Horses.release(unit.horse)
		end
	end
	column, battle = nil, nil
	table.clear(mists)
	table.clear(flames)
	if folder then
		folder:Destroy()
		folder = nil
	end
	SceneLight.off()
end

function SceneCast.at(name: string?, t: number)
	sceneAt = t
	if name ~= scene then
		scene = name
		clearScene()
		local spec = if name and battle then battle.scenes[name] else nil
		if spec then
			setScene(spec)
		end
	end
end

-- The light now, for the film tool.
function SceneCast.light(): SceneLight.Light?
	local l = if battle then battle.light else nil
	if l == nil then
		return nil
	end
	return SceneLight.between(l.from, l.to, math.clamp(since / (l.over or 480), 0, 1))
end

-- How high a scene has the colours on node `id`'s pole (0 to 1), when it raises them itself; nil: as the battle has it.
function SceneCast.hoist(id: number): number?
	local spec = if battle and scene then battle.scenes[scene] else nil
	local h = if spec then spec.hoist else nil
	if h == nil or h.node ~= id then
		return nil
	end
	local u = math.clamp((sceneAt - h.from) / (h.to - h.from), 0, 1)
	return u * u * (3 - 2 * u)
end

function SceneCast.step(dt: number)
	if battle == nil then
		return
	end
	table.clear(parts)
	table.clear(cframes)
	since += dt
	local now = os.clock()
	stepColumn(dt, now, workspace.CurrentCamera.CFrame.Position)
	stepCast(dt, now)
	for _, f in flocks do
		stepFlock(f)
	end
	flicker(now)
	if since - lightAt > 2 or since < lightAt then
		lightAt = since
		local l = SceneCast.light()
		if l then
			SceneLight.put(l)
		end
		local left = if scene then 1 else math.clamp(1 - since / (battle.mist and battle.mist.lifts or 60), 0, 1)
		for _, m in mists do
			m.e.Rate = m.rate * left
			m.e.Enabled = left > 0
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return SceneCast
