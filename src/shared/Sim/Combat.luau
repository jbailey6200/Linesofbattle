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
local Arsenal = require("./Arsenal")
local Ballistics = require("./Ballistics")
local Battery = require("./Battery")
local BatteryDrill = require("./BatteryDrill")
local Grid = require("./Grid")
local LineOfSight = require("./LineOfSight")
local Men = require("./Men")
local RegimentSim = require("./RegimentSim")
local Rng = require("./Rng")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance
type Rng = Rng.Rng

local Combat = {}

Combat.LANE = 0.8 -- studs a firing man's line must clear a friend by (item 22)
Combat.LANE_AHEAD = 8 -- studs ahead of him that are checked for friends
local LEAN_STEPS = 20 -- a rear-rank man leans up to ±10° (1° steps) for a clear line
local WALL_TRIES = 6 -- marks a man behind a building tries before he holds

export type Modifiers = {
	cover: number?, -- 7B.4, 1 = none
	defense: number?, -- any other defensive multiplier (smoke, defilade, disorder 1/0.7)
	offense: number?, -- any other offensive multiplier (skills, fire by command)
	longShot: boolean?, -- fire now: men fire out to the weapon's max range, not its effective range
	slots: { number }?, -- only these men fire (Loose: aimed shots man by man); default the firing ranks
	grid: Grid.Grid?, -- the map: a man with a building between him and his mark holds (Dec 24)
}

export type VolleyResult = {
	hits: number,
	victims: { number },
	shooters: number,
	misfires: number, -- men whose lock snapped and gave no shot (not among the shooters)
	walled: number, -- men who held because a building stood between them and every mark they had
	p: number,
	band: SimTypes.Band,
	range: number,
}

-- The ball's path (for clients that draw it): it grazes at (grazeX, grazeZ) and runs along (dirX, dirZ).
export type ShotResult = {
	victims: { number },
	raking: boolean,
	band: SimTypes.Band,
	grazeX: number,
	grazeZ: number,
	dirX: number,
	dirZ: number,
}

-- Extra round-shot and shell inputs: range (a gun on a hill reaches 20% further), aim error
-- multiplier (a hill: ×0.7), kill chance multiplier (reverse slope ×0.3, dead ground shells ×0.7).
export type ShotExtra = { range: number?, errorMult: number?, killMult: number?, gun: any? } -- gun: Sim/Ordnance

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

--[[
	A volley, one real ball per shooter (stage 2 item 7). Every firing man aims at the centre of the
	target's men within ±45° of the front and his range (Dec 24): the target's centre, unless it is
	too wide for his cone close up. The ball leaves with an angle error (Balance volley.ball.errorDeg, a bell from two uniform draws), so
	it spreads wider with range. Its line of flight is walked through the living enemy, nearest
	first: each man within ball.bodyRadius of it is struck with the strike chance at his distance
	(balls going high or low: base(range) × ball.strike × offense × defense), else the ball flies on
	to the next. Packed and deep formations lose more, open order less, and fire down a flank rakes the
	line by itself, so formationTaken and enfilade only remain where the geometry doesn't say it
	(Loose, Cavalry). Bearers are skipped while soldiers live. Seeded, deterministic.
]]
function Combat.volley(shooter: Regiment, target: Regiment, rng: Rng, balance: Balance, mods: Modifiers?): VolleyResult
	local m: Modifiers = mods or {}
	local weapon = Arsenal.gun(shooter, balance)
	local ball = balance.volley.ball
	local cx, cz = RegimentSim.center(target)
	local range = RegimentSim.distance(shooter.x, shooter.z, cx, cz)
	local band = Arcs.band(target, shooter.x, shooter.z, balance)
	local base = Combat.baseHit(range, weapon.maxRange, balance)
	local result: VolleyResult =
		{ hits = 0, victims = {}, shooters = 0, misfires = 0, walled = 0, p = 0, band = band, range = range }
	local grid = if LineOfSight.hasBuildings(m.grid) then m.grid else nil
	-- Range by man (Dec 22): each man fires only at a mark within range of him, and his ball's
	-- chance goes by his own distance; the rest hold their shot.
	local manRange = if m.longShot then weapon.maxRange else weapon.effectiveRange

	-- Accuracy (aim, experience, Shaken) is in the ball's spread (Ballistics), not here.
	-- The Aim stat also keeps balls from going high or low (Dec 22: against a wide line a ball off to
	-- the side mostly finds the next man, so the spread alone left Aim nearly worthless).
	-- So does a better made gun (its tier's accuracy, Arsenal).
	local offense = (m.offense or 1) * (shooter.stats.aim or 1) * (weapon.accuracy or 1) * (weapon.hit or 1)
	-- Only what the geometry doesn't already say: a skirmish screen and horses.
	local takenKey = if target.role == "Cavalry" then "Cavalry" else target.formation
	local taken = balance.volley.formationTaken[takenKey] or 1
	local defense = taken * (m.cover or 1) * (m.defense or 1)
	local strike = math.clamp(base * ball.strike * offense * defense, 0, ball.strikeMax)
	local function strikeAt(d: number): number
		return math.clamp(
			Combat.baseHit(d, weapon.maxRange, balance) * ball.strike * offense * defense,
			0,
			ball.strikeMax
		)
	end

	local slots = m.slots or Arcs.firingSlots(shooter, balance)
	local fireFacing = shooter.facing
	if shooter.formation == "Square" then
		slots, fireFacing = Arcs.squareFace(shooter, cx, cz)
	end
	local shooters = Men.positions(shooter)
	local enemies = Men.positions(target)
	local half = Arcs.manHalfAngle(shooter, balance)
	type Man = Arcs.Mark
	local men: { Man } = {}
	for _, slot in RegimentSim.hittableSlots(target) do
		local p = enemies[slot]
		if p then
			table.insert(men, { slot = slot, x = p.x, z = p.z, down = false })
		end
	end
	if #men == 0 then
		return result
	end
	local errRad = Ballistics.spread(shooter, balance)
	-- Friends a rear-rank man must fire past (item 22): the shooter's own men, and which of the
	-- firing slots stand behind the front rank.
	local layout = RegimentSim.layout(shooter)
	local isRear: { [number]: boolean } = {}
	for _, slot in slots do
		local lp = layout[slot]
		isRear[slot] = lp ~= nil and lp.z > 0.5
	end
	local friends = shooters
	local function laneBlocked(from: { x: number, z: number }, heading: number): boolean
		local dx, dz = RegimentSim.forward(heading)
		for _, f in friends do
			if f ~= from then
				local vx, vz = f.x - from.x, f.z - from.z
				local t = vx * dx + vz * dz
				if t > 0.3 and t < Combat.LANE_AHEAD then
					local lx, lz = vx - dx * t, vz - dz * t
					if lx * lx + lz * lz < Combat.LANE * Combat.LANE then
						return true
					end
				end
			end
		end
		return false
	end
	local radius2 = ball.bodyRadius * ball.bodyRadius
	type Hit = { man: Man, t: number }
	local misfire = weapon.misfire or 0
	local power = weapon.power or 1
	for _, slot in slots do
		local from = shooters[slot]
		if from then
			-- His aim (Dec 24): the centre of the target's living men within ±45° of his front and
			-- within his range. Mostly that is the whole target, so he aims at its centre; only a
			-- target too wide for his cone (a long line close up) is cut to the part he can bear on,
			-- so a line squarely opposite still fires all along. Nobody there: he holds his shot.
			local ax, az = Arcs.aimPoint(from, fireFacing, half, manRange, men)
			if ax == nil or az == nil then
				continue
			end
			-- He lays his musket on the man nearest that line (the middle man first; once he is
			-- struck, the next), so balls centre on men, not on a gap in an open screen.
			local toCentre = RegimentSim.headingTo(from.x, from.z, ax, az)
			local aim = toCentre
			local bestOff = math.huge
			local mark: Man? = nil
			for _, e in men do
				if not e.down then
					local h = RegimentSim.headingTo(from.x, from.z, e.x, e.z)
					local off = math.abs(RegimentSim.angleDiff(h, toCentre))
					if off < bestOff and math.abs(RegimentSim.angleDiff(h, fireFacing)) <= half then
						local d = RegimentSim.distance(from.x, from.z, e.x, e.z)
						if d <= manRange then
							aim, bestOff, mark = h, off, e
						end
					end
				end
			end
			-- Dec 24 (Jeremy: "they just shouldn't shoot at all if the building is in between them
			-- and opponent"): a building between him and his mark: the nearest man in his cone he
			-- can see (a few tries), else he holds his shot.
			if grid and mark and LineOfSight.wallBetween(grid, from.x, from.z, mark.x, mark.z) then
				mark = nil
				type Seen = { man: Man, d: number }
				local near: { Seen } = {}
				for _, e in men do
					if not e.down then
						local d = RegimentSim.distance(from.x, from.z, e.x, e.z)
						local h = RegimentSim.headingTo(from.x, from.z, e.x, e.z)
						if d <= manRange and math.abs(RegimentSim.angleDiff(h, fireFacing)) <= half then
							table.insert(near, { man = e, d = d })
						end
					end
				end
				table.sort(near, function(a: Seen, b: Seen): boolean
					return a.d < b.d
				end)
				for k = 1, math.min(#near, WALL_TRIES) do
					local e = near[k].man
					if not LineOfSight.wallBetween(grid, from.x, from.z, e.x, e.z) then
						mark, aim = e, RegimentSim.headingTo(from.x, from.z, e.x, e.z)
						break
					end
				end
				if mark == nil then
					result.walled += 1
					continue
				end
			end
			-- The lock snaps and nothing goes off (every flintlock did it).
			if misfire > 0 and rng:next() < misfire then
				result.misfires += 1
				continue
			end
			-- Item 22: a rear-rank man fires through the gap in front of him. If his line to the
			-- centre would pass within LANE studs of a friend ahead, he leans a few degrees either
			-- way for a clear line (nearest first); with none he fires on the centre anyway (his
			-- ball can't hit a friend).
			if isRear[slot] and laneBlocked(from, aim) then
				for k = 1, LEAN_STEPS do
					local lean = math.rad(math.ceil(k / 2)) * (if k % 2 == 1 then 1 else -1)
					if not laneBlocked(from, aim + lean) then
						aim += lean
						break
					end
				end
			end
			result.shooters += 1
			local heading = aim + (rng:next() + rng:next() - 1) * errRad
			local dx, dz = RegimentSim.forward(heading)
			-- Walk the line of flight, nearest first; a ball that strays into a wall stops there.
			local reach = LineOfSight.wallAt(grid, from.x, from.z, dx, dz, weapon.maxRange) or weapon.maxRange
			local along: { Hit } = {}
			for _, e in men do
				if not e.down then
					local px, pz = e.x - from.x, e.z - from.z
					local t = px * dx + pz * dz
					if t > 0 and t <= reach then
						local lx, lz = px - dx * t, pz - dz * t
						if lx * lx + lz * lz <= radius2 then
							table.insert(along, { man = e, t = t })
						end
					end
				end
			end
			table.sort(along, function(a: Hit, b: Hit): boolean
				return a.t < b.t
			end)
			local struck = 0
			for _, h in along do
				if rng:next() < strikeAt(h.t) then
					h.man.down = true
					table.insert(result.victims, h.man.slot)
					struck += 1
					-- A musket ball may carry on through him into the next man in its path (at most
					-- 2 men a ball), more often close up: fire down a line's length rakes it.
					if struck >= ball.carryMax then
						break
					end
					local share =
						math.clamp((h.t - ball.carryNearRange) / (ball.carryFarRange - ball.carryNearRange), 0, 1)
					local carry = (ball.carryNear + (ball.carryFar - ball.carryNear) * share) * power -- (a heavy ball)
					if rng:next() >= carry then
						break
					end
				end
			end
		end
	end
	result.p = strike
	result.hits = #result.victims
	return result
end

Combat.HORSE_HALF = 3 -- studs of horse before and behind its rider: a ball or a splinter in it fells him too
Combat.HORSE_SHARE = 0.5 -- ... of a ball's kill chance, when it would have passed the rider himself

--[[
	The men of a regiment who sit on horses, by slot, with the way each horse faces: a horseman is as big a mark
	for a gun as his horse is (Jeremy Dec 25). Empty for foot.
]]
function Combat.horses(target: Regiment): { [number]: { x: number, z: number } }
	local out: { [number]: { x: number, z: number } } = {}
	local function add(slot: number)
		local man = if target.men then target.men[slot] else nil
		local x, z = RegimentSim.forward(if man then man.yaw else target.facing)
		out[slot] = { x = x, z = z }
	end
	if target.role == "Cavalry" then
		for slot in target.alive do
			add(slot)
		end
	elseif target.role == "Artillery" and target.gunType ~= "mortar" then
		for _, posts in Battery.posts(target.alive, target.startingStrength, #target.gunReload) do
			for _, place in BatteryDrill.RIDERS do
				if posts[place] then
					add(posts[place])
				end
			end
		end
	end
	return out
end

-- How far (x, z) is from a man at p, or from the nearest of his horse.
function Combat.reach(p: { x: number, z: number }, horse: { x: number, z: number }?, x: number, z: number): number
	if horse == nil then
		return RegimentSim.distance(p.x, p.z, x, z)
	end
	local k = math.clamp((x - p.x) * horse.x + (z - p.z) * horse.z, -Combat.HORSE_HALF, Combat.HORSE_HALF)
	return RegimentSim.distance(p.x + horse.x * k, p.z + horse.z * k, x, z)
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
	errorDeg: number?,
	extra: ShotExtra?
): ShotResult?
	local rs = if extra and extra.gun then extra.gun.roundShot else balance.roundShot
	-- Laid on the target's middle; a square is laid on its near face (R7: a square is ~100 across,
	-- and a ball laid on its hollow middle grazed past the near face and fell short of the far one).
	local ax, az = RegimentSim.center(target)
	local nearest = if target.formation == "Square" then math.huge else -math.huge
	for _, p in (if target.formation == "Square" then Men.positions(target) else {}) :: { any } do
		local d = RegimentSim.distance(gx, gz, p.x, p.z)
		if d < nearest then
			nearest, ax, az = d, p.x, p.z
		end
	end
	local range = RegimentSim.distance(gx, gz, ax, az)
	local x: ShotExtra = extra or {}
	if range > (x.range or rs.range) or range < rs.minRange then
		return nil
	end
	local err = (errorDeg or rs.errorDeg) * (x.errorMult or 1)
	local killMult = x.killMult or 1
	local heading = RegimentSim.headingTo(gx, gz, ax, az) + rng:range(-err, err) * math.pi / 180
	local dx, dz = RegimentSim.forward(heading)
	local sx = gx + dx * (range - rs.grazeShort)
	local sz = gz + dz * (range - rs.grazeShort)

	-- Candidates in path order.
	local positions = Men.positions(target)
	type Candidate = { slot: number, t: number, share: number }
	local candidates: { Candidate } = {}
	local horses = Combat.horses(target)
	for _, slot in RegimentSim.hittableSlots(target) do
		local p = positions[slot]
		local px, pz = p.x - sx, p.z - sz
		local horse, share = horses[slot], 1
		if horse then
			if math.abs(px * dz - pz * dx) > rs.killRadius then
				share = Combat.HORSE_SHARE
			end
			-- The part of his horse nearest the ball's path.
			local off, slant = px * dz - pz * dx, horse.x * dz - horse.z * dx
			local k = if math.abs(slant) > 1e-3
				then math.clamp(-off / slant, -Combat.HORSE_HALF, Combat.HORSE_HALF)
				else 0
			px, pz = px + horse.x * k, pz + horse.z * k
		end
		local t = px * dx + pz * dz
		local inSkip = t >= rs.skipStart and t <= rs.skipStart + rs.skipLength
		if t >= 0 and t <= rs.pathLength and not inSkip and math.abs(px * dz - pz * dx) <= rs.killRadius then
			table.insert(candidates, { slot = slot, t = t, share = share })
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
		if rng:next() < rs.killChance * rs.killDecay ^ #victims * killMult * c.share then
			table.insert(victims, c.slot)
		end
	end

	-- Raking: the path runs along the frontage, or down a column from the front or rear.
	local rx, rz = RegimentSim.right(target.facing)
	local alongFront = math.abs(dx * rx + dz * rz)
	local limit = math.cos(rs.rakingDeg * math.pi / 180)
	local fx, fz = RegimentSim.forward(target.facing)
	local raking = alongFront >= limit or (target.formation == "Column" and math.abs(dx * fx + dz * fz) >= limit)
	return {
		victims = victims,
		raking = raking,
		band = Arcs.band(target, gx, gz, balance),
		grazeX = sx,
		grazeZ = sz,
		dirX = dx,
		dirZ = dz,
	}
end

-- Canister falloff by range (7.4): 1 at 20 studs or less, down to 0.25 at 120. Always deadlier closer.
function Combat.canisterFalloff(range: number, balance: Balance, gun: any?): number
	local c = if gun then gun.canister else balance.canister
	if range <= c.nearRange then
		return 1
	end
	local t = math.clamp((range - c.nearRange) / (c.range - c.nearRange), 0, 1)
	return c.farFalloff + (1 - c.farFalloff) * (1 - t) ^ (c.curve or 1)
end

export type CanisterResult = { victims: { number }, band: SimTypes.Band, range: number, expected: number }

--[[
	Canister (7.4, 7B.15): one gun's blast into a 30° cone, within 120 studs. It kills
	binomial(40, 0.1 × falloff × killMult × flank) of the target's men inside the cone (×1.3 into a
	flank or the rear), picked at random among them. Bearers are skipped while any soldier lives.
	nil out of range.
]]
function Combat.canister(
	gx: number,
	gz: number,
	target: Regiment,
	rng: Rng,
	balance: Balance,
	extra: ShotExtra?
): CanisterResult?
	local c = if extra and extra.gun then extra.gun.canister else balance.canister
	local x: ShotExtra = extra or {}
	local ax, az = RegimentSim.center(target)
	local range = RegimentSim.distance(gx, gz, ax, az)
	if range > c.range then
		return nil
	end
	local band = Arcs.band(target, gx, gz, balance)
	local heading = RegimentSim.headingTo(gx, gz, ax, az)
	local half = math.rad(c.coneDeg / 2)
	local positions = Men.positions(target)
	local inCone: { number } = {}
	for _, slot in RegimentSim.hittableSlots(target) do -- bearers only once the soldiers are gone
		local p = positions[slot]
		if p and RegimentSim.distance(gx, gz, p.x, p.z) <= c.range then
			local h = RegimentSim.headingTo(gx, gz, p.x, p.z)
			if math.abs(RegimentSim.angleDiff(h, heading)) <= half then
				table.insert(inCone, slot)
			end
		end
	end
	local p = c.p
		* Combat.canisterFalloff(range, balance, x.gun)
		* (x.killMult or 1)
		* (if band == "Front" then 1 else c.flank)
	local n = 0
	for _ = 1, c.balls do
		if rng:next() < p then
			n += 1
		end
	end
	return { victims = pick(inCone, n, rng), band = band, range = range, expected = c.balls * p }
end

--[[
	A howitzer shell (7B.15): lands at the aim point ± the aim error (sideways and in range), ignores
	line of sight. Each living man within 6 studs of the burst dies with 0.25 (× killMult), nearest
	first, at most 8. Bearers are skipped while any soldier lives. Minimum range 80 studs.
]]
function Combat.shell(
	gx: number,
	gz: number,
	target: Regiment,
	rng: Rng,
	balance: Balance,
	extra: ShotExtra?
): { number }?
	local sh = balance.shell
	local x: ShotExtra = extra or {}
	local ax, az = RegimentSim.center(target)
	local range = RegimentSim.distance(gx, gz, ax, az)
	if range > (x.range or balance.roundShot.range) or range < sh.minRange then
		return nil
	end
	local err = math.tan(balance.roundShot.errorDeg * (x.errorMult or 1) * math.pi / 180) * range
	local heading = RegimentSim.headingTo(gx, gz, ax, az)
	local fx, fz = RegimentSim.forward(heading)
	local rx, rz = RegimentSim.right(heading)
	local side, long = rng:range(-err, err), rng:range(-err, err)
	local bx, bz = ax + rx * side + fx * long, az + rz * side + fz * long

	type Candidate = { slot: number, d: number }
	local positions = Men.positions(target)
	local candidates: { Candidate } = {}
	for _, slot in RegimentSim.hittableSlots(target) do
		local p = positions[slot]
		local d = RegimentSim.distance(p.x, p.z, bx, bz)
		if d <= sh.radius then
			table.insert(candidates, { slot = slot, d = d })
		end
	end
	table.sort(candidates, function(a: Candidate, b: Candidate): boolean
		if a.d == b.d then
			return a.slot < b.slot
		end
		return a.d < b.d
	end)
	local victims: { number } = {}
	local chance = sh.killChance * (x.killMult or 1)
	for _, c in candidates do
		if #victims >= sh.maxKills then
			break
		end
		if rng:next() < chance then
			table.insert(victims, c.slot)
		end
	end
	return victims
end

return Combat
