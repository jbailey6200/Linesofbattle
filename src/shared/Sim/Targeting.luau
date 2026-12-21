--!strict
--[[
	Targeting (bible 7B.1, 7B.2, 7B.3): who a regiment may shoot, line of sight with a 1 s cache, and
	auto-face.

	Target choice follows 7B.2 (see Targeting.update). Auto-face: when the target, or with no target
	the nearest visible enemy in range, is outside the ±35° arc, a standing regiment turns toward it at
	wheel speed, unless it is set to Hold facing or its player gave a facing in the last 10 s.
	Not yet: "never fire at an enemy in melee with a friend" (comes with Melee).
]]

local Arcs = require("./Arcs")
local Formations = require("./Formations")
local Grid = require("./Grid")
local LineOfSight = require("./LineOfSight")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Targeting = {}

function Targeting.canBeTargeted(target: Regiment): boolean
	return target.moraleState ~= "Broken" and target.moraleState ~= "Spent" and RegimentSim.isAlive(target)
end

-- The regiment's footprint on the ground (for friendly regiments blocking fire).
function Targeting.footprint(r: Regiment): LineOfSight.Box
	local layout = RegimentSim.layout(r)
	local maxX, maxZ = 0, 0
	for i = 1, #r.alive do
		local p = layout[i]
		if p then
			maxX = math.max(maxX, math.abs(p.x))
			maxZ = math.max(maxZ, p.z)
		end
	end
	local halfDepth = maxZ / 2 + 1
	local fx, fz = RegimentSim.forward(r.facing)
	return {
		cx = r.x - fx * (halfDepth - 1),
		cz = r.z - fz * (halfDepth - 1),
		halfWidth = maxX + Formations.FILE_SPACING / 2,
		halfDepth = halfDepth,
		facing = r.facing,
	}
end

local function groundAt(state: BattleState, x: number, z: number): number
	return if state.grid then Grid.heightAt(state.grid, x, z) else 0
end

--[[
	Line of sight from a point of regiment a (its front center, or a gun) to b's center, cached for 1 s
	per (a, point, b). Returns the result, what blocked it and the crest distance (LineOfSight.detail).
]]
function Targeting.sightFrom(
	state: BattleState,
	a: Regiment,
	fromX: number,
	fromZ: number,
	pointKey: string,
	b: Regiment
): (LineOfSight.Result, LineOfSight.Reason, number)
	local key = `{a.id}:{pointKey}:{b.id}`
	local cached = state.losCache[key]
	local balance = state.balance
	if cached and state.time - cached.at < balance.los.cacheSeconds then
		return cached.result :: LineOfSight.Result, (cached :: any).reason, (cached :: any).crest
	end
	local blockers: { LineOfSight.Box } = {}
	local myGround = groundAt(state, fromX, fromZ)
	for _, f in state.regiments do
		if f ~= a and f.side == a.side and RegimentSim.isAlive(f) then
			local over = a.role == "Artillery"
				and myGround - groundAt(state, f.x, f.z) >= balance.los.gunOverFriendHeight
			if not over then
				table.insert(blockers, Targeting.footprint(f))
			end
		end
	end
	local cx, cz = RegimentSim.center(b)
	local result, reason, crest = LineOfSight.detail(
		state.grid,
		fromX,
		fromZ,
		balance.los.eye[a.role],
		cx,
		cz,
		balance.los.eye[b.role],
		balance,
		blockers
	)
	state.losCache[key] = { result = result, at = state.time, reason = reason, crest = crest } :: any
	return result, reason, crest
end

-- Line of sight from a's front center to b's center.
function Targeting.sight(state: BattleState, a: Regiment, b: Regiment): LineOfSight.Result
	local result = Targeting.sightFrom(state, a, a.x, a.z, "front", b)
	return result
end

-- Ground height at a point (0 without a grid).
function Targeting.ground(state: BattleState, x: number, z: number): number
	return groundAt(state, x, z)
end

--[[
	Share of the target's front-rank men (every 4th file) whose own sight line from the shooter is
	only partial or blocked (7B.23 partial defilade). Not cached: it runs once per volley.
]]
function Targeting.partialShare(state: BattleState, a: Regiment, b: Regiment): number
	if state.grid == nil then
		return 0
	end
	local balance = state.balance
	local layout = RegimentSim.layout(b)
	local positions = RegimentSim.worldPositions(b)
	local checked, hidden = 0, 0
	local file = 0
	for i = 1, b.startingStrength do
		local p = layout[i]
		if p and p.z == 0 then
			file += 1
			if file % 4 == 1 then
				local w = positions[i]
				local result = LineOfSight.check(
					state.grid,
					a.x,
					a.z,
					balance.los.eye[a.role],
					w.x,
					w.z,
					balance.los.eye[b.role],
					balance
				)
				checked += 1
				if result ~= "clear" then
					hidden += 1
				end
			end
		end
	end
	return if checked > 0 then hidden / checked else 0
end

-- Nearest visible enemy within maxRange of r whose center passes `accept` (nil: any angle).
function Targeting.nearest(
	state: BattleState,
	r: Regiment,
	maxRange: number,
	accept: ((number, number) -> boolean)?
): Regiment?
	local best: Regiment? = nil
	local bestDist = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and Targeting.canBeTargeted(e) then
			local cx, cz = RegimentSim.center(e)
			local d = RegimentSim.distance(r.x, r.z, cx, cz)
			if d <= maxRange and d < bestDist and (accept == nil or accept(cx, cz)) then
				if Targeting.sight(state, r, e) ~= "blocked" then
					best, bestDist = e, d
				end
			end
		end
	end
	return best
end

local function byId(state: BattleState, id: number?): Regiment?
	if id == nil then
		return nil
	end
	for _, e in state.regiments do
		if e.id == id then
			return e
		end
	end
	return nil
end

-- Alive, targetable, in range and in sight (any angle)?
local function reachable(state: BattleState, r: Regiment, e: Regiment?, maxRange: number): boolean
	if e == nil or e.side == r.side or not Targeting.canBeTargeted(e) then
		return false
	end
	local cx, cz = RegimentSim.center(e)
	return RegimentSim.distance(r.x, r.z, cx, cz) <= maxRange and Targeting.sight(state, r, e) ~= "blocked"
end

-- How many of r's front files could fire on e (the tie-break in 7B.2).
local function filesReaching(state: BattleState, r: Regiment, e: Regiment): number
	local slots = {}
	for i = 1, math.min(r.files, r.startingStrength) do
		table.insert(slots, i)
	end
	local w = Arcs.fileWeights(
		RegimentSim.worldPositions(r),
		slots,
		r.facing,
		RegimentSim.worldPositions(e),
		#e.alive,
		state.balance
	)
	local n = 0
	for _, slot in slots do
		if (w[slot] or 0) > 0 then
			n += 1
		end
	end
	return n
end

-- Weaker first: Shaken before Steady, then lower strength.
local function weakness(e: Regiment): number
	return (if e.moraleState == "Shaken" then 0 else 1000) + e.strength
end

--[[
	Keeps or picks the infantry target for this tick (sets r.targetId). Priority (7B.2):
	  1 the assigned target (Target order), while reachable
	  2 an enemy charging this regiment within 80 studs
	  3 the current target, kept until it leaves range or sight, breaks, dies, or stays out of the
	    arc for 3 s
	  4 the nearest enemy inside the arc; near-ties go to the one most files can reach, then the weakest
	Returns the target and whether it is inside the arc (only then may the regiment fire).
]]
function Targeting.update(state: BattleState, r: Regiment, maxRange: number): (Regiment?, boolean)
	local balance = state.balance
	local function arc(e: Regiment): boolean
		local cx, cz = RegimentSim.center(e)
		return Arcs.inArc(r, cx, cz, balance)
	end
	local function settle(e: Regiment?): (Regiment?, boolean)
		r.targetId = if e then e.id else nil
		if e == nil then
			r.outOfArcSince = nil
			return nil, false
		end
		local inside = arc(e)
		if inside then
			r.outOfArcSince = nil
		else
			r.outOfArcSince = r.outOfArcSince or state.time
		end
		return e, inside
	end

	-- 1 Assigned.
	local assigned = byId(state, r.assignedTargetId)
	if r.assignedTargetId ~= nil then
		if reachable(state, r, assigned, maxRange) then
			return settle(assigned)
		end
		r.assignedTargetId = nil
	end

	-- 2 Charging us.
	local chargeRange = balance.targeting.chargeAlert
	local charger: Regiment? = nil
	local chargerDist = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and e.charging and e.chargeTargetId == r.id and Targeting.canBeTargeted(e) then
			local d = RegimentSim.distance(r.x, r.z, e.x, e.z)
			if d <= chargeRange and d < chargerDist then
				charger, chargerDist = e, d
			end
		end
	end
	if charger then
		return settle(charger)
	end

	-- 3 Sticky current target.
	local current = byId(state, r.targetId)
	if reachable(state, r, current, maxRange) then
		local cur = current :: Regiment
		local graceOver = r.outOfArcSince ~= nil
			and not arc(cur)
			and state.time - (r.outOfArcSince :: number) >= balance.targeting.arcGrace
		if not graceOver then
			return settle(cur)
		end
	end
	r.outOfArcSince = nil

	-- 4 Nearest in the arc, then files reaching, then weakest.
	local best: Regiment? = nil
	local bestDist, bestFiles, bestWeak = math.huge, -1, math.huge
	for _, e in state.regiments do
		if reachable(state, r, e, maxRange) and arc(e) then
			local cx, cz = RegimentSim.center(e)
			local d = RegimentSim.distance(r.x, r.z, cx, cz)
			local better = d < bestDist - balance.targeting.tieDistance
			if not better and math.abs(d - bestDist) <= balance.targeting.tieDistance then
				local files = filesReaching(state, r, e)
				local weak = weakness(e)
				better = files > bestFiles or (files == bestFiles and weak < bestWeak)
			end
			if better then
				best, bestDist = e, d
				bestFiles, bestWeak = filesReaching(state, r, e), weakness(e)
			end
		end
	end
	return settle(best)
end

-- Auto-face (7B.1): turn toward `toward` (the target outside the arc), or the nearest visible enemy.
function Targeting.autoFace(state: BattleState, r: Regiment, maxRange: number, dt: number, toward: Regiment?)
	local balance = state.balance
	if r.holdFacing or r.marching or r.move ~= nil then
		return
	end
	if state.time - r.lastFacingOrderAt < balance.facing.autoFaceAfterOrder then
		return
	end
	local enemy = toward or Targeting.nearest(state, r, maxRange, nil)
	if enemy == nil then
		return
	end
	local cx, cz = RegimentSim.center(enemy)
	local heading = RegimentSim.headingTo(r.x, r.z, cx, cz)
	local diff = RegimentSim.angleDiff(heading, r.facing)
	local stepMax = balance.movement.wheelDegPerSec * math.pi / 180 * dt
	r.facing = (r.facing + math.clamp(diff, -stepMax, stepMax)) % (2 * math.pi)
end

return Targeting
