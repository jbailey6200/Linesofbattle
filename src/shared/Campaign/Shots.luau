--!strict
--[[
	Shots: where a campaign scene's camera is at a moment (Config/CampaignScenes), in plain numbers: UI/Film
	plays it in the game and tools/film films the same outside it. Pure.
	height: the ground's at a place; where: the map place of a shot's `of`, the way it faces, and half its width.
	A shot `along` something is set out as if that faced north: x to its left, z ahead of it; x is in halves of its
	front, so that the camera walks past the men who are there, however few.
]]

local Shots = {}

export type Spot = { number } -- x, studs over the ground there, z
export type View = { eye: { number }, at: { number }, lens: number }

Shots.LENS = 70 -- degrees up and down: Roblox's own view

local function smooth(u: number): number
	return u * u * (3 - 2 * u)
end

function Shots.seconds(shots: { any }): number
	local all = 0
	for _, s in shots do
		all += s.seconds
	end
	return all
end

-- The shot under way t seconds into the scene, and how far into it; nil once it is over.
function Shots.at(shots: { any }, t: number): (number?, number)
	for i, s in shots do
		if t < s.seconds then
			return i, t
		end
		t -= s.seconds
	end
	return nil, 0
end

--[[
	The view t seconds into a shot: from `from` to `to`, looking from `at` to `toAt`, easing in and out.
	Heights are taken at the ends of the move only: the ground in between doesn't shake the camera.
	shake: studs it trembles (guns far off); lens, toLens: degrees.
]]
function Shots.view(
	shot: any,
	t: number,
	height: (x: number, z: number) -> number,
	where: (of: string) -> (number, number, number?, number?)
): View
	local ox, oz, facing, half = 0, 0, nil :: number?, nil :: number?
	if shot.of then
		ox, oz, facing, half = where(shot.of)
	end
	local yaw = if shot.along then facing or 0 else 0
	local cos, sin = math.cos(yaw), math.sin(yaw)
	local function spot(p: Spot): (number, number)
		local x = if shot.along then p[1] * (half or 20) else p[1]
		return ox + x * cos + p[3] * sin, oz - x * sin + p[3] * cos
	end
	local u = math.clamp(t / shot.seconds, 0, 1)
	u = if shot.steady then u else smooth(u)
	local function between(a: Spot, b: Spot): { number }
		local ax, az = spot(a)
		local bx, bz = spot(b)
		local ay, by = height(ax, az) + a[2], height(bx, bz) + b[2]
		return { ax + (bx - ax) * u, ay + (by - ay) * u, az + (bz - az) * u }
	end
	local eye, at = between(shot.from, shot.to), between(shot.at, shot.toAt)
	local shake = shot.shake or 0
	if shake > 0 then
		eye[1] += shake * math.sin(t * 23) * math.sin(t * 3.1)
		eye[2] += shake * math.sin(t * 29 + 1) * math.sin(t * 2.3)
	end
	local lens = shot.lens or Shots.LENS
	return { eye = eye, at = at, lens = lens + ((shot.toLens or lens) - lens) * u }
end

return Shots
