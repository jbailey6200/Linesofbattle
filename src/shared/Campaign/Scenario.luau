--!strict
--[[
	Scenario: one campaign battle (Config/Campaigns) on the ordinary Sim, with nothing in Battle changed.
	Pure Luau (Lune runs it: tools/campaigntest, tests/Campaign.spec.luau).

	- build: the Battle config. Every regiment is on the field from the start; the enemy's later waves
	  wait out of sight at the far edge until their time. The nodes in play start as yours. Your side
	  comes back at its camp, or at a crossing it holds; the enemy never comes back. Your side's
	  tickets are the battle's reserve.
	- hook: the Battle's ai hook. It runs the camp's bots (SimpleBots) for every regiment no player
	  commands, but first takes some of them out of the bots' hands:
	    an enemy wave before its time (it waits), and on the march to its goal until it is near it or
	    meets someone (then the bots fight it out, and go for the crossings as they do in the camp);
	    an ally, unless an enemy has come over to its own bank near its post: it stands where it
	    started and fires across (the bots would walk it over the bridge into the enemy's fire, or
	    after his waiting waves);
	    your side's battery always: it stands where it was sited and fires (the bots took it over the
	    bridge);
	    an ally worn under PULL_BACK of its men: it walks back to the nearest camp and is filled up
	    there (Respawn.fresh, as the camp's Play).
	- refit: a player's regiments get fresh men a few at a time while they are at a camp of his, or at a place
	  of a later stage (the lodge), as in every match (Respawn.REFILL).
	- stage: a battle may be fought in stages (def.stages: "hold the front, then fall back to the
	  lodge"). Only the nodes of the stage it is in can lose it. The ones given up are the
	  enemy's from then on: his regiments don't turn back for them (one stood at the sawmill to the end),
	  and none of yours comes back to life there.
	- outcome: won when the clock runs out, or when every wave is out and none of them can fight;
	  lost when the reserve is spent, the enemy holds every crossing at once or keeps one
	  too long. Stars as Campaigns says.
]]

local Battle = require("../Sim/Battle")
local Catalog = require("../Config/Catalog")
local Objectives = require("../Sim/Objectives")
local Ordnance = require("../Sim/Ordnance")
local RegimentSim = require("../Sim/RegimentSim")
local Respawn = require("../Sim/Respawn")
local SimTypes = require("../Sim/SimTypes")
local SimpleBots = require("../Sim/SimpleBots")
local SpawnZone = require("../Sim/SpawnZone")
local TakeAndHold = require("../Config/TakeAndHold")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Scenario = {}

Scenario.GUARD = 230 -- studs: an enemy this near an ally's post (by centre) and the bots fight it
Scenario.ARRIVE = 220 -- studs from its goal: an enemy wave stops marching and fights
Scenario.MEET = 170 -- studs: ... or this near one of ours, on the way
Scenario.BANK = 15 -- studs past the node's centre (the river's middle): on the ally's own bank
Scenario.HOME = 30 -- studs: an ally this near where it started is home
Scenario.PULL_BACK = 0.25 -- share of its men: an ally this worn walks back to a camp and is filled up there
Scenario.AT_CAMP = 40 -- studs from the camp: it is there
Scenario.REFIT = 0.5 -- share of its men: a player's regiment under this is told where fresh men join it
Scenario.RESEND = 10 -- seconds before a march that stalled is ordered again
Scenario.ENEMY_TICKETS = 1e9 -- the enemy has no loss limit: his waves are the limit

local MAPS: { [string]: any } = {
	Rivercross = require("../Maps/Rivercross"),
	Millfield = require("../Maps/Millfield"),
	Ridge = require("../Maps/Ridge"),
	Pinewood = require("../Maps/Pinewood"),
	FrozenLake = require("../Maps/FrozenLake"),
}

-- The player's own line infantry: weapons by slot, their tiers, and his stars by skill.
export type Mine = { arms: { [string]: string }?, armTiers: { [string]: number }?, stars: { [string]: number }? }
export type Outcome = { won: boolean, reason: string, stars: number, starLines: { boolean }, place: string? }

export type Ctx = {
	def: any,
	map: any,
	byId: { [number]: any }, -- the battle's regiment lines, by id
	isHuman: (number) -> boolean, -- a person commands it
	held: { [number]: boolean }, -- the scenario has it this second, not the bots
	released: { [number]: boolean }, -- an enemy wave let go
	marched: { [number]: boolean }, -- ... that has reached its goal or met us
	worn: { [number]: boolean }, -- an ally on its way back to be filled up
	sent: { [number]: { x: number, z: number, at: number } }, -- last march ordered, by regiment
	bots: SimpleBots.Bots,
	stage: number, -- the stage it was in last tick
	fell: boolean, -- the enemy has held a crossing at some time, while it counted
	since: { [number]: number }, -- node id -> when the enemy took it (battle time), while he holds it
	state: BattleState?,
}

-- The stage the battle is in at `time`, and its number. A battle without stages is one: all its nodes
-- until the end.
function Scenario.stage(
	def: any,
	time: number
): ({ nodes: { number }, till: number, goal: string?, timer: string? }, number)
	local stages = def.stages
	if stages == nil then
		return { nodes = def.nodes, till = def.seconds, goal = def.goal }, 1
	end
	for i, s in stages do
		if time < s.till then
			return s, i
		end
	end
	return stages[#stages], #stages
end

function Scenario.map(def: any): any
	local map = MAPS[def.map]
	assert(map, `no map {def.map}`)
	return map
end

local function nobody(_: number): boolean
	return false
end

-- The Battle config and the context the hook and outcome use. opts.isHuman: whether a person
-- commands a regiment (the server's OrderService.isOwned; nil in the tools: bots play everyone).
function Scenario.build(
	def: any,
	opts: { seed: number, balance: any, statTiers: any?, isHuman: ((number) -> boolean)?, mine: Mine? }
): (any, Ctx)
	local map = Scenario.map(def)
	local specs: { any } = {}
	local byId: { [number]: any } = {}
	for _, r in def.regiments do
		byId[r.id] = r
		local mine: Mine? = if r.player and r.role == "Line" then opts.mine else nil
		table.insert(specs, {
			id = r.id,
			side = r.side,
			role = r.role,
			strength = r.strength or Catalog.UNITS[r.role].men,
			x = r.x,
			z = r.z,
			facing = r.facing,
			arms = if mine and mine.arms then mine.arms else r.arms or SimpleBots.arms(r.id, r.role),
			armTiers = if mine and mine.arms then mine.armTiers else nil,
			tiers = if mine then mine.stars else nil,
			formation = r.formation,
		})
	end
	local grid = map.grid()
	for _, spec in specs do
		Ordnance.deploy(spec, opts.balance, grid) -- batteries limbered, mortars set up (as BattleMode)
	end
	local isHuman = opts.isHuman or nobody
	local nodes: { any } = {}
	for _, id in def.nodes do
		for _, n in map.NODES :: { any } do
			if n.id == id then
				-- Only your side comes back at a crossing.
				table.insert(
					nodes,
					{ id = n.id, name = n.name, primary = n.primary, x = n.x, z = n.z, musters = { n.musters[1], {} } }
				)
			end
		end
	end
	local rules = table.clone(TakeAndHold) :: any
	rules.pointsToWin = math.huge -- no points win this
	local hold = Objectives.new(nodes, rules)
	for _, n in hold.nodes do
		n.banner, n.up, n.held = 1, 1, true
	end
	local ctx: Ctx = {
		def = def,
		map = map,
		byId = byId,
		isHuman = isHuman,
		held = {},
		released = {},
		marched = {},
		worn = {},
		sent = {},
		bots = nil :: any,
		stage = 1,
		fell = false,
		since = {},
		state = nil,
	}
	ctx.bots = SimpleBots.new(function(id: number): boolean
		return isHuman(id) or ctx.held[id] == true
	end, isHuman)
	local config = {
		seed = opts.seed,
		balance = opts.balance,
		regiments = specs,
		statTiers = opts.statTiers,
		grid = grid,
		obstacles = map.obstacles(),
		tickets = def.reserve,
		spawnZone = SpawnZone.RADIUS, -- (his attacks go for the places you hold, never into your camps)
		camps = { def.camps or (map.CAMPS :: any)[1], {} }, -- (a battle may bring its side's own, nearer)
		hold = hold,
		isHuman = isHuman,
		ai = function(state: BattleState)
			Scenario.step(ctx, state)
		end,
	}
	return config, ctx
end

-- A new battle, ready to step.
function Scenario.start(def: any, opts: any): (BattleState, Ctx)
	local config, ctx = Scenario.build(def, opts)
	local state = Battle.new(config)
	state.tickets[2] = Scenario.ENEMY_TICKETS
	ctx.state = state
	return state, ctx
end

local function able(r: Regiment): boolean
	return RegimentSim.isAlive(r) and r.goneAt == nil and r.moraleState ~= "Broken" and r.moraleState ~= "Spent"
end

local function nodeOf(state: BattleState, id: number?): SimTypes.HoldNode?
	local hold = state.hold
	return if hold and id then Objectives.node(hold, id) else nil
end

-- Studs from (x, z) to the nearest able regiment of `side`, by centre.
local function nearest(state: BattleState, side: number, x: number, z: number): number
	local best = math.huge
	for _, o in state.regiments do
		if o.side == side and able(o) then
			local cx, cz = RegimentSim.center(o)
			best = math.min(best, RegimentSim.distance(cx, cz, x, z))
		end
	end
	return best
end

-- An able enemy within GUARD of the post, on this side of it (the ally's own bank).
local function crossed(state: BattleState, post: SimTypes.HoldNode, line: any): boolean
	local own = if line.z >= post.z then 1 else -1
	for _, o in state.regiments do
		if o.side ~= line.side and able(o) then
			local cx, cz = RegimentSim.center(o)
			if
				(cz - post.z) * own > Scenario.BANK
				and RegimentSim.distance(cx, cz, post.x, post.z) <= Scenario.GUARD
			then
				return true
			end
		end
	end
	return false
end

local function march(ctx: Ctx, state: BattleState, r: Regiment, x: number, z: number, facing: number?)
	local last = ctx.sent[r.id]
	if last and last.x == x and last.z == z and (r.move ~= nil or state.time - last.at < Scenario.RESEND) then
		return
	end
	ctx.sent[r.id] = { x = x, z = z, at = state.time }
	Battle.order(state, r.id, { kind = "Move", x = x, z = z, facing = facing })
end

-- Every tick: fresh men for a player's regiments at his camps, or at a later stage's place.
local function refit(ctx: Ctx, state: BattleState)
	local spots: { any } = {}
	for _, c in (state.camps :: any)[1] or {} do
		table.insert(spots, c)
	end
	local stage, index = Scenario.stage(ctx.def, state.time)
	if index > 1 then
		for _, id in stage.nodes do
			local n = nodeOf(state, id) :: any
			table.insert(spots, { x = n.x, z = n.z, near = Respawn.REFILL.near })
		end
	end
	for _, r in state.regiments do
		if r.side == 1 and ctx.isHuman(r.id) and r.role ~= "Artillery" then
			Respawn.freshMen(state, r, spots)
		end
	end
end

-- Once a second: who the scenario keeps from the bots, and their marches.
local function look(ctx: Ctx, state: BattleState)
	for _, r in state.regiments do
		local line = ctx.byId[r.id]
		ctx.held[r.id] = nil
		if line == nil or ctx.isHuman(r.id) or not able(r) or r.charge ~= nil or r.brawl ~= nil then
			continue
		end
		local cx, cz = RegimentSim.center(r)
		if r.side == 2 then
			if not ctx.released[r.id] then
				if state.time >= (line.release or 0) then
					ctx.released[r.id] = true
				else
					ctx.held[r.id] = true -- waiting out of sight
					continue
				end
			end
			if not ctx.marched[r.id] and r.role ~= "Artillery" then -- (the bots site a battery themselves)
				local goal = nodeOf(state, line.goal)
				if
					goal == nil
					or RegimentSim.distance(cx, cz, goal.x, goal.z) <= Scenario.ARRIVE
					or nearest(state, 1, cx, cz) <= Scenario.MEET
				then
					ctx.marched[r.id] = true
				else
					ctx.held[r.id] = true
					-- To its own side of the goal, facing it (for the crossings: the far bank).
					local away = if cz >= goal.z then 1 else -1
					march(ctx, state, r, goal.x, goal.z + 140 * away, if away > 0 then math.pi else 0)
				end
			end
		elseif r.role == "Artillery" then
			ctx.held[r.id] = true -- your side's guns stay where they were sited, and fire from there
		else
			if ctx.worn[r.id] or r.strength < Scenario.PULL_BACK * r.startingStrength then
				-- Worn down: back to the nearest camp, and filled up from the reserve there.
				ctx.worn[r.id] = true
				ctx.held[r.id] = true
				local camp, d = nil :: any, math.huge
				for _, c in (state.camps :: any)[r.side] or {} do
					local dc = RegimentSim.distance(cx, cz, c.x, c.z)
					if dc < d then
						camp, d = c, dc
					end
				end
				if camp == nil then
					ctx.worn[r.id] = nil
				elseif d <= Scenario.AT_CAMP then
					ctx.worn[r.id] = nil
					Respawn.fresh(state, r)
				else
					march(ctx, state, r, camp.x, camp.z, camp.facing)
				end
				continue
			end
			local post = nodeOf(state, line.post)
			if post and not crossed(state, post, line) then
				ctx.held[r.id] = true
				if RegimentSim.distance(r.x, r.z, line.x, line.z) > Scenario.HOME then
					march(ctx, state, r, line.x, line.z, line.facing)
				end
			end
		end
	end
end

-- A new stage: what neither it nor a later one needs goes to the enemy.
local function giveUp(ctx: Ctx, state: BattleState, index: number)
	local hold = state.hold
	if hold == nil then
		return
	end
	for _, n in hold.nodes do
		local needed = false
		for i, s in ctx.def.stages or {} do
			needed = needed or (i >= index and table.find(s.nodes, n.id) ~= nil)
		end
		if not needed then
			n.banner, n.up, n.held = 2, 1, true
		end
	end
end

-- The Battle's ai hook, every tick.
function Scenario.step(ctx: Ctx, state: BattleState)
	local hold = state.hold
	if hold then
		local stage, index = Scenario.stage(ctx.def, state.time)
		if index ~= ctx.stage then
			ctx.stage = index
			giveUp(ctx, state, index)
		end
		for _, n in hold.nodes do
			if Objectives.holder(n) == 2 and table.find(stage.nodes, n.id) then
				ctx.fell = true
				ctx.since[n.id] = ctx.since[n.id] or state.time
			else
				ctx.since[n.id] = nil
			end
		end
	end
	if state.tick % SimpleBots.EVERY == 0 then
		look(ctx, state)
	end
	refit(ctx, state)
	SimpleBots.step(ctx.bots, state)
end

-- Every crossing of this stage in the enemy's hands (a stage with only one: he has to keep it).
local function allHeld(ctx: Ctx, state: BattleState): boolean
	local stage = Scenario.stage(ctx.def, state.time)
	if #stage.nodes < 2 then
		return false
	end
	for _, id in stage.nodes do
		local n = nodeOf(state, id)
		if n == nil or Objectives.holder(n) ~= 2 then
			return false
		end
	end
	return true
end

-- The crossing the enemy has held longest, and the seconds left to take it back; nil when none, or
-- when the battle has no such rule.
function Scenario.fallen(ctx: Ctx, state: BattleState): (SimTypes.HoldNode?, number)
	local limit = ctx.def.loseIfHeldFor
	local worst: SimTypes.HoldNode? = nil
	local left = math.huge
	if limit then
		for id, at in ctx.since do
			local l = limit - (state.time - at)
			if l < left then
				worst, left = nodeOf(state, id), l
			end
		end
	end
	return worst, math.max(left, 0)
end

-- Every wave is out and not one of them can fight.
local function attackBroken(ctx: Ctx, state: BattleState): boolean
	for _, r in state.regiments do
		if r.side == 2 and (not ctx.released[r.id] or able(r)) then
			return false
		end
	end
	return true
end

function Scenario.stars(ctx: Ctx, state: BattleState): (number, { boolean })
	local s = ctx.def.stars or {}
	local lines = {
		true,
		state.lost[1] <= (s.keepShare or 0.5) * ctx.def.reserve,
		if s.bonus == "neverFell" then not ctx.fell else false,
	}
	local n = 0
	for _, ok in lines do
		n += if ok then 1 else 0
	end
	return n, lines
end

-- The result once the battle is over, else nil. Call it every tick, after Battle.step.
function Scenario.outcome(ctx: Ctx, state: BattleState): Outcome?
	local def = ctx.def
	local reason: string? = nil
	local won = false
	local place: string? = nil
	local node, left = Scenario.fallen(ctx, state)
	if state.tickets[1] <= 0 then
		reason = "reserve"
	elseif def.loseIfAllHeld and allHeld(ctx, state) then
		reason = "crossings"
	elseif node ~= nil and left <= 0 then
		reason, place = "fallen", node.name
	elseif state.time >= def.seconds then
		reason, won = "held", true
	elseif attackBroken(ctx, state) then
		reason, won = "broken", true
	end
	if reason == nil then
		return nil
	end
	if not won then
		return { won = false, reason = reason :: string, stars = 0, starLines = { false, false, false }, place = place }
	end
	local stars, lines = Scenario.stars(ctx, state)
	return { won = true, reason = reason :: string, stars = stars, starLines = lines }
end

return Scenario
