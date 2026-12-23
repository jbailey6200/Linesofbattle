--!strict
--[[
	AIPolicy (bible 7.8): the regiment utility scores. Pure: each action scores 0 to 1 from what the
	regiment sees (no fog of war, the same rules as players), and AIPlanner multiplies by the
	weights in Balance.ai and picks the best.
	M1 actions: HoldPosition, AdvanceToSlot, EngageTarget, FormSquare, LeaveSquare, Charge
	(cavalry), Withdraw. Refill, CounterBattery, Skirmish and HoldBehindCrest come with M2.
]]

local Arcs = require("./Arcs")
local Charge = require("./Charge")
local HorsePlan = require("./HorsePlan")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance

local AIPolicy = {}

export type Action =
	"HoldPosition"
	| "AdvanceToSlot"
	| "EngageTarget"
	| "FormSquare"
	| "LeaveSquare"
	| "Charge"
	| "Withdraw"

AIPolicy.ACTIONS = {
	"HoldPosition",
	"AdvanceToSlot",
	"EngageTarget",
	"FormSquare",
	"LeaveSquare",
	"Charge",
	"Withdraw",
} :: { Action }

export type Slot = { x: number, z: number, facing: number }

-- The pair's Odds band (docs/ai-decision-tree.md, step 1; HoldPlanner sets p.bands). nil counts as Even.
export type Band = "Ahead" | "Even" | "Behind" | "Swamped"

export type Context = {
	r: Regiment,
	now: number,
	slot: Slot?,
	enemies: { Regiment }, -- alive, not Spent, in id order
	friends: { Regiment }?, -- its own side, alive, not Spent, in id order (for the horse)
	inMelee: boolean,
	meleeSeconds: number?, -- how long it has been in this fight
	contactStrength: number?, -- men of the enemies in contact with it
	meleeHoldSeconds: number?, -- this regiment's own 6-10 s before it may give up a losing fight
	cavalryClearSince: number, -- last time an enemy horse was a threat to it (cavalryThreat)
	band: string?, -- its pair's Odds band (HoldPlanner's p.bands; nil: Even)
	balance: Balance,
	-- The pair (docs/ai-decision-tree.md, "Infantry, when fighting"). All optional: without them it
	-- fights as an Even regiment with no partner.
	band: Band?,
	pairTarget: Regiment?, -- the pair's shared target (HoldPlanner's p.pairTarget, or the partner's)
	partner: Regiment?, -- its partner foot regiment, alive
	partnerIsPlayer: boolean?, -- ... and a person commands it: it leads
	lastChargeAt: number?, -- when this regiment last began a charge
}

local function dist(a: Regiment, b: Regiment): number
	local ax, az = RegimentSim.center(a)
	local bx, bz = RegimentSim.center(b)
	return RegimentSim.distance(ax, az, bx, bz)
end

--[[
	Is this enemy horse a threat worth a square? (Dec 23: foot spent nearly a third of a match in
	square because horse hovered near, and stayed in it while any horse was within 150 studs.)
	Only a real one:
	- it is charging us;
	- it is riding at us: within ai.squareRange (by our nearest man) round on our flank or rear, or
	  within ai.squareFront (its charge's reach) from any side; a square watches every side out to
	  squareRange;
	- or it stands right on top of us (ai.squareClose), not already fighting us hand to hand.
	A horse standing off, riding past, or charging someone else is not, firefight or not.
]]
function AIPolicy.cavalryThreat(r: Regiment, e: Regiment, balance: Balance): boolean
	if e.role ~= "Cavalry" or e.moraleState == "Broken" or e.strength <= 0 then
		return false
	end
	if e.charging or e.charge then
		return (e.chargeTargetId or (e.charge and e.charge.targetId)) == r.id
	end
	local ai = balance.ai
	local gap, mx, mz = Charge.gap(e, r)
	if gap > ai.squareRange then
		return false
	end
	if gap <= ai.squareClose then
		return e.brawl == nil
	end
	-- Riding at us: where it is going next (its path's next point, or the end of its move) is
	-- within squareCloseDeg of our nearest man.
	local move = e.move
	if move == nil then
		return false
	end
	local path, i = e.path, e.pathIndex
	local wx, wz = move.x, move.z
	if path and path[i] then
		wx, wz = path[i].x, path[i].z
	end
	local going = RegimentSim.headingTo(e.x, e.z, wx, wz)
	local at = RegimentSim.headingTo(e.x, e.z, mx, mz)
	if math.abs(RegimentSim.angleDiff(going, at)) > math.rad(ai.squareCloseDeg) then
		return false
	end
	-- Really coming (Jeremy Dec 23, light infantry): its ride ends near us, not at a place short of us
	-- (a horse going to its waiting place 150 studs off that happens to face us is no threat).
	local dest = ai.squareDest
	if dest and RegimentSim.distance(move.x, move.z, mx, mz) > dest then
		return false
	end
	if r.formation == "Square" or r.formingTo == "Square" or gap <= ai.squareFront then
		return true
	end
	local cx, cz = RegimentSim.center(r)
	local bearing = RegimentSim.headingTo(cx, cz, e.x, e.z)
	return math.abs(RegimentSim.angleDiff(bearing, r.facing)) > math.rad(ai.squareFlankDeg)
end

-- Any enemy horse a threat to it now?
function AIPolicy.underThreat(r: Regiment, enemies: { Regiment }, balance: Balance): Regiment?
	for _, e in enemies do
		if AIPolicy.cavalryThreat(r, e, balance) then
			return e
		end
	end
	return nil
end

-- Is it an enemy square in musket range of this foot regiment (infantry line 2: fire at it)?
local function squareInRange(r: Regiment, e: Regiment, balance: Balance): boolean
	if not (e.formation == "Square" or e.formingTo == "Square") or e.moraleState == "Broken" then
		return false
	end
	if r.role ~= "Line" and r.role ~= "Light" then
		return false
	end
	return dist(r, e) <= balance.weapons[r.weapon].effectiveRange
end

-- Its partner's charge, while the partner is still more than keepFiringUntil from it (infantry
-- line 4): the target the partner is running at, and whether to keep firing at it (true) or leave it
-- (false: our men are nearly on it).
local function partnerCharge(ctx: Context): (number?, boolean)
	local q = ctx.partner
	if q == nil or q.strength <= 0 then
		return nil, false
	end
	local id = if q.charge then q.charge.targetId elseif q.charging then q.chargeTargetId else nil
	if id == nil then
		return nil, false
	end
	for _, e in ctx.enemies do
		if e.id == id then
			local gap = Charge.gap(q, e)
			return id, gap > ctx.balance.ai.foot.keepFiringUntil and q.lockedSince == nil and q.brawl == nil
		end
	end
	return id, false
end

--[[
	Who to shoot (infantry lines 2, 4, 6), closest × weakest plus:
	- an enemy square within musket range, first of all: packed, and it can barely fire back;
	- the target its charging partner runs at, until our men are keepFiringUntil from it; then not
	  at all (it switches to the next);
	- whoever is shooting at us (a line that splits its fire loses the duel);
	- then the pair's shared target, so the pair's fire lands on one regiment.
	Returns it and its value.
]]
function AIPolicy.bestTarget(ctx: Context): (Regiment?, number)
	local r, balance = ctx.r, ctx.balance
	local ai = balance.ai
	local reach = if r.role == "Artillery"
		then balance.roundShot.range
		elseif r.role == "Cavalry" then balance.charge.cavalryRange
		else balance.weapons[r.weapon].maxRange
	local chargedId, keep = partnerCharge(ctx)
	local shared = ctx.pairTarget
	local best: Regiment? = nil
	local bestValue = 0
	for _, e in ctx.enemies do
		local d = dist(r, e)
		if d <= reach and e.moraleState ~= "Broken" and not (e.id == chargedId and not keep) then
			local close = 1 - d / reach
			local weak = 1 - e.strength / math.max(e.startingStrength, 1)
			local threat = if e.targetId == r.id and e.role ~= "Cavalry" then ai.returnFire else 0
			local value = 0.5 + 0.35 * close + 0.15 * weak + threat
			if squareInRange(r, e, balance) then
				value += ai.foot.squareFire
			elseif e.id == chargedId then
				value += ai.foot.chargeFire
			elseif shared and e.id == shared.id then
				value += ai.foot.pairFire
			end
			if value > bestValue then
				best, bestValue = e, value
			end
		end
	end
	return best, bestValue
end

-- How close it stands to the enemy it fires at, by the pair's band (infantry line 5). Even: nil, the
-- line the general lays (0.8 of effective range, about 120 studs).
function AIPolicy.standOff(band: Band?, balance: Balance): number?
	local f = balance.ai.foot
	if band == "Ahead" then
		return f.standAhead
	elseif band == "Behind" or band == "Swamped" then
		return f.standBehind
	end
	return nil
end

--[[
	What a foot regiment may charge, by its pair's band (infantry line 3). Never a square, never horse,
	never into a regiment twice its size.
	- Ahead: guns, a flank or rear within flankWithin, or a regiment of chargeAheadShare of our men
	  or fewer.
	- Even: the same with chargeEvenShare.
	- Behind or Swamped: only guns within flankWithin.
	Returns its score (0: no).
]]
function AIPolicy.footChargeScore(r: Regiment, e: Regiment, band: Band?, balance: Balance): number
	local c, f = balance.charge, balance.ai.foot
	if e.formation == "Square" or e.formingTo == "Square" or e.role == "Cavalry" or e.strength <= 0 then
		return 0
	end
	if e.role ~= "Artillery" and r.strength < 0.5 * e.strength then
		return 0
	end
	local gap = Charge.gap(r, e)
	local b = band or "Even"
	-- Enemy light that comes too close is charged (or marched at, out of reach): it can't stand a
	-- charge (Jeremy Dec 23). Ahead or Even; Behind only one within flankWithin.
	local lightCharge = f.lightCharge
	if lightCharge and e.role == "Light" and r.role == "Line" and gap <= lightCharge then
		if b == "Ahead" or b == "Even" or gap <= f.flankWithin then
			return 1.1
		end
		return 0
	end
	if gap > c.infantryRange then
		return 0
	end
	-- (Above standing and firing, EngageTarget's best is about 0.85 after its weight.)
	if e.role == "Artillery" then
		return if b == "Behind" or b == "Swamped" then (if gap <= f.flankWithin then 1.1 else 0) else 1.1
	end
	if b == "Behind" or b == "Swamped" then
		return 0
	end
	if gap <= f.flankWithin and Arcs.band(e, r.x, r.z, balance) ~= "Front" then
		return 1.05 -- a flank or rear, close enough that it can't turn to meet it
	end
	local share = if b == "Ahead" then f.chargeAheadShare else f.chargeEvenShare
	if e.strength <= share * r.strength then
		return 1.0
	end
	return 0
end

local function slotDistance(ctx: Context): number
	local s = ctx.slot
	if s == nil then
		return 0
	end
	return RegimentSim.distance(ctx.r.x, ctx.r.z, s.x, s.z)
end

function AIPolicy.score(action: Action, ctx: Context): (number, Regiment?)
	local r, ai = ctx.r, ctx.balance.ai
	local foot = r.role == "Line" or r.role == "Light"
	local strengthShare = r.strength / math.max(r.startingStrength, 1)
	if action == "Withdraw" then
		if ai.withdrawOnLosses and strengthShare < ai.withdrawStrength and not ctx.inMelee then
			return 1, nil
		end
		-- Horse rides out of a fight after its own 6-10 s, winning or losing, to re-form and come
		-- again: it hits and goes, it doesn't stand and hack until one side is gone. It stays to
		-- finish an enemy it has all but beaten, and to the end when only a handful are left.
		-- (Not a withdrawal for its losses: those stay off, withdrawOnLosses.)
		-- Only touching an enemy, with no charge made: it gets clear at once.
		local stay = if r.brawl == nil then 0 else ctx.meleeHoldSeconds or 8
		if r.role == "Cavalry" and ctx.inMelee and (ctx.meleeSeconds or 0) >= stay then
			local h = HorsePlan.tune(ctx.balance)
			local enemy = ctx.contactStrength or 0
			-- (A handful fights it out, unless outnumbered: Dec 22, horse fought horse to 10 and 5 men.)
			local stays = r.strength <= h.lastMen and enemy <= r.strength
			return if not stays and enemy > h.finishUnder * r.strength then 1.2 else 0, nil
		end
		-- In hand to hand (Dec 22): it stays in the fight unless clearly losing (under half the
		-- enemy's men in the fight), and then only after its own 6-10 s.
		if
			ai.withdrawOnLosses
			and ctx.inMelee
			and (ctx.meleeSeconds or 0) >= (ctx.meleeHoldSeconds or 8)
			and r.strength < ai.meleeLosing * (ctx.contactStrength or 0)
		then
			return 1.2, nil
		end
		if r.role == "Artillery" then
			for _, e in ctx.enemies do
				if e.role == "Cavalry" and dist(r, e) <= ai.gunsFleeCavalry then
					return 1, nil
				end
			end
		end
		return 0, nil
	elseif action == "FormSquare" then
		-- (light infantry has no square: it falls back on its friends instead, HoldPlanner.lightPlace)
		if not foot or r.role == "Light" or r.formation == "Square" then
			return 0, nil
		end
		local e = AIPolicy.underThreat(r, ctx.enemies, ctx.balance)
		return if e then 1 else 0, e
	elseif action == "LeaveSquare" then
		if r.formation ~= "Square" then
			return 0, nil
		end
		-- (1.2: above standing and firing, which a square goes on doing. At 0.9 a square with an
		-- enemy in range never opened up again: Dec 23, squares of 40 s with no horse near.)
		return if ctx.now - ctx.cavalryClearSince >= ai.leaveSquareSeconds then 1.2 else 0, nil
	elseif action == "Charge" then
		-- (light infantry never charges: it shoots from afar and steps back)
		if r.charge ~= nil or r.lockedSince ~= nil or ctx.inMelee or r.role == "Artillery" or r.role == "Light" then
			return 0, nil
		end
		local c = ctx.balance.charge
		if r.stamina < ctx.balance.stamina.minRun then
			return 0, nil -- blown: no wind for the run
		end
		if r.role ~= "Cavalry" then
			-- Foot (infantry line 3): a formed line with wind, 30 s after its last charge, charges
			-- what its pair's band allows (footChargeScore).
			if r.formation ~= "Line" or r.formingTo ~= nil or r.strength < 0.25 * r.startingStrength then
				return 0, nil
			end
			local f = ctx.balance.ai.foot
			if r.stamina < f.chargeStamina or ctx.now - (ctx.lastChargeAt or -math.huge) < f.chargeCooldown then
				return 0, nil
			end
			-- Line 2 comes first: an enemy square in musket range is shot at, not left for a charge.
			for _, e in ctx.enemies do
				if squareInRange(r, e, ctx.balance) then
					return 0, nil
				end
			end
			-- With you as the partner: it charges when you charge, if its own band allows.
			local q = ctx.partner
			if ctx.partnerIsPlayer and q and (q.charge or q.charging) then
				local id = if q.charge then q.charge.targetId else q.chargeTargetId
				local b = ctx.band or "Even"
				for _, e in ctx.enemies do
					if
						e.id == id
						and (b == "Ahead" or b == "Even")
						and e.formation ~= "Square"
						and e.role ~= "Cavalry"
						and Charge.gap(r, e) <= c.infantryRange
					then
						return 1.05, e
					end
				end
			end
			-- One of a pair charges while the other fires: not within chargeCooldown of its partner's charge.
			if
				f.pairTakesTurns
				and q
				and not ctx.partnerIsPlayer
				and ctx.now - (q.chargeStartedAt or -math.huge) < f.chargeCooldown
			then
				return 0, nil
			end
			local best: Regiment? = nil
			local bestScore = 0
			for _, e in ctx.enemies do
				local s = AIPolicy.footChargeScore(r, e, ctx.band, ctx.balance)
				if s > bestScore then
					best, bestScore = e, s
				end
			end
			return bestScore, best
		end
		-- Horse charges openings, and enemy horse only to keep it off our foot (HorsePlan).
		local best: Regiment? = nil
		local bestScore = 0
		for _, e in ctx.enemies do
			local d = Charge.gap(r, e)
			if d >= c.cavalryMinRunup and d <= c.cavalryRange then
				local s =
					HorsePlan.opening(r, e, ctx.friends or {}, ctx.slot, ctx.now, ctx.balance, ctx.band, ctx.enemies)
				if s > bestScore then
					best, bestScore = e, s
				end
			end
		end
		return bestScore, best
	elseif action == "EngageTarget" then
		if r.role == "Cavalry" then
			return 0, nil
		end
		local target, value = AIPolicy.bestTarget(ctx)
		return value, target
	elseif r.formation == "Square" then
		return 0, nil -- a square stays put until LeaveSquare
	elseif action == "AdvanceToSlot" then
		return math.clamp((slotDistance(ctx) - ai.atSlot) / ai.advanceFull, 0, 1), nil
	elseif action == "HoldPosition" then
		return if slotDistance(ctx) <= ai.atSlot then 0.45 else 0.1, nil
	end
	return 0, nil
end

return AIPolicy
