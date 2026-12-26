--!strict
--[[
	Charge (bible 7B.10): infantry bayonet charges and cavalry charges, from the order to the end.
	- Infantry: target within 60 studs and visible; runs at 14 studs/s for at most 6 s. A loaded target
	  that isn't holding fire gives a point-blank reaction volley (×1.3) as the charge starts. A
	  Steady charger arriving on a Shaken target costs it another -10. A charger that turns Shaken on
	  the way stops 20 studs short ("faltered").
	- Cavalry: needs 30+ studs of run-up, charges at 32. At brawlAt studs it goes in man to man like
	  foot (BrawlSim, Dec 22): each horseman rides a man down, on through, wheels and comes again.
	  A Line facing the charge at 80%+ strength and Steady braces itself (less impact).
	- Against a Square cavalry bounces: the square's volley and one melee exchange, disordered 8 s,
	  and it pulls back 40 studs on its own.
	- Countercharge: cavalry charged by cavalry, with 20+ studs of room and auto-countercharge on,
	  charges back at once.
	- Pursuit: when cavalry's target breaks, it chases the routers for 6 s killing at melee ×2, then
	  stops, disordered for 5 s. "Halt" recalls it early.
	Any charge contact leaves both sides disordered for 3 s.

	Lock distance (item 19, Dec 22; replaces the 6 s / 4 s run limits and the start-of-charge reaction
	volley): a charge may start when the nearest enemy man is within reach (infantry 120, cavalry 120
	studs from the charger's front). It goes at the target, foot at the quick march until 60 studs
	off and then at the run. Once the gap closes to the lock distance
	(infantry 30, cavalry 45) both regiments are locked: the target stops where it is and its foot
	rushes in to meet the charge, the target fires a point-blank volley if loaded, and the two will
	fight hand to hand. Orders wait while locked (the last one is kept and given when the lock ends);
	falling back works only after 3 s of fighting. If the target keeps outside the lock distance, the
	charge misses: it stops after 120 studs run (cavalry 240) or when the men's wind is spent, and
	re-forms (disordered a few seconds).
]]

local Arcs = require("./Arcs")
local Arsenal = require("./Arsenal")
local BrawlSim = require("./BrawlSim")
local Combat = require("./Combat")
local Disorder = require("./Disorder")
local Fire = require("./Fire")
local Melee = require("./Melee")
local Morale = require("./Morale")
local Movement = require("./Movement")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Stakes = require("./Stakes")
local Targeting = require("./Targeting")
local Water = require("./Water")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Charge = {}

local function byId(state: BattleState, id: number?): Regiment?
	for _, r in state.regiments do
		if r.id == id then
			return r
		end
	end
	return nil
end

local function event(state: BattleState, r: Regiment, target: number, what: string)
	local e: SimTypes.Event = { kind = "Charge", regiment = r.id, target = target, what = what }
	table.insert(state.events, e)
end

-- The gap a charge closes: from the charger's front centre to the target's nearest man (and where
-- he stands: the charge runs at him, straight at the part of the line in front of it, rather than
-- swinging a wide line round toward the target's middle).
function Charge.gap(r: Regiment, target: Regiment): (number, number, number)
	local best, bx, bz = math.huge, target.x, target.z
	for _, p in RegimentSim.worldPositions(target) do
		local d = RegimentSim.distance(r.x, r.z, p.x, p.z)
		if d < best then
			best, bx, bz = d, p.x, p.z
		end
	end
	return best, bx, bz
end

-- Reach and lock distance for a charger's role.
function Charge.distances(r: Regiment, balance: SimTypes.Balance): (number, number)
	local c = balance.charge
	if r.role == "Cavalry" then
		return c.cavalryRange, c.cavalryLock
	end
	return c.infantryRange, c.infantryLock
end

-- May r charge target now? Returns ok and, if not, why: "busy", "resting" (since the last charge), "tired", "tooFar", "tooClose", "hidden",
-- "water" (the river lies between),
-- "protected" (at its camp: SpawnZone), "invalid" (for the HUD's lit or dimmed Charge button and the AI).
function Charge.check(state: BattleState, r: Regiment, target: Regiment?): (boolean, string?)
	local c = state.balance.charge
	if r.role == "Artillery" or r.moraleState == "Broken" or r.moraleState == "Spent" or r.strength <= 0 then
		return false, "invalid"
	end
	if r.formation == "Square" or r.formingTo ~= nil then
		return false, "busy"
	end
	if r.charge ~= nil or r.lockedSince ~= nil or r.brawl ~= nil then
		return false, "busy"
	end
	if state.inMelee[r.id] then
		-- Touching an enemy already (Dec 24: the Charge button did nothing just when it was wanted): at
		-- him, whatever the wind or the last charge. Horse against a square is thrown back, so not that.
		if target ~= nil and Charge.touching(state, r, target) then
			return true, nil
		end
		return false, "busy"
	end
	if state.time - (r.chargeStartedAt or -math.huge) < c.cooldown then
		return false, "resting"
	end
	if r.stamina < state.balance.stamina.minRun then
		return false, "tired" -- no wind for the run (Stamina)
	end
	if target and target.sheltered and target.side ~= r.side then
		return false, "protected"
	end
	if target == nil or target.side == r.side or not Targeting.canBeTargeted(target) then
		return false, "invalid"
	end
	local reach = Charge.distances(r, state.balance)
	local gap, ax, az = Charge.gap(r, target)
	if gap > reach then
		return false, "tooFar"
	end
	if r.role == "Cavalry" and gap < c.cavalryMinRunup then
		return false, "tooClose"
	end
	if Targeting.sight(state, r, target) == "blocked" then
		return false, "hidden"
	end
	if Water.between(state.grid, r.x, r.z, ax, az) then
		return false, "water"
	end
	return true, nil
end

-- Is r in contact with this enemy, and could the two go at it hand to hand?
function Charge.touching(state: BattleState, r: Regiment, target: Regiment): boolean
	return target.side ~= r.side
		and Targeting.canBeTargeted(target)
		and target.role ~= "Artillery"
		and not (r.role == "Cavalry" and target.formation == "Square")
		and Melee.inContact(r, target, state.balance)
end

local function finish(r: Regiment)
	r.charge = nil
	r.charging = false
	r.chargeTargetId = nil
end

function Charge.cancel(r: Regiment)
	finish(r)
end

-- Starts a charge at targetId (or the nearest enemy in the arc). Returns false if not allowed.
function Charge.start(state: BattleState, r: Regiment, targetId: number?, applyHits: Melee.ApplyHits): boolean
	local balance = state.balance
	local reach = Charge.distances(r, balance)
	local target = byId(state, targetId)
	if state.inMelee[r.id] and r.brawl == nil and (target == nil or not Charge.touching(state, r, target)) then
		target = nil -- in contact: at the one it touches, whoever was named
		for _, e in state.regiments do
			if Charge.touching(state, r, e) then
				target = e
				break
			end
		end
	end
	if target == nil and r.role ~= "Artillery" then
		local best: Regiment? = nil
		local bestGap = math.huge
		for _, e in state.regiments do
			if e.side ~= r.side and Targeting.canBeTargeted(e) then
				local cx, cz = RegimentSim.center(e)
				if Arcs.inArc(r, cx, cz, balance) then
					local g = Charge.gap(r, e)
					if g <= reach and g < bestGap then
						best, bestGap = e, g
					end
				end
			end
		end
		target = best
	end
	local ok = Charge.check(state, r, target)
	if not ok then
		event(state, r, if target then target.id else 0, "refused")
		return false
	end
	local t = target :: Regiment
	Movement.halt(r)
	table.clear(r.waypoints)
	r.following = false
	r.charge = { targetId = t.id, phase = "Run", startedAt = state.time, startX = r.x, startZ = r.z, runup = 0 }
	r.charging = true
	r.chargeTargetId = t.id
	r.chargeStartedAt = state.time
	event(state, r, t.id, "start")
	if state.inMelee[r.id] and BrawlSim.clash(state, r, t) then
		local charge = r.charge :: SimTypes.ChargeState
		charge.phase, charge.locked, charge.lockedAt = "Brawl", true, state.time
		charge.contactAt = state.time
		event(state, r, t.id, "impact")
		return true
	end
	-- Countercharge.
	local cavalry = r.role == "Cavalry"
	local c = balance.charge
	if cavalry and t.role == "Cavalry" and t.autoCountercharge and t.charge == nil then
		local cx, cz = RegimentSim.center(t)
		if RegimentSim.distance(r.x, r.z, cx, cz) >= c.counterchargeRoom then
			Charge.start(state, t, r.id, applyHits)
		end
	end
	return true
end

-- The gap has closed to the lock distance: both regiments are committed (item 19).
local function lock(state: BattleState, r: Regiment, target: Regiment, applyHits: Melee.ApplyHits)
	local balance, c = state.balance, state.balance.charge
	local charge = r.charge :: SimTypes.ChargeState
	charge.locked = true
	charge.lockedAt = state.time
	event(state, r, target.id, "locked")
	-- How the charge caught it (for the impact, BrawlSim): on the march, or reloading.
	-- One that is charging back at it isn't caught at all.
	charge.caught = if target.charge ~= nil and target.charge.targetId == r.id
		then nil
		elseif target.marching or target.move ~= nil then "march"
		elseif target.reload > 0 and target.role ~= "Artillery" then "reload"
		else nil
	-- The target stops where it is (a charge of its own at someone else is given up).
	Movement.halt(target)
	table.clear(target.waypoints)
	target.following = false
	if target.charge and target.charge.targetId ~= r.id then
		finish(target)
	end
	-- Its point-blank volley, if loaded (not into cavalry bouncing off a square: the square fires then).
	local canReact = target.role ~= "Cavalry"
		and target.role ~= "Artillery"
		and not (r.role == "Cavalry" and target.formation == "Square")
		and target.reload <= 0
		and not target.holdFire
		and target.moraleState ~= "Broken"
		and not state.inMelee[target.id]
		and not Arsenal.hasPlug(target, balance) -- (they plug the muzzle to meet it)
	if canReact then
		local cx, cz = RegimentSim.center(target)
		local d = math.max(RegimentSim.distance(r.x, r.z, cx, cz), 1e-6)
		-- Houses stop these balls too, and with nobody facing the charge (it comes from behind) nobody
		-- fires and the muskets stay loaded (Dec 24).
		local result = Combat.volley(target, r, state.rng, balance, { offense = c.reactionAim, grid = state.grid })
		if result.shooters == 0 then
			return
		end
		local kills = applyHits(
			state,
			target,
			r,
			result.victims,
			{ kills = #result.victims, band = result.band },
			(r.x - cx) / d,
			(r.z - cz) / d
		)
		Fire.record(state, target, r, kills, result.shooters, result.band)
		target.reload = balance.weapons[target.weapon].reload * target.stats.reload
	end
end

-- Who is locked now: chargers with a locked charge and their targets. Starts and ends locks, and
-- gives the order held during a lock once it ends.
local function updateLocks(state: BattleState)
	local locked: { [number]: boolean } = {}
	for _, r in state.regiments do
		local charge = r.charge
		if charge and charge.locked then
			locked[r.id] = true
			locked[charge.targetId] = true
		end
		if r.brawl ~= nil then
			locked[r.id] = true -- a clash with no charge holds them as one does
		end
	end
	for _, r in state.regiments do
		if locked[r.id] then
			if r.lockedSince == nil then
				r.lockedSince = state.time
			end
			if r.fightingSince == nil and state.inMelee[r.id] then
				r.fightingSince = state.time
			end
		elseif r.lockedSince ~= nil then
			r.lockedSince = nil
			r.fightingSince = nil
			local held = r.heldOrder
			r.heldOrder = nil
			if held and RegimentSim.isAlive(r) then
				table.insert(state.orders, { regimentId = r.id, kind = held.kind, order = held })
			end
		end
	end
end

-- A locked target's foot rushes in to meet the charge (item 19).
local function rushIn(state: BattleState, dt: number)
	local c = state.balance.charge
	for _, r in state.regiments do
		local charge = r.charge
		if charge and charge.locked and charge.phase == "Run" then
			local target = byId(state, charge.targetId)
			if
				target
				and (target.role == "Line" or target.role == "Light")
				and target.formation ~= "Square"
				and not (r.role == "Cavalry" and Stakes.between(target, r.x, r.z)) -- they stay behind their stakes
				and target.charge == nil
				and not state.inMelee[target.id]
				and target.moraleState ~= "Broken"
			then
				local h = RegimentSim.headingTo(target.x, target.z, r.x, r.z)
				local diff = RegimentSim.angleDiff(h, target.facing)
				if math.abs(diff) < math.rad(60) then -- only if it faces the charge
					local fx, fz = RegimentSim.forward(h)
					target.x, target.z = Water.step(
						state.grid,
						target.x,
						target.z,
						target.x + fx * c.rushSpeed * dt,
						target.z + fz * c.rushSpeed * dt
					)
					target.marching = true
				end
			end
		end
	end
end

local function braces(target: Regiment, band: SimTypes.Band, state: BattleState): boolean
	local c = state.balance.charge
	return (target.role == "Line" or target.role == "Light")
		and target.formation == "Line"
		and band == "Front"
		and target.strength >= c.braceStrength * target.startingStrength
		and target.moraleState == "Steady"
end

-- Horse thrown back by a square or stakes: disordered, and off out of the foot's musket range.
function Charge.turnAway(state: BattleState, r: Regiment, target: Regiment)
	local balance, c = state.balance, state.balance.charge
	local cx, cz = RegimentSim.center(target)
	Disorder.set(r, state.time, c.bounceDisorder)
	local away = RegimentSim.headingTo(cx, cz, r.x, r.z)
	local fx, fz = RegimentSim.forward(away)
	local clear = balance.weapons[target.weapon].effectiveRange + 40 - RegimentSim.distance(cx, cz, r.x, r.z)
	local back = math.max(c.bounceBack, clear)
	finish(r)
	local bx, bz = Water.bank(state.grid, r.x + fx * back, r.z + fz * back)
	Movement.order(r, bx, bz, away)
	r.withdrawing = true -- pulling back is part of the bounce: contact doesn't stop it
	event(state, r, target.id, "bounce")
end

-- Horse on the stakes in front of light infantry: the front riders go down on them, the rest turn.
local function ontoStakes(state: BattleState, r: Regiment, target: Regiment, applyHits: Melee.ApplyHits)
	local victims = Stakes.victims(r)
	local loss = { kills = #victims, band = "Front", cause = "charge" } :: any
	applyHits(state, target, r, victims, loss, r.x - target.x, r.z - target.z)
	Morale.charged(target, r.id, true, state.time, state.balance)
	Charge.turnAway(state, r, target)
end

local function impact(state: BattleState, r: Regiment, target: Regiment, applyHits: Melee.ApplyHits)
	local balance, c = state.balance, state.balance.charge
	local charge = r.charge :: SimTypes.ChargeState
	charge.contactAt = state.time
	charge.phase = "Melee"
	Disorder.set(r, state.time, c.contactDisorder)
	Disorder.set(target, state.time, c.contactDisorder)
	if r.role ~= "Cavalry" then
		if r.moraleState == "Steady" and target.moraleState == "Shaken" then
			Morale.apply(target, c.shockMorale, state.time)
		end
		event(state, r, target.id, "impact")
		return
	end
	-- Horse only comes this far against a square (anyone else it meets man to man, BrawlSim).
	if target.formation == "Square" then
		-- Bounce: the square's volley, one exchange, disorder, and back off out of musket range
		-- (Dec 22: they re-formed under the square's guns and were shot down standing there).
		-- A square told to hold fire holds it (Jeremy Dec 23): no volley, only the bayonets.
		if not target.holdFire and not Arsenal.hasPlug(target, balance) then
			local result = Combat.volley(target, r, state.rng, balance)
			local cx, cz = RegimentSim.center(target)
			local kills = applyHits(
				state,
				target,
				r,
				result.victims,
				{ kills = #result.victims, band = result.band },
				r.x - cx,
				r.z - cz
			)
			Fire.record(state, target, r, kills, result.shooters, result.band)
		end
		Melee.strike(state, target, r, applyHits)
		Morale.charged(target, r.id, true, state.time, balance)
		Charge.turnAway(state, r, target)
		return
	end
end

function Charge.step(state: BattleState, dt: number, applyHits: Melee.ApplyHits)
	local balance, c = state.balance, state.balance.charge
	updateLocks(state)
	rushIn(state, dt)
	-- A regiment stays braced while cavalry that hit it is still in melee with it.
	for _, r in state.regiments do
		if r.braced then
			local held = false
			for _, o in state.regiments do
				if o.charge and o.charge.targetId == r.id and o.charge.phase ~= "Run" then
					held = true
				end
			end
			r.braced = held
		end
	end
	for _, r in state.regiments do
		local charge = r.charge
		if charge then
			local target = byId(state, charge.targetId)
			if target == nil or not RegimentSim.isAlive(target) or target.moraleState == "Spent" then
				finish(r)
				continue
			end
			if target.sheltered and charge.phase ~= "Brawl" then
				-- It got home (SpawnZone).
				finish(r)
				event(state, r, target.id, "missed")
				continue
			end
			-- A charger that breaks (or is spent) gives up the charge: it doesn't land it while routing.
			if r.moraleState == "Broken" or r.moraleState == "Spent" then
				finish(r)
				event(state, r, target.id, "end")
				continue
			end
			local cavalry = r.role == "Cavalry"
			local speed = if cavalry then c.cavalrySpeed else c.infantrySpeed
			local cx, cz = RegimentSim.center(target)
			if charge.phase == "Run" then
				local _, lockAt = Charge.distances(r, balance)
				local gap, ax, az = Charge.gap(r, target)
				if not charge.locked and gap <= lockAt then
					lock(state, r, target, applyHits)
				end
				-- Foot or horse, on anyone but a square (that bounces horse): inside brawlAt both blocks dissolve into a free-for-all
				-- (Brawl, Jeremy Dec 22). A brawl the target is already in takes this regiment too.
				local row = if cavalry then Stakes.between(target, r.x, r.z) else nil
				local bounces = cavalry and (row ~= nil or target.formation == "Square") and target.brawl == nil
				if charge.locked and not bounces and gap <= balance.melee.brawlAt then
					local id = target.brawl or r.id
					if cavalry and braces(target, Arcs.band(target, r.x, r.z, balance), state) then
						target.braced = true
						event(state, target, r.id, "braced")
					end
					-- Two charges meeting head on (a countercharge): both hit at a run.
					local meets = target.charge ~= nil and target.charge.targetId == r.id
					BrawlSim.join(state, r, id, true, target)
					BrawlSim.join(state, target, id, meets and target.role == "Cavalry", r)
					charge.phase = "Brawl"
					charge.contactAt = state.time
					Disorder.set(r, state.time, c.contactDisorder)
					event(state, r, target.id, "impact")
					continue
				end
				-- Foot marches quick until the gap is runAt, then runs; horse runs all the way.
				local running = cavalry or charge.locked == true or gap <= c.infantryRunAt
				if running and charge.runFrom == nil then
					charge.runFrom = state.time
				end
				local stepSpeed = if running then speed else balance.movement.speeds[r.role]
				-- Out of wind: the run lasts at most maxRun seconds, longer for fitter men.
				local maxRun = (if cavalry then c.cavalryMaxRun else c.infantryMaxRun) / r.stats.stamina
				local maxStuds = if cavalry then c.cavalryMaxRunStuds else c.infantryMaxRunStuds
				local ranFor = state.time - (charge.runFrom or state.time)
				if not charge.locked and not cavalry and r.moraleState == "Shaken" then
					local h = RegimentSim.headingTo(cx, cz, r.x, r.z)
					local fx, fz = RegimentSim.forward(h)
					finish(r)
					local sx, sz = Water.bank(state.grid, cx + fx * c.falterShort, cz + fz * c.falterShort)
					Movement.order(r, sx, sz, h + math.pi)
					event(state, r, target.id, "faltered")
				elseif row and row <= Stakes.STOP then
					ontoStakes(state, r, target, applyHits)
				elseif Melee.inContact(r, target, balance) then
					impact(state, r, target, applyHits)
				elseif not charge.locked and (charge.runup >= maxStuds or ranFor > maxRun) then
					-- Missed: the target kept out of reach. It stops and re-forms.
					finish(r)
					Disorder.set(r, state.time, c.missDisorder)
					event(state, r, target.id, "missed")
				else
					local h = RegimentSim.headingTo(r.x, r.z, ax, az)
					local fx, fz = RegimentSim.forward(h)
					local nx, nz = r.x + fx * stepSpeed * dt, r.z + fz * stepSpeed * dt
					if Water.at(state.grid, nx, nz) then
						-- The target got the river between them: they pull up on the bank.
						finish(r)
						Disorder.set(r, state.time, c.missDisorder)
						event(state, r, target.id, "missed")
					else
						r.facing = h
						r.x, r.z = nx, nz
						charge.runup += stepSpeed * dt
						r.marching = true
					end
				end
			elseif charge.phase == "Brawl" then
				if r.brawl == nil then
					finish(r)
				end
			elseif charge.phase == "Melee" then
				if target.moraleState == "Broken" then
					if cavalry then
						charge.phase = "Pursuit"
						charge.startedAt = state.time
						event(state, r, target.id, "pursuit")
					else
						finish(r)
						event(state, r, target.id, "end")
					end
				elseif not Melee.inContact(r, target, balance) then
					finish(r)
				end
			elseif charge.phase == "Pursuit" then
				if state.time - charge.startedAt >= c.pursuitSeconds or target.moraleState ~= "Broken" then
					finish(r)
					Disorder.set(r, state.time, c.pursuitDisorder)
					event(state, r, target.id, "end")
				elseif Melee.inContact(r, target, balance) then
					local every = math.max(1, math.round(balance.melee.interval / balance.tickSeconds))
					if state.tick % every == 0 then
						Melee.strike(state, r, target, applyHits, c.pursuitMult)
					end
				else
					local h = RegimentSim.headingTo(r.x, r.z, cx, cz)
					local fx, fz = RegimentSim.forward(h)
					local nx, nz = r.x + fx * speed * dt, r.z + fz * speed * dt
					if Water.at(state.grid, nx, nz) then
						finish(r) -- they don't follow a rout across the river
						Disorder.set(r, state.time, c.pursuitDisorder)
						event(state, r, target.id, "end")
					else
						r.facing = h
						r.x, r.z = nx, nz
						r.marching = true
					end
				end
			end
		end
	end
end

return Charge
