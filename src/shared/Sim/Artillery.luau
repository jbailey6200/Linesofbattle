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
	- Mortars throw over anything, but only at an enemy that they or any friendly regiment can see (Jeremy Dec 25:
	  "spotted by friendly units"): the one the player picked, else the closest.
	- A gun 6+ studs above its target (a hill) reaches 20% further with 30% less aim error.
]]

local Arcs = require("./Arcs")
local Battery = require("./Battery")
local Combat = require("./Combat")
local Men = require("./Men")
local Morale = require("./Morale")
local Ordnance = require("./Ordnance")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Artillery = {}

-- A bot's guns take canister inside this share of its reach: beyond it the balls are too few.
local CHOOSE_CANISTER = 0.5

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

-- Seconds a bomb is in the air over `d` studs, thrown at 45 degrees.
function Artillery.flight(d: number, balance: SimTypes.Balance): number
	return math.sqrt(2 * d / balance.mortar.gravity)
end

-- Throws a bomb at (tx, tz), give or take the aim error; it bursts there later (Artillery.burst).
local function lob(state: BattleState, r: Regiment, target: Regiment, gx: number, gz: number, errorMult: number)
	local m = Ordnance.of(r, state.balance).mortar
	local tx, tz = RegimentSim.center(target)
	local d = math.max(RegimentSim.distance(gx, gz, tx, tz), 1e-6)
	local fx, fz = (tx - gx) / d, (tz - gz) / d
	local err = math.tan(math.rad(m.errorDeg * errorMult)) * d
	local side, long = state.rng:range(-err, err), state.rng:range(-err, err)
	local bx, bz = tx + fz * side + fx * long, tz - fx * side + fz * long
	local flight = m.fuse + Artillery.flight(RegimentSim.distance(gx, gz, bx, bz), state.balance)
	local bombs = state.bombs or {}
	state.bombs = bombs
	table.insert(bombs, { from = r.id, x = gx, z = gz, at = state.time + flight, toX = bx, toZ = bz, gun = r.gun })
	local event: SimTypes.Event =
		{ kind = "Shell", from = r.id, to = target.id, hits = 0, gx = gx, gz = gz, bx = bx, bz = bz, flight = flight }
	table.insert(state.events, event)
end

type Near = { r: Regiment, slot: number, d: number }

-- A bomb comes down: every enemy regiment with men near it loses some, those nearest it first.
local function burst(state: BattleState, bomb: SimTypes.Bomb, applyHits: ApplyHits)
	local m = Ordnance.gun(bomb.gun, state.balance).mortar
	local by: Regiment? = nil
	for _, r in state.regiments do
		if r.id == bomb.from then
			by = r
		end
	end
	if by == nil then
		return
	end
	local near: { Near } = {}
	for _, e in state.regiments do
		if e.side ~= by.side and e.strength > 0 then
			local places = Men.positions(e)
			local horses = Combat.horses(e)
			for _, slot in RegimentSim.hittableSlots(e) do
				local p = places[slot]
				local d = Combat.reach(p, horses[slot], bomb.toX, bomb.toZ)
				if d <= m.radius then
					table.insert(near, { r = e, slot = slot, d = d })
				end
			end
		end
	end
	table.sort(near, function(a: Near, b: Near): boolean
		if a.d ~= b.d then
			return a.d < b.d
		end
		return if a.r.id == b.r.id then a.slot < b.slot else a.r.id < b.r.id
	end)
	local victims: { [Regiment]: { number } } = {}
	local killed = 0
	for _, c in near do
		if killed < m.maxKills and state.rng:next() < m.killNear + (m.killFar - m.killNear) * c.d / m.radius then
			victims[c.r] = victims[c.r] or {}
			table.insert(victims[c.r], c.slot)
			killed += 1
		end
	end
	for _, e in state.regiments do
		local list = victims[e]
		if list then
			local cx, cz = RegimentSim.center(e)
			local d = math.max(RegimentSim.distance(bomb.toX, bomb.toZ, cx, cz), 1e-6)
			applyHits(state, by, e, list, {
				kills = #list,
				band = Arcs.band(e, bomb.x, bomb.z, state.balance),
				artillery = true,
				cause = "shell",
			}, (cx - bomb.toX) / d, (cz - bomb.toZ) / d)
		end
	end
end

export type Mark = { target: Regiment, spotted: "own" | "friend", d: number }

-- The enemies a mortar battery can throw at once it faces them, closest first: in range and spotted.
function Artillery.marks(state: BattleState, r: Regiment): { Mark }
	local balance = state.balance
	local reach = Ordnance.of(r, balance).mortar.range
	local list: { Mark } = {}
	for _, e in state.regiments do
		if e.side ~= r.side and Targeting.canBeTargeted(e) and not Targeting.inFriendlyMelee(state, r.side, e) then
			local cx, cz = RegimentSim.center(e)
			local d = RegimentSim.distance(r.x, r.z, cx, cz)
			local high = Targeting.ground(state, r.x, r.z) - Targeting.ground(state, cx, cz) >= balance.height.hill
			if d >= balance.mortar.minRange and d <= reach * (if high then balance.height.gunRange else 1) then
				local spotted = Targeting.spotted(state, r, e)
				if spotted then
					table.insert(list, { target = e, spotted = spotted, d = d })
				end
			end
		end
	end
	table.sort(list, function(a: Mark, b: Mark): boolean
		return if a.d == b.d then a.target.id < b.target.id else a.d < b.d
	end)
	return list
end

type Choice = { target: Regiment, killMult: number, range: number, errorMult: number }

-- Picks gun k's target: the assigned one if it can reach it, else the nearest in arc and range that
-- this gun type can reach, with its modifiers.
local function choose(state: BattleState, r: Regiment, k: number, gx: number, gz: number, shot: SimTypes.Shot?): Choice?
	local balance = state.balance
	local half = balance.arcs.gunHalfDeg * math.pi / 180
	local own = Ordnance.of(r, balance)
	local howitzer = r.gunType == "howitzer"
	local mortar = r.gunType == "mortar"
	local minRange = if mortar
		then balance.mortar.minRange
		elseif howitzer then balance.shell.minRange
		else own.roundShot.minRange
	local best: Choice? = nil
	local bestDist = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and Targeting.canBeTargeted(e) and not Targeting.inFriendlyMelee(state, r.side, e) then
			local cx, cz = RegimentSim.center(e)
			local d = RegimentSim.distance(gx, gz, cx, cz)
			local onHill = Targeting.ground(state, gx, gz) - Targeting.ground(state, cx, cz) >= balance.height.hill
			local range = (if mortar then own.mortar.range else own.roundShot.range)
				* (if onHill then balance.height.gunRange else 1)
			if shot == "canister" and not howitzer and not mortar then
				range = own.canister.range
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
				elseif mortar then -- (it throws over anything, at whoever its side can see)
					killMult = if Targeting.spotted(state, r, e) then 1 else nil
				elseif result ~= "blocked" then
					killMult = 1
				elseif reverseSlope then
					killMult = balance.defilade.reverseSlopeBall
				end
				if shot == "canister" and not howitzer and not mortar and killMult ~= nil and killMult < 1 then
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
	local bombs = state.bombs
	if bombs then
		for i = #bombs, 1, -1 do
			if state.time >= bombs[i].at then
				burst(state, table.remove(bombs, i) :: SimTypes.Bomb, applyHits)
			end
		end
	end
	for _, r in state.regiments do
		local active = r.role == "Artillery"
			and r.strength > 0
			and r.moraleState ~= "Broken"
			and r.moraleState ~= "Spent"
		if active then
			local own = Ordnance.of(r, balance)
			-- A standing battery with no enemy in its arc slowly traverses toward the nearest one in
			-- range (Dec 22: the AI's guns stood facing the gap between the lines and never fired).
			-- (Hand to hand at the guns, nobody serves or turns them.)
			local ready = Battery.inAction(r) and not state.inMelee[r.id] and r.brawl == nil
			local turnTo = r.turnTo
			if turnTo ~= nil and ready then
				local diff = RegimentSim.angleDiff(turnTo, r.facing)
				local stepMax = own.roundShot.traverseDegPerSec * math.pi / 180 * dt
				r.facing = (r.facing + math.clamp(diff, -stepMax, stepMax)) % (2 * math.pi)
				if math.abs(diff) <= stepMax then
					r.turnTo = nil
				end
			elseif ready and not r.holdFacing and not r.marching and r.move == nil then
				local enemy: Regiment? = nil
				if r.gunType == "mortar" then
					for i, mark in Artillery.marks(state, r) do
						if i == 1 or mark.target.id == r.assignedTargetId then
							enemy = mark.target -- (one it can throw at: the Target order's, else the closest)
						end
					end
				else
					for _, e in state.regiments do
						if e.id == r.assignedTargetId and e.side ~= r.side and Targeting.canBeTargeted(e) then
							enemy = e -- the Target order's comes first
						end
					end
					enemy = enemy or Targeting.nearest(state, r, own.range, nil)
				end
				if enemy then
					local cx, cz = RegimentSim.center(enemy)
					local diff = RegimentSim.angleDiff(RegimentSim.headingTo(r.x, r.z, cx, cz), r.facing)
					if math.abs(diff) > balance.arcs.gunHalfDeg * math.pi / 180 * 0.5 then
						local stepMax = own.roundShot.traverseDegPerSec * math.pi / 180 * dt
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
				if
					ready
					and r.gunReload[k] <= 0
					and crew > 0
					and not r.holdFire
					and not r.marching
					and not r.sheltered
				then
					local gx, gz = Artillery.gunPosition(r, k)
					local choice = choose(state, r, k, gx, gz, shotKind)
					if choice then
						local target = choice.target
						local extra: Combat.ShotExtra = {
							range = choice.range,
							errorMult = choice.errorMult,
							killMult = choice.killMult,
							gun = own,
						}
						local cx, cz = RegimentSim.center(target)
						local d = math.max(RegimentSim.distance(gx, gz, cx, cz), 1e-6)
						local dirX, dirZ = (cx - gx) / d, (cz - gz) / d
						if r.gunType == "mortar" then
							lob(state, r, target, gx, gz, choice.errorMult)
							r.gunReload[k] = own.mortar.interval * r.stats.reload
						elseif r.gunType == "howitzer" then
							local victims = Combat.shell(gx, gz, target, state.rng, balance, extra) or {}
							local band = Arcs.band(target, gx, gz, balance)
							local kills = applyHits(state, r, target, victims, {
								kills = #victims,
								band = band,
								artillery = true,
								cause = "shell",
							}, dirX, dirZ)
							local event: SimTypes.Event = {
								kind = "Shell",
								from = r.id,
								to = target.id,
								hits = kills,
								gx = gx,
								gz = gz,
								bx = cx,
								bz = cz,
								flight = 0,
							}
							table.insert(state.events, event)
							r.gunReload[k] = balance.shell.reload * r.stats.reload
						elseif
							shotKind ~= "round"
							and d <= own.canister.range * (if shotKind == nil and r.gun then CHOOSE_CANISTER else 1)
							and choice.killMult >= 1
						then
							-- (Left to choose, a gun takes canister with a clear line where it beats round shot, 7B.15.)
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
							r.gunReload[k] = own.interval * r.stats.reload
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
							r.gunReload[k] = own.interval * r.stats.reload
						end
					end
				end
			end
		end
	end
end

return Artillery
