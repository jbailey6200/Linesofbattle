--!strict
--[[
	BattleService (bible 4.2, 4.2b, 7.1): owns the one battle on this server and runs its 10 Hz tick.
	A thin wrapper: the rules live in Shared/Sim/Battle, which gets the secret Balance table from
	ServerStorage. Each tick hands the state to ReplicationService for snapshots and events.

	M1: MatchService starts a prototype battle every round (startPrototype): 1 v 1 line infantry plus
	a battery off the blue line's flank; during Deploy the Sim only marches (state.deploying).
	AIService generals play every regiment no player commands (OrderService), so a lone player fights the AI and an empty server is AI v AI.
]]

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Artillery = require(ReplicatedStorage.Shared.Sim.Artillery)
local Battle = require(ReplicatedStorage.Shared.Sim.Battle)
local CampaignBattle = require(ReplicatedStorage.Shared.Campaign.CampaignBattle)
local Grid = require(ReplicatedStorage.Shared.Sim.Grid)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local MatchRules = require(ReplicatedStorage.Shared.Sim.MatchRules)
local Stats = require(ReplicatedStorage.Shared.Sim.Stats)
local RegimentSim = require(ReplicatedStorage.Shared.Sim.RegimentSim)
local RegimentSizes = require(ReplicatedStorage.Shared.Config.RegimentSizes)
local Map = require(ReplicatedStorage.Shared.Maps.Current)
local StatTiers = require(ReplicatedStorage.Shared.Config.StatTiers)
local HoldMode = require(game:GetService("ServerScriptService").Server.Util.HoldMode)
local UnitTestMode = require(game:GetService("ServerScriptService").Server.Util.UnitTestMode)
local LobbyMode = require(game:GetService("ServerScriptService").Server.Util.LobbyMode)
local SimpleBots = require(ReplicatedStorage.Shared.Sim.SimpleBots)
local SpawnZone = require(ReplicatedStorage.Shared.Sim.SpawnZone)
local Balance = require(ServerStorage.Balance)

local BattleService = {}

export type Spec = { id: number, side: number, strength: number, x: number, z: number, facing: number }

local services: { [string]: any } = {}
local state: any = nil
local battleId = 0
local accumulator = 0
local heartbeat: RBXScriptConnection? = nil
local running = false -- held still at Results; runs through Deploy (marching only) and Battle
local devKill: string? = nil -- Studio checks only: the workspace attribute DevKill, for the next tick
local tickHooks: { (state: any) -> () } = {}

--[[
	A mortar's player chooses among the enemies its side has spotted, which only the server knows: their ids,
	closest first, on the player as MortarMarks, "4,7s" (s: only friends see that one). Twice a second.
]]
local function mortarMarks(s: any)
	if s.tick % 5 ~= 0 then
		return
	end
	for _, player in game:GetService("Players"):GetPlayers() do
		local id = player:GetAttribute("RegimentId")
		local r = if type(id) == "number" then Battle.regiment(s, id) else nil
		local text: string? = nil
		if r and r.gunType == "mortar" then
			local parts = {}
			for _, mark in Artillery.marks(s, r) do
				table.insert(parts, `{mark.target.id}{if mark.spotted == "friend" then "s" else ""}`)
			end
			text = table.concat(parts, ",")
		end
		player:SetAttribute("MortarMarks", text)
	end
end

-- Studio checks only: DevKill = "regiment,slot": a round shot from straight ahead takes that man (a battery's
-- drivers are 6, 7, 16 and 17 of 20).
local function shootOne(st: any, text: string)
	local id, slot = string.match(text, "^(%d+),(%d+)$")
	local r = if id then Battle.regiment(st, tonumber(id) :: number) else nil
	local man = tonumber(slot or "")
	if r == nil or man == nil or not RegimentSim.kill(r, man) then
		return
	end
	local by = r.id
	for _, e in st.regiments do
		by = if e.side ~= r.side then e.id else by
	end
	local fx, fz = math.sin(r.facing), math.cos(r.facing)
	table.insert(st.events, { kind = "Death", regiment = r.id, slot = man, cause = "ball", by = by })
	table.insert(st.events, {
		kind = "RoundShot",
		from = by,
		to = r.id,
		hits = 1,
		raking = false,
		gx = r.x + fx * 120,
		gz = r.z + fz * 120,
		sx = r.x,
		sz = r.z,
		heading = (r.facing + math.pi) % (2 * math.pi),
	})
end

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

-- Standard mode's loss limit: LIVES times the larger side's soldiers (the camp's: MatchRules.campLosses).
local LIVES = 5
local function lossLimit(regiments: { Spec }): number
	if LobbyMode.on() then
		return MatchRules.campLosses(Lobby.regimentsPerSide, Catalog.UNITS.Line.men)
	end
	local men = { 0, 0 }
	for _, r in regiments do
		men[r.side] += r.strength
	end
	return LIVES * math.max(men[1], men[2])
end

-- The camp: what a wiped-out bot comes back as. One bot a side is light infantry, the rest line,
-- whatever a player left behind; nil: as it was.
local function respawnAs(st: any, r: any): any?
	local role = SimpleBots.respawnRole(st, r, services.OrderService.isOwned)
	if role == nil then
		return nil
	end
	-- (Its own weapons too: not the ones of a player who has left it.)
	return {
		role = role,
		strength = Catalog.UNITS[role].men,
		stats = Stats.freeze(StatTiers, role, 1),
		arms = SimpleBots.arms(r.id, role),
	}
end

-- Starts a battle with these regiments. Stops any running one first.
-- override: a campaign battle (CampaignService) changes the finished config last (its own regiments,
-- ground, nodes, camps, tickets and ai).
function BattleService.startBattle(regiments: { Spec }, seed: number?, override: ((config: any) -> ())?)
	BattleService.stopBattle()
	battleId = (battleId + 1) % 256
	local battleSeed = seed or os.time()
	-- The unit testing ground has no AI at all (UnitTestMode): no planner is even made.
	-- The field camp's bots are the simple ones (SimpleBots), not the AI generals.
	local ai = if UnitTestMode.on()
		then nil
		elseif LobbyMode.on() then SimpleBots.hook(SimpleBots.new(services.OrderService.isOwned))
		else services.AIService.hookFor(battleSeed, { 1, 2 }, services.OrderService.isOwned)
	-- R8: the hill the players see is the hill the rules use (height bonus to fire and guns, sight).
	-- 10-stud cells over the whole field; heights from the same map the terrain is built from.
	local cells = math.floor(Map.HALF * 2 / 10)
	local grid = Grid.new(cells, cells, 10, -Map.HALF, -Map.HALF)
	-- Clients show the Morale bar only when morale is on (Balance.morale.enabled).
	workspace:SetAttribute("MoraleEnabled", (Balance :: any).morale.enabled == true)
	-- Charge reach and lock distances for the HUD and the lines on the grass (item 19).
	local charge = (Balance :: any).charge
	workspace:SetAttribute("ChargeReachFoot", charge.infantryRange)
	workspace:SetAttribute("ChargeRest", charge.cooldown)
	workspace:SetAttribute("ChargeLockFoot", charge.infantryLock)
	workspace:SetAttribute("ChargeReachHorse", charge.cavalryRange)
	workspace:SetAttribute("ChargeLockHorse", charge.cavalryLock)
	-- Range by man: men fire at enemy men within this of them (the HUD's "in range" checks).
	workspace:SetAttribute("FireRange", (Balance :: any).weapons.musket.effectiveRange)
	workspace:SetAttribute("GunTurnOnly", (Balance :: any).artillery.turnOnly) -- (InputController: "must limber first")
	Grid.setHeights(grid, Map.height)
	local config: any = {
		seed = battleSeed,
		balance = Balance :: any,
		regiments = regiments :: any,
		ai = ai,
		isHuman = services.OrderService.isOwned, -- the Odds count a person's regiment stronger
		grid = grid,
		obstacles = Map.obstacles(), -- men walk round the trees (item 11)
		statTiers = StatTiers, -- stat x tier (Jeremy Dec 22)
		tickets = lossLimit(regiments),
		camps = Map.CAMPS :: any, -- Standard mode: the wiped out come back (Respawn)
		respawnAs = if LobbyMode.on() then respawnAs else nil,
	}
	HoldMode.battle(config) -- Take and Hold: its nodes and the village's grid
	UnitTestMode.battle(config) -- the unit testing ground: every AI decision off, no camps
	CampaignBattle.finish(config, override)
	state = Battle.new(config)
	workspace:SetAttribute("SpawnZone", SpawnZone.say(state)) -- (the clients draw the circles: Render/CampRings)
	accumulator = 0
	services.ReplicationService.battleStarted(state, battleId)
	local dt = Balance.tickSeconds
	heartbeat = RunService.Heartbeat:Connect(function(frameDt: number)
		accumulator += frameDt
		-- At most 3 catch-up ticks per frame, so a long hitch can't spiral.
		local ticks = 0
		if not running then
			accumulator = 0
			return
		end
		while accumulator >= dt and ticks < 3 do
			accumulator -= dt
			ticks += 1
			for _, e in Battle.step(state) :: { any } do
				if e.kind == "FreshMen" then
					services.ReplicationService.whole() -- (who is alive goes out now, not with the next keyframe)
				elseif e.kind == "Respawn" then
					-- A bot may come back as another unit type: every client rebuilds its men (else a no-op).
					local r = Battle.regiment(state, e.regiment)
					if r then
						services.ReplicationService.setRole(r.id, r.role, #r.alive, r.arms, r.armTiers)
						services.ReplicationService.whole()
					end
				end
			end
			local shoot = devKill
			if shoot then
				devKill = nil
				shootOne(state, shoot)
			end
			services.ReplicationService.publish(state, battleId)
			mortarMarks(state)
			for _, hook in tickHooks do
				hook(state)
			end
		end
		if ticks == 3 then
			accumulator = 0
		end
	end)
end

-- Runs or holds the battle's tick (MatchService holds it at Results).
function BattleService.setRunning(on: boolean)
	running = on
end

function BattleService.isRunning(): boolean
	return running
end

-- Called after every tick with the state (MatchService watches for the end).
function BattleService.onTick(hook: (state: any) -> ())
	table.insert(tickHooks, hook)
end

function BattleService.stopBattle()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	state = nil
	running = false
end

-- The M1 prototype battle (MatchService starts one for every round), at the battle's regiment size.
function BattleService.startPrototype(seed: number?, size: number?, tiers: { number }?)
	local strength = if RegimentSizes.valid(size) then size :: number else RegimentSizes.DEFAULT
	local t = tiers or { 1, 1 }
	local specs: { any } = {
		-- One regiment a side on the hill scene (Jeremy Dec 21). The battery is out until it has
		-- cannons to draw; the artillery code stays.
		{ id = 1, side = 1, strength = strength, x = 0, z = -110, facing = 0, tier = t[1] },
		{ id = 2, side = 2, strength = strength, x = 0, z = 110, facing = math.pi, tier = t[2] },
	}
	-- Cavalry work (Dec 22): in Studio, workspace attribute DevCavalry = n adds n horse a side on
	-- the flank, until cavalry is in the game proper.
	local horse = workspace:GetAttribute("DevCavalry")
	if game:GetService("RunService"):IsStudio() and type(horse) == "number" and horse > 0 then
		table.insert(specs, { id = 3, side = 1, role = "Cavalry", strength = horse, x = -90, z = -120, facing = 0 })
		table.insert(specs, { id = 4, side = 2, role = "Cavalry", strength = horse, x = 90, z = 120, facing = math.pi })
	end
	-- Studio, DevLight = true: both foot regiments are light infantry (their stakes, Dec 22).
	if game:GetService("RunService"):IsStudio() and workspace:GetAttribute("DevLight") == true then
		specs[1].role, specs[2].role = "Light", "Light"
	end
	-- Studio scenes for the cavalry checks (Dec 22): workspace DevScene = "stakes" (30
	-- horse facing light infantry behind its stakes), "hack" (8 horse at the end
	-- of a 10-man line), "flank" (30 horse beside a 40-man line), "square" (30 horse facing a square).
	-- Regiment 3 is the horse (DevCommand = 3 hands it to the player); 1 stands well back.
	local scene = workspace:GetAttribute("DevScene")
	if game:GetService("RunService"):IsStudio() and type(scene) == "string" then
		local horseCount = if scene == "hack" then 8 else 30
		local footCount = if scene == "hack" then 10 else 40
		specs = {
			{ id = 1, side = 1, strength = 25, x = 0, z = -220, facing = 0 },
			{
				id = 2,
				side = 2,
				strength = footCount,
				x = 0,
				z = 60,
				facing = math.pi,
				formation = if scene == "square" then "Square" else nil,
				role = if scene == "stakes" then "Light" else nil,
			},
		}
		if scene == "square" or scene == "stakes" then
			table.insert(
				specs,
				{ id = 3, side = 1, role = "Cavalry", strength = horseCount, x = 0, z = -40, facing = 0 }
			)
		else
			table.insert(
				specs,
				{ id = 3, side = 1, role = "Cavalry", strength = horseCount, x = -95, z = 62, facing = math.pi / 2 }
			)
		end
	end
	BattleService.startBattle(HoldMode.roster(strength, t) or specs :: any, seed)
	if scene == "stakes" and state then
		Battle.order(state, 2, { kind = "Stakes", on = true })
	end
	if scene == "hack" and state then
		for _, r in state.regiments do
			if r.id == 2 then
				r.holdFire = true -- no smoke over the hacks
			end
		end
	end
end

function BattleService.init(s: { [string]: any })
	services = s
end

-- Studio checks only: setting workspace DevDump writes the live regiments (brawl, fighters' targets,
-- charge, orders) to workspace DevDumpOut as text.
local function dump(): string
	local st = state
	if st == nil then
		return "no battle"
	end
	local lines = {}
	for _, r in st.regiments do
		local c = r.charge
		table.insert(
			lines,
			string.format(
				"r%d side %d %s n%d at %.0f,%.0f brawl %s charge %s move %s withdrawing %s formation %s",
				r.id,
				r.side,
				tostring(r.role),
				r.strength,
				r.x,
				r.z,
				tostring(r.brawl),
				if c then string.format("%s->%s", tostring(c.phase), tostring(c.targetId)) else "nil",
				if r.move then string.format("%.0f,%.0f", r.move.x, r.move.z) else "nil",
				tostring(r.withdrawing),
				tostring(r.formation)
			)
		)
		for slot, f in r.fighters or {} do
			table.insert(
				lines,
				string.format(
					"  slot %d target %s through %s colours %s pos %.0f,%.0f",
					slot,
					tostring(f.target),
					tostring(f.through),
					tostring(f.colours),
					f.pos.x,
					f.pos.z
				)
			)
		end
	end
	return table.concat(lines, "\n")
end

function BattleService.start()
	if game:GetService("RunService"):IsStudio() then
		workspace:GetAttributeChangedSignal("DevDump"):Connect(function()
			workspace:SetAttribute("DevDumpOut", dump())
		end)
		workspace:GetAttributeChangedSignal("DevKill"):Connect(function()
			devKill = tostring(workspace:GetAttribute("DevKill"))
		end)
	end
end

return BattleService
