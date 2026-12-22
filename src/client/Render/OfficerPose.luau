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

-- How he carries it otherwise (Jeremy Dec 22: it was "always just sticking straight up", Roblox's own
-- tool pose). On foot the arm hangs a little bent, swinging as he walks, the blade low and forward;
-- mounted, the hand is at his thigh and the blade slopes back past the shoulder. Degrees like above;
-- the blade stands 65 forward of the arm in the grip (Kit), so its angle is arm + 65 + hand.
OfficerPose.CARRY = {
	r15 = { shoulder = 4, elbow = 24, hand = -30 }, -- blade 63 up from straight down: low, forward
	r6 = { shoulder = 14, elbow = 0, hand = -16 },
	mounted = { shoulder = 34, elbow = 0, hand = 98 }, -- blade up and 17 back
}
local SWING = 0.35 -- of the other arm's swing, the other way

type Joints = { shoulder: Motor6D, elbow: Motor6D?, wrist: Motor6D?, other: Motor6D?, grip: Weld?, r6: boolean }

local startedAt: { [Model]: number } = {}
local rests: { [Weld]: CFrame } = setmetatable({}, { __mode = "k" }) :: any -- each grip as Roblox made it

local function joint(character: Model, part: string, name: string): Motor6D?
	local p = character:FindFirstChild(part)
	local j = p and p:FindFirstChild(name)
	return if j and j:IsA("Motor6D") then j else nil
end

local function joints(character: Model): Joints?
	local r6 = joint(character, "Torso", "Right Shoulder")
	local shoulder = r6 or joint(character, "RightUpperArm", "RightShoulder")
	if shoulder == nil then
		return nil
	end
	local arm = if r6 then character:FindFirstChild("Right Arm") else nil
	local grip = arm and arm:FindFirstChild("RightGrip")
	return {
		shoulder = shoulder,
		elbow = joint(character, "RightLowerArm", "RightElbow"),
		wrist = joint(character, "RightHand", "RightWrist"),
		other = if r6
			then joint(character, "Torso", "Left Shoulder")
			else joint(character, "LeftUpperArm", "LeftShoulder"),
		-- R6 has no wrist: the tool's RightGrip turns instead.
		grip = if grip and grip:IsA("Weld") then grip else nil,
		r6 = r6 ~= nil,
	}
end

function OfficerPose.point(character: Model)
	local at = startedAt[character]
	if at == nil or os.clock() - at >= OfficerPose.SECONDS then
		startedAt[character] = os.clock() -- a second start doesn't throw the arm up again
	end
end

-- Lays shoulder, elbow and hand over the frame's animation; the sword's carry and point together.
local function sword(character: Model, j: Joints)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local mounted = humanoid ~= nil and humanoid.Sit
	local carry = if mounted
		then OfficerPose.CARRY.mounted
		elseif j.r6 then OfficerPose.CARRY.r6
		else OfficerPose.CARRY.r15
	local swing = 0
	if j.other and not mounted then
		local x, _, z = j.other.Transform:ToEulerAnglesXYZ()
		swing = if j.r6 then math.deg(z) * SWING else -math.deg(x) * SWING
	end
	local arm, elbow, hand = carry.shoulder + math.clamp(swing, -20, 20), carry.elbow, carry.hand
	local at = startedAt[character]
	if at then
		local t = os.clock() - at
		if t >= OfficerPose.SECONDS then
			startedAt[character] = nil
		else
			local up, along, weight = OfficerPose.angles(t)
			arm += (up - arm) * weight
			elbow *= 1 - weight
			hand += (along - hand) * weight
		end
	end
	-- R6 shoulders turn about their own z; R15's about x.
	j.shoulder.Transform = if j.r6 then CFrame.Angles(0, 0, math.rad(arm)) else CFrame.Angles(math.rad(arm), 0, 0)
	if j.elbow then
		j.elbow.Transform = CFrame.Angles(math.rad(elbow), 0, 0)
	end
	if j.wrist then
		j.wrist.Transform = CFrame.Angles(math.rad(hand), 0, 0)
	end
	local g = j.grip
	if g then
		local rest = rests[g] or g.C0
		rests[g] = rest
		g.C0 = rest * CFrame.Angles(math.rad(hand), 0, 0)
	end
end

-- Looking through the spyglass, as the others see it: the glass at his right eye, level. Degrees
-- forward for shoulder and elbow, back for the wrist; R6 has one straight arm, so it holds it out.
local LOOK_SHOULDER, LOOK_ELBOW, LOOK_WRIST, LOOK_IN = 62, 108, -80, 16
local LOOK_R6 = 112

local function look(j: Joints)
	if j.r6 then
		j.shoulder.Transform = CFrame.Angles(0, 0, math.rad(LOOK_R6))
	elseif j.elbow and j.wrist then
		j.shoulder.Transform = CFrame.Angles(math.rad(LOOK_SHOULDER), 0, 0) * CFrame.Angles(0, 0, math.rad(-LOOK_IN))
		j.elbow.Transform = CFrame.Angles(math.rad(LOOK_ELBOW), 0, 0)
		j.wrist.Transform = CFrame.Angles(math.rad(LOOK_WRIST), 0, 0)
	end
end

-- After the animations of each frame (RunService.PreSimulation), for the officers on the field.
function OfficerPose.step(officers: { Model })
	for _, character in officers do
		local j = joints(character)
		if j == nil then
			continue
		end
		if character:FindFirstChild("Spyglass") then
			look(j)
		elseif character:FindFirstChild("Sword") then
			sword(character, j)
		end
	end
	for character in startedAt do
		if character.Parent == nil then
			startedAt[character] = nil
		end
	end
end

return OfficerPose
