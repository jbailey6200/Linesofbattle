--!strict
--[[
	Ragdolls (perf test): the game's cannonball ragdolls (src/client/Render/Ragdoll.luau, mapped in by
	the project) on a share of each volley's dead, to measure what they cost. Same budget as the game:
	at most 16 at once on PC, 8 on phones, frozen after 6 s or when a newer one needs the slot. Options
	A and B only (C has no joints to swap).
]]

local UserInputService = game:GetService("UserInputService")

local Ragdoll = require(script.Parent.Ragdoll)

local Ragdolls = {}

Ragdolls.enabled = false

local SECONDS = 6
type Active = { rig: any, endsAt: number }
local active: { Active } = {}
local started = 0

local function cap(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 8 else 16
end

-- The game's Ragdoll wants every part of the rig.
local function rigOf(soldier: any): any
	local parts = {}
	for _, d in soldier.model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	return { model = soldier.model, root = soldier.parts[1], parts = parts, joints = soldier.joints }
end

local function freezeOldest()
	local a = table.remove(active, 1)
	if a then
		Ragdoll.freeze(a.rig)
	end
end

-- Ragdolls a soldier flung along (dirX, dirZ). Returns false when ragdolls are off.
function Ragdolls.start(soldier: any, dirX: number, dirZ: number, seed: number, now: number): boolean
	if not Ragdolls.enabled then
		return false
	end
	while #active >= cap() do
		freezeOldest()
	end
	local rig = rigOf(soldier)
	soldier.ragdollRig = rig
	Ragdoll.start(rig, dirX, dirZ, seed)
	table.insert(active, { rig = rig, endsAt = now + SECONDS })
	started += 1
	return true
end

function Ragdolls.restore(soldier: any)
	if soldier.ragdollRig then
		for i, a in active do
			if a.rig == soldier.ragdollRig then
				table.remove(active, i)
				break
			end
		end
		Ragdoll.restore(soldier.ragdollRig)
		soldier.ragdollRig = nil
	end
end

function Ragdolls.step(now: number)
	while active[1] and now >= active[1].endsAt do
		freezeOldest()
	end
end

function Ragdolls.active(): number
	return #active
end

function Ragdolls.started(): number
	return started
end

function Ragdolls.cap(): number
	return cap()
end

return Ragdolls
