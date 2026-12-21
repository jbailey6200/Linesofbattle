--!strict
-- Word check, client side (see WordCheckServer): records every combat word the game floats.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "WordCheck" then
	return
end

local player = Players.LocalPlayer
local words: { string } = {}
player:GetAttributeChangedSignal("LastCombatWord"):Connect(function()
	table.insert(words, player:GetAttribute("LastCombatWord") :: string)
end)
task.wait(25)
local controllers = (script.Parent :: any).Client.Controllers
local n, shownCount = (require :: any)(controllers.LabelController).stats()
table.insert(
	words,
	`labels={n} shown={shownCount} snaps={player:GetAttribute("SnapshotsReceived")} battle={player:GetAttribute(
		"BattleId"
	)}`
)
local remote = ReplicatedStorage:WaitForChild("WordCheckReport", 10) :: RemoteEvent
remote:FireServer(words)
