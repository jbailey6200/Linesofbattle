--!strict
--[[
	OfficerTurn: turns the player's own officer the way he walks at TurnRule's pace, in place of
	Roblox's AutoRotate. CameraController calls update every frame.
]]

local Players = game:GetService("Players")

local TurnRule = require(script.Parent.TurnRule)

local OfficerTurn = {}

local JUMP = 10 -- studs in one frame: he was put somewhere else, facing a new way

local root: BasePart? = nil
local align: AlignOrientation? = nil
local yaw = 0
local last = Vector3.zero

local function yawOf(v: Vector3): number
	return math.atan2(v.X, v.Z)
end

local function attach(r: BasePart, humanoid: Humanoid)
	local at = Instance.new("Attachment")
	at.Name = "TurnAttachment"
	at.Parent = r
	local a = Instance.new("AlignOrientation")
	a.Name = "OfficerTurn"
	a.Mode = Enum.OrientationAlignmentMode.OneAttachment
	a.Attachment0 = at
	a.MaxTorque = math.huge
	a.Responsiveness = 200
	a.Parent = r
	humanoid.AutoRotate = false
	root, align = r, a
	yaw, last = yawOf(r.CFrame.LookVector), r.Position
end

function OfficerTurn.update(dt: number)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local r = character and character:FindFirstChild("HumanoidRootPart")
	if character == nil or humanoid == nil or r == nil or not r:IsA("BasePart") then
		return
	end
	if r ~= root or align == nil or align.Parent ~= r then
		attach(r, humanoid)
	end
	local a = align :: AlignOrientation
	a.Enabled = humanoid.Health > 0 and not humanoid.Sit and not humanoid.PlatformStand
	if not a.Enabled or (r.Position - last).Magnitude > JUMP then
		yaw = yawOf(r.CFrame.LookVector)
	end
	last = r.Position
	local want = yaw
	-- In first person Roblox asks for the body to face the way the camera looks.
	if
		(UserSettings():GetService("UserGameSettings") :: UserGameSettings).RotationType
		== Enum.RotationType.CameraRelative
	then
		want = yawOf(workspace.CurrentCamera.CFrame.LookVector)
	elseif humanoid.MoveDirection.Magnitude > 0.05 then
		want = yawOf(humanoid.MoveDirection)
	end
	yaw = TurnRule.step(yaw, want, dt, character:FindFirstChild("Horse") ~= nil)
	a.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(math.sin(yaw), 0, math.cos(yaw)))
end

return OfficerTurn
