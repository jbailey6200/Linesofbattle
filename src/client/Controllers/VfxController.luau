--!strict
--[[
	VfxController (bible 8.4, 7B.6): smoke, flashes and sound, from BattleEvent records.
	- Every volley draws its sim smoke cloud for the cloud's full life (12 s): one pooled smoke
	  volume 15 studs ahead of the line, as wide as the line and 20 deep, so players see the smoke that
	  costs accuracy. The pool holds 40, the sim's cap; the oldest is reused.
	- A short burst at the front (Emit) adds the look of the shot; muzzle flashes are particle bursts,
	  never lights. Round shot and shells: a flash and a puff at the battery, a dust kick at the target.
	- Sound: this module says where and when, Sound/BattleSound what plays (docs/sound.md). The cracks
	  of a volley follow the men who fired.
	- Charges: dust all along the clash and a short shake of a near camera (the Shake setting); hoof
	  dust behind moving horse.
	- Phones (Touch) cut particle counts in half, never lifetimes. The Smoke setting off: thin smoke,
	  fewer puffs that go sooner. A budget caps the particles born each second (Render/VfxRules).
	- Item 9: faint streaks along each musket ball's path (pooled, 64; 32 on phones), dirt where a miss
	  lands, a hiss when one passes the camera; a killed man falls as his ball reaches him (ShotTrails).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local LineOfSight = require(ReplicatedStorage.Shared.Sim.LineOfSight)
local MAP_GRID = if Current.grid ~= nil then (Current :: any).grid() else nil
Current.changed(function()
	MAP_GRID = Current.grid()
end)
local GunState = require(script.Parent.Parent.Render.GunState)
local ShotTrails = require(script.Parent.Parent.Render.ShotTrails)
local VfxRules = require(script.Parent.Parent.Render.VfxRules)
local BattleSound = require(script.Parent.Parent.Sound.BattleSound)
local SoundPlayer = require(script.Parent.Parent.Sound.SoundPlayer)

local VfxController = {}

local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local FLASH_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local CLOUD_LIFE = 12
local CLOUD_AHEAD, CLOUD_DEPTH = 15, 20
local MOUNTED_HIGH = 7 -- a rider's levelled pistol above the ground
local MAX_CLOUDS = 40
local CLOUD_LIFETIME, PUFF_LIFETIME = { 4, 6 }, { 8, 12 } -- seconds a particle of each lives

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
type Shot = { part: Part, flash: ParticleEmitter, puff: ParticleEmitter, sparks: ParticleEmitter, light: PointLight }
local shots: { Shot } = {}
local nextShot = 1
type Pending = { at: number, pos: Vector3, kind: string }
local pending: { Pending } = {} -- cracks still to come

-- Item 9: musket ball streaks. A volley is armed when its record arrives; each man's shot (at his
-- moment in the rolling volley) then takes one: a killed man's ball goes to him and he falls as it
-- arrives, the rest are misses from the volley's seed that kick up dirt where they land.
-- A ball passing the camera whizzes.
type Streak = {
	part: Part,
	active: boolean,
	from: Vector3,
	dir: Vector3,
	total: number,
	t: number,
	dirt: boolean,
	hissed: boolean,
}
local streaks: { Streak } = {}
local nextStreak = 1
type Armed = { to: number, victims: { number }, spread: number, rng: ShotTrails.Rng, at: number }
local armed: { [number]: Armed } = {}
local controllersRef: { [string]: any } = {}

local folder: Folder? = nil
local clouds: { Cloud } = {}
local nextCloud = 1
local burst: { part: Part, smoke: ParticleEmitter, flash: ParticleEmitter }? = nil
local clock = 0

-- Dust: brown, low and quickly gone (hooves, a charge's clash, scuffling feet).
local DUST_POOL = 12
local DUST_COLOR = Color3.fromRGB(150, 128, 98)
type Dust = { part: Part, dust: ParticleEmitter, sparks: ParticleEmitter }
local dusts: { Dust } = {}
local nextDust = 1
local budget = VfxRules.budget(false)
local thin = false -- the Smoke setting is off
local hoofAt: { [number]: number } = {} -- when each troop's next puff is due
local horse: { at: Vector3, d: number, speed: number }? = nil -- the nearest moving horse this frame
local wheels: { at: Vector3, d: number }? = nil -- and the nearest moving guns
local shake = { strength = 0, from = 0 }

local function particleScale(): number
	return VfxRules.scale(UserInputService.PreferredInput == Enum.PreferredInput.Touch)
end

local function smokeScale(): number
	return VfxRules.smoke(UserInputService.PreferredInput == Enum.PreferredInput.Touch, thin)
end

local function emit(e: ParticleEmitter, count: number)
	local n = VfxRules.take(budget, count)
	if n > 0 then
		e:Emit(n)
	end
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
	e.Lifetime = NumberRange.new(CLOUD_LIFETIME[1], CLOUD_LIFETIME[2])
	e.Speed = NumberRange.new(0.5, 1.5)
	e.Acceleration = Vector3.new(0, 0.5, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 14) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.7, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Color = ColorSequence.new(Color3.fromRGB(225, 225, 220))
	-- Drawn a little toward the camera, so muskets and gear poking into the bank don't show
	-- through it as grey shapes (draw order, not thinner smoke).
	e.ZOffset = 3
	e.Parent = parent
	return e
end

-- The Smoke setting, on the emitters: thin smoke goes sooner.
local function followSmoke()
	thin = SoundPlayer.setting("Smoke") == false
	local k = VfxRules.smokeLife(thin)
	for _, s in shots do
		s.puff.Lifetime = NumberRange.new(PUFF_LIFETIME[1] * k, PUFF_LIFETIME[2] * k)
	end
	for _, c in clouds do
		c.smoke.Lifetime = NumberRange.new(CLOUD_LIFETIME[1] * k, CLOUD_LIFETIME[2] * k)
	end
end

local function buildDust()
	for _ = 1, DUST_POOL do
		local p = anchoredPart("Dust")
		p.Size = Vector3.new(3, 0.5, 3)
		local e = Instance.new("ParticleEmitter")
		e.Texture = SMOKE_TEXTURE
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Enabled = false
		e.Lifetime = NumberRange.new(0.7, 1.4)
		e.Speed = NumberRange.new(1, 4)
		e.SpreadAngle = Vector2.new(50, 50)
		e.Drag = 2
		e.RotSpeed = NumberRange.new(-30, 30)
		e.Rotation = NumberRange.new(0, 360)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 5) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
		e.Color = ColorSequence.new(DUST_COLOR)
		e.Parent = p
		local sparks = Instance.new("ParticleEmitter")
		sparks.Enabled = false
		sparks.Lifetime = NumberRange.new(0.12, 0.25)
		sparks.Speed = NumberRange.new(6, 12)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Acceleration = Vector3.new(0, -30, 0)
		sparks.Size = NumberSequence.new(0.1)
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 150))
		sparks.Parent = p
		table.insert(dusts, { part = p, dust = e, sparks = sparks })
	end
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
	local pool = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		then ShotTrails.POOL_PHONE
		else ShotTrails.POOL_PC
	for _ = 1, pool do
		local p = anchoredPart("BallStreak")
		p.Size = Vector3.new(0.12, 0.12, ShotTrails.LENGTH)
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 236, 200)
		p.CastShadow = false
		table.insert(streaks, {
			part = p,
			active = false,
			from = Vector3.zero,
			dir = Vector3.zAxis,
			total = 0,
			t = 0,
			dirt = false,
			hissed = false,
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
		puff.Lifetime = NumberRange.new(PUFF_LIFETIME[1], PUFF_LIFETIME[2])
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
		puff.ZOffset = 3 -- in front of the musket it comes out of (see smokeEmitter)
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
	buildDust()
	followSmoke()
end

-- The march sound sits at `at` (the nearest marching regiment) or fades out when `at` is nil.
VfxController.march = BattleSound.march

-- One musket going off at `pos`, muzzle toward `facing`.
local function fireShot(pos: Vector3, facing: number)
	local s = shots[nextShot]
	nextShot = nextShot % SHOT_POOL + 1
	s.part.CFrame = CFrame.lookAt(pos, pos + Vector3.new(math.sin(facing), 0, math.cos(facing)))
	local scale = particleScale()
	s.flash:Emit(2)
	emit(s.sparks, 4 * scale)
	emit(s.puff, 5 * smokeScale())
	s.light.Brightness = 3
	task.delay(0.09, function()
		s.light.Brightness = 0
	end)
end

-- One man's musket going off (called by RegimentView at his moment in the rolling volley).
function VfxController.shot(pos: Vector3, facing: number)
	if #shots > 0 then
		fireShot(pos, facing)
	end
end

-- A misfire: the powder in the pan flashes at his lock and nothing leaves the muzzle.
function VfxController.pan(pos: Vector3, facing: number)
	if #shots == 0 then
		return
	end
	local s = shots[nextShot]
	nextShot = nextShot % SHOT_POOL + 1
	local ahead = Vector3.new(math.sin(facing), 0, math.cos(facing))
	local at = pos - ahead * 2.4 + Vector3.new(0, 0.2, 0)
	s.part.CFrame = CFrame.lookAt(at, at + Vector3.yAxis, ahead)
	emit(s.sparks, 2 * particleScale())
	emit(s.puff, smokeScale())
end

-- A volley from a line whose front center is (x, z), facing `facing`, `width` studs wide, `men` firing.
-- `mounted`: riders' pistols, whose bank hangs at the height of their hands and is thin (a few small
-- charges), clear of the horses.
function VfxController.volley(x: number, z: number, facing: number, width: number, men: number, mounted: boolean?)
	if burst == nil then
		return
	end
	local fx, fz = math.sin(facing), math.cos(facing)
	local rx, rz = math.cos(facing), -math.sin(facing)
	local y0 = Current.height(x, z)
	local front = CFrame.lookAt(Vector3.new(x, y0 + 3.5, z), Vector3.new(x + fx, y0 + 3.5, z + fz))
	-- The shots themselves come from each man as he fires (RegimentView -> VfxController.shot); here
	-- only the cracks, as many as the men firing call for, spread over the ripple's second.
	local half = math.max(width, 2) / 2
	for _, wait in BattleSound.cracks(men) do
		local off = (math.random() - 0.5) * 2 * half
		local px, pz = x + rx * off, z + rz * off
		local pos = Vector3.new(px, Current.height(px, pz) + 4, pz)
		table.insert(pending, { at = clock + wait, pos = pos, kind = if mounted then "pistol" else "musket" })
	end
	-- The sim's cloud: 15 ahead, line-wide, 20 deep, for its full life.
	local cloud = clouds[nextCloud]
	nextCloud = nextCloud % MAX_CLOUDS + 1
	-- Down to the grass: a bank that started knee high left the far men's legs showing beneath it
	-- as grey shapes.
	cloud.part.Size = Vector3.new(math.max(width, 2), if mounted then 2 else 6, CLOUD_DEPTH)
	cloud.part.CFrame = front * CFrame.new(0, if mounted then MOUNTED_HIGH - 3.5 else -0.5, -CLOUD_AHEAD)
	cloud.smoke.Rate = (if mounted then 0.8 else 2) * smokeScale() * math.max(width, 10) / 50
	cloud.smoke.Enabled = true
	cloud.endsAt = clock + CLOUD_LIFE * VfxRules.smokeLife(thin)
end

local MUZZLE, GUN_HEIGHT = 3.4, 3.95 -- studs: a muzzle before its axle, and above the ground (`at`: the drawn one)

-- A gun or howitzer fired from (gx, gz) at (tx, tz). kind: its sound ("cannon", "canister", "mortar").
function VfxController.cannon(
	gx: number,
	gz: number,
	tx: number,
	tz: number,
	at: Vector3?,
	noDust: boolean?,
	kind: string?
)
	if burst == nil then
		return
	end
	local scale = particleScale()
	burst.part.Size = Vector3.new(2, 1, 2)
	-- At the muzzle: a few studs before the axle, on whatever ground the gun stands.
	local d = math.max(math.sqrt((tx - gx) ^ 2 + (tz - gz) ^ 2), 1)
	local mx, mz = gx + (tx - gx) / d * MUZZLE, gz + (tz - gz) / d * MUZZLE
	local muzzle = at or Vector3.new(mx, Current.height(gx, gz) + GUN_HEIGHT, mz)
	burst.part.CFrame = CFrame.new(muzzle)
	burst.flash:Emit(math.ceil(6 * scale))
	burst.smoke:Emit(math.ceil(8 * scale))
	if not noDust then
		burst.part.CFrame = CFrame.new(tx, Current.height(tx, tz) + 0.5, tz)
		burst.smoke:Emit(math.ceil(4 * scale)) -- dust kick at the target
	end
	BattleSound.shot(kind or "cannon", muzzle)
end

local function dust(at: Vector3, amount: number)
	if burst then
		burst.part.Size = Vector3.new(2, 1, 2)
		burst.part.CFrame = CFrame.new(at.X, Current.height(at.X, at.Z) + 0.5, at.Z)
		burst.smoke:Emit(math.ceil(amount * particleScale()))
	end
end

-- Brown dust at someone's feet, with a few sparks off steel.
local function kick(x: number, z: number, amount: number, sparks: number)
	if #dusts == 0 then
		return
	end
	local d = dusts[nextDust]
	nextDust = nextDust % #dusts + 1
	d.part.CFrame = CFrame.new(x, Current.height(x, z) + (if sparks > 0 then 3 else 0.6), z)
	emit(d.dust, amount * particleScale())
	if sparks > 0 then
		emit(d.sparks, sparks * particleScale())
	end
end

-- A blow in the fight lands at `at` (BattleSound.blows).
function VfxController.blow(at: Vector3, kind: string?)
	kick(at.X, at.Z, 1, if kind == "steel" then 4 else 0)
end

-- A regiment of horse on the move (SoldierRenderer, each frame): dust, and the nearest one's hooves.
function VfxController.hooves(id: number, at: Vector3, speed: number)
	local d = (at - workspace.CurrentCamera.CFrame.Position).Magnitude
	if horse == nil or d < horse.d then
		horse = { at = at, d = d, speed = speed }
	end
	if GunState.byRegiment[id] and (wheels == nil or d < wheels.d) then
		wheels = { at = at, d = d }
	end
	local every = VfxRules.hoofEvery(speed, SoundPlayer.phone())
	if every == nil or d > VfxRules.HOOF_SIGHT or clock < (hoofAt[id] or 0) then
		return
	end
	hoofAt[id] = clock + every * (0.7 + 0.6 * math.random())
	local alive = controllersRef.SnapshotController.alive(id)
	if alive then
		local slot = math.random(1, math.max(1, #alive))
		local where = alive[slot] and controllersRef.SoldierRenderer.slotWorld(id, slot)
		if where then
			kick(where.X, where.Z, 2, 0)
		end
	end
end

--[[
	A charge's record. (x, z): the chargers' middle; (tx, tz): the enemy's; width: the chargers' front.
	"start": the call and the officer's sword. "impact": the thud, dust along the clash, the shake.
]]
function VfxController.charge(
	what: string,
	mounted: boolean,
	x: number,
	z: number,
	tx: number,
	tz: number,
	width: number
)
	if what == "start" then
		BattleSound.charge(what, Vector3.new(x, Current.height(x, z) + 4, z), mounted)
	elseif what == "impact" then
		local mx, mz = (x + tx) / 2, (z + tz) / 2
		local at = Vector3.new(mx, Current.height(mx, mz) + 3, mz)
		BattleSound.charge(what, at, mounted)
		local dx, dz = tx - x, tz - z
		local len = math.max(math.sqrt(dx * dx + dz * dz), 1e-3)
		for _, off in VfxRules.impactPuffs(width, SoundPlayer.phone()) do
			kick(mx + dz / len * off, mz - dx / len * off, 5, 0)
		end
		local strength = VfxRules.shake((workspace.CurrentCamera.CFrame.Position - at).Magnitude)
		if strength > 0 and SoundPlayer.setting("Shake") and not GuiService.ReducedMotionEnabled then
			shake.strength, shake.from = strength, clock
		end
	end
end

-- Moves the camera by the shake's offset for this frame only: it is put back before anything else
-- reads it, so neither Roblox's camera nor ours drifts.
local shaken: { moved: CFrame, was: CFrame }? = nil
local function stepShake()
	local rx, uy = VfxRules.shakeAt(shake.strength, clock - shake.from)
	if rx == 0 and uy == 0 then
		return
	end
	local camera = workspace.CurrentCamera
	local was = camera.CFrame
	camera.CFrame = was * CFrame.new(rx, uy, 0)
	shaken = { moved = camera.CFrame, was = was }
end

local function unshake()
	local s = shaken
	if s then
		shaken = nil
		local camera = workspace.CurrentCamera
		if camera and camera.CFrame == s.moved then
			camera.CFrame = s.was
		end
	end
end

-- A round shot from the gun (gx, gz) that grazes at (sx, sz) heading along `heading`.
function VfxController.ball(gx: number, gz: number, sx: number, sz: number, heading: number, at: Vector3?)
	if #balls == 0 then
		return
	end
	local b = balls[nextBall]
	nextBall = nextBall % BALL_POOL + 1
	b.active = true
	b.t = 0
	b.gun = at or Vector3.new(gx, Current.height(gx, gz) + GUN_HEIGHT, gz)
	b.graze = Vector3.new(sx, Current.height(sx, sz) + 0.6, sz)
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

--[[
	A mortar's bomb from its mouth to where it bursts, `seconds` in the air: up at 45 degrees and down again, a thin
	trail of fuse smoke behind it. It bursts in a flash, a ring of dust and smoke.
]]
type Bomb = { part: Part, trail: Trail, from: Vector3, to: Vector3, high: number, t: number, seconds: number }
local bombs: { Bomb } = {}
local spare: { Bomb } = {}
local RING = 6 -- puffs round a burst

function VfxController.bomb(gx: number, gz: number, bx: number, bz: number, seconds: number, at: Vector3?)
	if folder == nil then
		return
	end
	local b = table.remove(spare)
	if b == nil then
		local p = anchoredPart("Bomb")
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * 1.3
		p.Color = Color3.fromRGB(30, 30, 33)
		p.Material = Enum.Material.Metal
		local top, low = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position, low.Position = Vector3.new(0, 0.3, 0), Vector3.new(0, -0.3, 0)
		top.Parent, low.Parent = p, p
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = top, low
		trail.Lifetime = 0.9
		trail.FaceCamera = true
		trail.Color = ColorSequence.new(Color3.fromRGB(205, 200, 192))
		trail.Transparency = NumberSequence.new(0.45, 1)
		trail.Parent = p
		b = { part = p, trail = trail, from = Vector3.zero, to = Vector3.zero, high = 0, t = 0, seconds = 1 }
	end
	local bomb = b :: Bomb
	bomb.from = at or Vector3.new(gx, Current.height(gx, gz) + 3, gz)
	bomb.to = Vector3.new(bx, Current.height(bx, bz) + 0.6, bz)
	bomb.high = (bomb.to - bomb.from).Magnitude / 4 -- the top of a 45 degree throw
	bomb.t, bomb.seconds = 0, seconds
	bomb.part.CFrame = CFrame.new(bomb.from)
	bomb.part.Transparency = 0
	bomb.trail:Clear()
	bomb.trail.Enabled = true
	table.insert(bombs, bomb)
end

local function burstAt(at: Vector3)
	local e = burst
	if e then
		local scale = particleScale()
		e.part.Size = Vector3.new(3, 2, 3)
		e.part.CFrame = CFrame.new(at + Vector3.new(0, 1.5, 0))
		e.flash:Emit(math.ceil(14 * scale))
		e.smoke:Emit(math.ceil(14 * scale))
	end
	for i = 1, RING do
		local a = i / RING * 2 * math.pi
		kick(at.X + math.cos(a) * 5, at.Z + math.sin(a) * 5, 6, if i % 2 == 0 then 5 else 0)
	end
	BattleSound.shot("bombBurst", at)
	BattleSound.strikes(at, true)
	local strength = VfxRules.shake((workspace.CurrentCamera.CFrame.Position - at).Magnitude)
	if strength > 0 and SoundPlayer.setting("Shake") and not GuiService.ReducedMotionEnabled then
		shake.strength, shake.from = strength, clock
	end
end

local function stepBombs(dt: number)
	for i = #bombs, 1, -1 do
		local b = bombs[i]
		b.t += dt
		local u = math.min(b.t / b.seconds, 1)
		b.part.CFrame = CFrame.new(b.from:Lerp(b.to, u) + Vector3.new(0, b.high * 4 * u * (1 - u), 0))
		if u >= 1 then
			burstAt(b.to)
			b.part.Transparency = 1
			b.trail.Enabled = false
			table.remove(bombs, i)
			table.insert(spare, b)
		end
	end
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
					BattleSound.strikes(b.graze, true)
					b.dusted = 1
				elseif b.dusted == 1 and d >= SKIP_END then
					dust(b.graze + b.dir * SKIP_END, 3)
					BattleSound.strikes(b.graze + b.dir * SKIP_END, false)
					b.dusted = 2
				end
				if d >= BALL_RUN then
					dust(b.graze + b.dir * BALL_RUN, 2)
					b.active = false
					b.part.Transparency = 1
					continue
				end
				local ground = b.graze + b.dir * d
				pos = Vector3.new(ground.X, Current.height(ground.X, ground.Z) + heightAlong(d), ground.Z)
			end
			b.part.CFrame = CFrame.new(pos)
		end
	end
end

-- A volley's record has come: arm it for its men's shots (item 9).
function VfxController.armVolley(from: number, to: number, victims: { number }, spread: number, seed: number)
	armed[from] = { to = to, victims = table.clone(victims), spread = spread, rng = ShotTrails.rng(seed), at = clock }
end

local function launch(from: Vector3, to: Vector3, dirt: boolean)
	if #streaks == 0 then
		return
	end
	local s = streaks[nextStreak]
	nextStreak = nextStreak % #streaks + 1
	local d = to - from
	s.active = true
	s.from = from
	s.total = d.Magnitude
	s.dir = if s.total > 1e-3 then d / s.total else Vector3.zAxis
	s.t = 0
	s.dirt = dirt
	s.hissed = false
	s.part.Transparency = 0.35
	s.part.CFrame = CFrame.lookAt(from, from + s.dir)
end

-- One man's shot (RegimentView, at his moment): his ball's streak, if his regiment's volley is armed.
function VfxController.streak(fromId: number, pos: Vector3, facing: number)
	local a = armed[fromId]
	if a == nil or clock - a.at > 3 then
		return
	end
	local renderer = controllersRef.SoldierRenderer
	local muzzle = pos + Vector3.new(0, 0.3, 0)
	local slot = table.remove(a.victims, 1)
	if slot and renderer then
		local at = renderer.slotWorld(a.to, slot)
		if at then
			local chest = at + Vector3.new(0, 0.6, 0)
			renderer.shotArrives(a.to, slot, (chest - muzzle).Magnitude / ShotTrails.SPEED)
			launch(muzzle, chest, false)
			return
		end
	end
	-- A miss: the range to the enemy along his line, then where the seed puts it.
	local target = renderer and renderer.slotWorld(a.to, 1)
	local range = if target
		then math.max(20, (Vector3.new(target.X, 0, target.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude)
		else 100
	local x, z, d = ShotTrails.miss(a.rng, pos.X, pos.Z, facing, a.spread, range)
	-- Dec 24: a ball that strays into a building stops at its wall.
	if d > 1e-3 then
		local wall = LineOfSight.wallAt(MAP_GRID, pos.X, pos.Z, (x - pos.X) / d, (z - pos.Z) / d, d)
		if wall then
			x, z = pos.X + (x - pos.X) / d * wall, pos.Z + (z - pos.Z) / d * wall
		end
	end
	launch(muzzle, Vector3.new(x, Current.height(x, z) + 0.2, z), true)
end

local function stepStreaks(dt: number)
	local cam = workspace.CurrentCamera.CFrame.Position
	for _, s in streaks do
		if s.active then
			s.t += dt
			local head = s.t * ShotTrails.SPEED
			if not s.hissed then
				s.hissed = true
				local to = s.from + s.dir * s.total
				local d = ShotTrails.closest(s.from.X, s.from.Y, s.from.Z, to.X, to.Y, to.Z, cam.X, cam.Y, cam.Z)
				if d < ShotTrails.HISS then
					SoundPlayer.play("ballWhiz")
				end
			end
			if head - ShotTrails.LENGTH >= s.total then
				s.active = false
				s.part.Transparency = 1
				if s.dirt then
					local land = s.from + s.dir * s.total
					if (land - cam).Magnitude < 220 then
						dust(land, 2)
						SoundPlayer.play("ballDirt", land)
					end
				end
			else
				local back = math.max(0, head - ShotTrails.LENGTH)
				local front = math.min(head, s.total)
				local mid = s.from + s.dir * ((back + front) / 2)
				s.part.Size = Vector3.new(0.12, 0.12, math.max(0.1, front - back))
				s.part.CFrame = CFrame.lookAt(mid, mid + s.dir)
			end
		end
	end
end

function VfxController.update(dt: number)
	clock += dt
	VfxRules.refill(budget, dt)
	stepBalls(dt)
	stepBombs(dt)
	stepStreaks(dt)
	BattleSound.horse(if horse and horse.d < 320 then horse.at else nil, if horse then horse.speed else 0)
	BattleSound.wheels(if wheels and wheels.d < 220 then wheels.at else nil)
	horse, wheels = nil, nil
	BattleSound.update(dt)
	-- The rolling volley's shots whose moment has come.
	local i = 1
	while i <= #pending do
		local p = pending[i]
		if clock >= p.at then
			BattleSound.shot(p.kind, p.pos)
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
	stepShake()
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

function VfxController.init(c: { [string]: any })
	controllersRef = c
end

function VfxController.start()
	budget = VfxRules.budget(SoundPlayer.phone())
	build()
	BattleSound.start(controllersRef)
	Players.LocalPlayer:GetAttributeChangedSignal("SettingSmoke"):Connect(followSmoke)
	RunService.Heartbeat:Connect(unshake) -- after the frame is drawn
end

return VfxController
