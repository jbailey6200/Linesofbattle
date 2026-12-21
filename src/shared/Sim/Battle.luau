--!strict
--[[
	Battle: the whole 10 Hz tick (bible 7.1, 4.2b). Takes a Balance table, so the server passes the
	real one (ServerStorage) and the tutorial and battlesim pass their own. Pure Luau and deterministic:
	the same seed and the same orders give the same battle (spec: tests/Battle.spec.luau).

	Tick order:
	  1 orders (one of each kind per regiment per tick)   2 AI (hook, every 1 s; AIPlanner later)
	  3 movement   4 contact (Melee, later)   5 volleys   6 artillery   7 melee (later)
	  8 morale and states   9 tickets (objectives later)   10 respawn (later)   11 events
]]

local Artillery = require("./Artillery")
local Collisions = require("./Collisions")
local Cover = require("./Cover")
local Disorder = require("./Disorder")
local Fire = require("./Fire")
local Formations = require("./Formations")
local Morale = require("./Morale")
local Movement = require("./Movement")
local RegimentSim = require("./RegimentSim")
local Rng = require("./Rng")
local SimTypes = require("./SimTypes")
local Smoke = require("./Smoke")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type Balance = SimTypes.Balance

local Battle = {}

export type Config = {
	seed: number,
	balance: Balance,
	regiments: { RegimentSim.Spec },
	grid: any?, -- Grid.Grid; nil = flat open ground
	weather: Smoke.Weather?,
	ai: ((state: BattleState) -> ())?,
}

export type Order =
	{ kind: "Move", x: number, z: number, facing: number? }
	| { kind: "Halt" }
	| { kind: "FireMode", holdFire: boolean }
	| { kind: "FireNow" }
	| { kind: "Target", targetId: number? }
	| { kind: "Formation", formation: SimTypes.SimFormation }
	| { kind: "HoldFacing", on: boolean }

function Battle.new(config: Config): BattleState
	local regiments: { Regiment } = {}
	for _, spec in config.regiments do
		table.insert(regiments, RegimentSim.new(spec, config.balance.morale.start))
	end
	table.sort(regiments, function(a: Regiment, b: Regiment): boolean
		return a.id < b.id
	end)
	local state: BattleState = {
		time = 0,
		tick = 0,
		seed = config.seed,
		rng = Rng.new(config.seed),
		regiments = regiments,
		tickets = { config.balance.tickets, config.balance.tickets },
		orders = {},
		events = {},
		balance = config.balance,
		grid = config.grid,
		clouds = {},
		weather = config.weather,
		losCache = {},
		ai = config.ai,
	}
	return state
end

function Battle.regiment(state: BattleState, id: number): Regiment?
	for _, r in state.regiments do
		if r.id == id then
			return r
		end
	end
	return nil
end

-- Queues an order; it is applied at the start of the next tick.
function Battle.order(state: BattleState, regimentId: number, order: Order)
	table.insert(state.orders, { regimentId = regimentId, kind = order.kind, order = order })
end

local function applyOrder(state: BattleState, r: Regiment, order: Order)
	if order.kind == "Move" then
		local x, z, facing = order.x, order.z, order.facing
		if facing ~= nil then
			-- A move ending near a hedge or wall lines up on it (7B.4).
			local sx, sz, sf = Cover.snap(state.grid, x, z, facing, state.balance)
			x, z, facing = sx, sz, sf
			r.lastFacingOrderAt = state.time
		end
		Movement.order(r, x, z, facing, state.grid, state.balance)
	elseif order.kind == "Halt" then
		Movement.halt(r)
	elseif order.kind == "FireMode" then
		r.holdFire = order.holdFire
	elseif order.kind == "FireNow" then
		-- Holding and loaded for 5 s: fire by command (7B.21). Otherwise fire at the next chance.
		if not Fire.command(state, r) then
			r.fireNow = true
			r.holdFire = false
		end
	elseif order.kind == "HoldFacing" then
		r.holdFacing = order.on
	elseif order.kind == "Target" then
		r.assignedTargetId = order.targetId
	elseif order.kind == "Formation" then
		r.formation = order.formation
		r.files = Formations.defaultFiles(order.formation, r.startingStrength)
		r.autoColumn = false
	end
end

local function applyOrders(state: BattleState)
	local seen: { [string]: boolean } = {}
	local later = {}
	for _, queued in state.orders do
		local key = `{queued.regimentId}:{queued.kind}`
		local r = Battle.regiment(state, queued.regimentId)
		if seen[key] then
			table.insert(later, queued)
		elseif r and r.moraleState ~= "Broken" and r.moraleState ~= "Spent" then
			seen[key] = true
			applyOrder(state, r, queued.order)
		end
	end
	state.orders = later
end

-- Kills victims, charges tickets and applies the morale loss. Returns the kills made.
local function applyHits(
	state: BattleState,
	attacker: Regiment,
	target: Regiment,
	victims: { number },
	loss: Morale.FireLoss,
	dirX: number,
	dirZ: number
): number
	local kills = 0
	for _, slot in victims do
		if RegimentSim.kill(target, slot) then
			kills += 1
			local event: SimTypes.Event =
				{ kind = "Death", regiment = target.id, slot = slot, cause = loss.cause or "volley" }
			table.insert(state.events, event)
		end
	end
	state.tickets[target.side] = math.max(0, state.tickets[target.side] - kills)
	loss.kills = kills
	local amount = Morale.fireLoss(target, attacker.id, loss, state.time, state.balance)
		* Disorder.morale(target, state.time, state.balance)
	Morale.apply(target, amount, state.time)
	Morale.recordFire(target, attacker.id, dirX, dirZ, state.time, state.balance)
	return kills
end

local HOOKS: Fire.Hooks = { applyHits = applyHits }

local function nearestEnemy(state: BattleState, r: Regiment): number
	local best = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and e.moraleState ~= "Spent" and RegimentSim.isAlive(e) then
			local cx, cz = RegimentSim.center(e)
			best = math.min(best, RegimentSim.distance(r.x, r.z, cx, cz))
		end
	end
	return best
end

local function updateMorale(state: BattleState, dt: number)
	local balance = state.balance
	for _, r in state.regiments do
		local changed = Morale.update(r, dt, state.time, nearestEnemy(state, r), balance)
		if changed then
			local event: SimTypes.Event = { kind = "MoraleState", regiment = r.id, state = changed }
			table.insert(state.events, event)
			if changed == "Broken" or changed == "Spent" then
				Movement.halt(r)
				for _, f in state.regiments do
					if f ~= r and f.side == r.side and f.moraleState ~= "Spent" then
						if RegimentSim.distance(f.x, f.z, r.x, r.z) <= balance.morale.neighbourRadius then
							Morale.neighbourBroke(f, balance)
						end
					end
				end
			end
			-- A spent regiment's survivors count as half kills for tickets (7.6).
			if changed == "Spent" and not r.spentCounted then
				r.spentCounted = true
				state.tickets[r.side] = math.max(0, state.tickets[r.side] - math.ceil(r.strength / 2))
			end
		end
	end
end

-- Advances the battle by one tick and returns this tick's events.
function Battle.step(state: BattleState): { SimTypes.Event }
	local dt = state.balance.tickSeconds
	state.events = {}
	state.tick += 1
	state.time = state.tick * dt

	applyOrders(state) -- 1
	Smoke.update(state.clouds, dt, state.time, state.weather, state.balance)
	local ai = state.ai
	if ai and state.tick % math.round(1 / dt) == 0 then
		ai(state) -- 2
	end
	for _, r in state.regiments do
		if r.moraleState ~= "Broken" and r.moraleState ~= "Spent" then
			local event = Movement.step(r, dt, state.balance, state.grid) -- 3
			if event then
				table.insert(state.events, event)
			end
		end
	end
	Collisions.resolve(state, dt)
	Fire.infantry(state, dt, HOOKS) -- 5
	Artillery.step(state, dt, applyHits) -- 6
	updateMorale(state, dt) -- 8
	return state.events -- 9 tickets are charged as deaths happen; 11 events
end

function Battle.isOver(state: BattleState): boolean
	return state.tickets[1] <= 0 or state.tickets[2] <= 0
end

-- A text fingerprint of the whole state, for determinism checks.
function Battle.fingerprint(state: BattleState): string
	local parts: { string } = { `t{state.tick} {state.tickets[1]}/{state.tickets[2]}` }
	for _, r in state.regiments do
		local mask = table.create(#r.alive, "0")
		for i = 1, #r.alive do
			mask[i] = if r.alive[i] then "1" else "0"
		end
		table.insert(
			parts,
			string.format(
				"%d %.4f %.4f %.4f %d %.4f %s %d %s",
				r.id,
				r.x,
				r.z,
				r.facing,
				r.strength,
				r.morale,
				r.moraleState,
				r.targetId or 0,
				table.concat(mask)
			)
		)
	end
	return table.concat(parts, "\n")
end

return Battle
