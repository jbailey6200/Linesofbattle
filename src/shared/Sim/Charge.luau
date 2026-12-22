--!strict
--[[
	Charge (bible 7B.10): infantry bayonet charges and cavalry charges, from the order to the end.
	- Infantry: target within 60 studs and visible; runs at 14 studs/s for at most 6 s. A loaded target
	  that isn't holding fire gives a point-blank reaction volley (×1.3) as the charge starts. A
	  Steady charger arriving on a Shaken target costs it another -10. A charger that turns Shaken on
	  the way stops 20 studs short ("faltered").
	- Cavalry: needs 30+ studs of run-up, charges at 32 for at most 4 s. On contact, instant losses of
	  8% of the target's strength × speed/32 × angle (front 1, flank 1.5, rear 2) × the target's
	  defence (square ×0.15, braced line ×0.7, disordered ×1.3, artillery ×1.5), then melee with the
	  charge bonus for 3 s. A Line facing the charge at 80%+ strength and Steady braces itself.
	- Against a Square cavalry bounces: the square's volley and one melee exchange, disordered 8 s,
	  and it pulls back 40 studs on its own.
	- Countercharge: cavalry charged by cavalry, with 20+ studs of room and auto-countercharge on,
	  charges back at once.
	- Pursuit: when cavalry's target breaks, it chases the routers for 6 s killing at melee ×2, then
	  stops, disordered for 5 s. "Halt" recalls it early.
	Any charge contact leaves both sides disordered for 3 s.
]]

local Arcs = require("./Arcs")
local Combat = require("./Combat")
local Disorder = require("./Disorder")
local Fire = require("./Fire")
local Melee = require("./Melee")
local Morale = require("./Morale")
local Movement = require("./Movement")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")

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
	local balance, c = state.balance, state.balance.charge
	if r.role == "Artillery" or r.moraleState == "Broken" or r.moraleState == "Spent" or r.strength <= 0 then
		return false
	end
	if r.formation == "Square" or r.formingTo ~= nil then
		return false -- no charge from a square, nor while changing formation (7B.19)
	end
	-- One charge at a time: not while charging or in contact, and not again within the cooldown
	-- (repeated orders re-ran the impact and the run limit).
	if r.charge ~= nil or state.inMelee[r.id] or state.time - (r.chargeStartedAt or -math.huge) < c.cooldown then
		event(state, r, targetId or 0, "refused")
		return false
	end
	local cavalry = r.role == "Cavalry"
	local range = if cavalry then c.cavalryRange else c.infantryRange
	local target = byId(state, targetId)
	if target == nil then
		target = Targeting.nearest(state, r, range, function(px: number, pz: number): boolean
			return Arcs.inArc(r, px, pz, balance)
		end)
	end
	if target == nil or target.side == r.side or not Targeting.canBeTargeted(target) then
		event(state, r, if target then target.id else 0, "refused")
		return false
	end
	local cx, cz = RegimentSim.center(target)
	local d = RegimentSim.distance(r.x, r.z, cx, cz)
	local visible = Targeting.sight(state, r, target) ~= "blocked"
	if d > range or not visible or (cavalry and d < c.cavalryMinRunup) then
		event(state, r, target.id, "refused")
		return false
	end
	Movement.halt(r)
	table.clear(r.waypoints)
	r.following = false
	r.charge = { targetId = target.id, phase = "Run", startedAt = state.time, startX = r.x, startZ = r.z, runup = 0 }
	r.charging = true
	r.chargeTargetId = target.id
	r.chargeStartedAt = state.time
	event(state, r, target.id, "start")

	-- The target's point-blank reaction volley against an infantry charge.
	local canReact = not cavalry
		and target.role ~= "Cavalry"
		and target.role ~= "Artillery"
		and target.reload <= 0
		and not target.holdFire
		and target.moraleState ~= "Broken"
	if canReact then
		local result = Combat.volley(target, r, state.rng, balance, { offense = c.reactionAim })
		local dx, dz = (r.x - cx) / math.max(d, 1e-6), (r.z - cz) / math.max(d, 1e-6)
		local kills =
			applyHits(state, target, r, result.victims, { kills = #result.victims, band = result.band }, dx, dz)
		Fire.record(state, target, r, kills, result.shooters, result.band)
		target.reload = balance.weapons[target.weapon].reload * target.stats.reload
	end
	-- Countercharge.
	if cavalry and target.role == "Cavalry" and target.autoCountercharge and target.charge == nil then
		if d >= c.counterchargeRoom then
			Charge.start(state, target, r.id, applyHits)
		end
	end
	return true
end

local function braces(target: Regiment, band: SimTypes.Band, state: BattleState): boolean
	local c = state.balance.charge
	return (target.role == "Line" or target.role == "Light")
		and target.formation == "Line"
		and band == "Front"
		and target.strength >= c.braceStrength * target.startingStrength
		and target.moraleState == "Steady"
end

local function impact(state: BattleState, r: Regiment, target: Regiment, speed: number, applyHits: Melee.ApplyHits)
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
	if target.formation == "Square" then
		-- Bounce: the square's volley, one exchange, disorder, and back off 40 studs.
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
		Melee.strike(state, target, r, applyHits)
		Morale.charged(target, r.id, true, state.time, balance)
		Disorder.set(r, state.time, c.bounceDisorder)
		local away = RegimentSim.headingTo(cx, cz, r.x, r.z)
		local fx, fz = RegimentSim.forward(away)
		finish(r)
		Movement.order(r, r.x + fx * c.bounceBack, r.z + fz * c.bounceBack, away)
		r.withdrawing = true -- pulling back is part of the bounce: contact doesn't stop it
		event(state, r, target.id, "bounce")
		return
	end
	local band = Arcs.band(target, r.x, r.z, balance)
	local angle = if band == "Rear" then c.angleRear elseif band == "Flank" then c.angleFlank else 1
	local def = 1
	if braces(target, band, state) then
		def *= c.defBraced
		target.braced = true
		event(state, target, r.id, "braced")
	end
	if Disorder.active(target, state.time - 0.001) and not target.braced then
		def *= c.defDisordered
	end
	if target.role == "Artillery" then
		def *= c.defArtillery
	end
	local expected = c.impactBase * target.strength * (speed / c.cavalrySpeed) * angle * def
	local n = math.floor(expected) + (if state.rng:next() < expected - math.floor(expected) then 1 else 0)
	local pool = RegimentSim.hittableSlots(target)
	local victims: { number } = {}
	for _ = 1, math.min(n, #pool) do
		local i = state.rng:int(1, #pool)
		table.insert(victims, pool[i])
		pool[i] = pool[#pool]
		pool[#pool] = nil
	end
	local cx, cz = RegimentSim.center(target)
	applyHits(state, r, target, victims, { kills = #victims, band = band }, cx - r.x, cz - r.z)
	Morale.charged(target, r.id, false, state.time, balance)
	Disorder.set(target, state.time, c.hitByCavalryDisorder)
	event(state, r, target.id, "impact")
end

function Charge.step(state: BattleState, dt: number, applyHits: Melee.ApplyHits)
	local balance, c = state.balance, state.balance.charge
	-- A regiment stays braced while cavalry that hit it is still in melee with it.
	for _, r in state.regiments do
		if r.braced then
			local held = false
			for _, o in state.regiments do
				if o.charge and o.charge.targetId == r.id and o.charge.phase == "Melee" then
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
				local maxRun = if cavalry then c.cavalryMaxRun else c.infantryMaxRun
				if not cavalry and r.moraleState == "Shaken" then
					local h = RegimentSim.headingTo(cx, cz, r.x, r.z)
					local fx, fz = RegimentSim.forward(h)
					finish(r)
					Movement.order(r, cx + fx * c.falterShort, cz + fz * c.falterShort, h + math.pi)
					event(state, r, target.id, "faltered")
				elseif Melee.inContact(r, target, balance) then
					impact(state, r, target, speed, applyHits)
				elseif state.time - charge.startedAt > maxRun then
					finish(r)
					event(state, r, target.id, "end")
				else
					local h = RegimentSim.headingTo(r.x, r.z, cx, cz)
					local fx, fz = RegimentSim.forward(h)
					r.facing = h
					r.x += fx * speed * dt
					r.z += fz * speed * dt
					charge.runup += speed * dt
					r.marching = true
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
					r.facing = h
					r.x += fx * speed * dt
					r.z += fz * speed * dt
					r.marching = true
				end
			end
		end
	end
end

return Charge
