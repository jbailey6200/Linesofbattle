--!strict
--[[
	SocialService: which players belong together, for the sides (Sim/LobbyRules): Roblox friends, someone
	who followed or was invited by the other, or members of one Roblox party. Asked once per pair when the
	later one joins, in the background, and remembered; until an answer comes the pair counts as strangers,
	so the march out never waits for it.
]]

local Players = game:GetService("Players")

local SocialService = {}

local together: { [string]: boolean } = {} -- pairs, by user ids

local function pairKey(a: number, b: number): string
	return `{math.min(a, b)}:{math.max(a, b)}`
end

function SocialService.linked(a: Player, b: Player): boolean
	return together[pairKey(a.UserId, b.UserId)] == true
end

-- Did one come here through the other, or are they in one party? (Nothing here yields.)
local function cameTogether(a: Player, b: Player): boolean
	local ok, yes = pcall(function(): boolean
		if a.FollowUserId == b.UserId or b.FollowUserId == a.UserId then
			return true
		end
		for _, pair in { { a, b }, { b, a } } do
			local join: any = pair[1]:GetJoinData()
			local with = join.Members -- those teleported here in one group
			if join.ReferredByPlayerId == pair[2].UserId then
				return true -- he took the other's invite
			end
			if type(with) == "table" and table.find(with, pair[2].UserId) then
				return true
			end
		end
		local party = (a :: any).PartyId
		return type(party) == "string" and party ~= "" and party == (b :: any).PartyId
	end)
	return ok and yes == true
end

local function meet(player: Player)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			task.spawn(function()
				local key = pairKey(player.UserId, other.UserId)
				if cameTogether(player, other) then
					together[key] = true
					return
				end
				local ok, friends = pcall(function(): boolean
					return player:IsFriendsWithAsync(other.UserId)
				end)
				if ok and friends and player.Parent and other.Parent then
					together[key] = true
				end
			end)
		end
	end
end

function SocialService.init(_services: { [string]: any }) end

function SocialService.start()
	Players.PlayerAdded:Connect(meet)
	for _, player in Players:GetPlayers() do
		meet(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local id = tostring(player.UserId)
		for key in together do
			local ids = string.split(key, ":")
			if ids[1] == id or ids[2] == id then
				together[key] = nil
			end
		end
	end)
end

return SocialService
