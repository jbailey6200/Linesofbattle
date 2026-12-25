--!strict
--[[
	Artillery: step 6 of the tick (bible 7.4, 7B.5, 7B.15, 7B.23). Each crewed gun fires on its own:
	round shot every 15 s (30 to 400 studs), switching to canister inside 120 studs with a clear
	line (a reverse slope stops canister: the ball still skips over), howitzer shells every 20 s (80 to 400 studs), inside the
	gun's ±30° arc. Sight is checked from each gun.

	- Only guns in action fire (Battery): not limbered, nor while limbering up or unlimbering.
	- A player says round shot or canister (r.shot, Jeremy Dec 24); told canister, the guns hold their
	  fire beyond its range. Bots' guns (no order) take canister inside its range by themselves.
	- A gun short of men loads slower (Battery.loadRate).
	- Round shot needs sight, except into a reverse slope (the target 10+ studs behind the crest that
	  hides it), where the ball mostly skips over: kill chance ×0.3. Dead ground can't be targeted.
	- Shells ignore sight; into dead ground they are ×0.7 accurate (kill chance), reverse slopes normal.
	- A gun 6+ studs above its target (a hill) reaches 20% further with 30% less aim error.
]]

local Arcs = require("./Arcs")
local Battery = require("./Battery")
local Combat = require("./Combat")
local Morale = require("./Morale")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Artillery = {}

export type ApplyHits = (
	state: BattleState,
	attacker: Regiment,
	target: Regiment,
	victims: { number },
	loss: Morale.FireLoss,
	dirX: number,
	dirZ: number
) -> number

-- Gun k of a battery stands (k - (guns + 1) / 2) × 12 studs along its front.
function Artillery.gunPosition(r: Regiment, k: number): (number, number)
	return RegimentSim.toWorld(r, Battery.gunX(k, #r.gunReload), 0)
end

-- The load ordered: a person's guns take round shot until told otherwise; a bot's choose (nil).
function Artillery.shot(state: BattleState, r: Regiment): SimTypes.Shot?
	if r.shot == nil and state.isHuman ~= nil and state.isHuman(r.id) then
		return "round"
	end
	return r.shot
end

type Choice = { target: Regiment, killMult: number, range: number, errorMult: number }

-- Picks gun k's target: the assigned one if it can reach it, else the nearest in arc and range that
-- this gun type can reach, with its modifiers.
local function choose(state: BattleState, r: Regiment, k: number, gx: number, gz: number, shot: SimTypes.Shot?): Choice?
	local balance = state.balance
	local half = balance.arcs.gunHalfDeg * math.pi / 180
	local howitzer = r.gunType == "howitzer"
	local minRange = if howitzer then balance.shell.minRange else balance.roundShot.minRange
	local best: Choice? = nil
	local bestDist = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and Targeting.canBeTargeted(e) and not Targeting.inFriendlyMelee(state, r.side, e) then
			local cx, cz = RegimentSim.center(e)
			local d = RegimentSim.distance(gx, gz, cx, cz)
			local onHill = Targeting.ground(state, gx, gz) - Targeting.ground(state, cx, cz) >= balance.height.hill
			local range = balance.roundShot.range * (if onHill then balance.height.gunRange else 1)
			if shot == "canister" and not howitzer then
				range = balance.canister.range
			end
			local heading = RegimentSim.headingTo(gx, gz, cx, cz)
			local inArc = math.abs(RegimentSim.angleDiff(heading, r.facing)) <= half
			-- The Target order's regiment comes first whenever this gun can reach it (7B.2).
			local rank = if e.id == r.assignedTargetId then -1 else d
			if inArc and d >= minRange and d <= range and rank < bestDist then
				local result, reason, crest = Targeting.sightFrom(state, r, gx, gz, `gun{k}`, e)
				local reverseSlope = result == "blocked"
					and reason == "terrain"
					and crest >= balance.defilade.reverseSlopeBehind
				local killMult: number? = nil
				if howitzer then
					killMult = if result == "blocked" and not reverseSlope then balance.defilade.deadGroundShell else 1
				elseif result ~= "blocked" then
					killMult = 1
				elseif reverseSlope then
					killMult = balance.defilade.reverseSlopeBall
				end
				if shot == "canister" and not howitzer and killMult ~= nil and killMult < 1 then
					killMult = nil -- (canister needs a clear line)
				end
				if killMult ~= nil then
					best = {
						target = e,
						killMult = killMult,
						range = range,
						errorMult = if onHill then balance.height.gunAim else 1,
					}
					bestDist = rank
				end
			end
		end
	end
	return best
end

function Artillery.step(state: BattleState, dt: number, applyHits: ApplyHits)
	local balance = state.balance
	for _, r in state.regiments do
		local active = r.role == "Artillery"
			and r.strength > 0
			and r.moraleState ~= "Broken"
			and r.moraleState ~= "Spent"
		if active then
			-- A standing battery with no enemy in its arc slowly traverses toward the nearest one in
			-- range (Dec 22: the AI's guns stood facing the gap between the lines and never fired).
			-- (Hand to hand at the guns, nobody serves or turns them.)
			local ready = Battery.inAction(r) and not state.inMelee[r.id] and r.brawl == nil
			local turnTo = r.turnTo
			if turnTo ~= nil and ready then
				local diff = RegimentSim.angleDiff(turnTo, r.facing)
				local stepMax = balance.roundShot.traverseDegPerSec * math.pi / 180 * dt
				r.facing = (r.facing + math.clamp(diff, -stepMax, stepMax)) % (2 * math.pi)
				if math.abs(diff) <= stepMax then
					r.turnTo = nil
				end
			elseif ready and not r.holdFacing and not r.marching and r.move == nil then
				local enemy: Regiment? = nil
				for _, e in state.regiments do
					if e.id == r.assignedTargetId and e.side ~= r.side and Targeting.canBeTargeted(e) then
						enemy = e -- the Target order's comes first
					end
				end
				enemy = enemy or Targeting.nearest(state, r, balance.roundShot.range, nil)
				if enemy then
					local cx, cz = RegimentSim.center(enemy)
					local diff = RegimentSim.angleDiff(RegimentSim.headingTo(r.x, r.z, cx, cz), r.facing)
					if math.abs(diff) > balance.arcs.gunHalfDeg * math.pi / 180 * 0.5 then
						local stepMax = balance.roundShot.traverseDegPerSec * math.pi / 180 * dt
						r.facing = (r.facing + math.clamp(diff, -stepMax, stepMax)) % (2 * math.pi)
					end
				end
			end
			local shotKind = Artillery.shot(state, r)
			local full = math.ceil(r.startingStrength / #r.gunReload)
			local posts = Battery.posts(r.alive, r.startingStrength, #r.gunReload)
			for k = 1, #r.gunReload do
				local crew = Battery.crew(posts[k])
				if ready and not (r.marching or r.move ~= nil) then -- guns load standing, like muskets (Fire.luau)
					r.gunReload[k] = math.max(0, r.gunReload[k] - dt * Battery.loadRate(crew, full))
				end
				if ready and r.gunReload[k] <= 0 and crew > 0 and not r.holdFire and not r.marching then
					local gx, gz = Artillery.gunPosition(r, k)
					local choice = choose(state, r, k, gx, gz, shotKind)
					if choice then
						local target = choice.target
						local extra: Combat.ShotExtra =
							{ range = choice.range, errorMult = choice.errorMult, killMult = choice.killMult }
						local cx, cz = RegimentSim.center(target)
						local d = math.max(RegimentSim.distance(gx, gz, cx, cz), 1e-6)
						local dirX, dirZ = (cx - gx) / d, (cz - gz) / d
						if r.gunType == "howitzer" then
							local victims = Combat.shell(gx, gz, target, state.rng, balance, extra) or {}
							local band = Arcs.band(target, gx, gz, balance)
							local kills = applyHits(state, r, target, victims, {
								kills = #victims,
								band = band,
								artillery = true,
								cause = "shell",
							}, dirX, dirZ)
							local event: SimTypes.Event = { kind = "Shell", from = r.id, to = target.id, hits = kills }
							table.insert(state.events, event)
							r.gunReload[k] = balance.shell.reload * r.stats.reload
						elseif shotKind ~= "round" and d <= balance.canister.range and choice.killMult >= 1 then
							-- (Left to choose, a gun takes canister inside 120 studs with a clear line, 7B.15.)
							local blast = Combat.canister(gx, gz, target, state.rng, balance, extra)
							local kills = 0
							if blast then
								kills = applyHits(state, r, target, blast.victims, {
									kills = #blast.victims,
									band = blast.band,
									artillery = true,
									cause = "canister",
								}, dirX, dirZ)
							end
							local event: SimTypes.Event = {
								kind = "Canister",
								from = r.id,
								to = target.id,
								hits = kills,
								gx = gx,
								gz = gz,
								heading = math.atan2(dirX, dirZ),
							}
							table.insert(state.events, event)
							r.gunReload[k] = balance.roundShot.interval * r.stats.reload
						else
							local shot = Combat.roundShot(gx, gz, target, state.rng, balance, nil, extra)
							if shot then
								local kills = applyHits(state, r, target, shot.victims, {
									kills = #shot.victims,
									band = shot.band,
									artillery = true,
									raking = shot.raking,
									cause = "ball",
								}, dirX, dirZ)
								local event: SimTypes.Event = {
									kind = "RoundShot",
									from = r.id,
									to = target.id,
									hits = kills,
									raking = shot.raking,
									gx = gx,
									gz = gz,
									sx = shot.grazeX,
									sz = shot.grazeZ,
									heading = math.atan2(shot.dirX, shot.dirZ),
								}
								table.insert(state.events, event)
							end
							r.gunReload[k] = balance.roundShot.interval * r.stats.reload
						end
					end
				end
			end
		end
	end
end

return Artillery
