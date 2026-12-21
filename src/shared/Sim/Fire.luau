--!strict
--[[
	Fire: steps 5 and 6 of the tick (bible 7.1): infantry volleys, then artillery. Deaths, morale and
	tickets are applied through Battle's hook so effects happen in the same order every run (arrays
	only, regiments in id order, guns in gun order).

	Infantry:
	- Auto-fire goes as soon as the regiment is loaded and its target is within effective range
	  (150 musket); "Fire now" allows max range. Hold fire keeps the target and stops auto volleys.
	- Fire by command (7B.21): holding, loaded for 5 s and with a target, "Fire now" starts "Make
	  ready" (0.8 s) and "Present" (0.6 s), then a full volley; within 50 studs it aims ×1.2 and costs
	  the target an extra -5 morale.
	- Every volley uses cover (7B.4), partial sight ×0.75 (7B.23) and smoke on the line (7B.6), and
	  leaves its own smoke cloud.
]]

local Combat = require("./Combat")
local Cover = require("./Cover")
local Morale = require("./Morale")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Smoke = require("./Smoke")
local Targeting = require("./Targeting")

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

local function canFire(r: Regiment): boolean
	return r.role ~= "Cavalry" and r.moraleState ~= "Broken" and r.moraleState ~= "Spent" and r.strength > 0
end

-- Is the regiment ready for fire by command right now?
function Fire.canCommand(state: BattleState, r: Regiment): boolean
	return r.holdFire
		and r.reload <= 0
		and r.loadedSince ~= nil
		and state.time - (r.loadedSince :: number) >= state.balance.command.holdSeconds
		and r.targetId ~= nil
end

-- Starts a fire-by-command volley (Make ready, Present, Fire). Returns false if not ready.
function Fire.command(state: BattleState, r: Regiment): boolean
	if not Fire.canCommand(state, r) or r.commandFireAt ~= nil then
		return false
	end
	local c = state.balance.command
	r.commandFireAt = state.time + c.makeReady + c.present
	return true
end

local function volley(state: BattleState, r: Regiment, target: Regiment, commanded: boolean, hooks: Hooks)
	local balance = state.balance
	local cx, cz = RegimentSim.center(target)
	local d = math.max(RegimentSim.distance(r.x, r.z, cx, cz), 1e-6)
	local close = commanded and d <= balance.command.closeRange
	local cover, coveredShare =
		Cover.forRegiment(state.grid, RegimentSim.worldPositions(target), target.startingStrength, r.x, r.z, balance)
	local partial = if Targeting.sight(state, r, target) == "partial" then balance.los.partialTaken else 1
	local smoke = Smoke.factor(state.clouds, r.x, r.z, cx, cz, balance)
	local result = Combat.volley(r, target, state.rng, balance, {
		cover = cover,
		defense = partial * smoke,
		offense = if close then balance.command.closeAim else 1,
	})
	local dirX, dirZ = (cx - r.x) / d, (cz - r.z) / d
	local kills = hooks.applyHits(state, r, target, result.victims, {
		kills = #result.victims,
		band = result.band,
		crossfire = Morale.inCrossfire(target, r.id, dirX, dirZ, state.time, balance),
		moraleMult = Cover.moraleMult(coveredShare, balance),
		extra = if close then balance.command.closeMorale else nil,
	}, dirX, dirZ)
	local event: SimTypes.Event = {
		kind = "Volley",
		from = r.id,
		to = target.id,
		hits = kills,
		shooters = result.shooters,
	}
	table.insert(state.events, event)

	local width = math.ceil(r.strength / 2) * 2.5
	Smoke.add(state.clouds, r.x, r.z, r.facing, width, state.time, state.weather, balance)
	local reload = balance.weapons[r.weapon].reload
	if r.moraleState == "Shaken" then
		reload *= balance.volley.shakenReload
	end
	r.reload = reload
	r.fireNow = false
	r.loadedSince = nil
end

function Fire.infantry(state: BattleState, dt: number, hooks: Hooks)
	local balance = state.balance
	for _, r in state.regiments do
		if r.role ~= "Artillery" and canFire(r) then
			r.reload = math.max(0, r.reload - dt)
			if r.reload <= 0 and r.holdFire then
				r.loadedSince = r.loadedSince or state.time
			elseif not r.holdFire then
				r.loadedSince = nil
			end

			local weapon = balance.weapons[r.weapon]
			local found, inArc = Targeting.update(state, r, weapon.maxRange)
			if not inArc then
				Targeting.autoFace(state, r, weapon.maxRange, dt, found)
			end
			local target = if inArc then found else nil

			if r.commandFireAt ~= nil and state.time >= (r.commandFireAt :: number) then
				r.commandFireAt = nil
				if target then
					volley(state, r, target, true, hooks)
				end
			elseif target and r.reload <= 0 and not r.holdFire and not r.marching then
				local cx, cz = RegimentSim.center(target)
				if RegimentSim.distance(r.x, r.z, cx, cz) <= weapon.effectiveRange or r.fireNow then
					volley(state, r, target, false, hooks)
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
					local target = Targeting.nearest(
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
