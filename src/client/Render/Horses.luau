--!strict
--[[
	Horses (cavalry step 1, Dec 22): the cavalry's mounts, from the pack's horse_basic (a Motor6D rig
	under an anchored HumanoidRootPart), drawn at Horses.SCALE, one per horseman.
	- A small pool: a horse is cloned once and reused; its parts never collide, touch or take
	  raycasts.
	- Every horse keeps the pack's texture, tinted: its SurfaceAppearances (tools/assets/horse_coats
	  gave each part one with its texture as ColorMap) take a coat colour that multiplies it: bay,
	  darker bay, brown, reddish chestnut, near-black. Matte. Sizes vary by about 4%.
	- A saddle cloth in the regiment's colour piped in its facings, and a dark saddle, for the rider.
	- Placed on the ground with its hooves on the slope: the body pitches between the height under
	  the fore hooves and under the hind hooves (Maps/Current), and rolls a little across.
	- Cheap at distance: past FAR studs from the camera a horse is parked out of sight (the far
	  LOD's blocks stand in for the whole regiment, RegimentView.setFar).
	Moving a horse moves only its root (BulkMoveTo); the welded rig follows.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Current = require(ReplicatedStorage.Shared.Maps.Current)
local HorseFall = require(script.Parent.Anim.HorseFall)
local HorseGaits = require(script.Parent.Anim.HorseGaits)

local Horses = {}

-- 0.88 (Jeremy Dec 22: it looked undersized; it was 0.75): withers 6 studs, above a soldier's
-- shoulders. True to life beside a man's height it looked thin under these broad block bodies.
Horses.SCALE = 0.88
Horses.FAR = 260 -- studs from the camera past which horses are parked
Horses.HIDDEN = CFrame.new(0, -500, 0)
Horses.BOLT, Horses.BOLT_SPEED, Horses.BOLT_ACCEL = 7, 26, 12 -- a riderless horse: seconds, studs/s, studs/s²
Horses.BOLT_TURN = 2.6 -- radians/s: how fast it wheels away
Horses.ANIMATE = 140 -- studs from the camera within which the legs move (beyond, they stand)

-- Coat tints over the pack's bay texture (multiplied, so they only darken).
Horses.COATS = {
	Color3.new(1, 1, 1), -- bay
	Color3.fromRGB(196, 176, 160), -- darker bay
	Color3.new(1, 1, 1),
	Color3.fromRGB(150, 128, 116), -- brown
	Color3.fromRGB(255, 196, 160), -- reddish chestnut
	Color3.new(1, 1, 1),
	Color3.fromRGB(84, 78, 76), -- near-black
}
Horses.SIZE_SPREAD = 0.04

export type Horse = {
	model: Model,
	root: BasePart,
	coats: { SurfaceAppearance }, -- the tintable texture of each part
	size: number, -- this horse's own scale factor (about 1)
	cloth: { BasePart }, -- the saddle cloth (the regiment's colour)
	piping: { BasePart }, -- its edging (the facing colour)
	seatCf: CFrame?, -- the seat in the torso's space (the saddle's top, for the rider)
	torso: BasePart?,
	joints: { [string]: Motor6D }, -- by the name of the part each moves (the clips' pose names)
	gait: string,
	prev: string?, -- the gait being blended out of
	blend: number, -- 0..1 into the current gait
	phase: { [string]: number }, -- seconds into each gait's clip
	foreZ: number, -- the fore hooves' and hind hooves' offsets along the body (studs, scaled)
	hindZ: number,
	rootUp: number, -- the root's height above the hoof soles (scaled)
	saddle: Attachment?,
	halfWidth: number, -- half the barrel's width (scaled): its root's height lying on its side
	speed: number, -- as last animated
	fall: Fall?, -- shot: going down, or lying
}
type Fall = {
	t: number,
	speed: number,
	x: number,
	z: number,
	yaw: number,
	side: number,
	bolt: boolean?,
	shoveX: number, -- studs a cannonball or a bomb pushes it as it goes down
	shoveZ: number,
	away: number?, -- bolting: it wheels round to this yaw
}

local pool: { Horse } = {}
local falling: { Horse } = {} -- shot horses, until they are gone or their slot lives again
local folder: Folder? = nil

local function template(): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local horses = assets and assets:FindFirstChild("Horses")
	local m = horses and horses:FindFirstChild("horse_basic")
	return if m and m:IsA("Model") then m else nil
end

local function home(): Folder
	local f = folder
	if f == nil or f.Parent == nil then
		f = Instance.new("Folder")
		f.Name = "HorsePool"
		f.Parent = workspace
		folder = f
	end
	return f :: Folder
end

local function build(): Horse?
	local t = template()
	if t == nil then
		return nil
	end
	local m = t:Clone()
	local saves = m:FindFirstChild("AnimSaves")
	if saves then
		saves:Destroy() -- the clips are read from the template (step 2), not carried by each horse
	end
	local controller = m:FindFirstChildOfClass("AnimationController")
	if controller then
		controller:Destroy() -- our own pose code moves the legs, not Roblox's animator
	end
	m:ScaleTo(Horses.SCALE)
	local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		m:Destroy()
		return nil
	end
	local lowest, foreZ, hindZ = math.huge, 0, 0
	local coats: { SurfaceAppearance } = {}
	local joints: { [string]: Motor6D } = {}
	for _, p in m:GetDescendants() do
		if p:IsA("Motor6D") and p.Part1 then
			joints[(p.Part1 :: BasePart).Name] = p
		end
		if p:IsA("SurfaceAppearance") then
			table.insert(coats, p)
		end
		if p:IsA("MeshPart") then
			p.Material = Enum.Material.Plastic -- matte
		end
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.Massless = true
			p.Anchored = p == root
			if p.Name == "HumanoidRootPart" or p.Name == "Head" then
				p.Transparency = 1 -- the rig's helpers, not the horse
			end
			local local3 = root.CFrame:PointToObjectSpace(p.Position)
			lowest = math.min(lowest, local3.Y - p.Size.Y / 2)
			if p.Name == "LFHoof" then
				foreZ = local3.Z
			elseif p.Name == "LBHoof" then
				hindZ = local3.Z
			end
		end
	end
	local torso = m:FindFirstChild("Torso") :: BasePart?
	local saddle = torso and torso:FindFirstChild("SaddleAttachment")
	-- The saddle cloth and saddle (Dec 22): back from the withers to the low point of the back. The
	-- cloth is three thin slabs (one across the back, one down each side, angled with the barrel), each
	-- over a slightly bigger slab in the facing colour that shows as piping, the rear corners cut by a
	-- wedge to a point; the dark leather saddle on top.
	local cloth: { BasePart } = {}
	local piping: { BasePart } = {}
	local seatCf: CFrame? = nil
	if torso then
		local at = if saddle and saddle:IsA("Attachment")
			then saddle.Position
			else Vector3.new(0, torso.Size.Y * 0.39, 0)
		local k0 = Horses.SCALE / 0.75 -- the cloth was cut on a horse at 0.75
		local top = torso.CFrame * CFrame.new(at.X, at.Y - 0.12 * k0, at.Z + 0.55 * k0)
		local half = torso.Size.X * 0.5
		local len = torso.Size.Z * 0.36
		local function slab(
			name: string,
			size: Vector3,
			cf: CFrame,
			list: { BasePart },
			material: Enum.Material
		): BasePart
			local part = Instance.new("Part")
			part.Name = name
			part.Size = size
			part.CFrame = cf
			part.Material = material
			part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
			part.CastShadow = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = torso
			w.Part1 = part
			w.Parent = part
			part.Parent = m
			table.insert(list, part)
			return part
		end
		-- across the back
		slab("ClothBack", Vector3.new(half * 1.5, 0.06, len), top, cloth, Enum.Material.Fabric)
		slab(
			"PipingBack",
			Vector3.new(half * 1.58, 0.05, len + 0.12),
			top * CFrame.new(0, -0.012, 0),
			piping,
			Enum.Material.Fabric
		)
		for _, k in { -1, 1 } do
			-- down the side, tilted out with the barrel
			local side = top
				* CFrame.new(k * (half * 0.84), -0.5 * k0, 0.05 * k0)
				* CFrame.Angles(0, 0, k * math.rad(12))
			slab("ClothSide", Vector3.new(0.06, 0.95 * k0, len), side, cloth, Enum.Material.Fabric)
			slab(
				"PipingSide",
				Vector3.new(0.05, 1.03 * k0, len + 0.12),
				side * CFrame.new(k * -0.012, -0.02, 0),
				piping,
				Enum.Material.Fabric
			)
			-- the pointed rear corner: a wedge in the cloth colour below the slab's back edge
			local wedge = Instance.new("WedgePart")
			wedge.Name = "ClothPoint"
			wedge.Size = Vector3.new(0.06, 0.4 * k0, 0.5 * k0)
			wedge.CFrame = side * CFrame.new(0, -0.66 * k0, len / 2 - 0.25 * k0) * CFrame.Angles(math.pi, 0, 0)
			wedge.Material = Enum.Material.Fabric
			wedge.CanCollide, wedge.CanTouch, wedge.CanQuery, wedge.Massless = false, false, false, true
			wedge.CastShadow = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = torso
			w.Part1 = wedge
			w.Parent = wedge
			wedge.Parent = m
			table.insert(cloth, wedge)
		end
		local seatPart = slab(
			"Saddle",
			Vector3.new(half * 1.05, 0.22, len * 0.78),
			top * CFrame.new(0, 0.13, -0.05),
			{},
			Enum.Material.Leather
		)
		seatPart.Color = Color3.fromRGB(58, 38, 26)
		seatCf = torso.CFrame:ToObjectSpace(top * CFrame.new(0, 0.24, -0.05)) -- the saddle's top
		-- The tail: narrower (the pack's reads as a board at a gallop).
		local tail = m:FindFirstChild("tail") :: BasePart?
		if tail then
			tail.Size = Vector3.new(tail.Size.X * 0.55, tail.Size.Y * 0.88, tail.Size.Z * 0.4)
		end
	end
	m.Parent = home()
	return {
		model = m,
		root = root,
		coats = coats,
		joints = joints,
		gait = "idle",
		prev = nil,
		blend = 1,
		phase = {},
		size = 1,
		cloth = cloth,
		piping = piping,
		seatCf = seatCf,
		torso = torso,
		foreZ = foreZ,
		hindZ = hindZ,
		rootUp = -lowest,
		saddle = if saddle and saddle:IsA("Attachment") then saddle else nil,
		halfWidth = if torso then torso.Size.X / 2 else 0.9,
		speed = 0,
		fall = nil,
	}
end

-- Its saddle cloth in `colour`, piped in `facing` (nil: as it is).
function Horses.dress(h: Horse, colour: Color3?, facing: Color3?)
	for _, p in h.cloth do
		p.Color = colour or p.Color
	end
	for _, p in h.piping do
		p.Color = facing or p.Color
	end
end

-- A horse for a regiment's slot (pooled), in its coat and size; its cloth in `colour` piped in `facing`.
function Horses.acquire(regimentId: number, slot: number, colour: Color3?, facing: Color3?): Horse?
	local h = table.remove(pool) or build()
	if h == nil then
		return nil
	end
	local k = regimentId * 7 + slot * 13
	local tint = Horses.COATS[k % #Horses.COATS + 1]
	for _, sa in h.coats do
		sa.Color = tint
	end
	Horses.dress(h, colour, facing)
	-- About 4% bigger or smaller, so a line doesn't look cloned.
	local size = 1 + ((k * 37) % 9 - 4) / 4 * Horses.SIZE_SPREAD
	if math.abs(size - h.size) > 1e-3 then
		h.model:ScaleTo(Horses.SCALE * size)
		local f = size / h.size
		h.rootUp *= f
		h.foreZ *= f
		h.hindZ *= f
		h.halfWidth *= f
		h.size = size
	end
	h.root.CFrame = Horses.HIDDEN
	return h
end

function Horses.release(h: Horse)
	Horses.up(h)
	h.root.CFrame = Horses.HIDDEN
	table.insert(pool, h)
end

-- Builds n horses ahead (spread over frames by the caller if needed).
function Horses.warm(n: number)
	for _ = #pool + 1, n do
		local h = build()
		if h == nil then
			return
		end
		h.root.CFrame = Horses.HIDDEN
		table.insert(pool, h)
	end
end

-- The root's CFrame for a horse standing at (x, z) facing `yaw` (radians, 0 = +Z), its hooves on
-- the ground: pitched between the ground under the fore and hind hooves, rolled across.
-- flat: the camp's level ground, not the battlefield's (whose edge would be read there).
function Horses.stand(h: Horse, x: number, z: number, yaw: number, flat: boolean?): CFrame
	if flat then
		return CFrame.new(x, h.rootUp, z) * CFrame.Angles(0, yaw + math.pi, 0)
	end
	local fx, fz = math.sin(yaw), math.cos(yaw)
	-- The rig faces its own -Z: the fore hooves sit at foreZ (negative), the hind at hindZ.
	local fore, hind = -h.foreZ, -h.hindZ -- distances ahead of the root (fore positive)
	local yf = Current.height(x + fx * fore, z + fz * fore)
	local yh = Current.height(x + fx * hind, z + fz * hind)
	local rx, rz = fz, -fx
	local yr = Current.height(x + rx * 0.6, z + rz * 0.6)
	local yl = Current.height(x - rx * 0.6, z - rz * 0.6)
	local pitch = math.atan2(yf - yh, fore - hind)
	local roll = math.clamp(math.atan2(yr - yl, 1.2), -0.2, 0.2) * 0.5
	local ground = (yf + yh) / 2
	local base = CFrame.new(x, ground + h.rootUp, z) * CFrame.Angles(0, yaw + math.pi, 0)
	return base * CFrame.Angles(pitch, 0, roll)
end

local SHOVE_SECONDS = 0.7
local TAIL_SWING, TAIL_LAG = 0.4, 0.08 -- the tail's share of the clip's swing, and its lag (s)

-- The clips, read once from the template's AnimSaves (at the drawn scale).
local clips: { [string]: HorseGaits.Clip }? = nil
local function loadClips(): { [string]: HorseGaits.Clip }
	local c = clips
	if c then
		return c
	end
	local out: { [string]: HorseGaits.Clip } = {}
	local t = template()
	local saves = t and t:FindFirstChild("AnimSaves")
	if saves then
		for _, seq in saves:GetChildren() do
			if seq:IsA("KeyframeSequence") then
				out[seq.Name] = HorseGaits.read(seq, Horses.SCALE)
			end
		end
	end
	clips = out
	return out
end

-- Moves a horse's legs for its speed (studs/s): picks the gait, plays its clip at the rate that
-- keeps the hooves from sliding, blends a change over HorseGaits.BLEND. `seed` puts each horse at
-- its own point of the cycle.
function Horses.animate(h: Horse, speed: number, dt: number, seed: number)
	h.speed = speed
	local all = loadClips()
	local want = HorseGaits.gait(speed / h.size, h.gait)
	if want ~= h.gait and all[want] then
		h.prev = h.gait
		h.gait = want
		h.blend = 0
	end
	h.blend = math.min(1, h.blend + dt / HorseGaits.BLEND)
	local function advance(g: string): HorseGaits.Clip?
		local clip = all[g]
		if clip == nil then
			return nil
		end
		local t = h.phase[g]
		if t == nil then
			t = ((seed * 0.618) % 1) * clip.length
		end
		h.phase[g] = t + dt * HorseGaits.rate(clip, g, speed / h.size)
		return clip
	end
	local cur = advance(h.gait)
	local prev = if h.prev and h.blend < 1 then advance(h.prev :: string) else nil
	if cur == nil then
		return
	end
	for name, joint in h.joints do
		-- The tail swings at 40% of the clip's and a little behind the body (it follows).
		local lag = if name == "tail" then TAIL_LAG * HorseGaits.rate(cur, h.gait, speed / h.size) else 0
		local a = HorseGaits.sample(cur, name, h.phase[h.gait] - lag)
		if prev then
			local b = HorseGaits.sample(prev, name, h.phase[h.prev :: string] - lag) or CFrame.identity
			a = b:Lerp(a or CFrame.identity, HorseGaits.ease(h.blend))
		end
		if name == "tail" and a then
			a = CFrame.new():Lerp(a, TAIL_SWING)
		end
		joint.Transform = a or CFrame.identity
	end
end

-- Shot: the horse goes down from where it is drawn (at, its man's spot), over onto one side.
-- side: which (1 its left), if it matters; shove: how far, and which way, it is pushed (HorseHit).
function Horses.fall(h: Horse, at: CFrame, seed: number, side: number?, shove: Vector3?)
	if h.fall then
		return
	end
	local look = at.LookVector
	h.fall = {
		t = 0,
		speed = h.speed,
		x = at.X,
		z = at.Z,
		yaw = math.atan2(look.X, look.Z),
		side = side or (if (seed * 0.618) % 1 < 0.5 then -1 else 1),
		shoveX = if shove then shove.X else 0,
		shoveZ = if shove then shove.Z else 0,
	}
	table.insert(falling, h)
end

-- Its rider is dead and it isn't: it runs off the way it faces, and is gone after BOLT seconds.
-- away: a yaw it wheels round to, away from what frightened it.
function Horses.bolt(h: Horse, at: CFrame, speed: number, seed: number, away: number?)
	if h.fall then
		return
	end
	h.speed = speed
	Horses.fall(h, at, seed)
	local f: Fall? = h.fall
	if f then
		f.bolt = true
		f.away = away
	end
end

-- Back on its feet (the slot lives again, or the horse goes back to the pool).
function Horses.up(h: Horse)
	if h.fall == nil then
		return
	end
	h.fall = nil
	h.speed = 0
	local k = table.find(falling, h)
	if k then
		table.remove(falling, k)
	end
end

-- Every frame: moves the shot horses (queued for BulkMoveTo).
function Horses.stepFalls(dt: number, camPos: Vector3, parts: { BasePart }, cframes: { CFrame })
	for k = #falling, 1, -1 do
		local h = falling[k]
		local f = h.fall :: Fall
		f.t += dt
		if f.bolt then
			f.speed = math.min(f.speed + Horses.BOLT_ACCEL * dt, Horses.BOLT_SPEED)
			local away = f.away
			if away then
				local turn = math.atan2(math.sin(away - f.yaw), math.cos(away - f.yaw))
				f.yaw += math.clamp(turn, -Horses.BOLT_TURN * dt, Horses.BOLT_TURN * dt)
			end
			f.x += math.sin(f.yaw) * f.speed * dt
			f.z += math.cos(f.yaw) * f.speed * dt
			local gone = f.t >= Horses.BOLT
			local far = (Vector3.new(f.x, camPos.Y, f.z) - camPos).Magnitude
			if gone then
				table.remove(falling, k)
			elseif far <= Horses.ANIMATE then
				Horses.animate(h, f.speed, dt, 1)
			end
			table.insert(parts, h.root)
			table.insert(cframes, if gone or far > Horses.FAR then Horses.HIDDEN else Horses.stand(h, f.x, f.z, f.yaw))
			continue
		end
		local p = HorseFall.at(f.t, f.speed, h.rootUp, h.halfWidth)
		local pushed = 1 - (1 - math.clamp(f.t / SHOVE_SECONDS, 0, 1)) ^ 2
		local x = f.x + math.sin(f.yaw) * p.ahead + f.shoveX * pushed
		local z = f.z + math.cos(f.yaw) * p.ahead + f.shoveZ * pushed
		local cf = Horses.HIDDEN
		if p.gone then
			table.remove(falling, k) -- stays marked as fallen, out of sight, until up()
		elseif (Vector3.new(x, camPos.Y, z) - camPos).Magnitude <= Horses.FAR then
			-- On the slope as it stood, then down by the fall: nose first, and over about its length.
			local stood = Horses.stand(h, x, z, f.yaw)
			cf = (stood - Vector3.new(0, h.rootUp - p.height, 0)) * CFrame.Angles(-p.pitch, 0, p.roll * f.side)
			if f.t < HorseFall.seconds(f.speed) + 0.2 then
				local run = f.speed * p.legs
				Horses.animate(h, run, dt, 1)
			end
		end
		table.insert(parts, h.root)
		table.insert(cframes, cf)
	end
end

-- Where a rider's seat is for a horse root CFrame (the saddle, scaled), or a fallback.
function Horses.seat(h: Horse, rootCf: CFrame): CFrame
	local torso, seat = h.torso, h.seatCf
	if torso and seat then
		-- The torso as the gait last moved it (it rises and falls with the stride), then the seat on it.
		return rootCf * h.root.CFrame:ToObjectSpace(torso.CFrame) * seat
	end
	local s = h.saddle
	if s then
		return rootCf * h.root.CFrame:ToObjectSpace(s.WorldCFrame)
	end
	return rootCf * CFrame.new(0, 1.6, 0)
end

-- The rider's clip for the horse's gait, and how far through it (in step with the horse's stride).
function Horses.riderClip(h: Horse, now: number, seed: number): (string, number)
	local g = h.gait
	local all: { [string]: HorseGaits.Clip } = clips or {}
	if g == "gallop" or g == "canter" then
		local clip = all[g]
		local u = if clip then (h.phase[g] or 0) / clip.length % 1 else (now * 1.6) % 1
		return "ride_charge", u
	elseif g == "trot" then
		local clip = all[g]
		local u = if clip then (h.phase[g] or 0) / clip.length * 2 % 1 else (now * 2) % 1
		return "ride_trot", u
	end
	return "ride_sit", ((now + seed * 0.37) / 2.4) % 1
end

return Horses
