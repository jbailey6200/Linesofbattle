--!strict
--[[
	Shots: where a campaign scene's camera is at a moment (Config/CampaignScenes), in plain numbers: UI/Film
	plays it in the game and tools/film films the same outside it. Pure.
	height: the ground's at a place; where: the map place of a shot's `of`, the way it faces, and half its width.
	fit: such a shot of a regiment can fall anywhere on the map, so it is turned or drawn in clear of trees and houses.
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

local FAR = 80 -- studs from the camera: past it a tree is scenery, nearer it fills the picture
local TREE, WALL = 7, 3 -- studs clear of a trunk, of a house's side
local WAYS = { { 1, 1 }, { -1, 1 }, { 1, 0.75 }, { -1, 0.75 }, { 1, 0.55 }, { -1, 0.55 } }

-- How much stands in a shot's way, over its move: a tree or a house in front of the camera, more if it is in one.
local function inWay(shot: any, map: any, where: any): number
	local n = 0
	for step = 0, 4 do
		local v = Shots.view(shot, shot.seconds * step / 4, map.height, where)
		local dx, dy, dz = v.at[1] - v.eye[1], v.at[2] - v.eye[2], v.at[3] - v.eye[3]
		local long = math.sqrt(dx * dx + dz * dz)
		for k = 0, 8 do
			local u = k / 10
			if long * u > FAR then
				break
			end
			local x, y, z = v.eye[1] + dx * u, v.eye[2] + dy * u, v.eye[3] + dz * u
			local up = y - map.height(x, z)
			local hit = up < 1
			for _, b in if up < 28 then map.BUILDINGS else {} do
				local r = math.max(b.w, b.d) / 2 + WALL
				hit = hit or (math.abs(x - b.x) < r and math.abs(z - b.z) < r)
			end
			for _, t in if up < 28 then map.TREES else {} do
				hit = hit or (x - t.x) ^ 2 + (z - t.z) ^ 2 < TREE * TREE
			end
			n += if not hit then 0 elseif k == 0 then 4 else 1
		end
	end
	return n
end

--[[
	The shot as it can be filmed where its subject is now: as written if nothing stands in the way, else from the
	other side or from nearer; if every way has something in it, the clearest. A shot of the map itself (no `of`)
	is written for its place and stays.
	map: Maps/Current, or a map.
]]
function Shots.fit(shot: any, map: any, where: (of: string) -> (number, number, number?, number?)): any
	if shot.of == nil then
		return shot
	end
	local best, least = shot, math.huge
	for _, way in WAYS do
		local side, near = way[1], way[2]
		local function spot(p: Spot): Spot
			return { p[1] * side * near, p[2], p[3] * near }
		end
		local tried = table.clone(shot)
		tried.from, tried.to = spot(shot.from), spot(shot.to)
		tried.at, tried.toAt =
			{ shot.at[1] * side, shot.at[2], shot.at[3] }, { shot.toAt[1] * side, shot.toAt[2], shot.toAt[3] }
		local n = inWay(tried, map, where)
		if n < least then
			best, least = tried, n
		end
		if n == 0 then
			break
		end
	end
	return best
end

return Shots
