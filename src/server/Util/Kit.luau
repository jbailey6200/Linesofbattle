--!strict
--[[
	Kit: what the officer has in his hand (Jeremy Dec 22: "you have a sword and shift takes out your
	spyglass"): the sword, always, and the spyglass while he looks through it. Each is a Roblox Tool,
	so everyone sees it with Roblox's own carrying pose. The sword is the infantry officer's sabre of the
	regiments' own set (Config/ArmsKit), or the pack's cavalry sabre while its mesh isn't there; the spyglass is wpn_spyglass, or our own shapes without it. In a Tool's grip -Z points out of the hand along the arm, +Y up.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmsKit = require(ReplicatedStorage.Shared.Config.ArmsKit)

local Kit = {}

local BRASS = Color3.fromRGB(196, 150, 72)
-- The pack sabre is 3.9 studs, cut for the riders; on the officer that read as a pole beside a 2 stud
-- arm (Dec 22 check). A sabre is about the arm and a bit: 2.7 studs.
local OFFICER_SABRE = 2.7 / 3.9
-- The new set's, in the one weight the riders' swords have (Jeremy Dec 25: the old ones were "too needly"), a little
-- shorter than theirs for the same reason.
local SWORD, SWORD_SIZE = "side_sabre_officer", 0.85
local LEATHER = Color3.fromRGB(84, 52, 34)

local function dress(p: BasePart)
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
end

local function piece(
	tool: Tool,
	handle: BasePart,
	size: Vector3,
	at: CFrame,
	colour: Color3,
	material: Enum.Material,
	round: boolean?
)
	local p = Instance.new("Part")
	p.Name = "Piece"
	p.Size = size
	p.Color = colour
	p.Material = material
	if round then
		p.Shape = Enum.PartType.Cylinder -- long side x
	end
	dress(p)
	p.CFrame = handle.CFrame * at
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = handle, p
	w.Parent = p
	p.Parent = tool
end

local function handleOf(tool: Tool, size: Vector3): Part
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Size = size
	h.Transparency = 1
	dress(h)
	h.Parent = tool
	return h
end

-- A tube along the way it points: `z` studs ahead of the hand (its middle).
local ALONG = CFrame.Angles(0, math.rad(90), 0)

local function spyglass(tool: Tool)
	local h = handleOf(tool, Vector3.new(0.3, 0.3, 0.8))
	piece(tool, h, Vector3.new(1.1, 0.42, 0.42), CFrame.new(0, 0, -0.35) * ALONG, LEATHER, Enum.Material.Leather, true)
	piece(tool, h, Vector3.new(0.7, 0.34, 0.34), CFrame.new(0, 0, 0.5) * ALONG, BRASS, Enum.Material.Metal, true)
	piece(tool, h, Vector3.new(0.16, 0.4, 0.4), CFrame.new(0, 0, 0.88) * ALONG, BRASS, Enum.Material.Metal, true)
	piece(tool, h, Vector3.new(0.18, 0.5, 0.5), CFrame.new(0, 0, -0.95) * ALONG, BRASS, Enum.Material.Metal, true)
	piece(tool, h, Vector3.new(0.12, 0.46, 0.46), CFrame.new(0, 0, 0.18) * ALONG, BRASS, Enum.Material.Metal, true)
end

-- The officer's sabre, made once as the server starts (it takes a web call): grip at the origin, point along -Z.
local sabre: MeshPart? = nil
task.spawn(function()
	local item = ArmsKit.items[SWORD]
	local ok, part = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(item.mesh))
	end)
	if not ok then
		warn(`[Kit] {SWORD} did not load, the officer carries the old sabre: {part}`)
		return
	end
	local p = part :: MeshPart
	p.Name = "Blade"
	p.Size = item.size * SWORD_SIZE
	p.TextureID = ArmsKit.finishes.fin_plain
	p.Color = Color3.new(1, 1, 1)
	p.Material = Enum.Material.SmoothPlastic
	dress(p)
	sabre = p
end)

local function officerSabre(tool: Tool): boolean
	local from = sabre
	if from == nil then
		return false
	end
	local h = handleOf(tool, Vector3.new(0.2, 0.2, 0.6))
	local blade = from:Clone()
	blade.CFrame = h.CFrame * CFrame.new(ArmsKit.items[SWORD].middle * SWORD_SIZE)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = h, blade
	w.Parent = blade
	blade.Parent = tool
	return true
end

-- A model from Assets/Weapons with its grip at the part "Grip" and pointing along that part's -Z.
local function fromAsset(tool: Tool, name: string, scale: number?): boolean
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weapons = assets and assets:FindFirstChild("Weapons")
	local source = weapons and weapons:FindFirstChild(name)
	if source == nil then
		return false
	end
	local model = source:Clone()
	local grip = model:FindFirstChild("Grip")
	if grip == nil or not grip:IsA("BasePart") then
		return false
	end
	if scale and model:IsA("Model") then
		model.PrimaryPart = grip
		model:ScaleTo(scale) -- about the grip, so the hilt stays in the fist
	end
	for _, d in model:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy() -- links from the file don't survive extract; welded fresh below
		end
	end
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") then
			dress(d)
			if d ~= grip then
				-- Held to the grip where the model put it (the cloned CFrames are the model's own).
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = grip, d
				w.Parent = d
			end
			d.Parent = tool
		end
	end
	grip.Name = "Handle"
	model:Destroy()
	return true
end

-- The officer's sword, or his spyglass (`glass`); nil if the sabre is missing.
function Kit.make(glass: boolean): Tool?
	local tool = Instance.new("Tool")
	tool.Name = if glass then "Spyglass" else "Sword"
	tool.CanBeDropped = false
	tool.ManualActivationOnly = true -- clicks are orders, never the tool's
	if glass then
		if not fromAsset(tool, "wpn_spyglass") then
			spyglass(tool)
		end
	elseif officerSabre(tool) or fromAsset(tool, "wpn_sabre_cavalry", OFFICER_SABRE) then
		-- Up out of the fist, leaning a little forward.
		tool.Grip = CFrame.Angles(math.rad(-65), 0, 0)
	else
		return nil
	end
	return tool
end

return Kit
