--!strict
--[[
	LobbyService (docs/lobby-design.md): the field camp's server side. Only with LobbyMode on.
	- Builds the camp (Maps/Camp) in Workspace.Camp once, lights its fire, walls its edge.
	- In camp a player is his own Roblox avatar (LoadCharacter), put at the fire; dead or fallen, he
	  comes back there after 3 s. The moment he has a regiment (march out, Play) his camp body goes
	  and OfficerService builds his officer on the field; back in camp (battle over, Leave) the
	  officer goes and the camp body comes back.
	- The Lobby remote, (action, arg), rate limited (Config/Lobby.requests), every case checked here and
	  answered with a LobbyReply (docs/remotes.md):
	    "play": in camp during a battle, Play offered (not the last 2 minutes), room on a side
	      (LobbyRules.canPlay): a fresh regiment at the side's camp in place of a wiped-out bot or the
	      weakest. The side: the one he fought on in this battle, else his friends', else the smaller.
	    "leave": on the field during a battle: back to camp, a bot takes his regiment where it stands.
	      "play" in the same battle then waits out the respawn time (Player attribute PlayAgainAt).
	    "vote", choice id: MatchService counts it while the vote is open.
	    "march", true (or nothing) or false: he wants to march now (MatchService counts them).
	    "busy", boolean or "campaign": a camp panel (shop, designer; the campaign's card) is open; at the march out he stays in camp, warned
	      15 s before (MarchSoon) and told after.
	  A refused request also sets the Player attribute LobbyRefused (why), for checks.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Battle = require(ReplicatedStorage.Shared.Sim.Battle)
local Camp = require(ReplicatedStorage.Shared.Maps.Camp)
local LobbyRules = require(ReplicatedStorage.Shared.Sim.LobbyRules)
local Ranks = require(ReplicatedStorage.Shared.Lobby.Ranks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Stats = require(ReplicatedStorage.Shared.Sim.Stats)
local Respawn = require(ReplicatedStorage.Shared.Sim.Respawn)
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)
local LobbyMode = require(ServerScriptService.Server.Util.LobbyMode)
local MapBuilder = require(ServerScriptService.Server.Util.MapBuilder)
local RateLimiter = require(ServerScriptService.Server.Util.RateLimiter)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local StatTiers = require(ReplicatedStorage.Shared.Config.StatTiers)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)

local LobbyService = {}

local RESPAWN_SECONDS = 3
local RETRY_SECONDS = 10 -- after a failed avatar load

local services: { [string]: any } = {}
local limiter = RateLimiter.new(Lobby.requests :: any)
local bodies: { [Player]: Model } = {}
local loading: { [Player]: boolean } = {}
local waitUntil: { [Player]: number } = {}
-- Who left the battle now on, and when, by user id: leaving the server and coming back is no way round it.
local left: { [number]: { at: number, round: number } } = {}
local spawns = Camp.spawns()
local nextSpawn = 0

local function buildCamp()
	local folder = Instance.new("Folder")
	folder.Name = "Camp"
	for name, specs in Camp.groups() do
		local model = Instance.new("Model")
		model.Name = name
		for _, spec in specs do
			MapBuilder.part(spec).Parent = model
		end
		model.Parent = folder
	end
	-- Firelight: a warm light and Roblox's own flames on the embers.
	local embers = folder:FindFirstChild("Embers", true)
	if embers and embers:IsA("BasePart") then
		embers.CastShadow = false
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Range = 30
		light.Brightness = 3
		light.Shadows = true
		light.Parent = embers
		local flames = Instance.new("Fire")
		flames.Heat = 10
		flames.Size = 7
		flames.Color = Color3.fromRGB(255, 140, 50)
		flames.SecondaryColor = Color3.fromRGB(255, 220, 120)
		flames.Parent = embers
	end
	-- Invisible walls at the grass's edge: nobody walks off into the void.
	local half = Camp.HALF - 6
	for _, side in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local wall = Instance.new("Part")
		wall.Name = "CampEdge"
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CanTouch = false
		wall.CastShadow = false
		wall.Size = if side[1] ~= 0 then Vector3.new(2, 120, half * 2) else Vector3.new(half * 2, 120, 2)
		wall.CFrame = CFrame.new(Camp.X + side[1] * half, 50, Camp.Z + side[2] * half)
		wall.Parent = folder
	end
	folder.Parent = Workspace
end

local function spawnCFrame(): CFrame
	nextSpawn = nextSpawn % #spawns + 1
	local s = spawns[nextSpawn]
	local pos = Vector3.new(s.x, 4, s.z)
	return CFrame.lookAt(pos, pos + Vector3.new(math.sin(s.facing), 0, math.cos(s.facing)))
end

-- His rank before his name, over his head in camp ("Lt. Jeremy").
local function wearRank(player: Player)
	local body = bodies[player]
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = `{Ranks.get(player:GetAttribute("OfficerRank")).short} {player.DisplayName}`
	end
end

-- His own avatar at the fire (yields while it loads).
local function spawnBody(player: Player)
	loading[player] = true
	task.spawn(function()
		local ok, err = pcall(function()
			player:LoadCharacter()
		end)
		loading[player] = nil
		if not ok then
			warn(`[LobbyService] could not load {player.Name}'s avatar: {err}`)
			waitUntil[player] = os.clock() + RETRY_SECONDS
			return
		end
		local body = player.Character
		if body == nil or player.Parent == nil then
			return
		end
		if services.OrderService.regimentOf(player) ~= nil then
			body:Destroy() -- he marched out while it loaded
			return
		end
		body:PivotTo(spawnCFrame())
		bodies[player] = body
		wearRank(player)
		services.TelemetryService.step(player, "Camp ready")
		local humanoid = body:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Died:Connect(function()
				waitUntil[player] = os.clock() + RESPAWN_SECONDS
			end)
		end
	end)
end

-- Four times a second: everyone without a regiment has a body at the camp; nobody with one does.
local function keepBodies()
	local t = os.clock()
	for _, player in Players:GetPlayers() do
		local body = bodies[player]
		if services.OrderService.regimentOf(player) ~= nil then
			if body then
				bodies[player] = nil
				body:Destroy()
			end
		elseif not loading[player] and t >= (waitUntil[player] or 0) then
			local humanoid = body and body:FindFirstChildOfClass("Humanoid")
			local gone = body == nil
				or body.Parent == nil
				or humanoid == nil
				or humanoid.Health <= 0
				or (body:GetPivot().Position.Y < -40)
			if gone then
				if body and humanoid and humanoid.Health <= 0 and waitUntil[player] == nil then
					waitUntil[player] = t + RESPAWN_SECONDS -- a dead body lies a moment
				else
					waitUntil[player] = nil
					spawnBody(player)
				end
			end
		end
	end
end

local function refuse(player: Player, action: string, why: string)
	player:SetAttribute("LobbyRefused", why)
	LobbyRequests.reply(player, action, false, why)
end

local function done(player: Player, action: string)
	player:SetAttribute("LobbyRefused", nil)
	LobbyRequests.reply(player, action, true)
end

-- How many of his friends fight on each side now.
local function friendsBySide(player: Player, regiments: { any }): { number }
	local out = { 0, 0 }
	for _, r in regiments do
		local owner = services.OrderService.ownerOf(r.id)
		if owner and owner ~= player and services.SocialService.linked(player, owner) then
			out[r.side] += 1
		end
	end
	return out
end

local function play(player: Player)
	local loop = services.MatchService.lobby()
	local state = services.BattleService.current()
	if loop == nil or state == nil then
		refuse(player, "play", "notBattle")
		return
	end
	local gone = left[player.UserId]
	local again = LobbyRules.playAgainAt(gone and gone.at, gone and gone.round, loop.round, Respawn.SECONDS)
	if again and Workspace:GetServerTimeNow() < again then
		player:SetAttribute("PlayAgainAt", again) -- (lost if he left the server meanwhile)
		refuse(player, "play", "wait")
		return
	end
	local rules = services.MatchService.lobbyRules()
	local isOwned = services.OrderService.isOwned
	local inBattle = services.OrderService.regimentOf(player) ~= nil
	local side, why = LobbyRules.canPlay(
		loop,
		Workspace:GetServerTimeNow(),
		state.regiments,
		isOwned,
		inBattle,
		rules,
		services.MatchService.sideOf(player),
		friendsBySide(player, state.regiments)
	)
	if side == nil then
		refuse(player, "play", why or "full")
		return
	end
	local id = LobbyRules.botFor(state.regiments, side, isOwned)
	local r = if id then Battle.regiment(state, id) else nil
	if id == nil or r == nil then
		refuse(player, "play", "full")
		return
	end
	-- A fresh regiment at his side's camp (joining never inherits a beaten one), of his own unit type.
	local shop: any = services.ShopService
	local role = if shop then shop.unitOf(player) else r.role
	local progress: any = services.ProgressionService
	local stars = if progress then progress.starsOf(player, role) else nil
	local stats = Stats.freeze(StatTiers, role, 1, stars)
	local arms, armTiers = nil :: any, nil :: any
	if shop then
		arms, armTiers = shop.armsFor(player, role)
	end
	Respawn.fresh(
		state,
		r,
		{ role = role, strength = Catalog.UNITS[role].men, stats = stats, arms = arms, armTiers = armTiers }
	)
	services.ReplicationService.setRole(r.id, r.role, #r.alive, r.arms, r.armTiers)
	services.ReplicationService.whole()
	services.OrderService.command(player, id)
	services.MatchService.joined(player, side, role)
	done(player, "play")
end

local function leave(player: Player)
	if services.MatchService.getState() ~= "Battle" or services.OrderService.regimentOf(player) == nil then
		refuse(player, "leave", "notInBattle")
		return
	end
	services.OrderService.command(player, nil) -- the bot takes it where it stands
	local loop = services.MatchService.lobby()
	if loop then
		local at = Workspace:GetServerTimeNow()
		left[player.UserId] = { at = at, round = loop.round }
		player:SetAttribute("PlayAgainAt", at + Respawn.SECONDS) -- the camp's strip counts it down
	end
	done(player, "leave")
end

local function onRequest(player: Player, action: any, arg: any)
	local allowed, _, first = RateLimiter.check(limiter, player, os.clock())
	if not allowed then
		if first then
			LobbyRequests.reply(
				player,
				if type(action) == "string" then string.sub(action, 1, 20) else "",
				false,
				"slow"
			)
		end
		return
	end
	if action == "play" then
		play(player)
	elseif action == "leave" then
		leave(player)
	elseif action == "vote" then
		if services.MatchService.vote(player, arg) then
			done(player, "vote")
		else
			refuse(player, "vote", "vote")
		end
	elseif action == "march" then
		if services.MatchService.march(player, arg ~= false) then
			done(player, "march")
		else
			refuse(player, "march", "notCamp")
		end
	elseif action == "busy" then
		if type(arg) == "boolean" or arg == "campaign" then -- (the campaign card: reading, not shopping)
			services.MatchService.setBusy(player, arg ~= false)
			if arg == true then
				services.TelemetryService.shop(player, "Opened a panel")
			end
		end
	end
end

function LobbyService.init(s: { [string]: any })
	services = s
end

function LobbyService.start()
	if not LobbyMode.on() then
		return
	end
	Workspace:SetAttribute("LobbyOn", true)
	Workspace:SetAttribute("CampX", Camp.X)
	Workspace:SetAttribute("CampZ", Camp.Z)
	buildCamp()
	Remotes.event("Lobby").OnServerEvent:Connect(onRequest)
	local function follow(player: Player)
		player:GetAttributeChangedSignal("OfficerRank"):Connect(function() -- (his save may load after his body)
			wearRank(player)
		end)
	end
	Players.PlayerAdded:Connect(follow)
	for _, player in Players:GetPlayers() do
		follow(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		RateLimiter.forget(limiter, player)
		bodies[player] = nil
		loading[player] = nil
		waitUntil[player] = nil
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= 0.25 then
			elapsed = 0
			keepBodies()
		end
	end)
end

return LobbyService
