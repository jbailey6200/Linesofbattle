--!strict
-- Two-client check, client side (see NetCheckServer). Records each decoded snapshot in ticks 400..440
-- from the SnapshotController's mirror attributes and sends them to the server once at tick 460.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FIRST, LAST, SEND = 400, 440, 460
local player = Players.LocalPlayer
local seen: { [string]: { [string]: { x: number, z: number, strength: number } } } = {}
local sent = false

player:GetAttributeChangedSignal("SnapTick"):Connect(function()
	local tick = player:GetAttribute("SnapTick") :: number
	if tick >= FIRST and tick <= LAST then
		local summary = {}
		for id, x, z, s in
			string.gmatch(player:GetAttribute("SnapSummary") :: string, "(%d+):([%d%.]+),([%d%.]+),(%d+)")
		do
			summary[id] = { x = tonumber(x) :: number, z = tonumber(z) :: number, strength = tonumber(s) :: number }
		end
		seen[tostring(tick)] = summary
	elseif tick >= SEND and not sent then
		local remote = ReplicatedStorage:WaitForChild("NetCheckReport", 10) :: RemoteEvent?
		if remote then
			sent = true
			remote:FireServer(seen)
		end
	end
end)
