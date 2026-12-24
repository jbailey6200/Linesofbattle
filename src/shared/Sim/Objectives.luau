--!strict
--[[
	Objectives: Take and Hold (Jeremy Dec 22; circles and who counts from bible 7.6, 7B.17).
	- A node has one pole. Holding it means your banner has gone all the way up; nobody has to stay,
	  and it is yours until an enemy regiment has taken the banner all the way down.
	- One regiment alone in the circle lowers an enemy banner, then raises its own; more go faster.
	- With both sides in the circle nothing moves and the node scores for neither.
	- Left half way, a banner goes slowly back to how it was: a held one up, any other down.
	- Every tickSeconds the side whose nodes are worth more gets the difference. First to pointsToWin.
	Off unless the battle is given a hold (Standard mode, tests, the tutorial).
	Pure Luau, no Roblox APIs (runs in Lune). The numbers are Config/TakeAndHold, handed in.
]]

local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type HoldNode = SimTypes.HoldNode
type Hold = SimTypes.Hold

local Objectives = {}

-- A map's node (Maps/<Name>.NODES).
export type NodeSpec = {
	id: number,
	name: string,
	primary: boolean?,
	x: number, -- the circle's centre, and the flagpole
	z: number,
	musters: { { SimTypes.Camp } }?, -- per side: where its regiments come back at this node
}

function Objectives.new(nodes: { NodeSpec }, rules: any): Hold
	local list: { HoldNode } = {}
	for _, n in nodes do
		table.insert(list, {
			id = n.id,
			name = n.name,
			x = n.x,
			z = n.z,
			worth = if n.primary then rules.primaryWorth else rules.secondaryWorth,
			musters = n.musters or {},
			banner = 0,
			up = 0,
			held = false,
			contested = false,
			rate = 0,
		})
	end
	return { nodes = list, rules = rules, points = { 0, 0 }, sinceTick = 0 }
end

function Objectives.node(hold: Hold, id: number): HoldNode?
	for _, n in hold.nodes do
		if n.id == id then
			return n
		end
	end
	return nil
end

-- The side that holds a node, 0 for nobody.
function Objectives.holder(n: HoldNode): number
	return if n.held then n.banner else 0
end

function Objectives.inside(hold: Hold, n: HoldNode, r: Regiment): boolean
	local cx, cz = RegimentSim.center(r)
	return RegimentSim.distance(cx, cz, n.x, n.z) <= hold.rules.radius
end

-- Who is in the circle: whether each side has anyone there, and its regiments' summed rate.
local function presence(state: BattleState, hold: Hold, n: HoldNode): ({ boolean }, { number })
	local rules = hold.rules
	local there, rate, counting = { false, false }, { 0, 0 }, { 0, 0 }
	for _, r in state.regiments do
		if r.strength > 0 and r.moraleState ~= "Spent" and Objectives.inside(hold, n, r) then
			-- A last handful (rules.minContest) can't stand in the way of a banner (Dec 24).
			there[r.side] = there[r.side] or r.strength >= (rules.minContest or 1)
			local share = rules.rates[r.role] or 0
			local counts = share > 0
				and r.moraleState ~= "Broken"
				and r.strength >= rules.minStrength * r.startingStrength
			if counts and counting[r.side] < rules.maxCounting then
				counting[r.side] += 1
				rate[r.side] += share
			end
		end
	end
	return there, rate
end

local function event(state: BattleState, n: HoldNode, side: number, what: string)
	table.insert(state.events, { kind = "Banner", node = n.id, side = side, what = what } :: any)
end

-- Moves the banner by `change` (a share of the pole) and settles what happens at either end.
local function move(state: BattleState, n: HoldNode, change: number)
	n.up = math.clamp(n.up + change, 0, 1)
	if n.up > 1 - 1e-6 then
		n.up = 1
		if not n.held then
			n.held = true
			event(state, n, n.banner, "up")
		end
	elseif n.up < 1e-6 then
		n.up = 0
		if n.held then
			event(state, n, n.banner, "down")
		end
		n.held = false
		n.banner = 0
	end
end

local function stepNode(state: BattleState, hold: Hold, n: HoldNode, dt: number)
	local rules = hold.rules
	local there, rate = presence(state, hold, n)
	n.contested = there[1] and there[2]
	n.rate = 0
	if n.contested then
		return
	end
	local side = if rate[1] > 0 then 1 elseif rate[2] > 0 then 2 else 0
	if side == 0 then
		if n.banner ~= 0 and n.up < 1 then
			n.rate = (if n.held then 1 else -1) / rules.driftSeconds
		end
	elseif n.banner == 0 or n.banner == side then
		n.banner = side
		if n.up < 1 then
			n.rate = rate[side] / rules.raiseSeconds
		end
	else
		n.rate = -rate[side] / rules.lowerSeconds
	end
	if n.rate ~= 0 then
		move(state, n, n.rate * dt)
	end
end

-- What each side's nodes are worth now (a contested node counts for neither).
function Objectives.worth(hold: Hold): (number, number)
	local worth = { 0, 0 }
	for _, n in hold.nodes do
		if n.held and not n.contested then
			worth[n.banner] += n.worth
		end
	end
	return worth[1], worth[2]
end

-- Every tick: the banners, and the points when a scoring tick is due.
function Objectives.step(state: BattleState, dt: number)
	local hold = state.hold
	if hold == nil then
		return
	end
	for _, n in hold.nodes do
		stepNode(state, hold, n, dt)
	end
	hold.sinceTick += 1
	if hold.sinceTick >= math.round(hold.rules.tickSeconds / dt) then
		hold.sinceTick = 0
		local a, b = Objectives.worth(hold)
		if a ~= b then
			local side = if a > b then 1 else 2
			hold.points[side] = math.min(hold.points[side] + math.abs(a - b), hold.rules.pointsToWin)
			table.insert(state.events, { kind = "Points", side = side, gained = math.abs(a - b) } :: any)
		end
	end
end

-- The winner once the match is over (0 a draw), else nil.
function Objectives.outcome(hold: Hold, timeUp: boolean): { winner: number, reason: "points" | "time" }?
	local p1, p2 = hold.points[1], hold.points[2]
	if p1 >= hold.rules.pointsToWin or p2 >= hold.rules.pointsToWin then
		return { winner = if p1 > p2 then 1 else 2, reason = "points" }
	end
	if timeUp then
		return { winner = if p1 > p2 then 1 elseif p2 > p1 then 2 else 0, reason = "time" }
	end
	return nil
end

-- May this side's regiments come back at the node: held, and no living enemy near it.
function Objectives.canRespawn(state: BattleState, n: HoldNode, side: number): boolean
	local hold = state.hold
	if hold == nil or Objectives.holder(n) ~= side then
		return false
	end
	for _, r in state.regiments do
		if r.side ~= side and RegimentSim.isAlive(r) then
			local cx, cz = RegimentSim.center(r)
			if RegimentSim.distance(cx, cz, n.x, n.z) < hold.rules.respawnClear then
				return false
			end
		end
	end
	return true
end

-- A free muster spot at the node: none of the side's own standing within `room`.
local function muster(state: BattleState, r: Regiment, n: HoldNode, room: number): SimTypes.Camp?
	for _, spot in n.musters[r.side] or {} do
		local free = true
		for _, o in state.regiments do
			if o ~= r and RegimentSim.isAlive(o) and RegimentSim.distance(spot.x, spot.z, o.x, o.z) < room then
				free = false
			end
		end
		if free then
			return spot
		end
	end
	return nil
end

--[[
	Where a wiped-out regiment comes back, or nil for a camp. Its player may have chosen
	(r.respawnNode: a node's id, or 0 for a camp); with no choice, or one that is no longer open, it
	is the open node nearest to one the side doesn't hold: the one with work to do.
]]
function Objectives.respawnSpot(state: BattleState, r: Regiment, room: number): SimTypes.Camp?
	local hold = state.hold
	if hold == nil or r.respawnNode == 0 then
		return nil
	end
	local best: SimTypes.Camp? = nil
	local bestD = math.huge
	for _, n in hold.nodes do
		local spot = if Objectives.canRespawn(state, n, r.side) then muster(state, r, n, room) else nil
		if spot then
			if n.id == r.respawnNode then
				return spot
			end
			local d = 1e6
			for _, o in hold.nodes do
				if Objectives.holder(o) ~= r.side then
					d = math.min(d, RegimentSim.distance(n.x, n.z, o.x, o.z))
				end
			end
			if d < bestD then
				best, bestD = spot, d
			end
		end
	end
	return best
end

return Objectives
