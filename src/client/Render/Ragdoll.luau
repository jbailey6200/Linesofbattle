--!strict
--[[
	Ragdoll: the physics fall of a soldier killed by a cannonball (Jeremy's ask; cosmetic only, the
	server sim is unchanged). Works on the pooled option A rigs in place:
	- each Motor6D is switched off and replaced by a BallSocketConstraint at the same joint frames;
	- the root is unanchored, the limbs collide with the ground, and the body is flung along the ball;
	- after a while it is frozen (anchored where it lies), which is the normal dead pose from then on;
	- restore() undoes all of it so the rig can go back to the pool.
	Ragdolls only run on this client; nobody else sees the same tumble, which is fine for a cosmetic.
]]

local Ragdoll = {}

local TAG = "RagdollJoint"
local FLING = 38 -- studs/s along the ball
local LIFT = 16

export type Rig = { model: Model, root: BasePart, parts: { BasePart }, joints: { Motor6D } }

function Ragdoll.start(rig: Rig, dirX: number, dirZ: number, seed: number)
	local model = rig.model
	-- R15 men walk on Roblox's animations: stop them, or they fight the tumble.
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0)
		end
	end
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Part0 and m.Part1 then
			local a0 = Instance.new("Attachment")
			a0.Name = TAG
			a0.CFrame = m.C0
			a0.Parent = m.Part0
			local a1 = Instance.new("Attachment")
			a1.Name = TAG
			a1.CFrame = m.C1
			a1.Parent = m.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Name = TAG
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = 70
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -45
			socket.TwistUpperAngle = 45
			socket.Parent = m.Part0
			m.Enabled = false
		end
	end
	for _, p in rig.parts do
		p.Anchored = false
		p.Massless = p == rig.root
		p.CanCollide = p ~= rig.root and p.Name ~= "Musket"
	end
	-- A little spread per man (seeded by slot), so a file hit by one ball doesn't fall as one.
	local spin = ((seed * 37) % 11 - 5) / 5
	local torso = (rig.model:FindFirstChild("Torso") or rig.model:FindFirstChild("UpperTorso")) :: BasePart?
	local body = torso or rig.root
	body.AssemblyLinearVelocity = Vector3.new(dirX * FLING + dirZ * spin * 6, LIFT, dirZ * FLING - dirX * spin * 6)
	body.AssemblyAngularVelocity = Vector3.new(dirZ * 6, spin * 3, -dirX * 6)
end

-- Holds the body where it lies (the dead pose from now on). Cheap: no physics after this.
function Ragdoll.freeze(rig: Rig)
	for _, p in rig.parts do
		p.Anchored = true
		p.AssemblyLinearVelocity = Vector3.zero
		p.AssemblyAngularVelocity = Vector3.zero
	end
end

-- Puts a ragdolled rig back to its pooled state (joints on, only the root anchored, no collisions).
function Ragdoll.restore(rig: Rig)
	for _, d in rig.model:GetDescendants() do
		if d.Name == TAG then
			d:Destroy()
		elseif d:IsA("Motor6D") then
			d.Enabled = true
			d.Transform = CFrame.identity
		end
	end
	for _, p in rig.parts do
		p.Anchored = p == rig.root
		p.CanCollide = false
		p.Massless = true
		p.AssemblyLinearVelocity = Vector3.zero
		p.AssemblyAngularVelocity = Vector3.zero
	end
end

return Ragdoll
