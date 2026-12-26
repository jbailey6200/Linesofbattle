--!strict
--[[
	Orders: step 1 of the tick (bible 7.1, 7B.18, 8.7). At most one order of each kind per regiment
	per tick; extras wait for the next tick. Broken and Spent regiments ignore orders.
	- Move: with append (Ctrl / "+ waypoint") it joins the queue, up to 3 waypoints, which run one
	  after another; without it, it replaces the queue. A move with a facing near a hedge or wall lines
	  up on it (7B.4). Any new move or a charge ends Follow.
	- Charge (7B.10): at the given target, or the nearest enemy in the arc; touching an enemy, at him.
	- Follow (8.7): the regiment follows its officer's checked position, which the server feeds each
	  tick with Battle.setFollowPoint; it re-plans at most once a second. Any other movement order
	  ends it.
	- Guns (Battery): a move limbers them up first; one of a few studs with a facing only turns them.
	- Halt also recalls a charge or a pursuit and clears the waypoints.
	- Locked into a charge (item 19): orders wait (the last is given when the lock ends); a move
	  away from the fight goes ahead after 3 s of fighting.
]]

local Battery = require("./Battery")
local BrawlSim = require("./BrawlSim")
local Charge = require("./Charge")
local Cover = require("./Cover")
local Disorder = require("./Disorder")
local Fire = require("./Fire")
local Formations = require("./Formations")
local Melee = require("./Melee")
local Men = require("./Men")
local Morale = require("./Morale")
local Movement = require("./Movement")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local SpawnZone = require("./SpawnZone")
local Stakes = require("./Stakes")
local Stamina = require("./Stamina")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Orders = {}

Orders.MAX_WAYPOINTS = 3
Orders.CLEAR = 60 -- studs: a move this long out of a brawl is pulling out, whichever way it goes

export type Order =
	{
		kind: "Move",
		x: number,
		z: number,
		facing: number?,
		append: boolean?,
		files: number?,
		keepFacing: boolean?,
		spacing: number?,
	}
	| { kind: "Halt" }
	| { kind: "FireMode", holdFire: boolean }
	| { kind: "Pace", run: boolean } -- walk (the default) or run (Stamina)
	| { kind: "FireNow" }
	| { kind: "Target", targetId: number? }
	| { kind: "Formation", formation: SimTypes.SimFormation }
	| { kind: "HoldFacing", on: boolean }
	| { kind: "Shot", shot: SimTypes.Shot? } -- guns: what to load (nil: they choose by range)
	| { kind: "Charge", targetId: number? }
	| { kind: "Follow", on: boolean? }
	| { kind: "AutoCountercharge", on: boolean }
	| { kind: "Stakes", on: boolean } -- light infantry: plant the row, or take it up

local function byId(state: BattleState, id: number): Regiment?
	for _, r in state.regiments do
		if r.id == id then
			return r
		end
	end
	return nil
end

local function startMove(state: BattleState, r: Regiment, x: number, z: number, facing: number?)
	if facing ~= nil then
		local sx, sz, sf = Cover.snap(state.grid, x, z, facing, state.balance)
		x, z, facing = sx, sz, sf
		r.lastFacingOrderAt = state.time
		-- Moving like people (Jeremy Dec 21): a short adjustment is made facing the new front; a
		-- longer move turns and marches forwards (Movement) and takes the new facing on arrival.
		-- A reversal is an about-face: the rear rank becomes the front, so the front moves to where
		-- the rear was, and that much is no move at all.
		local reversed = math.abs(RegimentSim.angleDiff(facing, r.facing)) > math.rad(135)
		local depth = 0
		if reversed then
			depth = (math.ceil(r.strength / math.max(RegimentSim.liveFiles(r), 1)) - 1)
				* Formations.rankStep(r.formation, r.spacing)
				* (if r.role == "Cavalry" then Formations.CAVALRY_RANKS else 1)
		end
		local near = state.balance.movement.shortMove + (if r.role == "Cavalry" then depth else 0)
		local far = RegimentSim.distance(r.x, r.z, x, z) > near
		if r.formation ~= "Column" and r.formation ~= "Limbered" and not far then
			-- No wheeling (Jeremy Dec 21): each man turns where he stands.
			if reversed then
				local fx, fz = RegimentSim.forward(r.facing)
				r.x -= fx * depth
				r.z -= fz * depth
			end
			-- The men face round on the spot (Locomotion): no volley until they have (Dec 23).
			local turn = math.abs(RegimentSim.angleDiff(facing, r.facing))
			if turn > math.rad(20) then
				r.settleUntil = state.time + state.balance.movement.aboutFaceSeconds * turn / math.pi
			end
			r.facing = facing
			if reversed then
				-- Everyone turns where he stands and takes the nearest spot in the new front, as the
				-- clients draw it (Dec 23: the Sim's foot walked through the block to the mirrored
				-- spot, 5 s and more; horses already did this).
				Men.aboutFace(r)
			end
		end
	end
	x, z = SpawnZone.goal(state, r.side, x, z)
	Movement.order(r, x, z, facing, SpawnZone.grid(state, r.side), state.balance)
end

-- Is (x, z) away from every enemy r is in contact with?
function Orders.awayFromContact(state: BattleState, r: Regiment, x: number, z: number): boolean
	for _, e in state.regiments do
		if e.side ~= r.side and RegimentSim.isAlive(e) and Melee.inContact(e, r, state.balance) then
			local ex, ez = RegimentSim.center(e)
			if (x - r.x) * (ex - r.x) + (z - r.z) * (ez - r.z) > 0 then
				return false
			end
		end
	end
	return true
end

-- An ordered withdrawal from melee (7B.11): every enemy in contact gets one free strike, the
-- regiment loses 10 morale (cavalry 5) and is disordered (7B.9). Contact then doesn't stop it.
function Orders.withdraw(state: BattleState, r: Regiment, applyHits: Melee.ApplyHits)
	local m = state.balance.melee
	for _, e in state.regiments do
		if e.side ~= r.side and RegimentSim.isAlive(e) and Melee.inContact(e, r, state.balance) then
			Melee.strike(state, e, r, applyHits)
		end
	end
	Morale.apply(r, m.withdrawMorale * (if r.role == "Cavalry" then 0.5 else 1), state.time)
	Disorder.set(r, state.time, m.withdrawDisorder)
	r.withdrawing = true
end

-- Locked into a charge (item 19): orders wait, except falling back away from the fight once it
-- has lasted pullBackAfter seconds. Returns true if the order goes ahead now.
function Orders.allowedWhileLocked(state: BattleState, r: Regiment, order: Order): boolean
	if r.lockedSince == nil then
		return true
	end
	if order.kind == "Move" then
		local fighting = r.fightingSince
		return fighting ~= nil
			and state.time - fighting >= state.balance.charge.pullBackAfter
			-- (Man to man both sides are mixed up and there is no "away": any place well clear of it.)
			and (
				Orders.awayFromContact(state, r, order.x, order.z)
				or (r.brawl ~= nil and RegimentSim.distance(r.x, r.z, order.x, order.z) >= Orders.CLEAR)
			)
	end
	return false
end

-- Guns in action don't move: "must limber first" (Jeremy Dec 24; they used to limber up by themselves).
-- A move that only turns them where they stand is all right.
function Orders.mustLimber(r: Regiment, order: Order, balance: SimTypes.Balance): boolean
	if r.formation ~= "Unlimbered" then
		return false
	elseif order.kind == "Follow" then
		return order.on ~= false and not r.following
	elseif order.kind ~= "Move" then
		return false
	end
	return order.facing == nil
		or order.append == true
		or RegimentSim.distance(r.x, r.z, order.x, order.z) > balance.artillery.turnOnly
end

local function apply(state: BattleState, r: Regiment, order: Order, applyHits: Melee.ApplyHits)
	if not Orders.allowedWhileLocked(state, r, order) then
		r.heldOrder = order -- the last one given waits for the lock to end
		local held: SimTypes.Event = { kind = "Charge", regiment = r.id, target = 0, what = "held" }
		table.insert(state.events, held)
		return
	end
	if Orders.mustLimber(r, order, state.balance) then
		return
	end
	if order.kind == "Move" then
		r.following = false
		if r.brawl then
			-- Falling back out of a brawl (after 3 s of it): parting blows on the men who turn away
			-- next to an enemy, then the block stands where the men are and marches off; the men run
			-- to their places.
			BrawlSim.partingBlows(state, r, applyHits)
			BrawlSim.leave(r, false)
			Disorder.set(r, state.time, state.balance.melee.withdrawDisorder)
			r.withdrawing = true
		end
		if r.charge then
			Charge.cancel(r)
		end
		-- Leaving melee by order: a plain move, or a first waypoint (an append with nothing queued),
		-- that goes away from every enemy in contact. A move toward one is no withdrawal: contact
		-- stops it (Battle's stopAt) and the fight goes on.
		local first = not order.append or (r.move == nil and #r.waypoints == 0)
		if
			state.inMelee[r.id]
			and not r.withdrawing
			and first
			and Orders.awayFromContact(state, r, order.x, order.z)
		then
			Orders.withdraw(state, r, applyHits)
		end
		if order.keepFacing then
			-- A player's dragged or clicked line keeps its facing until the next order: no turning
			-- back toward the nearest enemy (Jeremy Dec 21, like Bannerlord). AI orders don't set it.
			r.facingKept = true
		end
		if Battery.is(r.formation) then
			local studs = RegimentSim.distance(r.x, r.z, order.x, order.z)
			if
				r.formation == "Unlimbered"
				and order.facing ~= nil
				and not order.append
				and studs <= state.balance.artillery.turnOnly
			then
				r.turnTo = order.facing -- the guns are turned where they stand (Artillery)
				return
			end
			r.turnTo = nil
			if r.formingTo ~= nil then
				-- Limbering up: it goes when that is done (afterMovement takes up the waypoints).
				if not order.append then
					table.clear(r.waypoints)
				end
				if #r.waypoints < Orders.MAX_WAYPOINTS then
					table.insert(r.waypoints, { x = order.x, z = order.z, facing = order.facing })
				end
				return
			end
		end
		if order.files and not Formations.fixedShape(r.formation) and r.formingTo == nil then
			-- The dragged-out width: a line of that many files (2 = a column of twos), taken up on
			-- the move rather than as a standing 6 s change (Jeremy Dec 21).
			r.formation = Formations.openFor(r.role) -- light infantry stays Loose
			r.files = order.files
			r.ranks = math.ceil(math.max(r.strength, 1) / order.files) -- the depth to keep as men fall
			r.autoColumn = false
		end
		if order.spacing and not Formations.fixedShape(r.formation) then
			-- Open order from the drag's wheel (item 10); it stays until the next drag.
			r.spacing = math.clamp(order.spacing, 1, Formations.MAX_SPACING)
		end
		if order.append and (r.move ~= nil or #r.waypoints > 0) then
			if #r.waypoints < Orders.MAX_WAYPOINTS then
				table.insert(r.waypoints, { x = order.x, z = order.z, facing = order.facing })
			end
		else
			table.clear(r.waypoints)
			startMove(state, r, order.x, order.z, order.facing)
		end
		if r.withdrawing and r.move and r.role ~= "Cavalry" then
			-- (Horse turns and rides off: it can't back away, and at that pace it never got clear.)
			-- Fall back facing the enemy (no wheeling about through it); it turns at the end.
			r.move.slide = true
		end
	elseif order.kind == "Halt" then
		Movement.halt(r)
		table.clear(r.waypoints)
		r.following = false
		if r.charge then
			Charge.cancel(r)
		end
	elseif order.kind == "Charge" then
		if not state.deploying then
			Charge.start(state, r, order.targetId, applyHits)
		end
	elseif order.kind == "Follow" then
		r.following = if order.on == nil then not r.following else order.on
		if r.following then
			table.clear(r.waypoints)
		else
			Movement.halt(r)
		end
	elseif order.kind == "FireMode" then
		r.holdFire = order.holdFire
	elseif order.kind == "Pace" then
		Stamina.order(r, order.run, state.balance)
	elseif order.kind == "FireNow" then
		-- Holding and loaded for 5 s: fire by command (7B.21). Otherwise fire at the next chance.
		if not Fire.command(state, r) then
			r.fireNow = true
			r.holdFire = false
		end
	elseif order.kind == "HoldFacing" then
		r.holdFacing = order.on
	elseif order.kind == "Stakes" then
		if r.lockedSince == nil and Stakes.order(r, order.on, state.time) then
			Movement.halt(r)
			table.clear(r.waypoints)
			r.following = false
		end
	elseif order.kind == "AutoCountercharge" then
		r.autoCountercharge = order.on
	elseif order.kind == "Shot" then
		if r.role == "Artillery" and r.shot ~= order.shot then
			r.shot = order.shot
			-- A gun already loaded (or nearly) has its charge drawn first.
			for k, left in r.gunReload do
				r.gunReload[k] = math.max(left, state.balance.artillery.swapSeconds)
			end
		end
	elseif order.kind == "Target" then
		if order.targetId == nil and r.assignedTargetId ~= nil then
			-- Clearing a pick (Dec 24) goes back to the nearest now, not to the pick kept as "current".
			r.targetId = nil
			r.outOfArcSince = nil
		end
		r.assignedTargetId = order.targetId
	elseif order.kind == "Formation" then
		-- 7B.19: a change takes time, standing still, and into or out of Square disordered; the
		-- new formation counts only once it is formed. Not while charging.
		local to = order.formation
		if Battery.is(to) or r.role == "Artillery" then
			if Battery.is(to) and r.role == "Artillery" and not Battery.fixed(r) then
				Movement.halt(r)
				table.clear(r.waypoints)
				r.following = false
				r.turnTo = nil
				Battery.change(state, r, to)
			end
			return
		end
		if r.charge ~= nil or to == (r.formingTo or r.formation) then
			return
		end
		if r.formingTo ~= nil then -- a new order mid-change starts over from the current formation
			r.formingTo, r.formingUntil = nil, nil
			if to == r.formation then
				return
			end
		end
		local seconds = Orders.formationSeconds(r.formation, to) * r.stats.discipline
		local square = to == "Square" or r.formation == "Square"
		Movement.halt(r)
		table.clear(r.waypoints)
		r.following = false
		r.autoColumn = false
		r.formingTo, r.formingUntil = to, state.time + seconds
		if square then
			Disorder.set(r, state.time, seconds)
		end
	end
end

-- 7B.19 change times (the Discipline skill comes with M2).
function Orders.formationSeconds(from: string, to: string): number
	if to == "Square" then
		return if from == "Column" then 8 else 6
	elseif from == "Square" then
		return 5
	end
	return 6 -- Line <-> Column, Line <-> Wedge
end

-- Finishes a formation change whose time is up (tick step 1).
function Orders.updateFormation(state: BattleState, r: Regiment)
	local to = r.formingTo
	if to ~= nil and state.time >= (r.formingUntil or 0) then
		r.formation = to
		if not Battery.is(to) then -- (a battery's files are its guns)
			r.files = Formations.defaultFiles(to, r.startingStrength)
		end
		r.ranks = nil
		r.formingTo, r.formingUntil = nil, nil
	end
end

function Orders.apply(state: BattleState, applyHits: Melee.ApplyHits)
	local seen: { [string]: boolean } = {}
	local later = {}
	for _, queued in state.orders do
		local key = `{queued.regimentId}:{queued.kind}`
		local r = byId(state, queued.regimentId)
		if seen[key] then
			table.insert(later, queued)
		elseif r and r.moraleState ~= "Broken" and r.moraleState ~= "Spent" then
			seen[key] = true
			apply(state, r, queued.order, applyHits)
		end
	end
	state.orders = later
end

-- After movement: start the next waypoint, and keep a following regiment on its officer.
function Orders.afterMovement(state: BattleState, r: Regiment)
	if r.move == nil and #r.waypoints > 0 and r.charge == nil then
		local nextMove = table.remove(r.waypoints, 1) :: SimTypes.MoveOrder
		startMove(state, r, nextMove.x, nextMove.z, nextMove.facing)
	end
	if not r.following then
		r.followMarching = nil
	end
	if r.following and r.followX and r.followZ and r.charge == nil then
		local f = state.balance.follow
		-- The officer walks at the rear (OfficerRules.commandPoint: 4 studs behind the ranks), so
		-- the regiment aims to put that spot on him, not its front rank.
		local box = Targeting.footprint(r)
		local fx, fz = RegimentSim.forward(r.facing)
		local back = box.halfDepth + 4
		local tx = r.followX + (r.x - (box.cx - fx * back))
		local tz = r.followZ + (r.z - (box.cz - fz * back))
		-- Far off and behind or beside the line (Jeremy: "if I run off the other direction, they
		-- should turn their backs"): it turns and marches after him, front rank stopping a few studs
		-- short of him, until it has caught up. Near, it drifts after him keeping its facing.
		local toOfficer = RegimentSim.distance(r.x, r.z, r.followX, r.followZ)
		local heading = RegimentSim.headingTo(r.x, r.z, r.followX, r.followZ)
		local off = math.abs(RegimentSim.angleDiff(heading, r.facing))
		if toOfficer > f.turnDistance and off > math.rad(f.turnAngleDeg) then
			r.followMarching = true
		elseif toOfficer <= box.halfDepth + 4 + f.minGap then
			r.followMarching = nil
		end
		if r.followMarching then
			local hx, hz = RegimentSim.forward(heading)
			tx = r.followX - hx * (box.halfDepth + 4)
			tz = r.followZ - hz * (box.halfDepth + 4)
		end
		local far = RegimentSim.distance(r.x, r.z, tx, tz) > f.minGap
		if far and state.time - r.followPlannedAt >= f.replanSeconds then
			r.followPlannedAt = state.time
			tx, tz = SpawnZone.goal(state, r.side, tx, tz)
			Movement.order(r, tx, tz, nil, SpawnZone.grid(state, r.side), state.balance)
			if r.move then
				if r.followMarching or r.formation == "Limbered" then
					r.move.marchForward = true
					r.move.facing = nil -- keeps facing the way it marched after him
				else
					r.move.slide = true
					r.move.marchForward = nil
				end
			end
		end
	end
end

return Orders
