--!strict
--[[
	BattleService (bible 4.2, 4.2b, 7.1): owns the one battle on this server and runs its 10 Hz tick.
	A thin wrapper: the rules live in Shared/Sim/Battle, which gets the secret Balance table from
	ServerStorage. Each tick hands the state to ReplicationService for snapshots and events.

	M1: until MatchService exists (M3), start() opens a prototype battle on flat ground: 1 v 1 line
	infantry plus a battery off the blue line's flank. AIService generals play every regiment no
	player commands (OrderService), so a lone player fights the AI and an empty server is AI v AI.
]]

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Battle = require(ReplicatedStorage.Shared.Sim.Battle)
local Balance = require(ServerStorage.Balance)

local BattleService = {}

export type Spec = { id: number, side: number, strength: number, x: number, z: number, facing: number }

local services: { [string]: any } = {}
local state: any = nil
local battleId = 0
local accumulator = 0
local heartbeat: RBXScriptConnection? = nil

-- The current battle state (nil between battles).
function BattleService.current(): any
	return state
end

function BattleService.battleId(): number
	return battleId
end

-- Applies a validated order to a regiment of the current battle (OrderService calls this).
function BattleService.applyOrder(regimentId: number, order: any)
	if state then
		Battle.order(state, regimentId, order)
	end
end

-- Starts a battle with these regiments. Stops any running one first.
function BattleService.startBattle(regiments: { Spec }, seed: number?)
	BattleService.stopBattle()
	battleId = (battleId + 1) % 256
	local battleSeed = seed or os.time()
	local ai = services.AIService.hookFor(battleSeed, { 1, 2 }, services.OrderService.isOwned)
	state = Battle.new({ seed = battleSeed, balance = Balance :: any, regiments = regiments :: any, ai = ai })
	accumulator = 0
	services.ReplicationService.battleStarted(state, battleId)
	local dt = Balance.tickSeconds
	heartbeat = RunService.Heartbeat:Connect(function(frameDt: number)
		accumulator += frameDt
		-- At most 3 catch-up ticks per frame, so a long hitch can't spiral.
		local ticks = 0
		while accumulator >= dt and ticks < 3 do
			accumulator -= dt
			ticks += 1
			Battle.step(state)
			services.ReplicationService.publish(state, battleId)
		end
		if ticks == 3 then
			accumulator = 0
		end
	end)
end

function BattleService.stopBattle()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	state = nil
end

local function prototype()
	BattleService.startBattle({
		{ id = 1, side = 1, strength = 80, x = 0, z = -110, facing = 0 },
		{ id = 2, side = 2, strength = 80, x = 0, z = 110, facing = math.pi },
		-- A battery off the blue line's flank, to rake it (and show cannonballs and ragdolls).
		{
			id = 3,
			side = 1,
			role = "Artillery",
			strength = 20,
			guns = 5,
			x = 120,
			z = 61,
			facing = -math.pi / 2,
		},
	} :: any)
end

function BattleService.init(s: { [string]: any })
	services = s
end

function BattleService.start()
	prototype()
end

return BattleService
