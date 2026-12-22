--!strict
--[[
	Locomotion (Jeremy Dec 21, "I hate the movement"): how one drawn man walks to his spot. Pure
	maths, so Lune can test it; RegimentView keeps one state per man and steps it every frame.

	The Sim stays authoritative: it says where each man's spot is. This only decides how the drawn
	man gets there:
	- position and velocity, about 0.25 s to reach full speed and 0.25 s to brake;
	- a speed cap near the regiment's own speed, at most CATCH_UP times it to catch up;
	- he brakes so he arrives without creeping, and never overshoots his spot;
	- a small start delay per man, so a line steps off as men, not as one block;
	- while walking he faces the way he walks; once there he turns on the spot to the ordered
	  facing in about 0.35 s. An about-face with no move is only the turn. A sidestep under
	  SIDESTEP studs keeps the ordered facing.
	- gait (idle, walk or jog) and its playback rate come from his own speed, so feet don't skate.
]]

local Locomotion = {}

Locomotion.ACCEL_TIME = 0.25 -- seconds from standing to full speed (and back)
Locomotion.CATCH_UP = 1.5 -- the most a man goes above the regiment's speed to catch up
Locomotion.MIN_SPEED = 6 -- studs/s a reforming man walks even when the regiment stands
Locomotion.TURN_TIME = 0.35 -- seconds for a half turn on the spot
Locomotion.SIDESTEP = 3 -- studs: a shorter move keeps the ordered facing
Locomotion.ARRIVE = 0.05 -- studs: closer than this and slow, he is there
Locomotion.STRIDE = 5 -- studs per full walk cycle (two steps)
Locomotion.WALK_MAX = 9 -- studs/s: above this he jogs
Locomotion.IDLE_BELOW = 0.6 -- studs/s: below this he stands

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
	held: boolean?, -- this trip's start delay has been taken (so a spot moving every step doesn't renew it)
}

export type Gait = "idle" | "walk" | "jog"

local function wrap(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

function Locomotion.new(x: number, z: number, yaw: number): State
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
	}
end

-- The cap for a man of a regiment moving at `regimentSpeed` studs/s.
function Locomotion.cap(regimentSpeed: number): number
	return math.max(regimentSpeed, Locomotion.MIN_SPEED) * Locomotion.CATCH_UP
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

	local accel = cap / Locomotion.ACCEL_TIME
	local dx, dz = tx - s.x, tz - s.z
	local dist = math.sqrt(dx * dx + dz * dz)
	local desiredX, desiredZ = 0, 0
	if s.wait > 0 then
		s.wait -= dt
	elseif dist > 1e-6 then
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
	local diff = wrap(wantYaw - s.yaw)
	local rate = math.pi / Locomotion.TURN_TIME
	if math.abs(diff) <= rate * dt then
		s.yaw = wantYaw
	else
		s.yaw = wrap(s.yaw + (if diff > 0 then 1 else -1) * rate * dt)
	end
	return speed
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
