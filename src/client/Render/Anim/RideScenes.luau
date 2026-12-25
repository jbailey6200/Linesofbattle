--!strict
--[[
	RideScenes (Jeremy Dec 25: "cav charge animations with lance and sword and then the fight from horseback
	against both"): cavalry's half of the paired scenes, beside Bouts, which pairs the men on foot.

	- A pass: a horseman coming on fast at a man on foot rides by with him on the right hand (PASS_LANE), and
	  the man turns to face the horse. The two clips' clock is set so that the point arrives as the man does.
	  Nobody falls (the point is turned, he throws himself aside), or he is run through and thrown.
	- A halt: the horseman pulls up instead, the man on foot comes to his place by the horse's right shoulder,
	  and they fight, scene after scene, until one dies or the horseman rides out.
	- Two horsemen: they pass right hand to right hand at the gallop, or halt side by side and fight.
	- The server alone says who dies: slay(), as in Bouts. A man on foot whom nobody is on but an enemy
	  horseman is about to reach is taken by him. Whoever can't be shown falls at once, as before.
	While a man is in a scene (Fighter.held) this moves him, not the brawl.
	Pure, on the Brawl fighters, so Lune tests it. SoldierRenderer steps it, RegimentView plays clip().
]]

local SceneList = require("./SceneList")

local RideScenes = {}

local V, LANE = SceneList.PASS_SPEED, SceneList.PASS_LANE
local AWAY, OFF, SIDE = SceneList.HALT_AWAY, math.rad(SceneList.HALT_OFF), SceneList.SIDE_BY_SIDE
local PASS_SIDE = SIDE - 0.3 -- studs between two riders' lines as they pass
local PASS_AHEAD = 3.2 -- ... and how far ahead the other is as the blades meet
local SEAT = 0.417
RideScenes.SEAT = SEAT -- studs the rider sits behind his horse's middle (its position)
RideScenes.FAST = 13 -- studs/s: a horseman this fast goes by, a slower one pulls up
RideScenes.NEAR, RideScenes.FAR = 9, 26 -- studs: how near and far the man may be as a pass begins
RideScenes.HALT = 12 -- studs from his man a horseman may pull up
RideScenes.CONE = math.rad(40) -- the man is this near dead ahead
RideScenes.COMMIT = 0.3 -- seconds into a pass up to which it may still turn into a kill
RideScenes.RELEASE = 1.0 -- seconds into a pass the horseman rides his own way again (his clip plays on)
RideScenes.CLEAR = 1.6 -- ... and the man on foot is up and free
RideScenes.WITHIN = 1.1 -- seconds from slay() to the blow, at most
RideScenes.PASSES = 0.55 -- a horseman past his first charge goes by again this often, else he pulls up
RideScenes.STAY = 0.45 -- after a scene at the halt he stays for another this often
RideScenes.PATIENCE = 3 -- seconds to be on their marks, or it is given up
RideScenes.LIMP = 0.1 -- seconds after the blow a horseman is out of the saddle
RideScenes.AFTER = 1.1 -- seconds after his blow the one who killed is free
RideScenes.THROUGH, RideScenes.THROUGH_SECONDS = 22, 2.5 -- as Brawl's: he rides on this far, for this long
RideScenes.CONTACT = 0.47 -- Brawl.CONTACT: seconds from a blow's start to its landing
local ACCEL, BRAKE = 30, 70 -- studs/s²
local WALK, TURN = 9, math.rad(400) -- a man on foot, hurrying: studs/s and radians/s
local PIVOT, SHIFT = 2.6, 8 -- a horse coming to its mark: radians/s and studs/s

export type Pos = { x: number, z: number, yaw: number, vx: number?, vz: number? }
export type Man = {
	key: number,
	side: number,
	pos: Pos,
	target: number?,
	mounted: boolean?,
	alone: boolean?,
	colours: boolean?,
	blade: boolean?, -- on foot: a sword
	lance: boolean?, -- mounted: a lance
	held: boolean?,
	blowStart: number?,
	nextBlow: number?,
	nextPick: number?,
	impact: number?,
	speed: number?,
	through: any?,
	throughUntil: number?,
	lastCut: number?,
	walking: boolean?,
}
export type Pair = {
	kind: string, -- as SceneList.RIDES: pass, halt, rr, rrpass
	r: Man, -- the horseman
	m: Man, -- the man on foot, or the other horseman
	scene: string?,
	since: number, -- when the scene (its second 0) began or will, or the last one ended
	began: number,
	speed: number, -- the horse's, and the other's
	speed2: number,
	brake: number, -- halt: studs/s² he pulls up at
	x: number, -- rr: the first rider's mark
	z: number,
	yaw: number,
	pause: number,
	count: number,
	dead: number?, -- the key of the one who dies in it
	ends: number?,
	rGone: boolean?, -- already riding (or lying) his own way
	mGone: boolean?,
}
-- As Bouts.Dying. rider: he was in the saddle, and at `down` he goes limp and off it (RiderFall): his clip ends there.
export type Dying = {
	clip: string,
	since: number,
	seconds: number,
	blow: number,
	down: number,
	pos: Pos,
	rider: boolean,
}
type Tail = { clip: string, since: number, seconds: number }
export type State = {
	pairs: { Pair },
	of: { [number]: Pair },
	dying: { [number]: Dying },
	tails: { [number]: Tail }, -- a horseman's clip after the scene has let him go
}

function RideScenes.new(): State
	return { pairs = {}, of = {}, dying = {}, tails = {} }
end

local function hash01(a: number, b: number): number
	local h = (math.floor(a) * 73856093 + math.floor(b * 1000) * 19349663 + 83492791) % 2147483647
	h = (h * 48271) % 2147483647
	return (h % 100003) / 100003
end

local function wrap(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

local function toward(from: number, to: number, most: number): number
	return from + math.clamp(to - from, -most, most)
end

local function turnTo(p: Pos, yaw: number, most: number): number
	local left = wrap(yaw - p.yaw)
	p.yaw = wrap(p.yaw + math.clamp(left, -most, most))
	return math.abs(left)
end

local function speedOf(p: Pos): number
	return math.sqrt((p.vx or 0) ^ 2 + (p.vz or 0) ^ 2)
end

-- How far ahead of `p` (and to its right) the point is, and how far off.
local function seen(p: Pos, x: number, z: number): (number, number, number)
	local dx, dz = x - p.x, z - p.z
	local s, c = math.sin(p.yaw), math.cos(p.yaw)
	return dx * s + dz * c, dz * s - dx * c, math.sqrt(dx * dx + dz * dz)
end

local function clipOf(scene: string, role: string, m: Man): string
	if m.mounted then
		return `ride_{scene}_{role}` -- (SoldierFactory.riderClip: a lance has its own)
	end
	return if m.blade then `hand_{scene}_{role}` else `{scene}_{role}`
end

local function roleOf(p: Pair, m: Man): string
	return if m == p.r then "r" elseif m.mounted then "q" else "d"
end

local function reach(m: Man): number
	return (if m.lance then SceneList.PASS_REACH_LANCE else SceneList.PASS_REACH) + SEAT
end

local function free(state: State, p: Pair, m: Man, now: number)
	if state.of[m.key] == p then
		state.of[m.key] = nil
		m.held, m.walking, m.blowStart, m.target = nil, nil, nil, nil
		m.nextPick = now
	end
end

-- He rides on out of it, straight ahead, as after any blow at the gallop (Brawl).
local function rideOut(state: State, p: Pair, m: Man, now: number, speed: number)
	if state.of[m.key] ~= p then
		return
	end
	local other = if m == p.r then p.m else p.r
	free(state, p, m, now)
	local yaw = m.pos.yaw
	m.pos.vx, m.pos.vz = math.sin(yaw) * speed, math.cos(yaw) * speed
	m.through = {
		x = m.pos.x + math.sin(yaw) * RideScenes.THROUGH,
		z = m.pos.z + math.cos(yaw) * RideScenes.THROUGH,
	}
	m.throughUntil = now + RideScenes.THROUGH_SECONDS
	m.lastCut = other.key
	m.nextBlow = now + 0.5
	m.impact = 0
	if p.scene then
		local s = SceneList.RIDES[p.scene]
		state.tails[m.key] = { clip = clipOf(p.scene, roleOf(p, m), m), since = p.since, seconds = s.seconds }
	end
end

local function close(state: State, p: Pair, now: number)
	free(state, p, p.r, now)
	free(state, p, p.m, now)
	local i = table.find(state.pairs, p)
	if i then
		table.remove(state.pairs, i)
	end
end

local function open(state: State, kind: string, r: Man, m: Man, now: number): Pair
	local p: Pair = {
		kind = kind,
		r = r,
		m = m,
		scene = nil,
		since = now,
		began = now,
		speed = speedOf(r.pos),
		speed2 = speedOf(m.pos),
		brake = BRAKE,
		x = r.pos.x,
		z = r.pos.z,
		yaw = r.pos.yaw,
		pause = 0,
		count = 0,
	}
	if kind == "halt" then
		-- He pulls up so that the man is as far ahead of him as his mark is.
		local ahead = seen(r.pos, m.pos.x, m.pos.z)
		local room = math.max(ahead + SEAT - AWAY * math.cos(OFF), 0.1)
		p.brake = math.clamp(p.speed * p.speed / (2 * room), 18, BRAKE)
	elseif kind == "rr" then
		-- Each gives or gains half of what lies between them and their marks.
		p.yaw = r.pos.yaw + wrap(m.pos.yaw + math.pi - r.pos.yaw) / 2
		local cx, cz = (r.pos.x + m.pos.x) / 2, (r.pos.z + m.pos.z) / 2
		p.x = cx + math.cos(p.yaw) * SIDE / 2 + math.sin(p.yaw) * SEAT
		p.z = cz - math.sin(p.yaw) * SIDE / 2 + math.cos(p.yaw) * SEAT
	end
	for _, f in { r, m } do
		f.held = true
		f.blowStart = nil
		f.through = nil
		state.of[f.key] = p
		state.tails[f.key] = nil
	end
	r.target, m.target = m.key, r.key
	table.insert(state.pairs, p)
	return p
end

-- What this horseman may begin with that enemy, or nil.
local function meeting(r: Man, e: Man, now: number): string?
	local ahead, _, dist = seen(r.pos, e.pos.x, e.pos.z)
	local v = speedOf(r.pos)
	local before = ahead > dist * math.cos(RideScenes.CONE)
	if e.mounted then
		if e.colours then
			return nil
		end
		local back = seen(e.pos, r.pos.x, r.pos.z)
		local v2 = speedOf(e.pos)
		if v >= RideScenes.FAST and v2 >= RideScenes.FAST then
			local opposed = before and back > dist * math.cos(RideScenes.CONE)
			local least = PASS_AHEAD + (v + v2) * 0.2
			return if opposed and dist >= least and dist <= least + 30 then "rrpass" else nil
		end
		return if dist <= RideScenes.HALT and math.min(v, v2) < RideScenes.FAST then "rr" else nil
	end
	if v >= RideScenes.FAST then
		if not before or dist < RideScenes.NEAR or dist > RideScenes.FAR then
			return nil
		end
		if (r.impact or 0) > 0 or hash01(r.key + e.key * 3, math.floor(now / 4)) < RideScenes.PASSES then
			return if ahead >= reach(r) + v * 0.2 then "pass" else nil
		end
		return if dist <= RideScenes.HALT and ahead >= AWAY * math.cos(OFF) + v * v / (2 * BRAKE) then "halt" else nil
	end
	return if dist <= RideScenes.HALT * 0.8 then "halt" else nil
end

-- Seconds a horse at speed v takes over `s` studs of a pass (it comes to V on the way).
local function eta(s: number, v: number): number
	local settle = math.abs(v - V) / ACCEL
	local mean = (v + V) / 2
	return if s < mean * settle then s / mean else settle + (s - mean * settle) / V
end

local function may(m: Man): boolean
	return not m.held and not m.alone
end

-- The pair's horse goes on at its pass's speed, steering to leave the other `side` studs to its right.
local function gallop(r: Man, speed: number, x: number, z: number, side: number, dt: number): number
	local pos = r.pos
	local dx, dz = x - pos.x, z - pos.z
	local d = math.sqrt(dx * dx + dz * dz)
	speed = toward(speed, V, ACCEL * dt)
	if seen(pos, x, z) > 3 then
		turnTo(pos, math.atan2(dx, dz) + math.asin(math.clamp(side / d, 0, 0.9)), 2.4 * dt)
	end
	local vx, vz = math.sin(pos.yaw) * speed, math.cos(pos.yaw) * speed
	pos.vx, pos.vz = vx, vz
	pos.x += vx * dt
	pos.z += vz * dt
	return speed
end

-- A horse brought to a mark; whether it is there.
local function rideTo(r: Man, speed: number, x: number, z: number, yaw: number, dt: number): (boolean, number)
	local pos = r.pos
	local dx, dz = x - pos.x, z - pos.z
	local d = math.sqrt(dx * dx + dz * dz)
	speed = math.max(speed - BRAKE * 0.7 * dt, SHIFT)
	local step = math.min(speed * dt, d)
	if d > 1e-6 then
		pos.x += dx / d * step
		pos.z += dz / d * step
	end
	pos.vx, pos.vz = 0, 0
	local left = turnTo(pos, yaw, PIVOT * dt)
	return d - step < 0.3 and left < math.rad(10), speed
end

local function walkTo(m: Man, x: number, z: number, yaw: number, dt: number): boolean
	local pos = m.pos
	local dx, dz = x - pos.x, z - pos.z
	local d = math.sqrt(dx * dx + dz * dz)
	local step = math.min(WALK * dt, d)
	if d > 1e-6 then
		pos.x += dx / d * step
		pos.z += dz / d * step
	end
	local left = turnTo(pos, yaw, TURN * dt)
	m.walking = d > 0.4
	return d - step < 0.4 and left < math.rad(12)
end

-- Where the man on foot stands by a horse halted at (x, z), and the way he faces.
function RideScenes.beside(x: number, z: number, yaw: number): (number, number, number)
	local rx, rz = x - math.sin(yaw) * SEAT, z - math.cos(yaw) * SEAT
	local a = yaw - OFF
	return rx + math.sin(a) * AWAY, rz + math.cos(a) * AWAY, a + math.pi
end

-- The other rider's mark beside one halted at (x, z).
function RideScenes.other(x: number, z: number, yaw: number): (number, number, number)
	return x - math.cos(yaw) * SIDE - 2 * math.sin(yaw) * SEAT,
		z + math.sin(yaw) * SIDE - 2 * math.cos(yaw) * SEAT,
		yaw + math.pi
end

-- Moves both, and says whether they are on their marks (a pass: whether its clips run).
local function move(p: Pair, dt: number, now: number): boolean
	local r, m = p.r, p.m
	if p.kind == "pass" then
		if not p.rGone then
			p.speed = gallop(r, p.speed, m.pos.x, m.pos.z, LANE, dt)
		end
		local ahead = seen(r.pos, m.pos.x, m.pos.z)
		if ahead > 3 and not p.mGone then
			turnTo(m.pos, r.pos.yaw + math.pi, TURN * dt)
		end
		m.walking = nil
		if p.scene == nil or now - p.since < RideScenes.COMMIT then
			p.since = now - (SceneList.RIDES.pass_miss.contacts[1] - eta(ahead - reach(r), p.speed))
		end
		return now >= p.since
	elseif p.kind == "rrpass" then
		local rx, rz = r.pos.x, r.pos.z
		if not p.rGone then
			p.speed = gallop(r, p.speed, m.pos.x, m.pos.z, PASS_SIDE, dt)
		end
		if not p.mGone then
			p.speed2 = gallop(m, p.speed2, rx, rz, PASS_SIDE, dt)
		end
		if p.scene == nil or now - p.since < RideScenes.COMMIT then
			local ahead = seen(r.pos, m.pos.x, m.pos.z)
			p.since = now
				- (
					SceneList.RIDES.rr_pass.contacts[1]
					- eta((ahead + 2 * SEAT - PASS_AHEAD) / 2, (p.speed + p.speed2) / 2)
				)
		end
		return now >= p.since
	elseif p.kind == "halt" then
		local pos = r.pos
		p.speed = math.max(p.speed - p.brake * dt, 0)
		local s, c = math.sin(pos.yaw), math.cos(pos.yaw)
		pos.vx, pos.vz = s * p.speed, c * p.speed
		pos.x += s * p.speed * dt
		pos.z += c * p.speed * dt
		if p.mGone or p.scene and p.dead == m.key then
			return true
		end
		-- The man goes to his place by where the horse will stand; a standing horse turns its shoulder to him.
		local stop = p.speed * p.speed / (2 * p.brake)
		local there = true
		if p.scene == nil and p.speed < 1 then
			local want = math.atan2(m.pos.x - pos.x, m.pos.z - pos.z) + OFF
			there = math.abs(wrap(want - pos.yaw)) < math.rad(25)
			if not there then
				turnTo(pos, want, PIVOT * dt)
			end
		end
		local x, z, yaw = RideScenes.beside(pos.x + s * stop, pos.z + c * stop, pos.yaw)
		return walkTo(m, x, z, yaw, dt) and there and p.speed < 1
	end
	local a, b = true, true
	if not p.rGone and p.dead ~= r.key then
		a, p.speed = rideTo(r, p.speed, p.x, p.z, p.yaw, dt)
	end
	if not p.mGone and p.dead ~= m.key then
		local x, z, yaw = RideScenes.other(p.x, p.z, p.yaw)
		b, p.speed2 = rideTo(m, p.speed2, x, z, yaw, dt)
	end
	return a and b
end

local NEXT: { [string]: string } = { pass = "pass_miss", halt = "halt_press", rr = "rr_press", rrpass = "rr_pass" }

--[[
	One frame, after Bouts.step and before Brawl.step: lets go of whoever has left, pairs horsemen with the
	men they come at, moves each pair and its scene on. `fighters`: every living drawn fighter.
]]
function RideScenes.step(state: State, fighters: { Man }, dt: number, now: number)
	local byKey: { [number]: Man } = {}
	local riders = false
	for _, f in fighters do
		byKey[f.key] = f
		riders = riders or f.mounted == true
	end
	for key, tail in state.tails do
		if now - tail.since >= tail.seconds or byKey[key] == nil then
			state.tails[key] = nil
		end
	end
	for i = #state.pairs, 1, -1 do
		local p = state.pairs[i]
		for _, m in { p.r, p.m } do
			if byKey[m.key] ~= m and state.of[m.key] == p then
				state.of[m.key] = nil
				if p.dead ~= m.key then
					-- Gone (killed elsewhere): the other goes his own way.
					local other = if m == p.r then p.m else p.r
					if other.mounted then
						rideOut(state, p, other, now, math.max(p.speed, 6))
						state.tails[other.key] = nil
					end
					close(state, p, now)
					break
				end
			end
		end
	end
	if riders then
		for _, r in fighters do
			local e = if r.target then byKey[r.target] else nil
			if r.mounted and may(r) and r.through == nil and not r.colours and e and may(e) then
				local kind = meeting(r, e, now)
				if kind then
					open(state, kind, r, e, now)
				end
			end
		end
	end
	for i = #state.pairs, 1, -1 do
		local p = state.pairs[i]
		local ready = move(p, dt, now)
		local d = if p.dead then state.dying[p.dead] else nil
		if d and d.since ~= p.since then
			d.blow += p.since - d.since -- (a pass's clock follows the horse till they are close)
			d.down += p.since - d.since
			d.since = p.since
		end
		local name = p.scene
		local t = now - p.since
		if name == nil then
			if ready and t >= p.pause then
				p.scene = NEXT[p.kind]
				p.count += 1
				if p.kind == "halt" or p.kind == "rr" then
					p.since = now
				end
			elseif now - p.began - p.count * 4 > RideScenes.PATIENCE then
				close(state, p, now)
			end
			continue
		end
		local s = SceneList.RIDES[name]
		if p.kind == "pass" or p.kind == "rrpass" then
			if t >= RideScenes.RELEASE and not p.rGone then
				p.rGone = true
				if p.dead ~= p.r.key then
					rideOut(state, p, p.r, now, p.speed)
				end
			end
			local clear = if p.kind == "rrpass" then RideScenes.RELEASE else RideScenes.CLEAR
			if t >= clear or (p.dead == p.m.key and t >= (s.down :: number)) then
				if p.dead ~= p.m.key and p.m.mounted then
					rideOut(state, p, p.m, now, p.speed2)
				end
				p.mGone = true
			end
			if p.rGone and p.mGone then
				close(state, p, now)
			end
		elseif p.ends then
			if now >= (p.ends :: number) then
				local left = if p.dead == p.r.key then p.m else p.r
				if left.mounted then
					rideOut(state, p, left, now, 4)
				end
				close(state, p, now)
			end
		elseif t >= s.seconds then
			if hash01(p.r.key + p.count, now) < RideScenes.STAY then
				p.scene, p.since = nil, now
				p.pause = hash01(p.m.key, now) * 0.5
			else
				rideOut(state, p, p.r, now, 4)
				if p.m.mounted then
					rideOut(state, p, p.m, now, 4)
				end
				close(state, p, now)
			end
		end
	end
	-- The sound and sparks of each contact, as in Bouts.
	for _, p in state.pairs do
		if state.of[p.r.key] == p or state.of[p.m.key] == p then
			local m = if state.of[p.r.key] == p then p.r else p.m
			m.blowStart = nil
			if p.scene then
				local t = now - p.since
				for _, c in SceneList.RIDES[p.scene].contacts do
					if t >= c - 0.3 and t < c + 0.2 then
						m.blowStart = p.since + c - RideScenes.CONTACT
					end
				end
			end
		end
	end
end

-- The man `key` (of `fighters`) has been killed (the server says so). True: a scene shows it, and the blow
-- lands `seconds` from now. False: he falls at once.
function RideScenes.slay(state: State, key: number, fighters: { Man }, now: number): (boolean, number)
	local p = state.of[key]
	local dead: Man? = nil
	if p == nil then
		for _, f in fighters do
			if f.key == key then
				dead = f
			end
		end
		if dead == nil or dead.mounted or not may(dead) then
			return false, 0
		end
		-- The first enemy horseman about to reach him takes him.
		local best: Man? = nil
		local soonest: number = RideScenes.WITHIN
		for _, r in fighters do
			if r.mounted and r.side ~= dead.side and may(r) and not r.colours then
				local v = speedOf(r.pos)
				local ahead, _, dist = seen(r.pos, dead.pos.x, dead.pos.z)
				if
					v >= RideScenes.FAST
					and ahead > dist * math.cos(RideScenes.CONE)
					and ahead >= reach(r) + v * 0.2
					and eta(ahead - reach(r), v) < soonest
				then
					best = r
					soonest = eta(ahead - reach(r), v)
				end
			end
		end
		if best == nil then
			return false, 0
		end
		local taken = open(state, "pass", best, dead, now)
		taken.since = now - (SceneList.RIDES.pass_miss.contacts[1] - soonest)
		p = taken
	end
	local pair = p :: Pair
	local m = if pair.r.key == key then pair.r else pair.m
	if pair.dead then
		return false, 0
	end
	local passing = pair.kind == "pass" or pair.kind == "rrpass"
	local name: string
	if passing then
		if now - pair.since > RideScenes.COMMIT or (pair.kind == "pass" and m == pair.r) then
			close(state, pair, now)
			return false, 0
		end
		name = if pair.kind == "pass" then "pass_kill" else "rr_pass_kill"
	else
		if pair.scene == nil and (pair.speed > 1 or m.walking or pair.m.walking) then
			close(state, pair, now)
			return false, 0
		end
		name = if pair.kind == "rr" then "rr_kill" elseif m == pair.r then "halt_fall" else "halt_kill"
		pair.since = now
	end
	if m.mounted and m == pair.r and pair.kind ~= "halt" then
		-- The scenes for two horsemen have the one who dies as q; they are the same seen from either side.
		pair.r, pair.m = pair.m, pair.r
		pair.speed, pair.speed2 = pair.speed2, pair.speed
		pair.x, pair.z, pair.yaw = RideScenes.other(pair.x, pair.z, pair.yaw)
	end
	local s = SceneList.RIDES[name]
	pair.scene, pair.dead = name, key
	pair.ends = pair.since + (s.kill :: number) + RideScenes.AFTER
	state.of[key] = nil
	state.dying[key] = {
		clip = clipOf(name, roleOf(pair, m), m),
		since = pair.since,
		seconds = s.seconds,
		blow = pair.since + (s.kill :: number),
		down = pair.since + (if m.mounted then (s.kill :: number) + RideScenes.LIMP else s.down :: number),
		pos = m.pos,
		rider = m.mounted == true,
	}
	return true, math.max(pair.since + (s.kill :: number) - now, 0)
end

-- As Bouts.dying.
function RideScenes.dying(state: State, key: number, now: number): (Dying?, number)
	local m = state.dying[key]
	return m, if m then math.clamp((now - m.since) / m.seconds, 0, 1) else 0
end

function RideScenes.forget(state: State, key: number)
	state.dying[key] = nil
end

-- The clip and u (0 to 1) of a man in a scene, or of a horseman riding out of one; nil if neither.
function RideScenes.clip(state: State, key: number, now: number): (string?, number)
	local p = state.of[key]
	if p == nil then
		local tail = state.tails[key]
		if tail then
			return tail.clip, math.clamp((now - tail.since) / tail.seconds, 0, 1)
		end
		return nil, 0
	end
	local m = if p.r.key == key then p.r else p.m
	if p.scene then
		return clipOf(p.scene, roleOf(p, m), m), math.clamp((now - p.since) / SceneList.RIDES[p.scene].seconds, 0, 1)
	end
	if m.mounted then
		return nil, 0 -- his sabre goes up, or he sits, as he comes on
	end
	if m.walking then
		return "charge", ((now + hash01(key, 1)) % 0.62) / 0.62
	end
	return if m.blade then "hand_scene_guard" else "scene_guard", ((now + hash01(key, 1) * 2) % 2) / 2
end

return RideScenes
