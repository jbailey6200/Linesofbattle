--!strict
--[[
	Battle: the whole 10 Hz tick (bible 7.1, 4.2b). Takes a Balance table, so the server passes the
	real one (ServerStorage) and the tutorial and battlesim pass their own. Pure Luau and deterministic:
	the same seed and the same orders give the same battle (spec: tests/Battle.spec.luau).

	Tick order:
	  1 orders (one of each kind per regiment per tick)   2 AI (hook, every 1 s; AIPlanner later)
	  3 movement   4 contact (Melee, later)   5 volleys   6 artillery   7 melee (later)
	  8 morale and states   9 tickets, Take and Hold's nodes   10 respawn (Respawn)   11 events
]]

local Artillery = require("./Artillery")
local Battery = require("./Battery")
local BrawlSim = require("./BrawlSim")
local Charge = require("./Charge")
local Clash = require("./Clash")
local Collisions = require("./Collisions")
local Fire = require("./Fire")
local Morale = require("./Morale")
local Objectives = require("./Objectives")
local Odds = require("./Odds")
local Melee = require("./Melee")
local Men = require("./Men")
local Movement = require("./Movement")
local Steer = require("./Steer")
local Orders = require("./Orders")
local RegimentSim = require("./RegimentSim")
local Routing = require("./Routing")
local Respawn = require("./Respawn")
local Rng = require("./Rng")
local SimTypes = require("./SimTypes")
local SpawnZone = require("./SpawnZone")
local Stakes = require("./Stakes")
local Stamina = require("./Stamina")
local Smoke = require("./Smoke")
local Targeting = require("./Targeting")
local Water = require("./Water")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type Balance = SimTypes.Balance

local Battle = {}

export type Config = {
	seed: number,
	balance: Balance,
	regiments: { RegimentSim.Spec },
	grid: any?, -- Grid.Grid; nil = flat open ground
	obstacles: { Steer.Obstacle }?, -- round things men walk round (tree trunks), item 11
	statTiers: any?, -- Config/StatTiers: the stat x tier table (nil: every multiplier 1)
	weather: Smoke.Weather?,
	spawns: { [number]: { x: number, z: number } }?,
	ai: ((state: BattleState) -> ())?,
	isHuman: ((regimentId: number) -> boolean)?, -- whether a person commands it (Odds)
	tickets: number?, -- each side's tickets (default: Balance.tickets)
	camps: { { SimTypes.Camp } }?, -- per side: wiped-out regiments come back here (Respawn)
	refill: boolean?, -- regiments get fresh men at their camps (Respawn.REFILL)
	shelterSeconds: number?, -- how long it shelters a whole regiment (SpawnZone.LINGER); nil: always
	spawnZone: number?, -- studs round each camp no enemy enters or shoots into (SpawnZone.RADIUS)
	respawnAs: ((state: BattleState, r: Regiment) -> { role: string, strength: number, stats: any? }?)?, -- (Respawn)
	hold: SimTypes.Hold?, -- Take and Hold: Objectives.new(map.NODES, Config/TakeAndHold)
}

export type Order = Orders.Order

function Battle.new(config: Config): BattleState
	local regiments: { Regiment } = {}
	for _, spec in config.regiments do
		table.insert(regiments, RegimentSim.new(spec, config.balance.morale.start, config.statTiers))
	end
	table.sort(regiments, function(a: Regiment, b: Regiment): boolean
		return a.id < b.id
	end)
	local full = config.tickets or config.balance.tickets
	local state: BattleState = {
		time = 0,
		tick = 0,
		seed = config.seed,
		rng = Rng.new(config.seed),
		regiments = regiments,
		tickets = { full, full },
		ticketsFull = full,
		lost = { 0, 0 },
		kills = {},
		camps = config.camps,
		refill = config.refill,
		spawnZone = config.spawnZone,
		shelterSeconds = config.shelterSeconds,
		hold = config.hold,
		orders = {},
		events = {},
		balance = config.balance,
		grid = config.grid,
		clouds = {},
		weather = config.weather,
		losCache = {},
		inMelee = {},
		meleeSides = {},
		contacts = {},
		deploying = false,
		spawns = config.spawns,
		ai = config.ai,
		isHuman = config.isHuman,
		respawnAs = config.respawnAs,
		steer = Steer.world(config.obstacles, config.grid),
	}
	SpawnZone.mark(state)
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
	local before = target.strength
	for _, slot in SpawnZone.exposed(state, target, victims) do
		if RegimentSim.kill(target, slot) then
			kills += 1
			local event: SimTypes.Event =
				{ kind = "Death", regiment = target.id, slot = slot, cause = loss.cause or "volley", by = attacker.id }
			table.insert(state.events, event)
		end
	end
	if not target.spentCounted then -- a spent regiment's men were already charged at half (7.6)
		-- Standard mode counts soldiers, as the Results do: the two colour-bearers are free.
		local cost = if state.camps then before - target.strength else kills
		state.tickets[target.side] = math.max(0, state.tickets[target.side] - cost)
	end
	state.lost[target.side] += before - target.strength
	if attacker.side ~= target.side then
		attacker.killed = (attacker.killed or 0) + kills -- the kills board (Lobby/KillTally)
	end
	local tally = state.kills
	if tally and kills > 0 then
		tally[attacker.id] = (tally[attacker.id] or 0) + kills
	end
	Odds.record(state, attacker, target, kills)
	loss.kills = kills
	local amount = Morale.fireLoss(target, attacker.id, loss, state.time, state.balance)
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
				r.commandFireAt = nil -- a fire command doesn't outlast a rout
				r.formingTo, r.formingUntil = nil, nil -- nor a formation change
				if changed == "Broken" and Battery.is(r.formation) then
					r.formation = "Limbered" -- the gunners run with their teams
					r.turnTo = nil
				end
			end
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

-- Which regiments touch an enemy this tick (they fight in melee, and don't volley).
-- A regiment marching into an enemy stops there and fights (no walking through lines). Only a move
-- whose destination lies on the enemy's side counts (not one turning away, which may brush it, nor
-- a withdrawal, which goes away by definition), and not a charge or a rout.
local function stopAt(r: Regiment, enemy: Regiment)
	local move = r.move
	if move == nil or r.charge ~= nil or r.moraleState == "Broken" then
		return
	end
	local ex, ez = RegimentSim.center(enemy)
	if (move.x - r.x) * (ex - r.x) + (move.z - r.z) * (ez - r.z) > 0 then
		Movement.halt(r)
		table.clear(r.waypoints)
	end
end

local function markContacts(state: BattleState)
	local inMelee: { [number]: boolean } = {}
	local sides: { [number]: { [number]: boolean } } = {}
	local list = state.regiments
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			-- A spent regiment is out of the fight: it neither holds nor is held in melee (7.5).
			local fighting = a.moraleState ~= "Spent" and b.moraleState ~= "Spent" and not (a.sheltered or b.sheltered)
			local brawling = a.brawl ~= nil or b.brawl ~= nil
			if fighting and not brawling and a.side ~= b.side and Melee.inContact(a, b, state.balance) then
				inMelee[a.id] = true
				inMelee[b.id] = true
				sides[a.id] = sides[a.id] or {}
				sides[a.id][b.side] = true
				sides[b.id] = sides[b.id] or {}
				sides[b.id][a.side] = true
				stopAt(a, b)
				stopAt(b, a)
			end
		end
	end
	-- Regiments in a brawl are in melee with every enemy regiment in it (so friends don't fire into it).
	for _, a in list do
		if a.brawl then
			inMelee[a.id] = true
			for _, b in list do
				if b.brawl == a.brawl and b.side ~= a.side then
					sides[a.id] = sides[a.id] or {}
					sides[a.id][b.side] = true
				end
			end
		end
	end
	for _, r in list do
		if not inMelee[r.id] then
			r.withdrawing = nil
		end
	end
	state.inMelee = inMelee
	state.meleeSides = sides
end

-- The officer's checked position for a regiment in Follow mode (8.7), from the server each tick.
function Battle.setFollowPoint(state: BattleState, regimentId: number, x: number, z: number)
	local r = Battle.regiment(state, regimentId)
	if r then
		r.followX, r.followZ = x, z
	end
end

-- Where a regiment's human officer stands, as the server checked it (nil: he is gone). Within
-- balance.officer.near studs of it, it loads faster (Fire).
function Battle.setOfficer(state: BattleState, regimentId: number, x: number?, z: number?)
	local r = Battle.regiment(state, regimentId)
	if r == nil then
		return
	end
	local near = false
	if x and z and r.goneAt == nil and RegimentSim.isAlive(r) then
		local box = Targeting.footprint(r)
		local rx, rz = RegimentSim.right(box.facing)
		local fx, fz = RegimentSim.forward(box.facing)
		local dx, dz = x - box.cx, z - box.cz
		local u = math.max(math.abs(dx * rx + dz * rz) - box.halfWidth, 0)
		local v = math.max(math.abs(dx * fx + dz * fz) - box.halfDepth, 0)
		near = u * u + v * v <= state.balance.officer.near ^ 2
	end
	r.officerNear = near or nil
end

local function stepMen(state: BattleState, dt: number)
	-- Whatever moved it (a wheel, friends pushing past, a fight across the ford), no regiment's middle
	-- stays out in the river (Dec 25).
	for _, r in state.regiments do
		r.x, r.z = Water.bank(state.grid, r.x, r.z)
		if r.moraleState ~= "Broken" then
			r.routPath = nil
		end
	end
	if not Men.enabled then
		return
	end
	for _, r in state.regiments do
		Men.step(r, dt, Movement.speed(r, state.balance), state.steer)
	end
end

--[[
	Take and Hold: whether this tick runs through the regiments (and the AI sides) back to front.
	Regiments act one after another within a tick, and always going second won a side about 60% of
	192 matches; so they take turns, also between the AI's plans, which fall on whole seconds.
]]
function Battle.turned(state: BattleState): boolean
	return state.hold ~= nil and (state.tick + state.tick // 10) % 2 == 1
end

local function turn(state: BattleState)
	local list = state.regiments
	for i = 1, #list // 2 do
		list[i], list[#list + 1 - i] = list[#list + 1 - i], list[i]
	end
end

local function step(state: BattleState): { SimTypes.Event }
	local dt = state.balance.tickSeconds
	state.events = {}

	Orders.apply(state, applyHits) -- 1
	for _, r in state.regiments do
		Orders.updateFormation(state, r)
	end
	Smoke.update(state.clouds, dt, state.time, state.weather, state.balance)
	local ai = state.ai
	if state.deploying then
		-- Deploy (10.4): regiments march to their start spots; nothing else happens yet.
		for _, r in state.regiments do
			if r.moraleState ~= "Spent" then
				local event = Movement.step(r, dt, state.balance, SpawnZone.grid(state, r.side))
				if event then
					table.insert(state.events, event)
				end
				Orders.afterMovement(state, r)
			end
		end
		Collisions.resolve(state, dt)
		stepMen(state, dt)
		return state.events
	end
	if ai then
		ai(state) -- 2 (the AI keeps its own 1 s and 5 s cadence)
	end
	for _, r in state.regiments do -- 3
		if r.moraleState == "Broken" then
			Routing.step(state, r, dt)
		elseif r.moraleState ~= "Spent" and r.charge == nil and r.formingTo == nil then
			local event = Movement.step(r, dt, state.balance, SpawnZone.grid(state, r.side))
			if event then
				table.insert(state.events, event)
			end
			Orders.afterMovement(state, r)
		end
	end
	Stakes.step(state)
	for _, r in state.regiments do
		Stamina.step(state, r, dt)
	end
	Charge.step(state, dt, applyHits)
	BrawlSim.step(state, dt, applyHits) -- the free-for-all hand to hand (Dec 22)
	Collisions.resolve(state, dt)
	stepMen(state, dt) -- item 11: each man walks to his spot; balls and melee use where he is
	SpawnZone.hold(state) -- (spawn protection)
	markContacts(state) -- 4
	Clash.step(state) -- ... and those who have touched long enough go at it (Dec 24)
	Fire.infantry(state, dt, HOOKS) -- 5
	Artillery.step(state, dt, applyHits) -- 6
	Melee.step(state, applyHits) -- 7
	updateMorale(state, dt) -- 8
	Objectives.step(state, dt) -- 9 (Take and Hold only)
	Respawn.step(state) -- 10
	return state.events -- 9 tickets are charged as deaths happen; 11 events
end

-- Advances the battle by one tick and returns this tick's events.
function Battle.step(state: BattleState): { SimTypes.Event }
	state.tick += 1
	state.time = state.tick * state.balance.tickSeconds
	if not Battle.turned(state) then
		return step(state)
	end
	turn(state)
	local events = step(state)
	turn(state) -- the list itself keeps its order
	return events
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
