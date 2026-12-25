--!strict
--[[
	OrderService (bible 6.1 Order, SE-5): the Order remote. Each 7-byte buffer is checked in the
	skill's order: schema and types (OrderCodec.decode), rate (10 per 2.5 s, kick after 5
	violations in 5 minutes), ownership (the player's own regiment), then state, ranges, enums and
	targets (OrderRules), and only then handed to BattleService.
	M1 ownership: until MatchService assigns slots (M3), the first player commands regiment 1 and
	the second regiment 2. Each player's regiment is a server-set "RegimentId" attribute on the
	Player, and the owners list goes into BattleStart (ReplicationService.setOwners).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Map = require(ReplicatedStorage.Shared.Maps.Current)
local OrderCodec = require(ReplicatedStorage.Shared.Net.OrderCodec)
local Charge = require(ReplicatedStorage.Shared.Sim.Charge)
local OrderRules = require(ReplicatedStorage.Shared.Net.OrderRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local HoldMode = require(ServerScriptService.Server.Util.HoldMode)
local LobbyMode = require(ServerScriptService.Server.Util.LobbyMode)
local RateLimiter = require(ServerScriptService.Server.Util.RateLimiter)

local OrderService = {}

-- Regiments a player can command in the prototype battle, in the order they are handed out.
local PLAYER_REGIMENTS = HoldMode.playerRegiments() or { 1, 2 }
local MAP_HALF = 1600
local EDGE_ROOM = 40 -- studs: a regiment ordered off the ground stops this far inside it
local DEPLOY_LINE = Map.DEPLOY_LINE or 40 -- Deploy zones: each side's own half, 40 studs back from the middle
local KICK_MESSAGE = "Too many orders were sent. Please rejoin."

local services: { [string]: any } = {}
local limiter = RateLimiter.new(RateLimiter.ORDER)
local owners: { [Player]: number } = {}

-- The field camp's regiments: 5 a side, ids 1 to 10.
local CAMP_REGIMENTS: { number } = {}
for id = 1, Lobby.regimentsPerSide * 2 do
	table.insert(CAMP_REGIMENTS, id)
end
local ownerIds: { [number]: boolean } = {} -- the regiments with an Owner<id> attribute now

local function publishOwners()
	local list = {}
	-- (Without the camp, as before: only the regiments players are handed in turn.)
	for _, id in if LobbyMode.on() then CAMP_REGIMENTS else PLAYER_REGIMENTS do
		for player, owned in owners do
			if owned == id then
				table.insert(list, { regiment = id, userId = player.UserId })
			end
		end
	end
	services.ReplicationService.setOwners(list)
	-- The field camp hands regiments over mid-battle: each owner as a Workspace attribute
	-- Owner<id> = userId, so name plates change (LabelController).
	if LobbyMode.on() then
		local now: { [number]: boolean } = {}
		for _, o in list do
			now[o.regiment] = true
			if workspace:GetAttribute(`Owner{o.regiment}`) ~= o.userId then
				workspace:SetAttribute(`Owner{o.regiment}`, o.userId)
			end
		end
		for id in ownerIds do
			if not now[id] then
				workspace:SetAttribute(`Owner{id}`, nil)
			end
		end
		ownerIds = now
	end
end

local function assign(player: Player)
	if LobbyMode.on() then
		-- The field camp: a player has a regiment only once he marches out or presses Play.
		owners[player] = nil
		player:SetAttribute("RegimentId", nil)
		publishOwners()
		return
	end
	for _, id in PLAYER_REGIMENTS do
		local taken = false
		for _, owned in owners do
			if owned == id then
				taken = true
			end
		end
		if not taken then
			owners[player] = id
			player:SetAttribute("RegimentId", id)
			publishOwners()
			return
		end
	end
	player:SetAttribute("RegimentId", nil)
end

-- The regiment a player commands, if any.
function OrderService.regimentOf(player: Player): number?
	return owners[player]
end

-- Hands a player this regiment (the AI, where there is one, then leaves it alone); nil gives him
-- back his usual one. Studio's DevCommand and the unit testing ground (UnitTestMode) use it.
function OrderService.command(player: Player, id: number?)
	if id then
		owners[player] = id
		player:SetAttribute("RegimentId", id)
		publishOwners()
	else
		owners[player] = nil
		assign(player)
	end
end

-- Counts as Player attributes, for checks and the perf overlay (nothing secret).
local function count(player: Player, name: string)
	player:SetAttribute(name, ((player:GetAttribute(name) :: number?) or 0) + 1)
end

-- Why his charge won't go, for the hint (it used to do nothing, without a word): the Player attribute
-- ChargeRefused = "reason,seconds left,count" (the count makes the same answer twice a change).
local refusals = 0
local function tellRefusal(player: Player, regimentId: number, targetId: number)
	local state = services.BattleService.current()
	local mine: any, target: any = nil, nil
	for _, r in if state then state.regiments else {} do
		if r.id == regimentId then
			mine = r
		elseif r.id == targetId then
			target = r
		end
	end
	if mine and target then
		local ok, why = Charge.check(state, mine, target)
		if not ok then
			local left = state.balance.charge.cooldown - (state.time - (mine.chargeStartedAt or -math.huge))
			refusals += 1
			player:SetAttribute("ChargeRefused", `{why},{math.ceil(math.max(left, 0))},{refusals}`)
		end
	end
end

local function onOrder(player: Player, payload: any)
	-- The rate limit comes first, so badly formed payloads count against it too.
	local allowed, kick = RateLimiter.check(limiter, player, os.clock())
	if kick then
		task.defer(function()
			player:Kick(KICK_MESSAGE)
		end)
		return
	end
	if not allowed then
		count(player, "OrdersDropped")
		return
	end
	local wire = OrderCodec.decode(payload)
	if wire == nil then
		count(player, "OrdersRejected")
		return
	end
	local regimentId = owners[player]
	if regimentId == nil then
		return
	end
	local order, reason = OrderRules.toSim(wire, {
		state = services.BattleService.current(),
		regimentId = regimentId,
		originX = services.ReplicationService.originX(),
		originZ = services.ReplicationService.originZ(),
		halfSize = MAP_HALF,
		edge = Map.HALF - EDGE_ROOM,
		deployLine = if services.MatchService.getState() == "Deploy" then DEPLOY_LINE else nil,
	})
	if services.MatchService.getState() == "Results" then
		order, reason = nil, "noBattle" -- the battle is over
	end
	if order then
		if order.kind == "Charge" and order.targetId then
			tellRefusal(player, regimentId, order.targetId)
		end
		services.BattleService.applyOrder(regimentId, order)
		count(player, "OrdersAccepted")
	else
		count(player, "OrdersRejected")
		player:SetAttribute("LastOrderRejected", reason)
	end
end

-- The player commanding this regiment, if any.
function OrderService.ownerOf(regimentId: number): Player?
	for player, owned in owners do
		if owned == regimentId then
			return player
		end
	end
	return nil
end

-- Does a player command this regiment? (AIService leaves those alone.)
function OrderService.isOwned(regimentId: number): boolean
	-- Studio checks only: workspace DevPassive = a regiment id keeps the AI's hands off it (it stands).
	if game:GetService("RunService"):IsStudio() and workspace:GetAttribute("DevPassive") == regimentId then
		return true
	end
	for _, owned in owners do
		if owned == regimentId then
			return true
		end
	end
	return false
end

function OrderService.init(s: { [string]: any })
	services = s
end

function OrderService.start()
	Remotes.event("Order").OnServerEvent:Connect(onOrder)
	Players.PlayerAdded:Connect(assign)
	Players.PlayerRemoving:Connect(function(player: Player)
		owners[player] = nil
		RateLimiter.forget(limiter, player)
		publishOwners()
	end)
	for _, player in Players:GetPlayers() do
		if owners[player] == nil then
			assign(player)
		end
	end
	-- Studio checks only (cavalry work): workspace DevCommand = a regiment id hands the first player
	-- that regiment (the AI then leaves it alone); nil gives the usual one back.
	if game:GetService("RunService"):IsStudio() then
		workspace:GetAttributeChangedSignal("DevCommand"):Connect(function()
			local player = Players:GetPlayers()[1]
			local id = workspace:GetAttribute("DevCommand")
			if player == nil then
				return
			end
			OrderService.command(player, if type(id) == "number" then id else nil)
		end)
	end
end

return OrderService
