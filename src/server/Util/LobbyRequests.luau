--!strict
--[[
	LobbyRequests: the shared guard for the camp's remotes (ClaimReward, ShopBuy, SetLook, SetUnit,
	PlaceStar, FetchBoard, SetSetting, LobbyTest). Per player and per action sliding windows (Util/RateLimiter, Config/Economy
	LIMITS); a request over the limit is dropped, and nobody is ever kicked for tapping a panel quickly. The
	first one dropped in a burst is answered "slow". Every other request answers with one LobbyReply
	(action, ok, reason, extra).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(ServerScriptService.Server.Util.RateLimiter)

local LobbyRequests = {}

local limiters: { [string]: RateLimiter.Limiter } = {}
for action, limit in Lobby.LIMITS :: { [string]: any } do
	limiters[action] = RateLimiter.new({
		maxRequests = limit.maxRequests,
		windowSeconds = limit.windowSeconds,
	})
end

function LobbyRequests.reply(player: Player, action: string, ok: boolean, reason: string?, extra: any?)
	if player.Parent then
		Remotes.event("LobbyReply"):FireClient(player, action, ok, reason, extra)
	end
end

-- May this player make this request now?
function LobbyRequests.allow(player: Player, action: string): boolean
	local limiter = limiters[action]
	if limiter == nil then
		return false
	end
	local allowed, _, first = RateLimiter.check(limiter, player, os.clock())
	if first then
		LobbyRequests.reply(player, action, false, "slow")
	end
	return allowed
end

Players.PlayerRemoving:Connect(function(player: Player)
	for _, limiter in limiters do
		RateLimiter.forget(limiter, player)
	end
end)

return LobbyRequests
