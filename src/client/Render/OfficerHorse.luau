--!strict
--[[
	OfficerHorse: the mounted officer's horse walks, trots and gallops. The server's horse is welded under him
	as one stiff piece; every client hides it and draws one of its own (Horses) in the same place, its
	legs moved by how fast he goes. SnapshotController calls step each frame.
]]
local Horses = require(script.Parent.Horses)

local LIFT = Vector3.new(0, 0.2, 0) -- its hooves would sink this far into the ground (measured in Studio)

local OfficerHorse = {}

type Mount = { horse: Horses.Horse, shown: BasePart, last: Vector3, speed: number }
local mounts: { [Model]: Mount } = {}

local function make(character: Model): Mount?
	local stiff = character:FindFirstChild("Horse")
	local root = stiff and stiff:FindFirstChild("HumanoidRootPart")
	if stiff == nil or root == nil or not root:IsA("BasePart") then
		return nil
	end
	local horse = Horses.acquire(0, 1) -- (its size: exactly Horses.SCALE)
	if horse == nil then
		return nil
	end
	for _, d in stiff:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
		end
	end
	return { horse = horse, shown = root, last = root.Position, speed = 0 }
end

function OfficerHorse.step(officers: { Model }, dt: number)
	local seen: { [Model]: boolean } = {}
	for _, character in officers do
		if character:FindFirstChild("Horse") == nil then
			continue
		end
		local m = mounts[character] or make(character)
		if m == nil or m.shown.Parent == nil then
			continue
		end
		seen[character] = true
		mounts[character] = m
		local at = m.shown.CFrame
		local gone = (at.Position - m.last) * Vector3.new(1, 0, 1)
		m.last = at.Position
		if dt > 0 then
			m.speed += (math.min(gone.Magnitude / dt, 40) - m.speed) * math.min(1, dt * 8)
		end
		m.horse.root.CFrame = at + LIFT
		Horses.animate(m.horse, if m.speed < 0.3 then 0 else m.speed, dt, 1)
	end
	for character, m in mounts do
		if not seen[character] then
			Horses.release(m.horse)
			mounts[character] = nil
		end
	end
end

return OfficerHorse
