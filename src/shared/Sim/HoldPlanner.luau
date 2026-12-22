--!strict
--[[
	HoldPlanner: the AI general's plan in Take and Hold. AIPlanner calls it in place of its own line
	of battle; it only fills the planner's slots, and the regiments still engage, charge and form
	square by AIPolicy.
	- Every node is worth sending men to while it isn't ours, or while an enemy is near one that is.
	  Each regiment goes where it adds most to the chance of winning a node (its men against the
	  enemy's there), less the march; so one goes to an empty node and several to a fight.
	- A banner that is up needs nobody: the regiment gets its next node at once, and comes back when
	  an enemy threatens it.
	- Foot that sees an enemy in range on the way stops and fires (muskets load only standing still).
	- Lines that merely brush each other, with no charge, draw apart so somebody can charge or fire.
	- Horse takes the nodes with no enemy foot; with none left it waits off an enemy's flank.
	- Nothing to take and nothing threatened: out to meet the nearest enemy.
	Deterministic: regiments and nodes in id order, no random draws.
]]

local Grid = require("./Grid")
local Objectives = require("./Objectives")
local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type HoldNode = SimTypes.HoldNode
type Slot = { x: number, z: number, facing: number }

local HoldPlanner = {}

-- The part of AIPlanner.Planner this uses (AIPlanner requires this module).
type Planner = {
	side: number,
	nextPlanAt: number,
	slots: { [number]: Slot },
	memory: { [number]: any },
	skip: ((regimentId: number) -> boolean)?,
	nodes: { [number]: number }?, -- regiment id -> the node it is on its way to
}

-- Two regiments side by side in the circle, a third behind them: across and back, in studs.
local PLACES = { { { 0, 12 } }, { { -53, 12 }, { 53, 12 } }, { { -53, 0 }, { 53, 0 }, { 0, 45 } } }

local function distanceTo(r: Regiment, x: number, z: number): number
	local cx, cz = RegimentSim.center(r)
	return RegimentSim.distance(cx, cz, x, z)
end

local function isFoot(r: Regiment): boolean
	return r.role == "Line" or r.role == "Light"
end

local function nearest(list: { Regiment }, x: number, z: number): (Regiment?, number)
	local best: Regiment? = nil
	local bestD = math.huge
	for _, e in list do
		local d = distanceTo(e, x, z)
		if d < bestD then
			best, bestD = e, d
		end
	end
	return best, bestD
end

type Job = {
	node: HoldNode,
	value: number, -- 0: nothing to do there
	enemy: number, -- enemy men near it
	men: number, -- ours, there or sent
	sent: { Regiment },
	enemyFoot: boolean,
}

-- What each node is worth to this side now, and the enemy's men near it.
local function jobs(state: BattleState, side: number, enemies: { Regiment }): { Job }
	local hold = state.hold :: SimTypes.Hold
	local ai = hold.rules.ai
	local out: { Job } = {}
	for _, n in hold.nodes do
		local threat, foot = 0, false
		for _, e in enemies do
			if distanceTo(e, n.x, n.z) <= ai.threatRange then
				threat += e.strength
				foot = foot or isFoot(e)
			end
		end
		local holder = Objectives.holder(n)
		local value = 0
		if holder ~= side then
			value = n.worth * (if holder == 0 then 1 else 2) -- taking theirs swings twice its worth
		elseif threat > 0 or n.up < 1 then
			value = n.worth * 1.5
		end
		local job: Job = { node = n, value = value, enemy = threat, men = 0, sent = {}, enemyFoot = foot }
		table.insert(out, job)
	end
	return out
end

-- What `extra` more men add to the chance of winning a node, times its value.
local function gain(job: Job, extra: number): number
	local function chance(men: number): number
		return if men <= 0 then 0 else men / (men + job.enemy)
	end
	return job.value * (chance(job.men + extra) - chance(job.men))
end

-- Sends regiments to nodes, the best pairing first, until nobody is left or nobody adds anything.
local function assign(p: Planner, state: BattleState, list: { Job }, own: { Regiment }): { Regiment }
	local ai = (state.hold :: SimTypes.Hold).rules.ai
	local nodes = p.nodes or {}
	local free = table.clone(own)
	while #free > 0 do
		local bestScore, bestI, bestJob = -math.huge, 0, nil :: Job?
		for i, r in free do
			for _, job in list do
				local g = gain(job, r.strength)
				if g > ai.leastGain then
					local seconds = distanceTo(r, job.node.x, job.node.z) / state.balance.movement.speeds[r.role]
					local score = g
						- seconds / ai.travelSeconds
						+ (if nodes[r.id] == job.node.id then ai.sticky else 0)
						- (if r.role == "Cavalry" and job.enemyFoot then ai.horseAvoids else 0)
					if score > bestScore then
						bestScore, bestI, bestJob = score, i, job
					end
				end
			end
		end
		if bestJob == nil then
			break
		end
		local job = bestJob :: Job
		local r = table.remove(free, bestI) :: Regiment
		table.insert(job.sent, r)
		job.men += r.strength
	end
	return free
end

-- A passable spot: (x, z) or the nearest cell toward (tx, tz) that men can stand in.
local function passable(state: BattleState, x: number, z: number, tx: number, tz: number): (number, number)
	local grid = state.grid :: Grid.Grid?
	if grid == nil then
		return x, z
	end
	for k = 0, 10 do
		local px, pz = x + (tx - x) * k / 10, z + (tz - z) * k / 10
		if Path.passableAt(grid, px, pz, state.balance) then
			return px, pz
		end
	end
	return x, z
end

-- Places the regiments sent to a node inside its circle, facing the nearest enemy.
local function place(p: Planner, state: BattleState, job: Job, enemies: { Regiment })
	local n = job.node
	local enemy, d = nearest(enemies, n.x, n.z)
	local facing = if p.side == 1 then 0 else math.pi
	if enemy and d < 350 then
		local ex, ez = RegimentSim.center(enemy)
		facing = RegimentSim.headingTo(n.x, n.z, ex, ez)
	end
	local fx, fz = RegimentSim.forward(facing)
	local rx, rz = RegimentSim.right(facing)
	-- Left to right as they stand, so they don't cross each other.
	table.sort(job.sent, function(a: Regiment, b: Regiment): boolean
		local la, lb = a.x * rx + a.z * rz, b.x * rx + b.z * rz
		return if la == lb then a.id < b.id else la < lb
	end)
	local places = PLACES[math.min(#job.sent, #PLACES)]
	for k, r in job.sent do
		local at = places[math.min(k, #places)]
		local back = at[2] + math.max(0, k - #places) * 20
		local x, z = passable(state, n.x + rx * at[1] - fx * back, n.z + rz * at[1] - fz * back, n.x, n.z)
		p.slots[r.id] = { x = x, z = z, facing = facing }
	end
end

-- Regiments no node needs: to the hardest fight, or out to meet the nearest enemy.
local function spare(p: Planner, state: BattleState, r: Regiment, list: { Job }, enemies: { Regiment })
	local ai = (state.hold :: SimTypes.Hold).rules.ai
	local enemy = nearest(enemies, r.x, r.z)
	if enemy == nil then
		p.slots[r.id] = nil
		return
	end
	local ex, ez = RegimentSim.center(enemy)
	if r.role == "Cavalry" then
		local erx, erz = RegimentSim.right(enemy.facing)
		local side = if (r.x - ex) * erx + (r.z - ez) * erz >= 0 then 1 else -1
		local x, z = passable(state, ex + erx * side * ai.flankOut, ez + erz * side * ai.flankOut, r.x, r.z)
		p.slots[r.id] = { x = x, z = z, facing = RegimentSim.headingTo(x, z, ex, ez) }
		return
	end
	local best: Job? = nil
	for _, job in list do
		if #job.sent > 0 and job.enemyFoot and (best == nil or job.value > (best :: Job).value) then
			best = job
		end
	end
	if best then
		table.insert(best.sent, r)
		return
	end
	local h = RegimentSim.headingTo(ex, ez, r.x, r.z)
	local fx, fz = RegimentSim.forward(h)
	local off = if r.role == "Artillery" then 250 else ai.standRange * 0.9
	local x, z = passable(state, ex + fx * off, ez + fz * off, r.x, r.z)
	p.slots[r.id] = { x = x, z = z, facing = h + math.pi }
end

-- Foot with an enemy in sight and in range stands where it is and fires, rather than march past.
local function standAndFire(p: Planner, state: BattleState, r: Regiment, enemies: { Regiment })
	local range = (state.hold :: SimTypes.Hold).rules.ai.standRange
	local best: Regiment? = nil
	local bestD = range
	for _, e in enemies do
		local d = distanceTo(e, r.x, r.z)
		if d <= bestD and not state.inMelee[e.id] and Targeting.sight(state, r, e) ~= "blocked" then
			best, bestD = e, d
		end
	end
	if best then
		if r.formation == "Column" and r.formingTo == nil then
			-- Halted on its way through a gap: a column hardly fires.
			table.insert(
				state.orders,
				{ regimentId = r.id, kind = "Formation", order = { kind = "Formation", formation = "Line" } }
			)
		end
		local ex, ez = RegimentSim.center(best)
		p.slots[r.id] = { x = r.x, z = r.z, facing = RegimentSim.headingTo(r.x, r.z, ex, ez) }
		if r.move ~= nil and r.charge == nil and r.lockedSince == nil then
			p.memory[r.id].issuedSlot = nil -- so AIPlanner turns the march into this stand
			table.insert(state.orders, { regimentId = r.id, kind = "Halt", order = { kind = "Halt" } })
		end
	end
end

-- In contact but neither charging nor in a brawl: two lines whose ends touch. After a few seconds
-- it steps back, facing the enemy, and is free again.
local function drawApart(state: BattleState, r: Regiment, m: any, enemies: { Regiment })
	local ai = (state.hold :: SimTypes.Hold).rules.ai
	if not state.inMelee[r.id] or r.brawl ~= nil or r.charge ~= nil or r.lockedSince ~= nil then
		m.touchingSince = nil
		return
	end
	m.touchingSince = m.touchingSince or state.time
	local enemy = nearest(enemies, r.x, r.z)
	if enemy and state.time - m.touchingSince >= ai.touchSeconds then
		m.touchingSince = nil
		m.issuedSlot = nil
		local ex, ez = RegimentSim.center(enemy)
		local h = RegimentSim.headingTo(ex, ez, r.x, r.z)
		local fx, fz = RegimentSim.forward(h)
		local x, z = passable(state, r.x + fx * ai.drawApart, r.z + fz * ai.drawApart, r.x, r.z)
		table.insert(
			state.orders,
			{ regimentId = r.id, kind = "Move", order = { kind = "Move", x = x, z = z, facing = h + math.pi } }
		)
	end
end

function HoldPlanner.plan(p: Planner, state: BattleState)
	local hold = state.hold :: SimTypes.Hold
	p.nextPlanAt = state.time + hold.rules.ai.planSeconds
	local own: { Regiment }, players: { Regiment }, enemies: { Regiment } = {}, {}, {}
	for _, r in state.regiments do
		if r.strength > 0 and r.moraleState ~= "Spent" then
			local skip = p.skip
			table.insert(if r.side ~= p.side then enemies elseif skip and skip(r.id) then players else own, r)
		end
	end
	local list = jobs(state, p.side, enemies)
	-- A player's regiment at a node is counted there; the generals fill in round it.
	for _, r in players do
		for _, job in list do
			if distanceTo(r, job.node.x, job.node.z) <= hold.rules.radius then
				job.men += r.strength
			end
		end
	end
	for _, r in assign(p, state, list, own) do
		spare(p, state, r, list, enemies)
	end
	local nodes: { [number]: number } = {}
	for _, job in list do
		if #job.sent > 0 then
			place(p, state, job, enemies)
		end
		for _, r in job.sent do
			nodes[r.id] = job.node.id
		end
	end
	p.nodes = nodes
	for _, r in own do
		local m = p.memory[r.id]
		if m then
			drawApart(state, r, m, enemies)
			if isFoot(r) then
				standAndFire(p, state, r, enemies)
			end
			-- A fight or a respawn took it off its march: AIPlanner sends it on its way again.
			local slot = p.slots[r.id]
			if slot and r.move == nil and distanceTo(r, slot.x, slot.z) > state.balance.ai.atSlot then
				m.issuedSlot = nil
			end
		end
	end
end

return HoldPlanner
