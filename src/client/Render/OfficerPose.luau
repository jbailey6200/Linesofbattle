--!strict
--[[
	OfficerPose: when a regiment goes in, its officer throws his sword arm up and points at the enemy
	(Jeremy Dec 22). Played over Roblox's own animation on the right shoulder and wrist, on every
	client, for whichever player commands that regiment. angles() is pure and tested in Lune.
]]

local OfficerPose = {}

-- (Lune loads this module for its specs, where there is no game.)
local isStudio = typeof(game) == "Instance" and game:GetService("RunService"):IsStudio()

OfficerPose.SECONDS = 2.6
local UP, POINT = 165, 96 -- degrees the arm is raised forward from hanging: overhead, then at the enemy
local WRIST = -62 -- lays the blade along the arm (the sword stands up out of the fist otherwise)

local function ease(t: number): number
	local u = math.clamp(t, 0, 1)
	return u * u * (3 - 2 * u)
end

-- His other orders, shorter (Dec 25), each a line of { seconds, degrees the arm is raised }.
export type Order = "charge" | "fire" | "march" | "halt" | "form"
OfficerPose.ORDERS = {
	fire = { { 0, 160 }, { 0.3, 172 }, { 0.6, 172 }, { 0.78, 50 }, { 1.3, 58 }, { 1.7, 45 } }, -- up, and down hard
	march = { { 0, 120 }, { 0.35, 140 }, { 0.65, 92 }, { 1.2, 94 }, { 1.6, 70 } }, -- forward
	halt = { { 0, 130 }, { 0.3, 172 }, { 1.2, 170 }, { 1.6, 130 } }, -- held up
	form = { { 0, 140 }, { 0.3, 178 }, { 0.6, 140 }, { 0.9, 178 }, { 1.2, 140 }, { 1.5, 178 }, { 1.9, 130 } }, -- waved
} :: { [string]: { { number } } }

-- The sign for an order as its player sends it (InputController.send), or nil. following: the regiment is after
-- him already, so Follow stops it. (A charge shows when the server has begun it.)
function OfficerPose.signFor(kind: string, following: boolean): Order?
	if kind == "Follow" then
		return if following then "halt" else "march"
	elseif kind == "Move" then
		return "march"
	elseif kind == "Halt" then
		return "halt"
	elseif kind == "Formation" or kind == "Stakes" then
		return "form"
	elseif kind == "FireNow" then
		return "fire"
	end
	return nil
end

function OfficerPose.seconds(order: Order?): number
	local keys = if order then OfficerPose.ORDERS[order] else nil
	return if keys then keys[#keys][1] else OfficerPose.SECONDS
end

-- Arm and wrist in degrees, and how much of it shows over Roblox's animation (0..1).
function OfficerPose.angles(t: number, order: Order?): (number, number, number)
	local last = OfficerPose.seconds(order)
	if t < 0 or t >= last then
		return 0, 0, 0
	end
	local keys = if order then OfficerPose.ORDERS[order] else nil
	if keys then
		local arm = keys[1][2]
		for k = 2, #keys do
			local a, b = keys[k - 1], keys[k]
			if t >= a[1] then
				arm = a[2] + (b[2] - a[2]) * ease((t - a[1]) / (b[1] - a[1]))
			end
		end
		return arm, WRIST, ease(t / 0.2) * (1 - ease((t - last + 0.35) / 0.35))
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
	-- Sloped over the right shoulder (filmed Dec 22): the low forward carry crossed his knee at a run.
	r15 = { shoulder = 0, elbow = 60, hand = 85 },
	r6 = { shoulder = 14, elbow = 0, hand = -16 },
	-- Carry sabre: the hand by his thigh, the blade upright and leaning back on the shoulder (Jeremy Dec 24:
	-- "my sword is held stupidly", when it pointed ahead and down beside the horse). An R6 blade points
	-- arm + hand - 25 up from level.
	mounted = { shoulder = 30, elbow = 0, hand = 95 },
}
-- Mounted (always R6): the left hand forward with the reins, the legs still, whatever Roblox would play.
local REINS = 42
local SWING = 0.15 -- of the other arm's swing, the other way (more swung the sloped blade into his head)

-- Roblox's avatar joints are AnimationConstraints now (the Avatar Joint Upgrade), older rigs Motor6Ds;
-- both have the Transform the pose writes. Only Motor6D was looked for, so on an upgraded avatar the
-- carry, point and spyglass look never showed (Dec 22 check).
type Joint = Motor6D | AnimationConstraint
type Joints = { shoulder: Joint, elbow: Joint?, wrist: Joint?, other: Joint?, grip: Weld?, r6: boolean }

local startedAt: { [Model]: number } = {}
local orderOf: { [Model]: Order } = {}

local function joint(character: Model, part: string, name: string): Joint?
	local p = character:FindFirstChild(part)
	local j = p and p:FindFirstChild(name)
	if j and (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) then
		return j :: Joint
	end
	return nil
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

local CUT = 0.4 -- seconds into a sign after which another may cut it short

-- order: which (nil: the charge). A charge cuts any other short, and any other a different one but the charge.
function OfficerPose.point(character: Model, order: Order?)
	local new: Order = order or "charge"
	local at, old = startedAt[character], orderOf[character]
	local busy = at ~= nil and os.clock() - at < OfficerPose.seconds(old)
	local cuts = old ~= "charge" and old ~= new and (new == "charge" or at == nil or os.clock() - at > CUT)
	if not busy or cuts then
		startedAt[character] = os.clock() -- a second start doesn't throw the arm up again
		orderOf[character] = new
	end
end

-- Lays shoulder, elbow and hand over the frame's animation; the sword's carry and point together.
local function sword(character: Model, j: Joints)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	-- His horse is a model welded under him (OfficerService), not a seat: Sit stays false.
	local mounted = (humanoid ~= nil and humanoid.Sit) or character:FindFirstChild("Horse") ~= nil
	local carry = if mounted
		then OfficerPose.CARRY.mounted
		elseif j.r6 then OfficerPose.CARRY.r6
		else OfficerPose.CARRY.r15
	-- Studio tuning only: workspace DevCarry = "shoulder,elbow,hand" overrides the carry being used.
	if isStudio then
		local dev = workspace:GetAttribute("DevCarry")
		if type(dev) == "string" then
			local a, b, c = string.match(dev, "^(%-?[%d%.]+),(%-?[%d%.]+),(%-?[%d%.]+)$")
			if a then
				carry =
					{ shoulder = tonumber(a) :: number, elbow = tonumber(b) :: number, hand = tonumber(c) :: number }
			end
		end
	end
	local swing = 0
	if j.other and not mounted then
		local x, _, z = j.other.Transform:ToEulerAnglesXYZ()
		swing = if j.r6 then math.deg(z) * SWING else -math.deg(x) * SWING
	end
	local arm, elbow, hand = carry.shoulder + math.clamp(swing, -8, 8), carry.elbow, carry.hand
	local at = startedAt[character]
	if at then
		local t = os.clock() - at
		if t >= OfficerPose.seconds(orderOf[character]) then
			startedAt[character] = nil
		else
			local up, along, weight = OfficerPose.angles(t, orderOf[character])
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
		-- The grip as Roblox made it, kept on the weld itself: a weak table forgot it now and then, and each
		-- time the hand's turn was added again (the Dec 25 check: the sabre hung point down).
		local kept = g:GetAttribute("Rest")
		local rest = if typeof(kept) == "CFrame" then kept else g.C0
		if kept == nil then
			g:SetAttribute("Rest", rest)
		end
		g.C0 = rest * CFrame.Angles(math.rad(hand), 0, 0)
	end
end

-- Looking through the spyglass, as the others see it: the glass at his right eye, level. Degrees
-- forward for shoulder and elbow, back for the wrist; R6 has one straight arm, so it holds it out.
local LOOK_SHOULDER, LOOK_ELBOW, LOOK_WRIST, LOOK_IN = 62, 108, -80, 28
local LOOK_R6 = 112

local function look(j: Joints)
	local upper, elbow, wrist, inward, straight = LOOK_SHOULDER, LOOK_ELBOW, LOOK_WRIST, LOOK_IN, LOOK_R6
	-- Studio tuning only: workspace DevLook = "shoulder,elbow,wrist,in,r6".
	if isStudio then
		local dev = workspace:GetAttribute("DevLook")
		if type(dev) == "string" then
			local v = string.split(dev, ",")
			if #v == 5 then
				upper, elbow, wrist, inward, straight =
					tonumber(v[1]) or upper,
					tonumber(v[2]) or elbow,
					tonumber(v[3]) or wrist,
					tonumber(v[4]) or inward,
					tonumber(v[5]) or straight
			end
		end
	end
	if j.r6 then
		j.shoulder.Transform = CFrame.Angles(0, 0, math.rad(straight))
	elseif j.elbow and j.wrist then
		j.shoulder.Transform = CFrame.Angles(math.rad(upper), 0, 0) * CFrame.Angles(0, 0, math.rad(-inward))
		j.elbow.Transform = CFrame.Angles(math.rad(elbow), 0, 0)
		j.wrist.Transform = CFrame.Angles(math.rad(wrist), 0, 0)
	end
end

-- After the animations of each frame (RunService.PreSimulation), for the officers on the field.
function OfficerPose.step(officers: { Model })
	for _, character in officers do
		local j = joints(character)
		if j == nil then
			continue
		end
		if j.r6 and character:FindFirstChild("Horse") then
			if j.other then
				j.other.Transform = CFrame.Angles(0, 0, -math.rad(REINS))
			end
			for _, name in { "Right Hip", "Left Hip", "Neck" } do
				local hip = joint(character, "Torso", name)
				if hip then
					hip.Transform = CFrame.identity
				end
			end
		end
		if character:FindFirstChild("Spyglass") then
			look(j)
		elseif character:FindFirstChild("Sword") then
			sword(character, j)
		end
	end
	for character in startedAt do
		if character.Parent == nil then
			startedAt[character], orderOf[character] = nil, nil
		end
	end
end

return OfficerPose
