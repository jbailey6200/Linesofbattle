--!strict
--[[
	Morale (bible 7.5, 7B.23 crossfire)
	0..100, starts at 100. Losses: casualties (-60 over the whole regiment, so casualties alone stop
	at 40), a mass volley (12%+ of the regiment at once, -8), flank -12, rear -20, cavalry charge -15
	(square -3), artillery -1.5 per death or -4 per raking ball, a friend within 100 studs breaking -10.
	Flank, rear, charge and crossfire shocks fire at most once per attacker per 10 s. One volley costs
	at most 30 in all. Crossfire (shots from directions 60°+ apart) scales fire losses by 1.25.

	States: Shaken < 60, Broken < 25. A Broken regiment rallies to 45 (Shaken) after 8 s with no enemy
	within 120 studs. The 3rd break, or strength under 15%, makes it Spent.
	Recovery: +1.5/s after 5 s without being fired on.
]]

local Disorder = require("./Disorder")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance

local Morale = {}

export type FireLoss = {
	kills: number,
	band: SimTypes.Band,
	artillery: boolean?,
	raking: boolean?,
	crossfire: boolean?,
	moraleMult: number?, -- cover: ×0.7 while half the men are covered (7B.4)
	extra: number?, -- fire by command within 50 studs: -5 (7B.21)
	cause: ("volley" | "ball" | "shell" | "canister" | "melee" | "charge")?, -- for the Death events (clients draw ball kills as ragdolls)
}

-- True if this attacker's shock of this kind may count now (and marks it).
local function cadenceAllows(
	regiment: Regiment,
	kind: string,
	attackerId: number,
	now: number,
	balance: Balance
): boolean
	local key = `{kind}:{attackerId}`
	local last = regiment.cadence[key]
	if last and now - last < balance.morale.cadence then
		return false
	end
	regiment.cadence[key] = now
	return true
end

-- Morale lost to one volley or ball, before it is applied. Capped at volleyMoraleMax.
function Morale.fireLoss(regiment: Regiment, attackerId: number, loss: FireLoss, now: number, balance: Balance): number
	local m = balance.morale
	local total = loss.kills * m.casualtyTotal / regiment.startingStrength
	if loss.artillery then
		total += if loss.raking then m.rakingBall else loss.kills * m.artilleryDeath
	elseif loss.kills >= m.massShare * regiment.startingStrength then
		total += m.massLoss
	end
	if loss.band == "Flank" and cadenceAllows(regiment, "flank", attackerId, now, balance) then
		total += m.flank
	elseif loss.band == "Rear" and cadenceAllows(regiment, "rear", attackerId, now, balance) then
		total += m.rear
	end
	if loss.crossfire then
		total *= m.crossfireMult
	end
	total = total * (loss.moraleMult or 1) + (loss.extra or 0)
	-- Disorder's ×1.2 (7B.9) comes before the 30-a-volley cap (7.5), so the cap always holds.
	total *= Disorder.morale(regiment, now, balance)
	return math.min(total, balance.clamps.volleyMoraleMax)
end

function Morale.apply(regiment: Regiment, amount: number, now: number)
	regiment.morale = math.max(0, regiment.morale - amount)
	regiment.lastUnderFireAt = now
end

-- Charged by cavalry (once per attacker per cadence window).
function Morale.charged(regiment: Regiment, attackerId: number, square: boolean, now: number, balance: Balance)
	if cadenceAllows(regiment, "charge", attackerId, now, balance) then
		Morale.apply(regiment, if square then balance.morale.cavalryChargeSquare else balance.morale.cavalryCharge, now)
	end
end

function Morale.neighbourBroke(regiment: Regiment, balance: Balance)
	regiment.morale = math.max(0, regiment.morale - balance.morale.neighbourBreak)
end

-- Remembers where fire came from, for crossfire. dir is the shot's unit direction.
function Morale.recordFire(
	regiment: Regiment,
	attackerId: number,
	dirX: number,
	dirZ: number,
	now: number,
	balance: Balance
)
	local keep = {}
	for _, f in regiment.recentFire do
		if now - f.at <= balance.morale.crossfireWindow and f.from ~= attackerId then
			table.insert(keep, f)
		end
	end
	table.insert(keep, { from = attackerId, dirX = dirX, dirZ = dirZ, at = now })
	regiment.recentFire = keep
end

-- In crossfire if another attacker fired recently from a direction 60°+ away from this one.
function Morale.inCrossfire(
	regiment: Regiment,
	attackerId: number,
	dirX: number,
	dirZ: number,
	now: number,
	balance: Balance
): boolean
	local limit = math.cos(balance.morale.crossfireMinDeg * math.pi / 180)
	for _, f in regiment.recentFire do
		if f.from ~= attackerId and now - f.at <= balance.morale.crossfireWindow then
			if f.dirX * dirX + f.dirZ * dirZ <= limit then
				return true
			end
		end
	end
	return false
end

--[[
	Per-tick update: recovery, rally and state. nearestEnemy is the distance to the closest living
	enemy (math.huge if none). Returns the new state if it changed.
]]
function Morale.update(
	regiment: Regiment,
	dt: number,
	now: number,
	nearestEnemy: number,
	balance: Balance
): SimTypes.MoraleState?
	local m = balance.morale
	local before = regiment.moraleState
	if before == "Spent" then
		return nil
	end
	if not m.enabled then
		-- Morale off: always Steady at full morale; Spent only when the last man is down.
		regiment.morale = m.start
		local state: SimTypes.MoraleState = if regiment.strength <= 0 then "Spent" else "Steady"
		regiment.moraleState = state
		return if state ~= before then state else nil
	end
	if regiment.strength < m.spentShare * regiment.startingStrength then
		regiment.moraleState = "Spent"
		return "Spent"
	end

	if before == "Broken" then
		if nearestEnemy > m.rallyClearRadius then
			regiment.clearSince = regiment.clearSince or now
			if now - (regiment.clearSince :: number) >= m.rallyClearTime then
				regiment.morale = m.rallyTo
				regiment.clearSince = nil
				regiment.moraleState = "Shaken"
				return "Shaken"
			end
		else
			regiment.clearSince = nil
		end
		return nil
	end

	if now - regiment.lastUnderFireAt >= m.recoveryDelay then
		regiment.morale = math.min(m.start, regiment.morale + m.recoveryPerSec * dt)
	end

	local state: SimTypes.MoraleState
	if regiment.morale < m.broken then
		regiment.breaks += 1
		state = if regiment.breaks >= m.maxBreaks then "Spent" else "Broken"
		regiment.clearSince = nil
	elseif regiment.morale < m.shaken then
		state = "Shaken"
	else
		state = "Steady"
	end
	regiment.moraleState = state
	return if state ~= before then state else nil
end

return Morale
