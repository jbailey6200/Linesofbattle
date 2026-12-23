--!strict
--[[
	Locomotion (Jeremy Dec 21, "I hate the movement"): how one drawn man walks to his spot. Pure
	maths, so Lune can test it; RegimentView keeps one state per man and steps it every frame.

	The Sim stays authoritative: it says where each man's spot is. This only decides how the drawn
	man gets there:
	- position and velocity, about ACCEL_TIME to reach full speed and as long to brake;
	- a speed cap near the regiment's own speed, at most CATCH_UP times it to catch up (never a
	  sprint into place: a man closing up in a standing line walks, MIN_SPEED x CATCH_UP);
	- he brakes so he arrives without creeping, and never overshoots his spot;
	- a small start delay per man, so a line steps off as men, not as one block;
	- while walking he faces the way he walks; once there he turns on the spot to the ordered
	  facing, easing into and out of the turn, a half turn in TURN_TIME (and not before his start
	  delay is up, so an about-face ripples through the block). An about-face with no move is only
	  the turn. A sidestep under SIDESTEP studs keeps the ordered facing.
	Weight (Jeremy Dec 23: "These are supposed to mimic people"): Dec 21's 0.25 s pick-up, 0.35 s
	half turn, 1.5x catch-up and 6 studs/s re-forming made them look like machines.
	- gait (idle, walk or jog) and its playback rate come from his own speed, so feet don't skate.

	Horsemen (state.mounted, Jeremy Dec 22: "dragging the horse lines"): a horse goes where it points.
	It turns at a limited rate while it moves, so it wheels round in an arc instead of spinning on
	the spot, slows down for a sharp turn, and only shuffles sideways for the last few studs.
]]

local Locomotion = {}

Locomotion.ACCEL_TIME = 0.7 -- seconds from standing to full speed (and back); Dec 23, was 0.25
Locomotion.CATCH_UP = 1.2 -- the most a man goes above the regiment's speed to catch up; was 1.5
Locomotion.MIN_SPEED = 4.5 -- studs/s a reforming man walks (x CATCH_UP) when the regiment stands; was 6
Locomotion.TURN_TIME = 0.9 -- seconds for a half turn on the spot, eased in and out; was 0.35
Locomotion.SIDESTEP = 3 -- studs: a shorter move keeps the ordered facing
Locomotion.DEAD_ZONE = 0.3 -- studs: a standing man nudged less than this off his spot stays put (no fidgeting)
Locomotion.ARRIVE = 0.05 -- studs: closer than this and slow, he is there
Locomotion.STRIDE = 5 -- studs per full walk cycle (two steps)
-- studs/s: above this he jogs. 10.5 (was 9, Dec 22): a regiment walking in column (7.8 x 1.3 = 10.1)
-- still walks; the run (13 and up) jogs.
Locomotion.WALK_MAX = 10.5
Locomotion.IDLE_BELOW = 0.6 -- studs/s: below this he stands
Locomotion.HORSE_TURN = 2.4 -- radians/s: the tightest a moving horse turns
Locomotion.HORSE_SIDE = 45 -- studs/s²: at speed it turns wider (turn rate at most this / speed)
Locomotion.HORSE_PIVOT = 1.8 -- radians/s: turning its quarters round while standing
Locomotion.HORSE_ACCEL = 20 -- studs/s² picking up speed
Locomotion.HORSE_BRAKE = 35 -- studs/s² pulling up
Locomotion.HORSE_WHEEL = 7 -- studs/s it slows to for a turn right round
Locomotion.HORSE_SHUFFLE = 4 -- studs: closer than this and slow, it side-steps into place
Locomotion.HORSE_SHUFFLE_SPEED = 4 -- studs/s

export type State = {
	x: number,
	z: number,
	vx: number,
	vz: number,
	yaw: number, -- the way he faces (radians, Sim convention: forward = (sin, cos))
	wait: number, -- seconds left of his start delay
	tx: number, -- the spot he is walking to
	tz: number,
	walkFacing: boolean, -- this trip is long enough to face the way he walks
	phase: number, -- walk cycle phase, 0..1, advanced by distance walked
	trip: number, -- studs walked since he last stood still
	path: { { x: number, z: number } }?, -- Steer: waypoints round an obstacle while unstuck
	stuck: number?, -- Steer: seconds far off his goal without getting closer
	mounted: boolean?, -- a horseman: moves as a horse (Locomotion.ride)
	held: boolean?, -- this trip's start delay has been taken (so a spot moving every step doesn't renew it)
	yawV: number?, -- radians/s he is turning at (the turn eases in and out)
}

export type Gait = "idle" | "walk" | "jog"

local function wrap(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

function Locomotion.new(x: number, z: number, yaw: number, mounted: boolean?): State
	return {
		x = x,
		z = z,
		vx = 0,
		vz = 0,
		yaw = yaw,
		wait = 0,
		tx = x,
		tz = z,
		walkFacing = false,
		phase = 0,
		trip = 0,
		mounted = mounted,
	}
end

-- The cap for a man of a regiment moving at `regimentSpeed` studs/s.
function Locomotion.cap(regimentSpeed: number): number
	return math.max(regimentSpeed, Locomotion.MIN_SPEED) * Locomotion.CATCH_UP
end

--[[
	Rides a horse by dt toward (tx, tz), at most `cap` studs/s. `facing`: the way to stand once there
	(nil: it only rides through, no slowing down or side-stepping at the goal). Returns its speed.
]]
function Locomotion.ride(s: State, tx: number, tz: number, facing: number?, dt: number, cap: number): number
	local dx, dz = tx - s.x, tz - s.z
	local dist = math.sqrt(dx * dx + dz * dz)
	local v = math.sqrt(s.vx * s.vx + s.vz * s.vz)
	if facing and dist < Locomotion.HORSE_SHUFFLE and v <= Locomotion.HORSE_SHUFFLE_SPEED + 1 then
		-- The last few studs: it steps into its place while it turns to the ordered facing.
		local speed = if dist > Locomotion.ARRIVE then math.min(Locomotion.HORSE_SHUFFLE_SPEED, dist / dt) else 0
		if dist > 1e-6 then
			s.x += dx / dist * speed * dt
			s.z += dz / dist * speed * dt
			s.vx, s.vz = dx / dist * speed, dz / dist * speed
		end
		if speed == 0 then
			s.x, s.z, s.vx, s.vz = tx, tz, 0, 0
		end
		local diff = wrap(facing - s.yaw)
		local most = Locomotion.HORSE_PIVOT * dt
		s.yaw = if math.abs(diff) <= most then facing else wrap(s.yaw + (if diff > 0 then most else -most))
		return speed
	end
	local diff = if dist > 1e-6 then wrap(math.atan2(dx, dz) - s.yaw) else 0
	local off = math.abs(diff)
	local want = cap
	if facing then
		want = math.min(want, math.sqrt(2 * Locomotion.HORSE_BRAKE * dist))
	end
	-- Slower for a sharp turn, and never so fast that the goal lies inside its turning circle.
	want = math.min(want, math.max(Locomotion.HORSE_WHEEL, cap * (1 + math.cos(off)) / 2))
	if off > 0.1 then
		local s1 = if off < math.pi / 2 then math.sin(off) else 1
		want = math.min(want, math.max(Locomotion.HORSE_TURN * dist / (2 * s1), 1.5))
	end
	v = if want > v
		then math.min(want, v + Locomotion.HORSE_ACCEL * dt)
		else math.max(want, v - Locomotion.HORSE_BRAKE * dt)
	local rate = math.min(Locomotion.HORSE_TURN, Locomotion.HORSE_SIDE / math.max(v, 1e-6))
	local most = rate * dt
	s.yaw = wrap(s.yaw + math.clamp(diff, -most, most))
	s.vx, s.vz = math.sin(s.yaw) * v, math.cos(s.yaw) * v
	s.x += s.vx * dt
	s.z += s.vz * dt
	return v
end

--[[
	Steps one man by dt toward his spot (tx, tz) and the ordered facing. `delay` is his own start
	delay (seconds), used when his spot jumps (a new order). Returns his speed this step.
]]
function Locomotion.step(
	s: State,
	tx: number,
	tz: number,
	facing: number,
	dt: number,
	cap: number,
	delay: number
): number
	if dt <= 0 then
		return math.sqrt(s.vx * s.vx + s.vz * s.vz)
	end
	-- A new spot (an order): a short start delay if he was standing, and decide how he faces.
	local jump = math.sqrt((tx - s.tx) ^ 2 + (tz - s.tz) ^ 2)
	if jump > 0.5 then
		local speed0 = math.sqrt(s.vx * s.vx + s.vz * s.vz)
		if speed0 < Locomotion.IDLE_BELOW and not s.held then
			-- One start delay per trip: a marching block moves his spot every step, and renewing
			-- the delay each time would keep him waiting for ever.
			s.wait = delay
			s.held = true
		end
		local trip = math.sqrt((tx - s.x) ^ 2 + (tz - s.z) ^ 2)
		s.walkFacing = s.walkFacing or trip >= Locomotion.SIDESTEP
	end
	s.tx, s.tz = tx, tz

	if s.mounted then
		if s.wait > 0 then
			s.wait -= dt
			return math.sqrt(s.vx * s.vx + s.vz * s.vz)
		end
		local ridden = Locomotion.ride(s, tx, tz, facing, dt, cap)
		if ridden < Locomotion.IDLE_BELOW then
			s.held = false
		end
		s.phase = (s.phase + ridden * dt / Locomotion.STRIDE) % 1
		return ridden
	end

	local accel = cap / Locomotion.ACCEL_TIME
	local dx, dz = tx - s.x, tz - s.z
	local dist = math.sqrt(dx * dx + dz * dz)
	local desiredX, desiredZ = 0, 0
	if s.wait > 0 then
		s.wait -= dt
	elseif
		dist > 1e-6
		and not (
			dist < Locomotion.DEAD_ZONE
			and s.vx * s.vx + s.vz * s.vz < Locomotion.IDLE_BELOW * Locomotion.IDLE_BELOW
			and not s.held
		)
	then
		-- As fast as he may go, but no faster than lets him brake to a stop on his spot.
		local want = math.min(cap, math.sqrt(2 * accel * dist))
		desiredX, desiredZ = dx / dist * want, dz / dist * want
	end
	-- Change velocity toward the desired one, no faster than his acceleration.
	local cx, cz = desiredX - s.vx, desiredZ - s.vz
	local change = math.sqrt(cx * cx + cz * cz)
	local most = accel * dt
	if change > most then
		cx, cz = cx / change * most, cz / change * most
	end
	s.vx += cx
	s.vz += cz
	local stepX, stepZ = s.vx * dt, s.vz * dt
	local stepLen = math.sqrt(stepX * stepX + stepZ * stepZ)
	if stepLen >= dist and dist > 0 then
		-- He would pass his spot: stop on it.
		s.x, s.z = tx, tz
		s.vx, s.vz = 0, 0
		stepLen = dist
	else
		s.x += stepX
		s.z += stepZ
	end
	local speed = math.sqrt(s.vx * s.vx + s.vz * s.vz)
	if dist - stepLen < Locomotion.ARRIVE and speed < Locomotion.IDLE_BELOW then
		s.x, s.z = tx, tz
		s.vx, s.vz = 0, 0
		speed = 0
		s.held = false -- arrived: the next trip gets its own start delay
	end
	s.phase = (s.phase + stepLen / Locomotion.STRIDE) % 1
	-- Facing by travel, not by how far the spot jumped (Dec 21): a marching regiment moves its
	-- spots a little every frame, so a man who has walked more than a sidestep since he last stood
	-- faces the way he walks until he stops again (no flicker in between).
	if speed < Locomotion.IDLE_BELOW then
		s.trip = 0
		s.walkFacing = false
	else
		s.trip += stepLen
		if s.trip >= Locomotion.SIDESTEP then
			s.walkFacing = true
		end
	end

	-- Facing: the way he walks on a real trip; otherwise (and on arrival) the ordered facing.
	local wantYaw = facing
	if s.walkFacing and speed > Locomotion.IDLE_BELOW then
		wantYaw = math.atan2(s.vx, s.vz)
	end
	if s.wait > 0 and not s.walkFacing then
		wantYaw = s.yaw -- the word of command first: he turns once his start delay is up
	end
	Locomotion.turn(s, wantYaw, dt)
	return speed
end

--[[
	Turns him toward `want` by dt, easing in and out: he speeds his turn up and slows it down at the
	same angular rate, so a half turn from standing takes TURN_TIME.
]]
function Locomotion.turn(s: State, want: number, dt: number)
	local diff = wrap(want - s.yaw)
	local accel = 4 * math.pi / (Locomotion.TURN_TIME * Locomotion.TURN_TIME)
	local top = 2 * math.pi / Locomotion.TURN_TIME
	local v = s.yawV or 0
	local wantV = math.sign(diff) * math.min(top, math.sqrt(2 * accel * math.abs(diff)))
	local change = math.clamp(wantV - v, -accel * dt, accel * dt)
	v += change
	local step = v * dt
	if
		math.abs(diff) < 1e-4 or (step ~= 0 and math.abs(step) >= math.abs(diff) and math.sign(step) == math.sign(diff))
	then
		s.yaw = want
		s.yawV = 0
		return
	end
	s.yaw = wrap(s.yaw + step)
	s.yawV = v
end

-- Gait from his own speed, and the playback rate that keeps his feet on the ground for an
-- animation whose cycle covers `animStudsPerSecond` at rate 1.
function Locomotion.gait(speed: number): Gait
	if speed < Locomotion.IDLE_BELOW then
		return "idle"
	elseif speed <= Locomotion.WALK_MAX then
		return "walk"
	end
	return "jog"
end

function Locomotion.rate(speed: number, animStudsPerSecond: number): number
	if animStudsPerSecond <= 0 then
		return 1
	end
	return speed / animStudsPerSecond
end

-- How far he is from his spot (for "don't flash a musket from a man far off his spot").
function Locomotion.offSpot(s: State): number
	return math.sqrt((s.tx - s.x) ^ 2 + (s.tz - s.z) ^ 2)
end

return Locomotion
