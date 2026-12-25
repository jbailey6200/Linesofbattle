--!strict
--[[
	UnitTestMode: the server's side of the unit testing ground (Jeremy Dec 23). On when the place's
	workspace attribute GameMode is "UnitTest" (Maps/Current goes by the same one and gives
	TestGround); otherwise every function here says false or does nothing and the other modes run
	as they always have.
	- No AI, no rounds: MatchService puts the match straight into Battle with no clock and never
	  ends it; BattleService builds every battle through `battle` (UnitTest.battle: no AI hook, no
	  nodes, no camps). A regiment without orders stands, keeps the facing it was put with (Hold
	  facing on) and fires at what comes into range and arc.
	- The panel's requests come on the UnitTest remote, (action, ...), checked here:
	    "start", mine, mineCount, enemy, enemyCount, riders, guns: kinds Line / Light / Cavalry, counts 1 or 2,
	      riders Sabre / Lance / Pistols (what every horseman carries), guns a name of Config/GunNames;
	      removes every regiment and puts the new ones down 250 studs apart. Once in 2 s a player.
	    "order", name: one of UnitTest.ORDERS for every enemy regiment no player commands.
	    "control", on: the "Command the enemy" toggle (Player attribute UnitTestEnemyControl).
	    "command", id: take command of that regiment (his own side's always; the enemy's with the
	      toggle on). The usual order UI then gives it orders.
	  The buttons other than start: 8 in 2 s a player. Anything malformed is dropped.
	- Workspace attributes for the panel: UnitTestSetup "Line,1,Cavalry,2,Sabre,british" and UnitTestRoster
	  "1,3;2,4" (side 1's ids; side 2's).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Battle = require(ReplicatedStorage.Shared.Sim.Battle)
local Charge = require(ReplicatedStorage.Shared.Sim.Charge)
local Map = require(ReplicatedStorage.Shared.Maps.Current)
local RegimentSizes = require(ReplicatedStorage.Shared.Config.RegimentSizes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(ServerScriptService.Server.Util.RateLimiter)
local UnitTest = require(ReplicatedStorage.Shared.Net.UnitTestRules)

local UnitTestMode = {}

local CHARGE_EVERY = 5 -- ticks between looks at whether a "Charge me" regiment is in reach

local on = Workspace:GetAttribute("GameMode") == "UnitTest"
local services: { [string]: any } = {}
local startLimiter = RateLimiter.new(UnitTest.START_LIMIT :: any)
local buttonLimiter = RateLimiter.new(UnitTest.BUTTON_LIMIT :: any)
local enemyControl: { [Player]: boolean } = {}
local charging: { [number]: boolean } = {} -- regiments told "Charge me" that haven't gone in yet
local commanded: { [number]: boolean } = {} -- whether a player commanded each regiment at the last look

function UnitTestMode.on(): boolean
	return on
end

-- Changes a battle's config (Sim/Battle) to this mode's: the AI-off switch and the map's grid.
function UnitTestMode.battle(config: any)
	if on then
		UnitTest.battle(config)
		config.grid = Map.grid()
	end
end

local function regiment(state: any, id: number): any
	return if state then Battle.regiment(state, id) else nil
end

-- The enemy regiments (side 2) no player commands: the ones the panel's buttons order about.
local function enemyIds(state: any): { number }
	local out = {}
	for _, r in state.regiments do
		if r.side ~= 1 and not services.OrderService.isOwned(r.id) then
			table.insert(out, r.id)
		end
	end
	return out
end

local function spawn(setup: UnitTest.Setup)
	table.clear(charging)
	table.clear(commanded)
	-- Everyone back to his own regiment first (the one he had may not be in the new roster).
	for _, player in Players:GetPlayers() do
		services.OrderService.command(player, nil)
	end
	local specs = UnitTest.roster(setup, RegimentSizes.DEFAULT)
	services.BattleService.startBattle(specs, os.time())
	local state = services.BattleService.current()
	state.deploying = false
	services.BattleService.setRunning(true)
	local mine, enemy = UnitTest.ids(specs)
	Workspace:SetAttribute(
		"UnitTestSetup",
		string.format(
			"%s,%d,%s,%d,%s,%s",
			setup.mine,
			setup.mineCount,
			setup.enemy,
			setup.enemyCount,
			setup.riders or "Sabre",
			setup.guns or "british"
		)
	)
	Workspace:SetAttribute("UnitTestRoster", table.concat(mine, ",") .. ";" .. table.concat(enemy, ","))
end

local function command(player: Player, id: any)
	local state = services.BattleService.current()
	if type(id) ~= "number" or state == nil then
		return
	end
	local r = regiment(state, id)
	if r == nil or (r.side ~= 1 and not enemyControl[player]) then
		return
	end
	local current = services.OrderService.regimentOf(player)
	if current == id then
		return
	end
	if services.OrderService.isOwned(id) then
		return -- another player has it
	end
	services.OrderService.command(player, id)
	charging[id] = nil
end

local function onRequest(player: Player, action: any, a: any, b: any, c: any, d: any, e: any, f: any)
	if type(action) ~= "string" then
		return
	end
	local now = os.clock()
	if action == "start" then
		if not (RateLimiter.check(startLimiter, player, now)) then
			return
		end
		local setup = UnitTest.setup(a, b, c, d, e, f)
		if setup then
			spawn(setup)
		end
		return
	end
	if not (RateLimiter.check(buttonLimiter, player, now)) then
		return
	end
	local state = services.BattleService.current()
	if state == nil then
		return
	end
	if action == "order" then
		local name = UnitTest.orderName(a)
		if name == nil then
			return
		end
		local ids = enemyIds(state)
		for _, id in ids do
			charging[id] = nil
		end
		local issued, chargers = UnitTest.enemyOrders(state, name, ids)
		for _, o in issued do
			Battle.order(state, o.id, o.order)
		end
		for _, id in chargers do
			charging[id] = true
		end
	elseif action == "control" then
		if type(a) ~= "boolean" then
			return
		end
		enemyControl[player] = a
		player:SetAttribute("UnitTestEnemyControl", a)
		local id = services.OrderService.regimentOf(player)
		local r = if id then regiment(state, id) else nil
		if not a and r and r.side ~= 1 then
			services.OrderService.command(player, nil) -- back to his own
		end
	elseif action == "command" then
		command(player, a)
	end
end

--[[
	Every CHARGE_EVERY ticks:
	- A regiment nobody commands keeps the facing it was put with (Hold facing on: the Sim would
	  otherwise turn it toward the nearest enemy); one a player takes over turns as usual, and gets
	  Hold facing back when he lets it go.
	- "Charge me": they walk in (UnitTest.enemyOrders) and charge as soon as the Sim would let them.
]]
local function step(state: any)
	if state.tick % CHARGE_EVERY ~= 0 then
		return
	end
	for _, r in state.regiments do
		local owned = services.OrderService.isOwned(r.id)
		if commanded[r.id] ~= owned then
			commanded[r.id] = owned
			Battle.order(state, r.id, { kind = "HoldFacing", on = not owned })
		end
	end
	for id in charging do
		local r = regiment(state, id)
		if r == nil or r.strength <= 0 or r.charge ~= nil or services.OrderService.isOwned(id) then
			charging[id] = nil
		else
			local foe = UnitTest.nearestFoe(state, r)
			if foe and Charge.check(state, r, foe) then
				Battle.order(state, id, { kind = "Charge", targetId = foe.id })
			end
		end
	end
end

-- MatchService calls this instead of starting its rounds.
function UnitTestMode.start(s: { [string]: any })
	if not on then
		return
	end
	services = s
	Remotes.event("UnitTest").OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player: Player)
		enemyControl[player] = nil
		RateLimiter.forget(startLimiter, player)
		RateLimiter.forget(buttonLimiter, player)
	end)
	services.BattleService.onTick(step)
	spawn(UnitTest.DEFAULT)
end

return UnitTestMode
