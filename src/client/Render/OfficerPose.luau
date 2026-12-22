--!strict
--[[
	OfficerPose: when a regiment goes in, its officer throws his sword arm up and points at the enemy
	(Jeremy Dec 22). Played over Roblox's own animation on the right shoulder and wrist, on every
	client, for whichever player commands that regiment. angles() is pure and tested in Lune.
]]

local OfficerPose = {}

OfficerPose.SECONDS = 2.6
local UP, POINT = 165, 96 -- degrees the arm is raised forward from hanging: overhead, then at the enemy
local WRIST = -62 -- lays the blade along the arm (the sword stands up out of the fist otherwise)

local function ease(t: number): number
	local u = math.clamp(t, 0, 1)
	return u * u * (3 - 2 * u)
end

-- Arm and wrist in degrees, and how much of it shows over Roblox's animation (0..1).
function OfficerPose.angles(t: number): (number, number, number)
	if t < 0 or t >= OfficerPose.SECONDS then
		return 0, 0, 0
	end
	local swing = ease((t - 0.5) / 0.25) -- up for half a second, then down hard to the point
	local weight = ease(t / 0.22) * (1 - ease((t - 2.2) / 0.4))
	-- The blade along the arm the whole time: up at the sky, then at the enemy (Dec 22 check: with the
	-- wrist only turned for the point, the blade lay back over his head at the top).
	return UP + (POINT - UP) * swing, WRIST, weight
end

type Playing = {
	shoulder: Motor6D,
	wrist: Motor6D?,
	grip: Weld?, -- R6 has no wrist: the tool's RightGrip turns instead
	gripRest: CFrame?,
	r6: boolean,
	startedAt: number,
}
local playing: { [Model]: Playing } = {}

function OfficerPose.point(character: Model)
	local upper = character:FindFirstChild("RightUpperArm")
	local hand = character:FindFirstChild("RightHand")
	local torso = character:FindFirstChild("Torso")
	local shoulder = if upper
		then upper:FindFirstChild("RightShoulder")
		else (torso and torso:FindFirstChild("Right Shoulder"))
	local wrist = hand and hand:FindFirstChild("RightWrist")
	if shoulder == nil or not shoulder:IsA("Motor6D") then
		return
	end
	local going = playing[character]
	if going and os.clock() - going.startedAt < OfficerPose.SECONDS then
		return -- already pointing: a second start doesn't throw the arm up again
	end
	local r6 = upper == nil
	local arm = character:FindFirstChild("Right Arm")
	local grip = if r6 and arm then arm:FindFirstChild("RightGrip") else nil
	local weld = if grip and grip:IsA("Weld") then grip else nil
	playing[character] = {
		shoulder = shoulder,
		wrist = if wrist and wrist:IsA("Motor6D") then wrist else nil,
		grip = weld,
		gripRest = if weld then weld.C0 else nil,
		r6 = r6,
		startedAt = os.clock(),
	}
end

-- Looking through the spyglass, as the others see it: the glass at his right eye, level. Degrees
-- forward for shoulder and elbow, back for the wrist; R6 has one straight arm, so it holds it out.
local LOOK_SHOULDER, LOOK_ELBOW, LOOK_WRIST, LOOK_IN = 62, 108, -80, 16
local LOOK_R6 = 112

local function look(character: Model)
	local function joint(part: string, name: string): Motor6D?
		local p = character:FindFirstChild(part)
		local j = p and p:FindFirstChild(name)
		return if j and j:IsA("Motor6D") then j else nil
	end
	local r6 = joint("Torso", "Right Shoulder")
	if r6 then
		r6.Transform = CFrame.Angles(0, 0, math.rad(LOOK_R6))
		return
	end
	local shoulder = joint("RightUpperArm", "RightShoulder")
	local elbow = joint("RightLowerArm", "RightElbow")
	local wrist = joint("RightHand", "RightWrist")
	if shoulder and elbow and wrist then
		shoulder.Transform = CFrame.Angles(math.rad(LOOK_SHOULDER), 0, 0) * CFrame.Angles(0, 0, math.rad(-LOOK_IN))
		elbow.Transform = CFrame.Angles(math.rad(LOOK_ELBOW), 0, 0)
		wrist.Transform = CFrame.Angles(math.rad(LOOK_WRIST), 0, 0)
	end
end

-- After the animations of each frame (RunService.PreSimulation), for the officers on the field.
function OfficerPose.step(officers: { Model })
	for _, character in officers do
		if character:FindFirstChild("Spyglass") then
			look(character)
		end
	end
	for character, p in playing do
		local t = os.clock() - p.startedAt
		if t >= OfficerPose.SECONDS or p.shoulder.Parent == nil then
			local g, rest = p.grip, p.gripRest
			if g and rest and g.Parent then
				g.C0 = rest
			end
			playing[character] = nil
			continue
		end
		local arm, hand, weight = OfficerPose.angles(t)
		-- R6 shoulders turn about their own z; R15's about x.
		local raised = if p.r6 then CFrame.Angles(0, 0, math.rad(arm)) else CFrame.Angles(math.rad(arm), 0, 0)
		p.shoulder.Transform = p.shoulder.Transform:Lerp(raised, weight)
		if p.wrist then
			p.wrist.Transform = p.wrist.Transform:Lerp(CFrame.Angles(math.rad(hand), 0, 0), weight)
		end
		local g, rest = p.grip, p.gripRest
		if g and rest and g.Parent then
			g.C0 = rest:Lerp(rest * CFrame.Angles(math.rad(hand), 0, 0), weight)
		end
	end
end

return OfficerPose
