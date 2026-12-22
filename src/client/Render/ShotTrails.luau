--!strict
--[[
	ShotTrails (item 9): the paths of a volley's musket balls, for the faint streaks.
	- The server sends only the volley (who fired at whom, the ball spread, a seed) and the deaths.
	  Each man killed gets a ball straight to him; every other man's ball is a miss drawn from the
	  seed, so every client draws the same ones.
	- A miss leaves the muzzle on the man's facing plus a bell error of the regiment's spread (the same
	  rule as Ballistics/Combat, so a veteran regiment's balls visibly fly tighter) and comes down to
	  the ground short of, among or beyond the enemy: dirt kicks up where it lands.
	- A ball passing close to the camera hisses (nearMiss).
	Pure: Lune tests it; VfxController draws it.
]]

local ShotTrails = {}

ShotTrails.SPEED = 380 -- studs/s a ball's streak travels (faster than the eye can follow, but seen)
ShotTrails.LENGTH = 5 -- studs, the streak's length
ShotTrails.HISS = 6 -- a ball passing within this of the camera hisses
ShotTrails.POOL_PC, ShotTrails.POOL_PHONE = 64, 32

export type Rng = { state: number }

function ShotTrails.rng(seed: number): Rng
	return { state = (math.floor(seed) % 2147483646) + 1 }
end

-- Park-Miller: the next number in [0, 1).
function ShotTrails.next(r: Rng): number
	r.state = (r.state * 48271) % 2147483647
	return (r.state - 1) / 2147483646
end

-- A miss from (x, z) facing `facing`: where it comes down, `targetDist` studs being the range to the
-- enemy along its line. Returns the landing point and its distance.
function ShotTrails.miss(
	r: Rng,
	x: number,
	z: number,
	facing: number,
	spread: number,
	targetDist: number
): (number, number, number)
	local heading = facing + (ShotTrails.next(r) + ShotTrails.next(r) - 1) * spread
	local u = ShotTrails.next(r)
	local d = if u < 0.25
		then targetDist * (0.55 + u * 1.6) -- short: a low ball ploughs in in front of them
		else targetDist + 8 + (u - 0.25) * 120 -- high or wide: on past them
	return x + math.sin(heading) * d, z + math.cos(heading) * d, d
end

-- How close the segment a-b comes to the point p, and at what share t of the way (0..1).
function ShotTrails.closest(
	ax: number,
	ay: number,
	az: number,
	bx: number,
	by: number,
	bz: number,
	px: number,
	py: number,
	pz: number
): (number, number)
	local dx, dy, dz = bx - ax, by - ay, bz - az
	local len2 = dx * dx + dy * dy + dz * dz
	local t = if len2 > 1e-9 then math.clamp(((px - ax) * dx + (py - ay) * dy + (pz - az) * dz) / len2, 0, 1) else 0
	local qx, qy, qz = ax + dx * t - px, ay + dy * t - py, az + dz * t - pz
	return math.sqrt(qx * qx + qy * qy + qz * qz), t
end

return ShotTrails
