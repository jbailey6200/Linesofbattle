--!strict
-- Order check, client side (see OrderCheckServer). Uses the game's own InputController and HUD.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "OrderCheck" then
	return
end

local player = Players.LocalPlayer
local client = script.Parent:WaitForChild("Client", 10) :: Instance
local controllersFolder = client:WaitForChild("Controllers", 10) :: Instance
local InputController = (require :: any)(controllersFolder:WaitForChild("InputController"))
local HudController = (require :: any)(controllersFolder:WaitForChild("HudController"))
local OrderCodec = require(ReplicatedStorage.Shared.Net.OrderCodec)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local start = os.clock()
while (player:GetAttribute("RegimentId") == nil or InputController.view() == nil) and os.clock() - start < 60 do
	task.wait(0.25)
end
task.wait(1.5) -- past the input debounce, and the bar has drawn
local id = player:GetAttribute("RegimentId")
local function pressWait(name: string, arg: any?)
	InputController.press(name, arg)
	task.wait(0.3)
end

if id == 1 then
	pressWait("Formation", "Column")
	pressWait("HoldFire", true)
	InputController.send({ kind = "Move", x = 0, z = -90, facing = 0 })
else
	pressWait("HoldFacing", true)
	-- A formation the server must refuse (Wedge is not open to line infantry).
	Remotes.event("Order"):FireServer(OrderCodec.encode({ kind = "Formation", x = 0, z = 0, arg = 5 }))
	task.wait(3) -- let the window clear
	for _ = 1, 30 do
		Remotes.event("Order"):FireServer(OrderCodec.encode({ kind = "FireNow", x = 0, z = 0, arg = 0 }))
		task.wait(1 / 30)
	end
end

task.wait(1)
local buttons = HudController.buttons()
local n, minHeight = 0, math.huge
for _, b in buttons do
	n += 1
	minHeight = math.min(minHeight, b.AbsoluteSize.Y)
end
local gui = player:WaitForChild("PlayerGui"):FindFirstChild("BattleHud") :: ScreenGui?
local camera = Workspace.CurrentCamera
local remote = ReplicatedStorage:WaitForChild("OrderCheckReport", 10) :: RemoteEvent
remote:FireServer({
	buttons = n,
	minHeight = minHeight,
	visible = gui ~= nil and gui.Enabled,
	viewport = if camera then `{math.floor(camera.ViewportSize.X)}x{math.floor(camera.ViewportSize.Y)}` else "?",
})
