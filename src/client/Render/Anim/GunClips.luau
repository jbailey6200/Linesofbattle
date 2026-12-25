--!strict
--[[
	GunClips: reads the gun crews' drills (GunKeys and its sisters, made by tools/guns/crew.py): "six" for the
	6-pounders, the others by their guns' names (the Russian 12-pounder has the unicorn's). Pure numbers, so Lune tests it.
	A man's clip gives, at a time: each joint's Motor6D.Transform (seven numbers: place and quaternion, in
	KeyClips.JOINTS order without the last, the musket's), where he stands from his gun, and where what he
	holds is from his own middle (HumanoidRootPart).
]]
local GunKeys = require("./GunKeys")
local GunKeysAustrian12 = require("./GunKeysAustrian12")
local GunKeysMortar = require("./GunKeysMortar")
local GunKeysNine = require("./GunKeysNine")
local GunKeysRoyal = require("./GunKeysRoyal")
local GunKeysTeninch = require("./GunKeysTeninch")
local GunKeysTwelve = require("./GunKeysTwelve")
local GunKeysUnicorn = require("./GunKeysUnicorn")
local RideKeys = require("./RideKeys")

local GunClips = {}

export type Pose = { number } -- x, y, z, qx, qy, qz, qw
export type Frame = {
	joints: { Pose },
	x: number, -- where he stands: studs right of the gun and behind its axle
	z: number,
	yaw: number, -- degrees; 0 looks the way the gun points, 90 to its left
	held: Pose?, -- what he holds, its working end at -Z
	what: string?, -- staff, round (or canister), handspike, portfire, rope; bar, shell, powder, plumb
}
type Holds = { what: string, from: number, till: number }
type List = { frames: { Frame }, at: { number } } -- at: each one's number, GunKeys.FPS of them a second
type Keys = { clips: { [string]: any }, track: string }

local DRILLS: { [string]: Keys } = {
	six = GunKeys :: any,
	nine = GunKeysNine :: any,
	twelve = GunKeysTwelve :: any,
	austrian12 = GunKeysAustrian12 :: any,
	unicorn = GunKeysUnicorn :: any,
	mortar = GunKeysMortar :: any,
	teninch = GunKeysTeninch :: any,
	royal = GunKeysRoyal :: any,
}

GunClips.JOINTS = GunKeys.JOINTS :: { string }
-- A driver on his team horse: the horseman's seat, but both hands before him on the reins (the right as the left
-- turned over: the horseman's own right arm holds a sword).
local function driver(): { Pose }
	local at: { [string]: number } = {}
	for j, name in RideKeys.JOINTS :: { string } do
		at[name] = j
	end
	local out: { Pose } = {}
	for j, name in GunKeys.JOINTS :: { string } do
		local other = string.match(name, "^Right(%a+)$")
		if other == "Shoulder" or other == "Elbow" or other == "Wrist" then
			local p = RideKeys.clips.ride_sit.frames[1].j[at[`Left{other}`]]
			out[j] = { -p[1], p[2], p[3], p[4], -p[5], -p[6], p[7] }
		else
			out[j] = RideKeys.clips.ride_sit.frames[1].j[at[name]]
		end
	end
	return out
end
GunClips.DRIVER = driver()

GunClips.STAND = 3 -- a man's middle above the ground in these clips

local WIDTH = 2 * (1 + 3 + 3 * #GunKeys.JOINTS + 3 + 6) -- characters a frame
local digits: { [number]: number } = {}
for i = 1, #GunKeys.ALPHABET do
	digits[string.byte(GunKeys.ALPHABET, i)] = i - 1
end

local function number(s: string, at: number, most: number): number
	local n = digits[string.byte(s, at)] * 90 + digits[string.byte(s, at + 1)]
	return (n / 8099 * 2 - 1) * most
end

local function turn(s: string, at: number, x: number, y: number, z: number): Pose
	local a, b, c = number(s, at, 1), number(s, at + 2, 1), number(s, at + 4, 1)
	return { x, y, z, a, b, c, math.sqrt(math.max(0, 1 - a * a - b * b - c * c)) }
end

local function read(s: string, at: number): Frame
	local R = GunKeys.RANGES
	local joints: { Pose } = {}
	for j = 1, #GunKeys.JOINTS do
		local k = at + 6 * j
		if j == 1 then
			joints[j] = turn(s, k, number(s, at, R.root), number(s, at + 2, R.root), number(s, at + 4, R.root))
		else
			joints[j] = turn(s, k, 0, 0, 0)
		end
	end
	local p = at + 6 + 6 * #GunKeys.JOINTS
	local h = p + 6
	return {
		joints = joints,
		x = number(s, p, R.at),
		z = number(s, p + 2, R.at),
		yaw = number(s, p + 4, R.yaw),
		held = if string.sub(s, h, h) == " "
			then nil
			else turn(s, h + 6, number(s, h, R.held), number(s, h + 2, R.held), number(s, h + 4, R.held)),
	}
end

local cache: { [string]: List } = {}
local function frames(drill: string, clip: string, man: string): List
	local key = `{drill}/{clip}/{man}`
	local list = cache[key]
	if list == nil then
		local s = DRILLS[drill].clips[clip].men[man].frames
		list = { frames = {}, at = {} }
		for i = 1, #s // WIDTH do
			local from = (i - 1) * WIDTH + 1
			list.at[i] = digits[string.byte(s, from)] * 90 + digits[string.byte(s, from + 1)]
			list.frames[i] = read(s, from + 2)
		end
		cache[key] = list
	end
	return list
end

local function mix(a: Pose, b: Pose, k: number): Pose
	local out = table.create(7, 0)
	for i = 1, 3 do
		out[i] = a[i] + (b[i] - a[i]) * k
	end
	local dot = a[4] * b[4] + a[5] * b[5] + a[6] * b[6] + a[7] * b[7]
	local sign, long = if dot < 0 then -1 else 1, 0
	for i = 4, 7 do
		out[i] = a[i] + (b[i] * sign - a[i]) * k
		long += out[i] * out[i]
	end
	long = math.sqrt(long)
	for i = 4, 7 do
		out[i] /= long
	end
	return out
end

function GunClips.seconds(clip: string, drill: string?): number
	return DRILLS[drill or "six"].clips[clip].seconds
end

local tracks: { [string]: { { number } } } = {}
-- The piece itself t seconds into its "load" clip: studs back, then degrees: its turn, its tip and its tube's height.
function GunClips.track(drill: string, t: number): (number, number, number, number)
	local list = tracks[drill]
	if list == nil then
		list = {}
		local s, R = DRILLS[drill].track, GunKeys.RANGES
		for i = 1, #s // 8 do
			local p = (i - 1) * 8 + 1
			list[i] =
				{ number(s, p, R.root), number(s, p + 2, R.yaw), number(s, p + 4, R.yaw), number(s, p + 6, R.yaw) }
		end
		tracks[drill] = list
	end
	local at = math.clamp(t * GunKeys.FPS, 0, #list - 1)
	local i = math.min(math.floor(at) + 1, #list)
	local a, b, k = list[i], list[math.min(i + 1, #list)], at - (i - 1)
	return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k
end

-- A piece its crew carries, t seconds into a clip that has it off the ground: how high, its turn (degrees), and where
-- its box of shells is (x, y, z from the piece's spot).
local carries: { [string]: { { number } } } = {}
function GunClips.carried(drill: string, clip: string, t: number): { number }
	local key = `{drill}/{clip}`
	local list = carries[key]
	if list == nil then
		list = {}
		local s, R = DRILLS[drill].clips[clip].carried, GunKeys.RANGES
		for i = 1, #s // 10 do
			local row = table.create(5, 0)
			for k = 1, 5 do
				row[k] = number(s, (i - 1) * 10 + k * 2 - 1, if k == 2 then R.yaw else R.held)
			end
			list[i] = row
		end
		carries[key] = list
	end
	local at = math.clamp(t * GunKeys.FPS, 0, #list - 1)
	local i = math.min(math.floor(at) + 1, #list)
	local a, b, k = list[i], list[math.min(i + 1, #list)], at - (i - 1)
	local out = table.create(5, 0)
	for n = 1, 5 do
		out[n] = a[n] + (b[n] - a[n]) * k
	end
	return out
end

-- The studs one round of a marching clip covers.
function GunClips.paces(clip: string, drill: string): number
	return DRILLS[drill].clips[clip].paces
end

-- Seconds into the "fire" clip when the gun goes off.
GunClips.SHOT = GunKeys.clips.fire.shot :: number

function GunClips.has(clip: string, man: string, drill: string?): boolean
	local c = DRILLS[drill or "six"].clips[clip]
	return c ~= nil and c.men[man] ~= nil
end

-- Between two frames of one man, k of the way to b; what he holds is a's.
function GunClips.blend(a: Frame, b: Frame, k: number): Frame
	local joints: { Pose } = {}
	for joint, pose in a.joints do
		joints[joint] = mix(pose, b.joints[joint], k)
	end
	return {
		joints = joints,
		x = a.x + (b.x - a.x) * k,
		z = a.z + (b.z - a.z) * k,
		yaw = a.yaw + ((b.yaw - a.yaw + 180) % 360 - 180) * k,
		held = if a.held and b.held then mix(a.held, b.held, k) else a.held,
		what = a.what,
	}
end

-- One man of a clip at t seconds (held at its ends).
function GunClips.sample(clip: string, man: string, t: number, drill: string?): Frame
	local list = frames(drill or "six", clip, man)
	local n = #list.at
	local at = math.clamp(t * GunKeys.FPS, 0, list.at[n])
	local i, j = 1, n -- the frames either side
	while j - i > 1 do
		local mid = (i + j) // 2
		if list.at[mid] <= at then
			i = mid
		else
			j = mid
		end
	end
	local a, b = list.frames[i], list.frames[j]
	local k = if j > i then (at - list.at[i]) / (list.at[j] - list.at[i]) else 0
	local joints: { Pose } = {}
	for joint, pose in a.joints do
		joints[joint] = mix(pose, b.joints[joint], k)
	end
	local held, what = nil, nil
	local holds: { Holds }? = DRILLS[drill or "six"].clips[clip].men[man].holds
	if holds and a.held then
		for _, h in holds do
			if t >= h.from and t <= h.till then
				held, what = mix(a.held, b.held or a.held, k), h.what
			end
		end
	end
	return {
		joints = joints,
		x = a.x + (b.x - a.x) * k,
		z = a.z + (b.z - a.z) * k,
		yaw = a.yaw + ((b.yaw - a.yaw + 180) % 360 - 180) * k,
		held = held,
		what = what,
	}
end

return GunClips
