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

-- strength: 1 for a cannonball (thrown), about 0.15 for a musket ball or a bayonet (a push, then
-- he crumples). The musket comes out of his hand; the body never collides with the living or the
-- officer (collision group "Bodies", set up by the server's MapService).
-- thrown: a horseman's own velocity out of the saddle (RiderFall), the whole of him; the rest is ignored.
function Ragdoll.start(rig: Rig, dirX: number, dirZ: number, seed: number, strength: number?, thrown: Vector3?)
	local k = strength or 1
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
		if m:IsA("Motor6D") and (m.Name == "Musket Grip" or m.Name == "Hand Grip" or m.Name == "Sabre Grip") then
			m.Enabled = false -- he drops it (a sabre in its scabbard, or a slung musket, stays on him)
		elseif m:IsA("Motor6D") and m.Part0 and m.Part1 then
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
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = d == rig.root or d.Parent ~= model -- uniform and kit ride on the body
			d.CanCollide = d ~= rig.root and d.Parent == model
			d.CollisionGroup = "Bodies"
		end
	end
	-- A little spread per man (seeded by slot), so a file hit by one ball doesn't fall as one.
	local spin = ((seed * 37) % 11 - 5) / 5
	local torso = (rig.model:FindFirstChild("Torso") or rig.model:FindFirstChild("UpperTorso")) :: BasePart?
	local body = torso or rig.root
	if thrown then
		for _, d in model:GetChildren() do
			if d:IsA("BasePart") then
				d.AssemblyLinearVelocity = thrown
			end
		end
		body.AssemblyAngularVelocity = Vector3.new(thrown.Z, spin * 3, -thrown.X) * 0.35 -- over the way he goes
		return
	end
	body.AssemblyLinearVelocity = Vector3.new(
		dirX * FLING * k + dirZ * spin * 6 * k,
		LIFT * math.max(k, 0.2),
		dirZ * FLING * k - dirX * spin * 6 * k
	)
	body.AssemblyAngularVelocity = Vector3.new(dirZ * 6, spin * 3, -dirX * 6) * math.max(k, 0.3)
end

-- Holds the body where it lies (the dead pose from now on). Cheap: no physics after this.
function Ragdoll.freeze(rig: Rig)
	for _, d in rig.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false -- lying still: nothing to bump into
			d.AssemblyLinearVelocity = Vector3.zero
			d.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

-- Puts a ragdolled rig back to its pooled state (joints on, only the root anchored, no collisions).
function Ragdoll.restore(rig: Rig)
	for _, d in rig.model:GetDescendants() do
		if d.Name == TAG or d.Name == "Sling" then
			d:Destroy() -- (Sling: ArmsKit's, his musket off his back)
		elseif d:IsA("Weld") and d.Name == "HipWeld" then
			d.Enabled = true -- an infantry sabre back in its scabbard, out of his fist
		elseif d.Name == "Hand Grip" and d:IsA("Motor6D") then
			d.Enabled = false
		elseif d:IsA("Motor6D") then
			d.Enabled = true
			d.Transform = CFrame.identity
		end
	end
	for _, d in rig.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = d == rig.root
			d.CanCollide = false
			d.Massless = true
			d.CollisionGroup = "Soldiers" -- back in the ranks: collides with nothing (item 21)
			d.AssemblyLinearVelocity = Vector3.zero
			d.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

return Ragdoll
