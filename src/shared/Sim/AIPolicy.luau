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
	cavalryClearSince: number, -- last time an enemy horse was within the "leave square" range
	balance: Balance,
}

local function dist(a: Regiment, b: Regiment): number
	local ax, az = RegimentSim.center(a)
	local bx, bz = RegimentSim.center(b)
	return RegimentSim.distance(ax, az, bx, bz)
end

-- Is this enemy horse a threat: close, and charging us or facing us?
function AIPolicy.cavalryThreat(r: Regiment, e: Regiment, balance: Balance): boolean
	if e.role ~= "Cavalry" or e.moraleState == "Broken" then
		return false
	end
	-- Horse already charging us: seen from as far as it charges, so there may be time to form.
	if e.charging and e.chargeTargetId == r.id then
		return true
	end
	-- Otherwise by the nearest man: a horse waiting off the line's end is as near as one in front.
	if Charge.gap(e, r) > balance.ai.squareRange then
		return false
	end
	-- Working round onto our flank or rear: no need to wait until it turns in.
	-- (Forming takes 6 s and a charge gets there in 3, so it has to be seen coming.)
	local cx, cz = RegimentSim.center(r)
	local bearing = RegimentSim.headingTo(cx, cz, e.x, e.z)
	if math.abs(RegimentSim.angleDiff(bearing, r.facing)) > math.rad(balance.ai.squareFlankDeg) then
		return true
	end
	local h = RegimentSim.headingTo(e.x, e.z, r.x, r.z)
	return math.abs(RegimentSim.angleDiff(h, e.facing)) <= math.rad(balance.ai.facingDeg)
end

-- The best target in reach: closest × weakest, plus whoever is shooting at us. Returns it and its value.
function AIPolicy.bestTarget(ctx: Context): (Regiment?, number)
	local r, balance = ctx.r, ctx.balance
	local reach = if r.role == "Artillery"
		then balance.roundShot.range
		elseif r.role == "Cavalry" then balance.charge.cavalryRange
		else balance.weapons[r.weapon].maxRange
	local best: Regiment? = nil
	local bestValue = 0
	for _, e in ctx.enemies do
		local d = dist(r, e)
		if d <= reach and e.moraleState ~= "Broken" then
			local close = 1 - d / reach
			local weak = 1 - e.strength / math.max(e.startingStrength, 1)
			-- Answer whoever is shooting at us first (a line that splits its fire loses the duel).
			local threat = if e.targetId == r.id and e.role ~= "Cavalry" then ctx.balance.ai.returnFire else 0
			local value = 0.5 + 0.35 * close + 0.15 * weak + threat
			if value > bestValue then
				best, bestValue = e, value
			end
		end
	end
	return best, bestValue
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
			local c = ctx.balance.charge
			local enemy = ctx.contactStrength or 0
			-- (A handful fights it out, unless outnumbered: Dec 22, horse fought horse to 10 and 5 men.)
			local stays = r.strength <= c.horseRemnant and enemy <= r.strength
			return if not stays and enemy > c.horseFinishes * r.strength then 1.2 else 0, nil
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
		if not foot or r.formation == "Square" then
			return 0, nil
		end
		for _, e in ctx.enemies do
			if AIPolicy.cavalryThreat(r, e, ctx.balance) then
				return 1, e
			end
		end
		return 0, nil
	elseif action == "LeaveSquare" then
		if r.formation ~= "Square" then
			return 0, nil
		end
		return if ctx.now - ctx.cavalryClearSince >= ai.leaveSquareSeconds then 0.9 else 0, nil
	elseif action == "Charge" then
		if r.charge ~= nil or r.lockedSince ~= nil or ctx.inMelee or r.role == "Artillery" then
			return 0, nil
		end
		local c = ctx.balance.charge
		if r.stamina < ctx.balance.stamina.minRun then
			return 0, nil -- blown: no wind for the run
		end
		if r.role ~= "Cavalry" then
			-- Foot (item 19, same rules as a player's charge): a formed line within reach charges
			-- guns, a flank or rear, a regiment it outnumbers well, or one that has just fired close
			-- in. Never a square, never horse.
			if r.formation ~= "Line" or r.formingTo ~= nil or r.strength < 0.25 * r.startingStrength then
				return 0, nil
			end
			local best: Regiment? = nil
			local bestScore = 0
			for _, e in ctx.enemies do
				local gap = Charge.gap(r, e)
				-- Within reach, or close enough to march into reach first (AIPlanner closes in).
				-- Never into a regiment twice its size (guns aside).
				local outmatched = e.role ~= "Artillery" and r.strength < 0.5 * e.strength
				if
					gap <= c.infantryRange + c.aiCloseIn
					and e.formation ~= "Square"
					and e.role ~= "Cavalry"
					and not outmatched
				then
					local inReach = gap <= c.infantryRange
					local band = Arcs.band(e, r.x, r.z, ctx.balance)
					local s = 0
					-- (Above standing and firing, EngageTarget's best is about 0.85 after its weight.)
					if e.role == "Artillery" then
						s = 1.1
					elseif band ~= "Front" and gap <= c.aiFlankWithin then
						s = 1.05 -- a flank or rear, close enough that it can't turn to meet it
					elseif e.strength <= c.aiOutnumber * r.strength then
						s = 1.0
					end
					-- (Until Dec 22 it also charged any line that had just fired close in: with a 20 s
					-- reload that was nearly always, and musketry did under a fifth of the killing.)
					if s > 0 and not inReach and c.aiCloseIn <= 0 then
						s = 0
					end
					if s > bestScore then
						best, bestScore = e, s
					end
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
				local s = HorsePlan.opening(r, e, ctx.friends or {}, ctx.slot, ctx.now, ctx.balance)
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
