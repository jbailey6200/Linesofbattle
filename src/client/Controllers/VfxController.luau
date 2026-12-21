--!strict
--[[
	VfxController (bible 8.4, 7B.6): smoke, flashes and sound, from BattleEvent records.
	- Every volley draws its sim smoke cloud for the cloud's full life (12 s): one pooled smoke
	  volume 15 studs ahead of the line, as wide as the line and 20 deep, so players see the smoke that
	  costs accuracy. The pool holds 40, the sim's cap; the oldest is reused.
	- A short burst at the front (Emit) adds the look of the shot; muzzle flashes are particle bursts,
	  never lights. Round shot and shells: a flash and a puff at the battery, a dust kick at the target.
	- Sound: up to 24 pooled sounds through a "Battle" SoundGroup, near / mid / far variants by
	  distance. Sound ids are empty until free assets are picked (asset intake), and then nothing plays.
	- Phones (Touch) cut particle counts in half, never lifetimes.
]]

local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local VfxController = {}

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local FLASH_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local CLOUD_LIFE = 12
local CLOUD_AHEAD, CLOUD_DEPTH = 15, 20
local MAX_CLOUDS = 40
local MAX_SOUNDS = 24
-- Sound ids by distance band (near < 150, mid < 400, far beyond). Empty until assets are picked.
local VOLLEY_SOUNDS = { near = "", mid = "", far = "" }
local CANNON_SOUNDS = { near = "", mid = "", far = "" }

type Cloud = { part: Part, smoke: ParticleEmitter, endsAt: number }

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
	for _ = 1, MAX_CLOUDS do
		local p = anchoredPart("SmokeCloud")
		table.insert(clouds, { part = p, smoke = smokeEmitter(p, 3), endsAt = 0 })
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

local function play(set: { near: string, mid: string, far: string }, at: Vector3)
	local d = (workspace.CurrentCamera.CFrame.Position - at).Magnitude
	local id = if d < 150 then set.near elseif d < 400 then set.mid else set.far
	if id == "" then
		return
	end
	local s = sounds[nextSound]
	nextSound = nextSound % MAX_SOUNDS + 1;
	(s.Parent :: BasePart).CFrame = CFrame.new(at)
	s.SoundId = id
	s:Play()
end

-- A volley from a line whose front center is (x, z), facing `facing`, `width` studs wide.
function VfxController.volley(x: number, z: number, facing: number, width: number, files: number)
	if burst == nil then
		return
	end
	local fx, fz = math.sin(facing), math.cos(facing)
	local front = CFrame.lookAt(Vector3.new(x, 3.5, z), Vector3.new(x + fx, 3.5, z + fz))
	local scale = particleScale()
	burst.part.Size = Vector3.new(math.max(width, 2), 1, 1)
	burst.part.CFrame = front * CFrame.new(0, 0, -2.5)
	burst.flash:Emit(math.ceil(files * scale))
	burst.smoke:Emit(math.ceil(math.min(files * 2, 60) * scale))

	-- The sim's cloud: 15 ahead, line-wide, 20 deep, for its full life.
	local cloud = clouds[nextCloud]
	nextCloud = nextCloud % MAX_CLOUDS + 1
	cloud.part.Size = Vector3.new(math.max(width, 2), 4, CLOUD_DEPTH)
	cloud.part.CFrame = front * CFrame.new(0, 1, -CLOUD_AHEAD)
	cloud.smoke.Rate = 3 * scale * math.max(width, 10) / 50
	cloud.smoke.Enabled = true
	cloud.endsAt = clock + CLOUD_LIFE
	play(VOLLEY_SOUNDS, front.Position)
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

function VfxController.update(dt: number)
	clock += dt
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
