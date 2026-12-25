--!strict
--[[
	StakeRows: the sharpened stakes light infantry plants (Sim/Stakes, Jeremy Dec 22). The server
	puts each regiment's row in the workspace attribute "Stakes<id>" as "x,z,facing,half"; a row
	comes up out of the grass when it appears and goes with it. Our own shapes: a pole with a paler
	point cut on its end, leaning at the enemy.
]]

local TweenService = game:GetService("TweenService")

local BattleSound = require(script.Parent.Parent.Sound.BattleSound)

local StakeRows = {}

StakeRows.GAP = 2.6 -- studs between stakes
local LENGTH = 5.2
local DRIVE = 1.4 -- studs a stake is driven down
local EACH = 2.6 -- seconds the men are at one stake, of those they take over the row
local LEAN = math.rad(50) -- from upright, toward the enemy
local BARK = Color3.fromRGB(94, 68, 44)
local CUT = Color3.fromRGB(196, 164, 116)

local rows: { [string]: Folder } = {}
-- Rows still being driven in (StakeRows.begin): where each stands.
local growing: { [string]: { x: number, z: number, facing: number, half: number } } = {}

-- "x,z,facing,half" as numbers, or nil.
function StakeRows.parse(text: any): (number?, number, number, number)
	if type(text) ~= "string" then
		return nil, 0, 0, 0
	end
	local v = string.split(text, ",")
	local x, z, f, h = tonumber(v[1]), tonumber(v[2]), tonumber(v[3]), tonumber(v[4])
	if x and z and f and h then
		return x, z, f, h
	end
	return nil, 0, 0, 0
end

local function pole(parent: Instance, size: Vector3, colour: Color3, at: CFrame): Part
	local p = Instance.new("Part")
	p.Name = "Stake"
	p.Shape = Enum.PartType.Cylinder -- its long side is x
	p.Size = size
	p.Color = colour
	p.Material = Enum.Material.Wood
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CFrame = at
	p.Parent = parent
	return p
end

-- seconds: how long the men take to drive it in (nil: it comes up at once).
function StakeRows.set(key: string, text: any, height: (number, number) -> number, seconds: number?)
	local old, grown = rows[key], growing[key]
	growing[key] = nil
	if old and grown and seconds == nil then
		local gx, gz, gf, gh = StakeRows.parse(text)
		if
			gx
			and math.abs(gx - grown.x) + math.abs(gz - grown.z) < 1.5
			and math.abs(gf - grown.facing) < 0.05
			and math.abs(gh - grown.half) < 3
		then
			return -- the row its men have just driven in
		end
	end
	if old then
		old:Destroy()
		rows[key] = nil
	end
	local x, z, facing, half = StakeRows.parse(text)
	if x == nil then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = key
	rows[key] = folder
	local rx, rz = math.cos(facing), -math.sin(facing)
	local count = math.max(2, math.floor(half * 2 / StakeRows.GAP))
	local rng = Random.new(math.floor(math.abs(x) + math.abs(z)) + 1)
	for i = 0, count do
		local along = -half + 2 * half * i / count + rng:NextNumber(-0.3, 0.3)
		local px, pz = x + rx * along, z + rz * along
		-- Foot in the grass, head forward and up.
		local lean = LEAN + rng:NextNumber(-0.1, 0.1)
		local frame = CFrame.new(px, height(px, pz) - 0.6, pz)
			* CFrame.Angles(0, facing + rng:NextNumber(-0.12, 0.12), 0)
			* CFrame.Angles(lean, 0, 0) -- +y leans toward +z, the way the row faces
			* CFrame.Angles(0, 0, math.rad(90)) -- the cylinder's x along that
		local shaft = frame * CFrame.new(LENGTH / 2, 0, 0)
		-- Men work all along the row, and each has two or three to put in.
		local turn = if seconds then math.max(seconds - EACH, 0) * ((i * 0.618) % 1) else 0
		for _, part in
			{
				{ Vector3.new(LENGTH, 0.42, 0.42), BARK, shaft },
				-- The point, whittled down in steps.
				{ Vector3.new(0.32, 0.34, 0.34), CUT, frame * CFrame.new(LENGTH + 0.14, 0, 0) },
				{ Vector3.new(0.32, 0.23, 0.23), CUT, frame * CFrame.new(LENGTH + 0.42, 0, 0) },
				{ Vector3.new(0.34, 0.11, 0.11), CUT, frame * CFrame.new(LENGTH + 0.72, 0, 0) },
			} :: { { any } }
		do
			local info
			local from: CFrame
			if seconds then
				-- When its turn comes it is stood in its hole, then goes down to its depth under the mauls.
				from = part[3] * CFrame.new(DRIVE, 0, 0)
				info = TweenInfo.new(EACH * 0.8, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, turn)
			else
				from = part[3] * CFrame.new(-LENGTH, 0, 0)
				info = TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.6 * i / count)
			end
			local p = pole(folder, part[1], part[2], from)
			if seconds then
				p.Transparency = 1
				local shown = TweenInfo.new(0.15, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, turn)
				TweenService:Create(p, shown, { Transparency = 0 }):Play()
			end
			TweenService:Create(p, info, { CFrame = part[3] }):Play()
		end
	end
	folder.Parent = workspace
	if seconds then
		growing[key] = { x = x, z = z, facing = facing, half = half }
	end
	BattleSound.stakes(Vector3.new(x, height(x, z) + 2, z))
end

-- The men have stopped before it was done.
function StakeRows.cancel(key: string)
	local row = rows[key]
	if row and growing[key] then
		row:Destroy()
		rows[key], growing[key] = nil, nil
	end
end

return StakeRows
