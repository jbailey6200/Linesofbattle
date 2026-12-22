--!strict
--[[
	VfxController (bible 8.4, 7B.6): smoke, flashes and sound, from BattleEvent records.
	- Every volley draws its sim smoke cloud for the cloud's full life (12 s): one pooled smoke
	  volume 15 studs ahead of the line, as wide as the line and 20 deep, so players see the smoke that
	  costs accuracy. The pool holds 40, the sim's cap; the oldest is reused.
	- A short burst at the front (Emit) adds the look of the shot; muzzle flashes are particle bursts,
	  never lights. Round shot and shells: a flash and a puff at the battery, a dust kick at the target.
	- Sound: up to 24 pooled sounds through a "Battle" SoundGroup, near / mid / far variants by
	  distance. Placeholder sounds from the client's own rbxasset://sounds for now (volley and cannon;
	  canister uses the cannon's), until real recordings are picked.
	- Phones (Touch) cut particle counts in half, never lifetimes.
]]

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local HillField = require(ReplicatedStorage.Shared.Maps.HillField)

local VfxController = {}

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local FLASH_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local CLOUD_LIFE = 12
local CLOUD_AHEAD, CLOUD_DEPTH = 15, 20
local MAX_CLOUDS = 40
local MAX_SOUNDS = 24
-- Sound ids by distance band (near < 150, mid < 400, far beyond), with a playback speed so far
-- shots sound duller. PLACEHOLDERS: sounds that ship with every Roblox client (rbxasset://sounds),
-- so they always load and cost no asset rights. Swap for real musket and cannon recordings at the
-- sound intake; the code doesn't change.
type SoundSet = { near: string, mid: string, far: string, speed: { near: number, mid: number, far: number } }
local VOLLEY_SOUNDS: SoundSet = {
	near = "rbxasset://sounds/snap.wav",
	mid = "rbxasset://sounds/snap.wav",
	far = "rbxasset://sounds/bass.wav",
	speed = { near = 0.8, mid = 0.6, far = 0.7 },
}
local CANNON_SOUNDS: SoundSet = {
	near = "rbxasset://sounds/impact_explosion_03.mp3",
	mid = "rbxasset://sounds/impact_explosion_03.mp3",
	far = "rbxasset://sounds/bass.wav",
	speed = { near = 0.9, mid = 0.75, far = 0.5 },
}

type Cloud = { part: Part, smoke: ParticleEmitter, endsAt: number }

-- Cannonballs are the one projectile drawn in flight. The path matches the sim's round shot
-- (Balance.roundShot, display copy): it grazes 30 studs short of the aim point, then runs 60 studs,
-- skipping over heads from 40 to 48. Speed is a believable on-screen speed, not the real one.
VfxController.BALL_SPEED = 220
local BALL_RUN, SKIP_START, SKIP_END = 60, 40, 48
local BALL_POOL = 10
type Ball = {
	part: Part,
	active: boolean,
	t: number, -- seconds since firing
	gun: Vector3,
	graze: Vector3,
	dir: Vector3,
	toGraze: number, -- seconds to the graze point
	dusted: number, -- dust kicks done (graze, skip landing, end)
}
local balls: { Ball } = {}
local nextBall = 1

-- Rolling volley (Jeremy Dec 21): a volley starts at two or three men and spreads along the line in
-- about a second; each shot has its own flash, a warm glow at the men's feet, a few sparks and a puff
-- that joins the bank of smoke along the front, drifting sideways and thinning over several seconds.
local SHOT_POOL = 48
local RIPPLE = 1.0 -- seconds for a volley to run along the line
type Shot = { part: Part, flash: ParticleEmitter, puff: ParticleEmitter, sparks: ParticleEmitter, light: PointLight }
local shots: { Shot } = {}
local nextShot = 1
type Pending = { at: number, pos: Vector3, facing: number, sound: boolean }
local pending: { Pending } = {}

local folder: Folder? = nil
local clouds: { Cloud } = {}
local nextCloud = 1
local burst: { part: Part, smoke: ParticleEmitter, flash: ParticleEmitter }? = nil
local sounds: { Sound } = {}
local nextSound = 1
local clock = 0

local function particleScale(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 0.5 else 1
end

local function anchoredPart(name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(4, 1, 1)
	p.Parent = folder
	return p
end

local function smokeEmitter(parent: Instance, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE_TEXTURE
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = rate
	e.Enabled = false
	e.Lifetime = NumberRange.new(4, 6)
	e.Speed = NumberRange.new(0.5, 1.5)
	e.Acceleration = Vector3.new(0, 0.5, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 14) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.7, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Color = ColorSequence.new(Color3.fromRGB(225, 225, 220))
	e.Parent = parent
	return e
end

local function build()
	local f = Instance.new("Folder")
	f.Name = "BattleVfx"
	f.Parent = workspace
	folder = f
	for _ = 1, BALL_POOL do
		local p = anchoredPart("Cannonball")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(0.7, 0.7, 0.7)
		p.Transparency = 1
		p.Color = Color3.fromRGB(35, 35, 38)
		p.Material = Enum.Material.Metal
		table.insert(balls, {
			part = p,
			active = false,
			t = 0,
			gun = Vector3.zero,
			graze = Vector3.zero,
			dir = Vector3.zAxis,
			toGraze = 0,
			dusted = 0,
		})
	end
	for _ = 1, MAX_CLOUDS do
		local p = anchoredPart("SmokeCloud")
		table.insert(clouds, { part = p, smoke = smokeEmitter(p, 3), endsAt = 0 })
	end
	for _ = 1, SHOT_POOL do
		local p = anchoredPart("Shot")
		p.Size = Vector3.new(1, 1, 1)
		local flash = Instance.new("ParticleEmitter")
		flash.Texture = FLASH_TEXTURE
		flash.Enabled = false
		flash.Lifetime = NumberRange.new(0.06, 0.12)
		flash.Speed = NumberRange.new(4, 8)
		flash.SpreadAngle = Vector2.new(12, 12)
		flash.EmissionDirection = Enum.NormalId.Front
		flash.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0.4) })
		flash.LightEmission = 1
		flash.Color = ColorSequence.new(Color3.fromRGB(255, 214, 140))
		flash.Parent = p
		local puff = Instance.new("ParticleEmitter")
		puff.Texture = SMOKE_TEXTURE
		puff.Enabled = false
		puff.EmissionDirection = Enum.NormalId.Front
		puff.Lifetime = NumberRange.new(8, 12)
		puff.Speed = NumberRange.new(5, 9)
		puff.Drag = 1.6 -- shoots forward, then hangs
		puff.SpreadAngle = Vector2.new(18, 10)
		puff.Acceleration = Vector3.new(0.6, 0.25, 0.2) -- a light wind drifts the bank sideways
		puff.RotSpeed = NumberRange.new(-12, 12)
		puff.Rotation = NumberRange.new(0, 360)
		puff.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 4),
			NumberSequenceKeypoint.new(0.15, 9),
			NumberSequenceKeypoint.new(1, 17),
		})
		puff.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.6, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		puff.Color = ColorSequence.new(Color3.fromRGB(236, 236, 232))
		puff.Parent = p
		local sparks = Instance.new("ParticleEmitter")
		sparks.Enabled = false
		sparks.EmissionDirection = Enum.NormalId.Front
		sparks.Lifetime = NumberRange.new(0.2, 0.45)
		sparks.Speed = NumberRange.new(10, 18)
		sparks.SpreadAngle = Vector2.new(25, 25)
		sparks.Acceleration = Vector3.new(0, -30, 0)
		sparks.Size = NumberSequence.new(0.12)
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90))
		sparks.Parent = p
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Range = 10
		light.Brightness = 0
		light.Shadows = false
		light.Parent = p
		table.insert(shots, { part = p, flash = flash, puff = puff, sparks = sparks, light = light })
	end
	local bp = anchoredPart("VolleyBurst")
	local flash = Instance.new("ParticleEmitter")
	flash.Texture = FLASH_TEXTURE
	flash.Enabled = false
	flash.Shape = Enum.ParticleEmitterShape.Box
	flash.Lifetime = NumberRange.new(0.08, 0.15)
	flash.Speed = NumberRange.new(0, 1)
	flash.Size = NumberSequence.new(1.5)
	flash.LightEmission = 1
	flash.Color = ColorSequence.new(Color3.fromRGB(255, 200, 120))
	flash.Parent = bp
	burst = { part = bp, smoke = smokeEmitter(bp, 0), flash = flash }

	local group = Instance.new("SoundGroup")
	group.Name = "Battle"
	group.Parent = SoundService
	for _ = 1, MAX_SOUNDS do
		local s = Instance.new("Sound")
		s.SoundGroup = group
		s.RollOffMaxDistance = 1500
		s.Parent = anchoredPart("SoundSource")
		table.insert(sounds, s)
	end
end

local function play(set: SoundSet, at: Vector3)
	local d = (workspace.CurrentCamera.CFrame.Position - at).Magnitude
	local band = if d < 150 then "near" elseif d < 400 then "mid" else "far"
	local id = (set :: any)[band] :: string
	if id == "" then
		return
	end
	local s = sounds[nextSound]
	nextSound = nextSound % MAX_SOUNDS + 1;
	(s.Parent :: BasePart).CFrame = CFrame.new(at)
	s.SoundId = id
	s.PlaybackSpeed = (set.speed :: any)[band]
	s:Play()
end

-- One musket going off at `pos`, muzzle toward `facing`.
local function fireShot(pos: Vector3, facing: number)
	local s = shots[nextShot]
	nextShot = nextShot % SHOT_POOL + 1
	s.part.CFrame = CFrame.lookAt(pos, pos + Vector3.new(math.sin(facing), 0, math.cos(facing)))
	local scale = particleScale()
	s.flash:Emit(2)
	s.sparks:Emit(math.ceil(4 * scale))
	s.puff:Emit(math.ceil(5 * scale))
	s.light.Brightness = 3
	task.delay(0.09, function()
		s.light.Brightness = 0
	end)
end

-- A volley from a line whose front center is (x, z), facing `facing`, `width` studs wide.
function VfxController.volley(x: number, z: number, facing: number, width: number, files: number)
	if burst == nil then
		return
	end
	local fx, fz = math.sin(facing), math.cos(facing)
	local rx, rz = math.cos(facing), -math.sin(facing)
	local y0 = HillField.height(x, z)
	local front = CFrame.lookAt(Vector3.new(x, y0 + 3.5, z), Vector3.new(x + fx, y0 + 3.5, z + fz))
	-- The ripple: fire starts at two or three men and runs outward along the line in about a second.
	local half = math.max(width, 2) / 2
	local starts = { (math.random() - 0.5) * width, (math.random() - 0.5) * width }
	if width > 40 then
		table.insert(starts, (math.random() - 0.5) * width)
	end
	local count = math.clamp(math.ceil(files * 0.8), 1, 36)
	local soundsLeft = 4
	for n = 1, count do
		local off = -half + (n - 0.5) * (width / count) + (math.random() - 0.5) * 1.2
		local nearest = math.huge
		for _, s in starts do
			nearest = math.min(nearest, math.abs(off - s))
		end
		local delay = nearest / half * RIPPLE * 0.7 + math.random() * 0.25
		local px, pz = x + rx * off + fx * 1.2, z + rz * off + fz * 1.2
		local pos = Vector3.new(px, HillField.height(px, pz) + 4.2, pz)
		local sound = soundsLeft > 0 and (n % math.max(1, count // 4) == 0)
		if sound then
			soundsLeft -= 1
		end
		table.insert(pending, { at = clock + delay, pos = pos, facing = facing, sound = sound })
	end

	-- The sim's cloud: 15 ahead, line-wide, 20 deep, for its full life.
	local cloud = clouds[nextCloud]
	nextCloud = nextCloud % MAX_CLOUDS + 1
	cloud.part.Size = Vector3.new(math.max(width, 2), 4, CLOUD_DEPTH)
	cloud.part.CFrame = front * CFrame.new(0, 1, -CLOUD_AHEAD)
	cloud.smoke.Rate = 2 * particleScale() * math.max(width, 10) / 50
	cloud.smoke.Enabled = true
	cloud.endsAt = clock + CLOUD_LIFE
end

-- A gun or howitzer fired from (gx, gz) at (tx, tz).
function VfxController.cannon(gx: number, gz: number, tx: number, tz: number)
	if burst == nil then
		return
	end
	local scale = particleScale()
	burst.part.Size = Vector3.new(2, 1, 2)
	burst.part.CFrame = CFrame.new(gx, 2, gz)
	burst.flash:Emit(math.ceil(6 * scale))
	burst.smoke:Emit(math.ceil(8 * scale))
	burst.part.CFrame = CFrame.new(tx, 0.5, tz)
	burst.smoke:Emit(math.ceil(4 * scale)) -- dust kick at the target
	play(CANNON_SOUNDS, Vector3.new(gx, 2, gz))
end

local function dust(at: Vector3, amount: number)
	if burst then
		burst.part.Size = Vector3.new(2, 1, 2)
		burst.part.CFrame = CFrame.new(at.X, 0.5, at.Z)
		burst.smoke:Emit(math.ceil(amount * particleScale()))
	end
end

-- A round shot from the gun (gx, gz) that grazes at (sx, sz) heading along `heading`.
function VfxController.ball(gx: number, gz: number, sx: number, sz: number, heading: number)
	if #balls == 0 then
		return
	end
	local b = balls[nextBall]
	nextBall = nextBall % BALL_POOL + 1
	b.active = true
	b.t = 0
	b.gun = Vector3.new(gx, 2.5, gz)
	b.graze = Vector3.new(sx, 0.6, sz)
	b.dir = Vector3.new(math.sin(heading), 0, math.cos(heading))
	b.toGraze = (b.graze - b.gun).Magnitude / VfxController.BALL_SPEED
	b.dusted = 0
	b.part.Transparency = 0
	b.part.CFrame = CFrame.new(b.gun)
end

-- Height of the ball `d` studs past the graze point: low through the ranks, up over heads in the skip.
local function heightAlong(d: number): number
	if d >= SKIP_START and d <= SKIP_END then
		local u = (d - SKIP_START) / (SKIP_END - SKIP_START)
		return 1.2 + 5 * math.sin(u * math.pi)
	end
	return 1.2
end

local function stepBalls(dt: number)
	for _, b in balls do
		if b.active then
			b.t += dt
			local pos: Vector3
			if b.t < b.toGraze then
				pos = b.gun:Lerp(b.graze, b.t / b.toGraze)
			else
				local d = (b.t - b.toGraze) * VfxController.BALL_SPEED
				if b.dusted == 0 then
					dust(b.graze, 4)
					b.dusted = 1
				elseif b.dusted == 1 and d >= SKIP_END then
					dust(b.graze + b.dir * SKIP_END, 3)
					b.dusted = 2
				end
				if d >= BALL_RUN then
					dust(b.graze + b.dir * BALL_RUN, 2)
					b.active = false
					b.part.Transparency = 1
					continue
				end
				local ground = b.graze + b.dir * d
				pos = Vector3.new(ground.X, heightAlong(d), ground.Z)
			end
			b.part.CFrame = CFrame.new(pos)
		end
	end
end

function VfxController.update(dt: number)
	clock += dt
	stepBalls(dt)
	-- The rolling volley's shots whose moment has come.
	local i = 1
	while i <= #pending do
		local p = pending[i]
		if clock >= p.at then
			fireShot(p.pos, p.facing)
			if p.sound then
				play(VOLLEY_SOUNDS, p.pos)
			end
			pending[i] = pending[#pending]
			pending[#pending] = nil
		else
			i += 1
		end
	end
	for _, c in clouds do
		if c.smoke.Enabled and clock >= c.endsAt then
			c.smoke.Enabled = false
		end
	end
end

function VfxController.activeClouds(): number
	local n = 0
	for _, c in clouds do
		if c.smoke.Enabled then
			n += 1
		end
	end
	return n
end

function VfxController.init(_controllers: { [string]: any }) end

function VfxController.start()
	build()
end

return VfxController
