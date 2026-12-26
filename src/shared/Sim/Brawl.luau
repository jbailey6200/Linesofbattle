--!strict
--[[
	Brawl (Jeremy Dec 22: "it should feel like a clash"): hand to hand as a free-for-all.

	When a foot charge closes to brawlAt studs (after the point-blank volley), both regiments' blocks
	dissolve: no slots, ranks, spacing or gap closing. Every man is his own fighter:
	- He picks the nearest enemy man who has fewer than MAX_ON attackers (re-picking every 0.3 to
	  0.5 s, his own moment), so a crowded front sends him round the side or into a gap.
	- He runs at his own pace (his regiment's charge speed for chargers, a surge for the defenders,
	  each man ±15%), so they arrive ragged, and stops a bayonet's reach (REACH) from his man,
	  facing him.
	- Within reach he fights: a blow every BLOW_EVERY (±25%), landing CONTACT seconds in; a blow that
	  lands is a kill chance for the server (Brawl.blowChance) and a hit / parry for the drawing.
	- Bodies push apart softly (SPACE studs, both sides), nobody stands inside another.
	- The colour party (bearers and the GUARD soldiers nearest them) hangs back behind its own mass
	  and joins last (when few of its own are left fighting, or after JOIN_LATE seconds).
	Horsemen (Fighter.mounted, Jeremy Dec 22: cavalry in full) ride as horses do (Locomotion.ride):
	- They ride at a man, cut him down with the horse's speed behind them (the impact) and ride on
	  through, THROUGH studs beyond, cutting at whoever they pass; then wheel round and come again.
	- Between passes they fight from the saddle, a longer reach (HORSE_REACH), and after a few cuts
	  ride out again. Men on foot are shouldered aside; a horse hardly moves for them.
	Pure and deterministic, on plain fighter records: the Sim steps it with the real men (Men's
	Locomotion states) and decides kills; the clients step it with the drawn men for the look.
]]

local Grid = require("./Grid")
local Locomotion = require("./Locomotion")
local Water = require("./Water")

local Brawl = {}

Brawl.REACH = 2.2 -- studs: a man fights the one he is on from here
Brawl.SPACE = 3.3 -- studs: men who aren't fighting each other keep this far apart (pairs spread out)
Brawl.PAIR = 1.9 -- studs: a man and the one he fights may come this close
Brawl.EDGE = 4.4 -- studs: a man with no free enemy waits this far off the nearest, round the edge
Brawl.MAX_ON = 3 -- attackers on one man before others look for another
Brawl.MOP_UP = 8 -- the most on one man when a side is down to its last few (outnumbered over 3 to 1)
Brawl.PICK_MIN, Brawl.PICK_MAX = 0.3, 0.5 -- seconds between re-picks (each man his own)
Brawl.BLOW_EVERY = 1.1 -- seconds between a man's moves (about one a second)
Brawl.CONTACT = 0.47 -- seconds into a blow that it lands (FightKeys thrust and butt)
Brawl.HANG_BACK = 8 -- studs the colour party keeps behind its own mass
Brawl.HORSE_HANG = 18 -- ... a mounted one
Brawl.HORSE_SETTLED = 9 -- studs: a horse this near its place behind doesn't wheel about for it
Brawl.JOIN_LATE = 12 -- seconds before the colour party goes in anyway
Brawl.GUARD = 4 -- soldiers who stay by the colours
Brawl.HORSE_REACH = 3.4 -- studs: a horseman and a man on foot reach each other from here
Brawl.HORSE_ON_HORSE = 6.2 -- studs: two horsemen reach each other from here, side by side
Brawl.HORSE_PAIR = 2.6 -- studs: ... and may come this close
Brawl.HORSE_SPACE = 5.4 -- studs: two horses keep this far apart
Brawl.HORSE_YIELD = 0.12 -- the share of a push the horse takes (the man on foot takes the rest)
Brawl.GIVE_WAY = 30 -- studs/s, at most, he is pushed aside, or steps out of the way of a scene (clients)
Brawl.THROUGH = 22 -- studs a horseman rides on past the man he struck
Brawl.THROUGH_SECONDS = 2.5 -- ... for at most this long
Brawl.PASS_CUT = 5 -- studs: a man this close to a passing horseman is cut at
Brawl.STAY = 0.45 -- after a cut at the halt, the chance he stays for another (else he rides out)
Brawl.GALLOP = 32 -- studs/s of charging horsemen
Brawl.CANTER = 18 -- ... after the first pass, and of horsemen who are charged
Brawl.SURGE = 9 -- studs/s the defenders surge forward at (the chargers run at their charge speed)

export type Fighter = {
	key: number, -- regiment id * 1000 + slot
	group: number, -- regiment id
	side: number,
	pos: { x: number, z: number, yaw: number }, -- the man's position (a Locomotion state works)
	speed: number, -- studs/s, his own
	colours: boolean, -- bearer or guard: hangs back, joins last
	target: number?, -- the key of the man he is on
	waitOn: number?, -- no free enemy: the key of the one he circles, waiting his turn
	nextPick: number,
	blowStart: number?, -- when his current blow began
	nextBlow: number,
	landed: boolean, -- his current blow has landed
	impact: number, -- kill chance when he first reaches a man at a run (the charge's impact), 0 none
	impactUntil: number, -- the impact counts only this soon after the clash began
	mounted: boolean, -- a horseman
	through: { x: number, z: number }?, -- riding on through to here
	throughUntil: number,
	lastCut: number?, -- the key of the man he last cut at in passing
	alone: boolean?, -- (clients) never paired in a scene: a bearer, a battery's man
	blade: boolean?, -- (clients) he fights with a sword, not the bayonet
	lance: boolean?, -- (clients) a horseman's lance, not a sabre
	held: boolean?, -- (clients) in a paired scene: Bouts moves him, not the brawl
}

-- A small deterministic hash in [0, 1).
function Brawl.hash01(a: number, b: number): number
	local h = (a * 73856093 + b * 19349663 + 83492791) % 2147483647
	h = (h * 48271) % 2147483647
	return (h % 100003) / 100003
end

function Brawl.newFighter(
	regimentId: number,
	slot: number,
	side: number,
	pos: { x: number, z: number, yaw: number },
	speed: number,
	colours: boolean,
	now: number,
	mounted: boolean?
): Fighter
	local u = Brawl.hash01(regimentId, slot)
	return {
		key = regimentId * 1000 + slot,
		group = regimentId,
		side = side,
		pos = pos,
		speed = speed * (0.85 + 0.3 * u),
		colours = colours,
		target = nil,
		waitOn = nil,
		nextPick = now + u * Brawl.PICK_MIN,
		blowStart = nil,
		nextBlow = now + u * Brawl.BLOW_EVERY,
		landed = false,
		impact = 0,
		impactUntil = 0,
		mounted = mounted == true,
		through = nil,
		throughUntil = 0,
		lastCut = nil,
	}
end

export type Blow = { attacker: Fighter, defender: Fighter, impact: number?, behind: boolean }

-- Is a blow from `a` on `d` from behind him (he faces away from it)?
local function fromBehind(a: Fighter, d: Fighter): boolean
	local dx, dz = a.pos.x - d.pos.x, a.pos.z - d.pos.z
	local fx, fz = math.sin(d.pos.yaw), math.cos(d.pos.yaw)
	local len = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
	return (dx * fx + dz * fz) / len < -0.3
end

-- One step of a brawl: picking, moving, spacing, blows. `fighters` are every man of every regiment
-- in it (both sides), in a stable order. Returns the blows that landed this step. `joinColours`
-- says, per regiment id, whether its colour party may go in now.
-- `footReach` (the clients' drawn brawls only; the Sim never passes it): two men on foot stop this far
-- apart and strike no blows of their own: the paired scenes (Render/Anim/Bouts) take them from there.
function Brawl.step(
	fighters: { Fighter },
	dt: number,
	now: number,
	joinColours: { [number]: boolean },
	footReach: number?,
	grid: Grid.Grid?
): { Blow }
	-- (Where each man stood: nobody fights his way into the river. Water.)
	local stood: { { x: number, z: number } } = {}
	if grid then
		for i, f in fighters do
			stood[i] = { x = f.pos.x, z = f.pos.z }
		end
	end
	local byKey: { [number]: Fighter } = {}
	for _, f in fighters do
		byKey[f.key] = f
	end
	-- How many are on each man (from last step's picks), and each regiment's mass centre.
	local on: { [number]: number } = {}
	local mass: { [number]: { x: number, z: number, n: number } } = {}
	for _, f in fighters do
		local t = f.target
		if t and byKey[t] then
			on[t] = (on[t] or 0) + 1
		end
		if not f.colours then
			local m = mass[f.group]
			if m == nil then
				m = { x = 0, z = 0, n = 0 }
				mass[f.group] = m
			end
			m.x += f.pos.x
			m.z += f.pos.z
			m.n += 1
		end
	end
	-- The last few men of a side are mobbed: more than MAX_ON each once they are outnumbered past it.
	local count: { [number]: number } = {}
	for _, f in fighters do
		count[f.side] = (count[f.side] or 0) + 1
	end
	local function maxOn(e: Fighter): number
		local share = math.ceil((#fighters - count[e.side]) / count[e.side])
		return math.clamp(share, Brawl.MAX_ON, Brawl.MOP_UP)
	end
	-- Coarse cells for nearest-enemy picking and spacing.
	local CELL = 6
	local cells: { [number]: { Fighter } } = {}
	local function cellKey(x: number, z: number): number
		return math.floor(x / CELL) * 100003 + math.floor(z / CELL)
	end
	for _, f in fighters do
		local k = cellKey(f.pos.x, f.pos.z)
		local list = cells[k]
		if list == nil then
			list = {}
			cells[k] = list
		end
		table.insert(list, f)
	end
	local function nearestEnemy(f: Fighter): (Fighter?, boolean)
		local cx, cz = math.floor(f.pos.x / CELL), math.floor(f.pos.z / CELL)
		local best: Fighter? = nil
		local bestD = math.huge
		for ring = 0, 12 do
			for ix = cx - ring, cx + ring do
				for iz = cz - ring, cz + ring do
					if math.max(math.abs(ix - cx), math.abs(iz - cz)) == ring then
						local list = cells[ix * 100003 + iz]
						if list then
							for _, e in list do
								if e.side ~= f.side and (e.key == f.target or (on[e.key] or 0) < maxOn(e)) then
									local d = (e.pos.x - f.pos.x) ^ 2 + (e.pos.z - f.pos.z) ^ 2
									if d < bestD then
										best, bestD = e, d
									end
								end
							end
						end
					end
				end
			end
			if best and ring >= 1 then
				return best, true -- a ring beyond the one the nearest was found in can't hold a nearer one
			end
		end
		-- Everyone has enough on him (colour party included): the nearest enemy, to wait by.
		for _, e in fighters do
			if e.side ~= f.side then
				local d = (e.pos.x - f.pos.x) ^ 2 + (e.pos.z - f.pos.z) ^ 2
				if d < bestD then
					best, bestD = e, d
				end
			end
		end
		return best, false
	end

	local blows: { Blow } = {}
	-- Riding on past (x, z), the way he is going.
	local function rideOut(f: Fighter)
		local p = f.pos
		local lean = (Brawl.hash01(f.key, math.floor(now * 10)) - 0.5) * 0.7
		f.through = {
			x = p.x + math.sin(p.yaw + lean) * Brawl.THROUGH,
			z = p.z + math.cos(p.yaw + lean) * Brawl.THROUGH,
		}
		f.throughUntil = now + Brawl.THROUGH_SECONDS
	end
	-- The nearest enemy within `reach` of him (nil: none).
	local function inReach(f: Fighter, reach: number, notKey: number?): Fighter?
		local cx, cz = math.floor(f.pos.x / CELL), math.floor(f.pos.z / CELL)
		local best: Fighter? = nil
		local bestD = reach * reach
		for ix = cx - 1, cx + 1 do
			for iz = cz - 1, cz + 1 do
				for _, e in cells[ix * 100003 + iz] or {} do
					if e.side ~= f.side and e.key ~= notKey then
						local d = (e.pos.x - f.pos.x) ^ 2 + (e.pos.z - f.pos.z) ^ 2
						if d < bestD then
							best, bestD = e, d
						end
					end
				end
			end
		end
		return best
	end
	for _, f in fighters do
		if f.held then
			continue
		end
		local p = f.pos
		local through = f.through
		if through then
			-- Riding through: cut at whoever he passes, then come round again.
			local speed = Locomotion.ride(p :: any, through.x, through.z, nil, dt, f.speed)
			local victim = if now >= f.nextBlow then inReach(f, Brawl.PASS_CUT, f.lastCut) else nil
			if victim then
				f.blowStart = now
				f.lastCut = victim.key
				f.nextBlow = now + Brawl.BLOW_EVERY * 0.6
				local fresh = f.impact > 0 and now <= f.impactUntil
				table.insert(blows, {
					attacker = f,
					defender = victim,
					impact = if fresh then f.impact * 0.5 else nil, -- the second man he rides at
					behind = fromBehind(f, victim),
				})
				f.impact = 0
			end
			if f.blowStart and now - f.blowStart >= Brawl.BLOW_EVERY * 0.6 then
				f.blowStart = nil
			end
			local left = (through.x - p.x) ^ 2 + (through.z - p.z) ^ 2
			if left < 9 or now >= f.throughUntil or speed < 1 then
				f.through = nil
				f.target = nil
				f.waitOn = nil
				f.lastCut = nil
				f.nextPick = now
				f.speed = math.min(f.speed, Brawl.CANTER * (0.85 + 0.3 * Brawl.hash01(f.key, 3)))
			end
			continue
		end
		local cur = if f.target then byKey[f.target] else nil
		local hang = f.colours and not joinColours[f.group]
		if not hang and ((cur == nil and (f.waitOn == nil or now >= f.nextPick)) or now >= f.nextPick) then
			local old = f.target
			local e, free = nearestEnemy(f)
			f.target = if e and free then e.key else nil
			f.waitOn = if e and not free then e.key else nil
			if old and on[old] and f.target ~= old then
				on[old] -= 1
			end
			if f.target and f.target ~= old then
				on[f.target] = (on[f.target] or 0) + 1
			end
			f.nextPick = now
				+ Brawl.PICK_MIN
				+ (Brawl.PICK_MAX - Brawl.PICK_MIN) * Brawl.hash01(f.key, math.floor(now * 10))
			cur = if f.target then byKey[f.target] else nil
		end
		local gx, gz, face: number?
		if hang then
			-- Behind his own mass, away from the enemy's.
			local m = mass[f.group]
			local ex, ez, en = 0, 0, 0
			for g, mm in mass do
				if g ~= f.group and mm.n > 0 then
					local enemy = false
					for _, o in fighters do
						if o.group == g then
							enemy = o.side ~= f.side
							break
						end
					end
					if enemy then
						ex += mm.x / mm.n
						ez += mm.z / mm.n
						en += 1
					end
				end
			end
			if m and m.n > 0 and en > 0 then
				local mx, mz = m.x / m.n, m.z / m.n
				ex, ez = ex / en, ez / en
				local dx, dz = mx - ex, mz - ez
				local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
				local side = (Brawl.hash01(f.key, 7) - 0.5) * (if f.mounted then 24 else 6)
				local back = if f.mounted then Brawl.HORSE_HANG else Brawl.HANG_BACK
				gx = mx + dx / d * back + (-dz / d) * side
				gz = mz + dz / d * back + (dx / d) * side
				face = math.atan2(-dx, -dz)
			end
		elseif cur == nil and f.waitOn and byKey[f.waitOn] then
			-- Waiting his turn: round the edge, a few studs off, not pushing in.
			local e = byKey[f.waitOn] :: Fighter
			local dx, dz = p.x - e.pos.x, p.z - e.pos.z
			local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
			local edge = if footReach then footReach else Brawl.EDGE
			gx, gz = e.pos.x + dx / d * edge, e.pos.z + dz / d * edge
			face = math.atan2(-dx, -dz)
			f.blowStart = nil
		elseif cur then
			local dx, dz = cur.pos.x - p.x, cur.pos.z - p.z
			local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
			face = math.atan2(dx, dz)
			local reach = if f.mounted and cur.mounted
				then Brawl.HORSE_ON_HORSE
				elseif f.mounted or cur.mounted then Brawl.HORSE_REACH
				else (footReach or Brawl.REACH)
			if d > reach then
				gx, gz = cur.pos.x - dx / d * reach * 0.9, cur.pos.z - dz / d * reach * 0.9
			elseif footReach and not f.mounted and not cur.mounted then
				f.blowStart = nil -- on guard till his scene begins
			else
				-- The charge's impact: the first man he reaches at a run, with his speed behind him.
				if f.impact > 0 then
					if now <= f.impactUntil then
						table.insert(
							blows,
							{ attacker = f, defender = cur, impact = f.impact, behind = fromBehind(f, cur) }
						)
					end
					f.nextBlow = now + Brawl.BLOW_EVERY * 0.5
					if f.mounted then
						f.lastCut = cur.key
						f.blowStart = now
						f.nextBlow = now + Brawl.BLOW_EVERY * 0.3
						rideOut(f) -- on through them, with the impact left for one more man
						continue
					end
					f.impact = 0
				end
				-- On him: blows.
				if f.blowStart == nil and now >= f.nextBlow then
					f.blowStart = now
					f.landed = false
				end
				local bs = f.blowStart
				if bs and not f.landed and now - bs >= Brawl.CONTACT then
					f.landed = true
					table.insert(blows, { attacker = f, defender = cur, impact = nil, behind = fromBehind(f, cur) })
				end
				if bs and now - bs >= Brawl.BLOW_EVERY * 0.6 then
					f.blowStart = nil
					f.nextBlow = now + Brawl.BLOW_EVERY * (0.5 + 0.5 * Brawl.hash01(f.key, math.floor(now * 7)))
					if f.mounted and Brawl.hash01(f.key, math.floor(now * 11)) > Brawl.STAY then
						rideOut(f)
					end
				end
			end
		end
		if f.mounted then
			local near = if hang then Brawl.HORSE_SETTLED else 0.5
			if hang and gx and gz and (gx - p.x) * math.sin(p.yaw) + (gz - p.z) * math.cos(p.yaw) < 0 then
				gx, gz = nil, nil -- overshot: he pulls up and lets his own go on ahead, no wheeling back
			end
			if gx and gz and (gx - p.x) ^ 2 + (gz - p.z) ^ 2 > near * near then
				-- At a man he rides flat out; to a place behind his own he pulls up there.
				Locomotion.ride(p :: any, gx, gz, if cur then nil else face, dt, f.speed)
			elseif face then
				-- Pulls up, then stands turning to face his man.
				local v = math.sqrt((p :: any).vx ^ 2 + (p :: any).vz ^ 2)
				if v > Locomotion.HORSE_SHUFFLE_SPEED then
					-- (Half his braking distance: at the whole of it, asked anew every step, he never slows.)
					local stop = v * v / (4 * Locomotion.HORSE_BRAKE)
					Locomotion.ride(
						p :: any,
						p.x + math.sin(p.yaw) * stop,
						p.z + math.cos(p.yaw) * stop,
						face,
						dt,
						f.speed
					)
				else
					Locomotion.ride(p :: any, p.x, p.z, face, dt, f.speed)
				end
			end
			continue
		end
		if gx and gz then
			local dx, dz = gx - p.x, gz - p.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0.05 then
				local stepLen = math.min(d, f.speed * dt)
				p.x += dx / d * stepLen
				p.z += dz / d * stepLen
			end
		end
		if face then
			p.yaw = face
		end
	end
	-- (Drawn, 60 times a second: a crowd's pushes add up to a jump, so each man is moved at most GIVE_WAY.)
	local before: { { x: number, z: number } } = {}
	if footReach then
		for i, f in fighters do
			before[i] = { x = f.pos.x, z = f.pos.z }
		end
	end
	-- Bodies push apart (both sides), half each, in order: nobody inside anybody.
	for _ = 1, 2 do
		table.clear(cells)
		for _, f in fighters do
			local k = cellKey(f.pos.x, f.pos.z)
			local list = cells[k]
			if list == nil then
				list = {}
				cells[k] = list
			end
			table.insert(list, f)
		end
		for i, a in fighters do
			local cx, cz = math.floor(a.pos.x / CELL), math.floor(a.pos.z / CELL)
			for ix = cx - 1, cx + 1 do
				for iz = cz - 1, cz + 1 do
					local list = cells[ix * 100003 + iz]
					if list then
						for _, b in list do
							if b.key > a.key then
								local dx, dz = b.pos.x - a.pos.x, b.pos.z - a.pos.z
								local d2 = dx * dx + dz * dz
								local pair = a.target == b.key or b.target == a.key
								local keep = if a.mounted and b.mounted
									then Brawl.HORSE_SPACE
									elseif a.mounted or b.mounted then Brawl.HORSE_PAIR
									elseif pair then Brawl.PAIR
									else Brawl.SPACE
								if d2 < keep * keep then
									local d = math.sqrt(d2)
									if d < 1e-6 then
										local angle = (i * 7 + b.key * 13) * 0.61803
										dx, dz, d = math.cos(angle), math.sin(angle), 1
									end
									local push = (keep - math.min(d, keep)) * 0.6
									local share = if a.mounted == b.mounted
										then 0.5
										elseif a.mounted then Brawl.HORSE_YIELD
										else 1 - Brawl.HORSE_YIELD
									if a.held or b.held then
										-- A man in a scene keeps his mark; the other gives way (two such: Bouts).
										share = if a.held then 0 else 1
										push = if a.held and b.held then 0 else math.min(push, Brawl.GIVE_WAY * dt)
									end
									a.pos.x -= dx / d * push * share
									a.pos.z -= dz / d * push * share
									b.pos.x += dx / d * push * (1 - share)
									b.pos.z += dz / d * push * (1 - share)
								end
							end
						end
					end
				end
			end
		end
	end
	for i, was in before do
		local p = fighters[i].pos
		local dx, dz = p.x - was.x, p.z - was.z
		local d = math.sqrt(dx * dx + dz * dz)
		local most = Brawl.GIVE_WAY * dt
		if d > most then
			p.x, p.z = was.x + dx / d * most, was.z + dz / d * most
		end
	end
	for i, was in stood do
		local p = fighters[i].pos
		p.x, p.z = Water.step(grid, was.x, was.z, p.x, p.z)
	end
	return blows
end

-- The chance a landed blow kills (the Sim's roll): per blow, scaled by the attacker's Bayonet stat
-- and the charge bonus.
function Brawl.blowChance(base: number, bayonet: number, chargeMult: number): number
	return math.clamp(base * bayonet * chargeMult, 0, 0.9)
end

return Brawl
