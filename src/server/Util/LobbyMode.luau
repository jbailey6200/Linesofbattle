--!strict
--[[
	LobbyMode: is the field camp on (docs/lobby-design.md)? In Take and Hold unless the place sets
	the Workspace attribute Lobby = false (Config/Lobby.onFor). Read once at server start, like
	HoldMode and UnitTestMode. Off, every service runs as it did before the camp.
	The mode of the battle now on ("TakeAndHold" or "Standard", the vote's winner) is the Workspace
	attribute MatchMode, set at the march out.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)

local LobbyMode = {}

local on = Lobby.onFor(Workspace:GetAttribute("GameMode"), Workspace:GetAttribute("Lobby"))

function LobbyMode.on(): boolean
	return on
end

-- The battle on now plays Take and Hold (always, without the camp; with it, unless the vote chose
-- Standard).
function LobbyMode.holdNow(): boolean
	return not on or Workspace:GetAttribute("MatchMode") ~= "Standard"
end

return LobbyMode
