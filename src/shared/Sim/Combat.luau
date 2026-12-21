--!strict
--[[
	Combat (bible 7.4, 7B.1, 7B.23): volleys and round shot. Pure functions: they roll with the given
	seeded Rng and return who would die; Battle applies the deaths and the morale.

	Volley: p = base(range) × offense × defense, with offense (aim, weapon, enfilade, Shaken) capped
	at ×2.0, defense (formation taken, cover, ...) floored at ×0.30, and p clamped to 0.01..0.30.
	Each firing soldier rolls once (oblique files at ×0.85), so hits follow binomial(shooters, p).

	Round shot: the ball grazes 30 studs short of the (erroneous) aim point and then runs 60 studs;
	every living soldier within 1.5 studs of that path, in path order, dies with 0.6 × 0.65^n, at most
	4 per ball. The ball skips once: from 40 to 48 studs along the path it is above head height. Bearers are skipped while any soldier lives. Raking needs no extra multiplier.
]]

local Arcs = require("./Arcs")
local RegimentSim = require("./RegimentSim")
local Rng = require("./Rng")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance
type Rng = Rng.Rng

local Combat = {}

export type Modifiers = {
	cover: number?, -- 7B.4, 1 = none
	defense: number?, -- any other defensive multiplier (smoke, defilade, disorder 1/0.7)
	offense: number?, -- any other offensive multiplier (skills, fire by command)
}

export type VolleyResult = {
	hits: number,
	victims: { number },
	shooters: number,
	p: number,
	band: SimTypes.Band,
	range: number,
}

export type ShotResult = { victims: { number }, raking: boolean, band: SimTypes.Band }

-- Base hit chance at a range for a weapon (0 beyond max range).
function Combat.baseHit(range: number, maxRange: number, balance: Balance): number
	local v = balance.volley
	if range > maxRange then
		return 0
	elseif range <= v.nearRange then
		return v.nearHit
	end
	local t = (range - v.nearRange) / (maxRange - v.nearRange)
	return v.nearHit + (v.farHit - v.nearHit) * t
end

-- The clamped hit chance from its parts (7.4 clamps).
function Combat.hitChance(base: number, offense: number, defense: number, balance: Balance): number
	local c = balance.clamps
	local p = base * math.min(offense, c.offenseMax) * math.max(defense, c.defenseMin)
	return math.clamp(p, c.pMin, c.pMax)
end

-- Picks `count` distinct slots from `pool` with the Rng (pool is consumed).
local function pick(pool: { number }, count: number, rng: Rng): { number }
	local out: { number } = {}
	for _ = 1, math.min(count, #pool) do
		local i = rng:int(1, #pool)
		table.insert(out, pool[i])
		pool[i] = pool[#pool]
		pool[#pool] = nil
	end
	return out
end

function Combat.volley(shooter: Regiment, target: Regiment, rng: Rng, balance: Balance, mods: Modifiers?): VolleyResult
	local m: Modifiers = mods or {}
	local weapon = balance.weapons[shooter.weapon]
	local cx, cz = RegimentSim.center(target)
	local range = RegimentSim.distance(shooter.x, shooter.z, cx, cz)
	local band = Arcs.band(target, shooter.x, shooter.z, balance)
	local base = Combat.baseHit(range, weapon.maxRange, balance)
	local result: VolleyResult = { hits = 0, victims = {}, shooters = 0, p = 0, band = band, range = range }
	if base <= 0 then
		return result
	end

	local offense = shooter.aim * Arcs.enfilade(band, balance) * (m.offense or 1)
	if shooter.moraleState == "Shaken" then
		offense *= balance.volley.shakenAim
	end
	local taken = balance.volley.formationTaken[target.formation] or 1
	local defense = taken * (m.cover or 1) * (m.defense or 1)
	local pFull = Combat.hitChance(base, offense, defense, balance)
	local pOblique = Combat.hitChance(base, offense * balance.arcs.obliqueAim, defense, balance)

	local slots = Arcs.firingSlots(shooter, balance)
	local enemies = RegimentSim.worldPositions(target)
	local weights =
		Arcs.fileWeights(RegimentSim.worldPositions(shooter), slots, shooter.facing, enemies, #target.alive, balance)
	local hits = 0
	for _, slot in slots do
		local w = weights[slot]
		if w > 0 then
			result.shooters += 1
			if rng:next() < (if w >= 1 then pFull else pOblique) then
				hits += 1
			end
		end
	end
	result.p = pFull
	local pool = RegimentSim.hittableSlots(target)
	result.victims = pick(pool, hits, rng)
	result.hits = #result.victims
	return result
end

--[[
	One ball from a gun at (gx, gz) at the target's center. errorDeg overrides the Balance error
	(0 for an exact shot). Returns nil when out of range.
]]
function Combat.roundShot(
	gx: number,
	gz: number,
	target: Regiment,
	rng: Rng,
	balance: Balance,
	errorDeg: number?
): ShotResult?
	local rs = balance.roundShot
	local ax, az = RegimentSim.center(target)
	local range = RegimentSim.distance(gx, gz, ax, az)
	if range > rs.range or range <= 0 then
		return nil
	end
	local err = errorDeg or rs.errorDeg
	local heading = RegimentSim.headingTo(gx, gz, ax, az) + rng:range(-err, err) * math.pi / 180
	local dx, dz = RegimentSim.forward(heading)
	local sx = gx + dx * (range - rs.grazeShort)
	local sz = gz + dz * (range - rs.grazeShort)

	-- Candidates in path order.
	local positions = RegimentSim.worldPositions(target)
	type Candidate = { slot: number, t: number }
	local candidates: { Candidate } = {}
	for _, slot in RegimentSim.hittableSlots(target) do
		local p = positions[slot]
		local px, pz = p.x - sx, p.z - sz
		local t = px * dx + pz * dz
		local inSkip = t >= rs.skipStart and t <= rs.skipStart + rs.skipLength
		if t >= 0 and t <= rs.pathLength and not inSkip and math.abs(px * dz - pz * dx) <= rs.killRadius then
			table.insert(candidates, { slot = slot, t = t })
		end
	end
	table.sort(candidates, function(a: Candidate, b: Candidate): boolean
		if a.t == b.t then
			return a.slot < b.slot
		end
		return a.t < b.t
	end)

	local victims: { number } = {}
	for _, c in candidates do
		if #victims >= rs.maxKills then
			break
		end
		if rng:next() < rs.killChance * rs.killDecay ^ #victims then
			table.insert(victims, c.slot)
		end
	end

	-- Raking: the path runs along the frontage, or down a column from the front or rear.
	local rx, rz = RegimentSim.right(target.facing)
	local alongFront = math.abs(dx * rx + dz * rz)
	local limit = math.cos(rs.rakingDeg * math.pi / 180)
	local fx, fz = RegimentSim.forward(target.facing)
	local raking = alongFront >= limit or (target.formation == "Column" and math.abs(dx * fx + dz * fz) >= limit)
	return { victims = victims, raking = raking, band = Arcs.band(target, gx, gz, balance) }
end

return Combat
