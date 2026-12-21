--!strict
-- Officer check, client side (see OfficerCheckServer): presses Follow, walks the officer, presses again.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "OfficerCheck" then
	return
end

local player = Players.LocalPlayer
local InputController = (require :: any)((script.Parent :: any):WaitForChild("Client").Controllers.InputController)
local phase = ReplicatedStorage:WaitForChild("OfficerCheckPhase", 60) :: StringValue
local report = ReplicatedStorage:WaitForChild("OfficerCheckReport", 60) :: RemoteEvent

local function waitPhase(name: string)
	while phase.Value ~= name do
		phase.Changed:Wait()
	end
end

waitPhase("follow")
task.wait(0.5)
InputController.press("Follow")
local t0 = os.clock()
while player:GetAttribute("OfficerMode") ~= "Follow" and os.clock() - t0 < 10 do
	task.wait(0.1)
end
task.wait(0.5)
local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
if humanoid then
	-- Walk to the regiment's right (+x when it faces +z is to the left; any sideways will do).
	local t1 = os.clock()
	while os.clock() - t1 < 4 do
		humanoid:Move(Vector3.new(1, 0, 0), false)
		task.wait()
	end
	humanoid:Move(Vector3.zero, false)
end
report:FireServer("camera", player:GetAttribute("CameraMode"))
report:FireServer("walked", true)

waitPhase("command")
task.wait(1.6) -- past the input debounce
InputController.press("Follow")
local t2 = os.clock()
while player:GetAttribute("OfficerMode") ~= "Command" and os.clock() - t2 < 10 do
	task.wait(0.1)
end
task.wait(0.5)
report:FireServer("cameraBack", player:GetAttribute("CameraMode"))
report:FireServer("back", true)
