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
	Pure and deterministic, on plain fighter records: the Sim steps it with the real men (Men's
	Locomotion states) and decides kills; the clients step it with the drawn men for the look.
]]

local Brawl = {}

Brawl.REACH = 2.2 -- studs: a man fights the one he is on from here
Brawl.SPACE = 3.3 -- studs: men who aren't fighting each other keep this far apart (pairs spread out)
Brawl.PAIR = 1.9 -- studs: a man and the one he fights may come this close
Brawl.EDGE = 4.4 -- studs: a man with no free enemy waits this far off the nearest, round the edge
Brawl.MAX_ON = 3 -- attackers on one man before others look for another
Brawl.PICK_MIN, Brawl.PICK_MAX = 0.3, 0.5 -- seconds between re-picks (each man his own)
Brawl.BLOW_EVERY = 1.1 -- seconds between a man's moves (about one a second)
Brawl.CONTACT = 0.47 -- seconds into a blow that it lands (FightKeys thrust and butt)
Brawl.HANG_BACK = 8 -- studs the colour party keeps behind its own mass
Brawl.JOIN_LATE = 12 -- seconds before the colour party goes in anyway
Brawl.GUARD = 4 -- soldiers who stay by the colours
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
	now: number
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
function Brawl.step(fighters: { Fighter }, dt: number, now: number, joinColours: { [number]: boolean }): { Blow }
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
								if e.side ~= f.side and (e.key == f.target or (on[e.key] or 0) < Brawl.MAX_ON) then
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
	for _, f in fighters do
		local p = f.pos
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
				local side = (Brawl.hash01(f.key, 7) - 0.5) * 6
				gx = mx + dx / d * Brawl.HANG_BACK + (-dz / d) * side
				gz = mz + dz / d * Brawl.HANG_BACK + (dx / d) * side
				face = math.atan2(-dx, -dz)
			end
		elseif cur == nil and f.waitOn and byKey[f.waitOn] then
			-- Waiting his turn: round the edge, a few studs off, not pushing in.
			local e = byKey[f.waitOn] :: Fighter
			local dx, dz = p.x - e.pos.x, p.z - e.pos.z
			local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
			gx, gz = e.pos.x + dx / d * Brawl.EDGE, e.pos.z + dz / d * Brawl.EDGE
			face = math.atan2(-dx, -dz)
			f.blowStart = nil
		elseif cur then
			local dx, dz = cur.pos.x - p.x, cur.pos.z - p.z
			local d = math.max(math.sqrt(dx * dx + dz * dz), 1e-6)
			face = math.atan2(dx, dz)
			if d > Brawl.REACH then
				gx, gz = cur.pos.x - dx / d * Brawl.REACH * 0.9, cur.pos.z - dz / d * Brawl.REACH * 0.9
			else
				-- The charge's impact: the first man he reaches at a run, with his speed behind him.
				if f.impact > 0 then
					if now <= f.impactUntil then
						table.insert(
							blows,
							{ attacker = f, defender = cur, impact = f.impact, behind = fromBehind(f, cur) }
						)
					end
					f.impact = 0
					f.nextBlow = now + Brawl.BLOW_EVERY * 0.5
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
				end
			end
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
	-- Bodies push apart (both sides), half each, in order: nobody inside anybody.
	local space2 = Brawl.SPACE * Brawl.SPACE
	local pairSpace2 = Brawl.PAIR * Brawl.PAIR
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
								local keep = if pair then Brawl.PAIR else Brawl.SPACE
								if d2 < (if pair then pairSpace2 else space2) then
									local d = math.sqrt(d2)
									if d < 1e-6 then
										local angle = (i * 7 + b.key * 13) * 0.61803
										dx, dz, d = math.cos(angle), math.sin(angle), 1
									end
									local push = (keep - math.min(d, keep)) / 2 * 0.6
									a.pos.x -= dx / d * push
									a.pos.z -= dz / d * push
									b.pos.x += dx / d * push
									b.pos.z += dz / d * push
								end
							end
						end
					end
				end
			end
		end
	end
	return blows
end

-- The chance a landed blow kills (the Sim's roll): per blow, scaled by the attacker's Bayonet stat
-- and the charge bonus.
function Brawl.blowChance(base: number, bayonet: number, chargeMult: number): number
	return math.clamp(base * bayonet * chargeMult, 0, 0.9)
end

return Brawl
