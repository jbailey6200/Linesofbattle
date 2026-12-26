--!strict
--[[
	Targeting (bible 7B.1, 7B.2, 7B.3): who a regiment may shoot, line of sight with a 1 s cache, and
	auto-face.

	Target choice follows 7B.2 (see Targeting.update). Auto-face: when the target, or with no target
	the nearest visible enemy in range, is outside the ±45° arc, a standing regiment turns toward it at
	wheel speed, unless it is set to Hold facing or its player gave a facing in the last 10 s.
	Nobody fires at an enemy in melee with one of its own side (state.meleeSides, set at contact).
]]

local Arcs = require("./Arcs")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Visibility = require("./Visibility")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Targeting = {}

function Targeting.canBeTargeted(target: Regiment): boolean
	return target.moraleState ~= "Broken"
		and target.moraleState ~= "Spent"
		and not target.sheltered -- (spawn protection)
		and RegimentSim.isAlive(target)
end

-- Is e in melee with a regiment of `side`? Then that side must not fire into the melee.
function Targeting.inFriendlyMelee(state: BattleState, side: number, e: Regiment): boolean
	local sides = state.meleeSides[e.id]
	return sides ~= nil and sides[side] == true
end

-- Sight, footprints and ground live in Visibility.luau; re-exported here for callers.
Targeting.footprint = Visibility.footprint
Targeting.sightFrom = Visibility.sightFrom
Targeting.sight = Visibility.sight
Targeting.spotted = Visibility.spotted
Targeting.ground = Visibility.ground
Targeting.partialShare = Visibility.partialShare

-- Range by man (Dec 22): how far r's front is from e's nearest men, as the distance from r's front
-- line (its width) to e's footprint. Two lines 80 studs apart read 80; a regiment whose end is 80
-- studs away reads 80 though its middle is further.
function Targeting.reach(r: Regiment, e: Regiment): number
	local box = Visibility.footprint(e)
	local own = Visibility.footprint(r)
	local rx, rz = RegimentSim.right(r.facing)
	local ax, az = r.x - rx * own.halfWidth, r.z - rz * own.halfWidth
	local bx, bz = r.x + rx * own.halfWidth, r.z + rz * own.halfWidth
	-- e's box axes.
	local erx, erz = RegimentSim.right(box.facing)
	local efx, efz = RegimentSim.forward(box.facing)
	local function toBox(px: number, pz: number): number
		local dx, dz = px - box.cx, pz - box.cz
		local u = math.max(math.abs(dx * erx + dz * erz) - box.halfWidth, 0)
		local v = math.max(math.abs(dx * efx + dz * efz) - box.halfDepth, 0)
		return math.sqrt(u * u + v * v)
	end
	local sx, sz = bx - ax, bz - az
	local len2 = math.max(sx * sx + sz * sz, 1e-9)
	local function toSegment(px: number, pz: number): number
		local t = math.clamp(((px - ax) * sx + (pz - az) * sz) / len2, 0, 1)
		return RegimentSim.distance(px, pz, ax + sx * t, az + sz * t)
	end
	local best = math.min(toBox(ax, az), toBox(bx, bz), toBox(r.x, r.z))
	for _, cu in { -1, 1 } do
		for _, cv in { -1, 1 } do
			local cx = box.cx + erx * box.halfWidth * cu + efx * box.halfDepth * cv
			local cz = box.cz + erz * box.halfWidth * cu + efz * box.halfDepth * cv
			best = math.min(best, toSegment(cx, cz))
		end
	end
	return best
end

-- Nearest visible enemy within maxRange of r (range by man) whose center passes `accept` (nil: any
-- angle).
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
			local d = Targeting.reach(r, e)
			if d <= maxRange and d < bestDist and (accept == nil or accept(cx, cz)) then
				if Targeting.sight(state, r, e) ~= "blocked" then
					best, bestDist = e, d
				end
			end
		end
	end
	return best
end

-- Does the player's pick still stand? Only while that enemy regiment is on the field: a Broken one
-- keeps the pick (it may rally), a dead or Spent one ends it.
function Targeting.stillPicked(r: Regiment, e: Regiment?): boolean
	return e ~= nil and e.side ~= r.side and RegimentSim.isAlive(e) and e.moraleState ~= "Spent"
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
	if
		e == nil
		or e.side == r.side
		or not Targeting.canBeTargeted(e)
		or Targeting.inFriendlyMelee(state, r.side, e)
	then
		return false
	end
	return Targeting.reach(r, e) <= maxRange and Targeting.sight(state, r, e) ~= "blocked"
end

-- How many of r's firing men bear on e's centre (the tie-break in 7B.2).
local function filesReaching(state: BattleState, r: Regiment, e: Regiment): number
	local cx, cz = RegimentSim.center(e)
	return #Arcs.bearing(
		RegimentSim.worldPositions(r),
		Arcs.firingSlots(r, state.balance),
		r.facing,
		cx,
		cz,
		Arcs.manHalfAngle(r, state.balance)
	)
end

-- Weaker first: Shaken before Steady, then lower strength.
local function weakness(e: Regiment): number
	return (if e.moraleState == "Shaken" then 0 else 1000) + e.strength
end

--[[
	Keeps or picks the infantry target for this tick (sets r.targetId). Priority (7B.2):
	  1 the assigned target (Target order), while reachable; kept, not dropped, while it is not
	  2 an enemy charging this regiment within 80 studs
	  3 the current target, kept until it leaves range or sight, breaks, dies, or stays out of the
	    arc for 3 s, or is beyond effective range while another in the arc is within it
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

	-- 1 Assigned (the player's pick, Dec 24: "select which unit to focus fire on ... instead of it
	-- being closer all the time"). The pick stays until that regiment is gone (dead, spent or
	-- replaced) or the player picks again; while it is out of range or sight the men shoot whoever
	-- the rules below choose, and go back to the pick as soon as they can reach it.
	local assigned = byId(state, r.assignedTargetId)
	if r.assignedTargetId ~= nil and not Targeting.stillPicked(r, assigned) then
		r.assignedTargetId = nil
		assigned = nil
	end
	if assigned and Targeting.inFriendlyMelee(state, r.side, assigned) then
		return settle(nil) -- keep the order, but hold while friends are fighting it
	end
	if assigned and reachable(state, r, assigned, maxRange) then
		return settle(assigned)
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
		-- Dec 24: a sticky target beyond effective range gives way to an enemy in the arc within it
		-- (a regiment stood loaded, aiming at one 190 studs off, with another at 100).
		local effective = balance.weapons[r.weapon].effectiveRange
		local outranged = false
		if Targeting.reach(r, cur) > effective then
			for _, e in state.regiments do
				if e ~= cur and reachable(state, r, e, effective) and arc(e) then
					outranged = true
					break
				end
			end
		end
		if not graceOver and not outranged then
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

-- Loose order picks targets over a wide arc, but its men bear on a narrower cone: is `e` in between,
-- where hardly a man can fire? Then the regiment turns to it as if it were out of the arc (Dec 24).
function Targeting.beyondCone(r: Regiment, e: Regiment, balance: SimTypes.Balance): boolean
	if r.formation ~= "Loose" then
		return false
	end
	local cx, cz = RegimentSim.center(e)
	local off = RegimentSim.angleDiff(RegimentSim.headingTo(r.x, r.z, cx, cz), r.facing)
	return math.abs(off) > Arcs.manHalfAngle(r, balance)
end

-- Auto-face (7B.1): turn toward `toward` (the target outside the arc), or the nearest visible enemy.
function Targeting.autoFace(state: BattleState, r: Regiment, maxRange: number, dt: number, toward: Regiment?)
	local balance = state.balance
	if r.holdFacing or r.facingKept or r.marching or r.move ~= nil then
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
