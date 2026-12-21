--!strict
--[[
	Fire: steps 5 and 6 of the tick (bible 7.1): infantry target selection and volleys, then artillery.
	Deaths, morale and tickets are applied here through Battle's callbacks so the order of effects is
	the same every run (arrays only, regiments in id order, guns in gun order).

	Target selection (7B.2, first pass): keep the current target while it is alive, not Broken or
	Spent, in range and inside the arc; otherwise take the nearest such enemy. Assigned targets,
	charging enemies and the 3 s arc grace come with Charge and the HUD.
	Auto-fire starts at the weapon's effective range (150 musket); "Fire now" allows max range.
]]

local Arcs = require("./Arcs")
local Combat = require("./Combat")
local Morale = require("./Morale")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Fire = {}

export type Hooks = {
	-- Applies victims from `attacker` to `target` and the morale loss; returns kills.
	applyHits: (
		state: BattleState,
		attacker: Regiment,
		target: Regiment,
		victims: { number },
		loss: Morale.FireLoss,
		dirX: number,
		dirZ: number
	) -> number,
}

local function canBeTargeted(target: Regiment): boolean
	return target.moraleState ~= "Broken" and target.moraleState ~= "Spent" and RegimentSim.isAlive(target)
end

local function canFire(r: Regiment): boolean
	return r.role ~= "Cavalry" and r.moraleState ~= "Broken" and r.moraleState ~= "Spent" and r.strength > 0
end

-- Nearest valid enemy center inside the arc and within maxRange of (fromX, fromZ).
local function chooseTarget(
	state: BattleState,
	r: Regiment,
	maxRange: number,
	arcCheck: (number, number) -> boolean
): Regiment?
	local best: Regiment? = nil
	local bestDist = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and canBeTargeted(e) then
			local cx, cz = RegimentSim.center(e)
			local d = RegimentSim.distance(r.x, r.z, cx, cz)
			if d <= maxRange and d < bestDist and arcCheck(cx, cz) then
				best, bestDist = e, d
			end
		end
	end
	return best
end

local function byId(state: BattleState, id: number?): Regiment?
	if id == nil then
		return nil
	end
	for _, r in state.regiments do
		if r.id == id then
			return r
		end
	end
	return nil
end

function Fire.infantry(state: BattleState, dt: number, hooks: Hooks)
	local balance = state.balance
	for _, r in state.regiments do
		if r.role ~= "Artillery" and canFire(r) then
			r.reload = math.max(0, r.reload - dt)
			local weapon = balance.weapons[r.weapon]
			local function arc(px: number, pz: number): boolean
				return Arcs.inArc(r, px, pz, balance)
			end
			local target = byId(state, r.targetId)
			if target then
				local cx, cz = RegimentSim.center(target)
				local d = RegimentSim.distance(r.x, r.z, cx, cz)
				if not canBeTargeted(target) or d > weapon.maxRange or not arc(cx, cz) then
					target = nil
				end
			end
			target = target or chooseTarget(state, r, weapon.maxRange, arc)
			r.targetId = if target then target.id else nil

			if target and r.reload <= 0 and not r.holdFire and not r.marching then
				local cx, cz = RegimentSim.center(target)
				local d = RegimentSim.distance(r.x, r.z, cx, cz)
				if d <= weapon.effectiveRange or r.fireNow then
					local result = Combat.volley(r, target, state.rng, balance)
					local dirX, dirZ = (cx - r.x) / d, (cz - r.z) / d
					local crossfire = Morale.inCrossfire(target, r.id, dirX, dirZ, state.time, balance)
					local kills = hooks.applyHits(state, r, target, result.victims, {
						kills = #result.victims,
						band = result.band,
						crossfire = crossfire,
					}, dirX, dirZ)
					local event: SimTypes.Event = {
						kind = "Volley",
						from = r.id,
						to = target.id,
						hits = kills,
						shooters = result.shooters,
					}
					table.insert(state.events, event)
					local reload = weapon.reload
					if r.moraleState == "Shaken" then
						reload *= balance.volley.shakenReload
					end
					r.reload = reload
					r.fireNow = false
				end
			end
		end
	end
end

-- Gun k of an artillery regiment stands (k - (guns + 1) / 2) × 12 studs along its front.
function Fire.gunPosition(r: Regiment, k: number): (number, number)
	local guns = #r.gunReload
	return RegimentSim.toWorld(r, (k - (guns + 1) / 2) * 12, 0)
end

local function gunCrewed(r: Regiment, k: number): boolean
	for slot = 4 * k - 3, 4 * k do
		if r.alive[slot] then
			return true
		end
	end
	return false
end

function Fire.artillery(state: BattleState, dt: number, hooks: Hooks)
	local balance = state.balance
	local half = balance.arcs.gunHalfDeg * math.pi / 180
	for _, r in state.regiments do
		if r.role == "Artillery" and canFire(r) then
			for k = 1, #r.gunReload do
				r.gunReload[k] = math.max(0, r.gunReload[k] - dt)
				if r.gunReload[k] <= 0 and gunCrewed(r, k) and not r.holdFire and not r.marching then
					local gx, gz = Fire.gunPosition(r, k)
					local target = chooseTarget(
						state,
						r,
						balance.roundShot.range,
						function(px: number, pz: number): boolean
							local h = RegimentSim.headingTo(gx, gz, px, pz)
							return math.abs(RegimentSim.angleDiff(h, r.facing)) <= half
						end
					)
					if target then
						local shot = Combat.roundShot(gx, gz, target, state.rng, balance)
						if shot then
							local cx, cz = RegimentSim.center(target)
							local d = math.max(RegimentSim.distance(gx, gz, cx, cz), 1e-6)
							local kills = hooks.applyHits(state, r, target, shot.victims, {
								kills = #shot.victims,
								band = shot.band,
								artillery = true,
								raking = shot.raking,
							}, (cx - gx) / d, (cz - gz) / d)
							local event: SimTypes.Event = {
								kind = "RoundShot",
								from = r.id,
								to = target.id,
								hits = kills,
								raking = shot.raking,
							}
							table.insert(state.events, event)
						end
						r.gunReload[k] = balance.roundShot.interval
					end
				end
			end
		end
	end
end

return Fire
