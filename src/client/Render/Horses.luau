--!strict
--[[
	Horses (cavalry step 1, Dec 22): the cavalry's mounts, from the pack's horse_basic (a Motor6D rig
	under an anchored HumanoidRootPart), drawn at 0.75 scale, one per horseman.
	- A small pool: a horse is cloned once and reused; its parts never collide, touch or take
	  raycasts.
	- A few coats, picked per horse from its regiment and slot: the pack's textured bay, and plain
	  dark bay, black, chestnut and grey (a part's colour doesn't tint its texture, so those drop the
	  texture), with dark points (lower legs, hooves, tail) where the coat has them.
	- Placed on the ground with its hooves on the slope: the body pitches between the height under
	  the fore hooves and under the hind hooves (HillField), and rolls a little across.
	- Cheap at distance: past FAR studs from the camera a horse is parked out of sight (the far
	  LOD's blocks stand in for the whole regiment, RegimentView.setFar).
	Moving a horse moves only its root (BulkMoveTo); the welded rig follows.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HillField = require(ReplicatedStorage.Shared.Maps.HillField)

local Horses = {}

Horses.SCALE = 0.75
Horses.FAR = 260 -- studs from the camera past which horses are parked
Horses.HIDDEN = CFrame.new(0, -500, 0)

-- Coats: nil = the pack's textured bay; else a plain body colour, and whether the points are dark.
export type Coat = { body: Color3, points: boolean }?
Horses.COATS = {
	nil :: Coat,
	{ body = Color3.fromRGB(70, 46, 32), points = true }, -- dark bay
	nil :: Coat,
	{ body = Color3.fromRGB(40, 34, 30), points = true }, -- black
	{ body = Color3.fromRGB(150, 84, 44), points = true }, -- chestnut
	nil :: Coat,
	{ body = Color3.fromRGB(148, 144, 138), points = false }, -- grey
} :: { Coat }
Horses.COAT_COUNT = 7
local POINTS = Color3.fromRGB(30, 26, 24)
local function isPoint(name: string): boolean
	return string.find(name, "Hoof") ~= nil
		or name == "tail"
		or string.find(name, "Leg2") ~= nil
		or string.find(name, "Leg3") ~= nil
end
local function isHoof(name: string): boolean
	return string.find(name, "Hoof") ~= nil
end

export type Horse = {
	model: Model,
	root: BasePart,
	textures: { [MeshPart]: string }, -- the pack's texture per part (for the textured coat)
	foreZ: number, -- the fore hooves' and hind hooves' offsets along the body (studs, scaled)
	hindZ: number,
	rootUp: number, -- the root's height above the hoof soles (scaled)
	saddle: Attachment?,
}

local pool: { Horse } = {}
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
	local textures: { [MeshPart]: string } = {}
	for _, p in m:GetDescendants() do
		if p:IsA("MeshPart") then
			textures[p] = p.TextureID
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
	local torso = m:FindFirstChild("Torso")
	local saddle = torso and torso:FindFirstChild("SaddleAttachment")
	m.Parent = home()
	return {
		model = m,
		root = root,
		textures = textures,
		foreZ = foreZ,
		hindZ = hindZ,
		rootUp = -lowest,
		saddle = if saddle and saddle:IsA("Attachment") then saddle else nil,
	}
end

-- A horse for a regiment's slot (pooled), in its coat.
function Horses.acquire(regimentId: number, slot: number): Horse?
	local h = table.remove(pool) or build()
	if h == nil then
		return nil
	end
	local coat = Horses.COATS[(regimentId * 7 + slot * 13) % Horses.COAT_COUNT + 1]
	for p, texture in h.textures do
		if coat == nil then
			p.TextureID = texture
			p.Color = Color3.new(1, 1, 1)
			p.Material = Enum.Material.Plastic
		else
			p.TextureID = ""
			p.Material = Enum.Material.SmoothPlastic
			local dark = if coat.points then isPoint(p.Name) else isHoof(p.Name)
			p.Color = if dark then POINTS else coat.body
		end
	end
	h.root.CFrame = Horses.HIDDEN
	return h
end

function Horses.release(h: Horse)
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
function Horses.stand(h: Horse, x: number, z: number, yaw: number): CFrame
	local fx, fz = math.sin(yaw), math.cos(yaw)
	-- The rig faces its own -Z: the fore hooves sit at foreZ (negative), the hind at hindZ.
	local fore, hind = -h.foreZ, -h.hindZ -- distances ahead of the root (fore positive)
	local yf = HillField.height(x + fx * fore, z + fz * fore)
	local yh = HillField.height(x + fx * hind, z + fz * hind)
	local rx, rz = fz, -fx
	local yr = HillField.height(x + rx * 0.6, z + rz * 0.6)
	local yl = HillField.height(x - rx * 0.6, z - rz * 0.6)
	local pitch = math.atan2(yf - yh, fore - hind)
	local roll = math.clamp(math.atan2(yr - yl, 1.2), -0.2, 0.2) * 0.5
	local ground = (yf + yh) / 2
	local base = CFrame.new(x, ground + h.rootUp, z) * CFrame.Angles(0, yaw + math.pi, 0)
	return base * CFrame.Angles(pitch, 0, roll)
end

-- Where a rider's seat is for a horse root CFrame (the saddle, scaled), or a fallback.
function Horses.seat(h: Horse, rootCf: CFrame): CFrame
	local s = h.saddle
	if s then
		local rel = h.root.CFrame:ToObjectSpace(s.WorldCFrame)
		return rootCf * rel
	end
	return rootCf * CFrame.new(0, 1.6, 0)
end

return Horses
