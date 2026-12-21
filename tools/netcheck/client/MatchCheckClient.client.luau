--!strict
-- Match check, client side (see MatchCheckServer): presses Ready, reads the banner at Results, and
-- reports the battle id of round 2 and any client script error.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "MatchCheck" then
	return
end

local player = Players.LocalPlayer
local errors: { string } = {}
game:GetService("ScriptContext").Error:Connect(function(message: string)
	if #errors < 3 and not table.find(errors, message) then
		table.insert(errors, message)
	end
end)
local HudController = (require :: any)((script.Parent :: any):WaitForChild("Client").Controllers.HudController)
local report = ReplicatedStorage:WaitForChild("MatchCheckReport", 30) :: RemoteEvent

local function waitState(name: string)
	while Workspace:GetAttribute("MatchState") ~= name do
		task.wait(0.1)
	end
end

waitState("Deploy")
task.wait(2)
local readyButton = player.PlayerGui:WaitForChild("BattleHud"):FindFirstChild("Ready", true)
local controllers = (script.Parent :: any).Client.Controllers
local probes = {}
for _, name in { "CameraController", "InputController", "VfxController" } do
	local okP, errP = pcall((require :: any)(controllers[name]).update, 0)
	table.insert(probes, `{name} {if okP then "ok" else tostring(errP)}`)
end
local logLines = {}
for _, entry in game:GetService("LogService"):GetLogHistory() do
	if entry.messageType == Enum.MessageType.MessageError or entry.messageType == Enum.MessageType.MessageWarning then
		if #logLines < 4 and string.sub(entry.message, 1, 8) ~= "[Roblox]" then
			table.insert(logLines, string.sub(entry.message, 1, 200))
		end
	end
end
table.insert(probes, "log: " .. table.concat(logLines, " || "))
local before = HudController.bannerText() .. ` calls {HudController.updateCalls()}; {table.concat(probes, ", ")}`
local okU, errU = pcall(HudController.update)
task.wait(0.3)
local okU2, errU2 = pcall(HudController.update)
report:FireServer(
	"deployBanner",
	`{HudController.bannerText()} (before: '{before}', update: {okU and "ok" or tostring(errU)} / {okU2 and "ok" or tostring(
		errU2
	)}, attr {Workspace:GetAttribute("MatchState")})`
)
-- Press Ready the way the button does.
require(ReplicatedStorage.Shared.Remotes).event("Ready"):FireServer()
report:FireServer("readySent", readyButton ~= nil and (readyButton :: GuiObject).Visible)
waitState("Results")
task.wait(0.6)
report:FireServer("results", HudController.bannerText())
local firstBattle = player:GetAttribute("BattleId")
while player:GetAttribute("BattleId") == firstBattle do
	task.wait(0.1)
end
task.wait(2)
report:FireServer("errors", if #errors > 0 then table.concat(errors, " || ") else "none")
report:FireServer("round2", player:GetAttribute("BattleId"))
