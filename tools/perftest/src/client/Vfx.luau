--!strict
--[[
	Vfx (perf test): one pooled smoke and flash emitter per regiment, fired with Emit() on each volley.
	Built-in particle textures only, so the test needs no uploaded assets.
	Caps follow bible 8.4 in spirit: a fixed number of particles per volley, scaled by files.
]]

local Vfx = {}

export type Emitter = { part: Part, smoke: ParticleEmitter, flash: ParticleEmitter }

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local FLASH_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local MAX_SMOKE_PER_VOLLEY = 60

Vfx.enabled = true

function Vfx.new(parent: Instance): Emitter
	local part = Instance.new("Part")
	part.Name = "VolleyEmitter"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.new(4, 1, 1)
	part.Parent = parent

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = SMOKE_TEXTURE
	smoke.Enabled = false
	smoke.Shape = Enum.ParticleEmitterShape.Box
	smoke.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	smoke.Lifetime = NumberRange.new(6, 9)
	smoke.Speed = NumberRange.new(2, 4)
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.EmissionDirection = Enum.NormalId.Front
	smoke.Acceleration = Vector3.new(0, 0.6, 0)
	smoke.Drag = 1
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 12) })
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.7, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Color = ColorSequence.new(Color3.fromRGB(225, 225, 220))
	smoke.LightInfluence = 1
	smoke.Parent = part

	local flash = Instance.new("ParticleEmitter")
	flash.Name = "Flash"
	flash.Texture = FLASH_TEXTURE
	flash.Enabled = false
	flash.Shape = Enum.ParticleEmitterShape.Box
	flash.Lifetime = NumberRange.new(0.08, 0.15)
	flash.Speed = NumberRange.new(0, 1)
	flash.Size = NumberSequence.new(1.5)
	flash.LightEmission = 1
	flash.Color = ColorSequence.new(Color3.fromRGB(255, 200, 120))
	flash.Parent = part

	return { part = part, smoke = smoke, flash = flash }
end

-- One volley along a front: frontCFrame faces the enemy, width in studs, files fire.
function Vfx.volley(emitter: Emitter, frontCFrame: CFrame, width: number, files: number)
	if not Vfx.enabled then
		return
	end
	emitter.part.Size = Vector3.new(math.max(width, 1), 1, 1)
	emitter.part.CFrame = frontCFrame * CFrame.new(0, 0.5, -2.5)
	emitter.flash:Emit(files)
	emitter.smoke:Emit(math.min(files * 2, MAX_SMOKE_PER_VOLLEY))
end

return Vfx
