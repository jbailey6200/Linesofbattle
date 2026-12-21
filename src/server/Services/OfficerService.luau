--!strict
--[[
	OfficerService (bible 8.7, 12.3): the server side of Follow.
	Every 0.5 s, for each player whose regiment is in Follow mode, it checks the officer's reported
	position (OfficerRules: speed × 1.3 cap, map clamp, no impassable cells) and feeds the checked
	point to the Sim (Battle.setFollowPoint). On a violation the officer is snapped back.
	The officer model itself (8B.5, a Humanoid at the regiment's center rear, anchored in command
	mode) and the chase camera are not built yet; until then the reported position is the player's
	Character root if there is one, so Follow is driven from Studio tests or a spawned character.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Battle = require(ReplicatedStorage.Shared.Sim.Battle)
local Movement = require(ReplicatedStorage.Shared.Sim.Movement)
local OfficerRules = require(ReplicatedStorage.Shared.Net.OfficerRules)
local Balance = require(ServerStorage.Balance)

local OfficerService = {}

local MAP_HALF = 1600

local services: { [string]: any } = {}
local checked: { [Player]: OfficerRules.Checked } = {}
local elapsed = 0

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function tick(dt: number)
	local state = services.BattleService.current()
	if state == nil then
		return
	end
	for _, player in Players:GetPlayers() do
		local id = services.OrderService.regimentOf(player)
		local r = id and Battle.regiment(state, id)
		local root = rootOf(player)
		if r and r.following and root then
			local last = checked[player] or { x = r.x, z = r.z }
			local p = root.Position
			local maxSpeed = Movement.speed(r, Balance :: any)
			local nextPoint, violation = OfficerRules.check(last, p.X, p.Z, dt, maxSpeed, MAP_HALF, state.grid)
			if violation then
				root.CFrame = CFrame.new(last.x, p.Y, last.z)
			end
			checked[player] = nextPoint
			Battle.setFollowPoint(state, r.id, nextPoint.x, nextPoint.z)
		else
			checked[player] = nil
		end
	end
end

function OfficerService.init(s: { [string]: any })
	services = s
end

function OfficerService.start()
	RunService.Heartbeat:Connect(function(frameDt: number)
		elapsed += frameDt
		if elapsed >= OfficerRules.CHECK_SECONDS then
			tick(elapsed)
			elapsed = 0
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		checked[player] = nil
	end)
end

return OfficerService
