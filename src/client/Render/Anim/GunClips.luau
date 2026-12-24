--!strict
--[[
	GunClips: reads the gun crew's drill (GunKeys, made by tools/guns/crew.py). Pure numbers, so Lune tests it.
	A man's clip gives, at a time: each joint's Motor6D.Transform (seven numbers: place and quaternion, in
	KeyClips.JOINTS order without the last, the musket's), where he stands from his gun, and where what he
	holds is from his own middle (HumanoidRootPart).
]]
local GunKeys = require("./GunKeys")

local GunClips = {}

export type Pose = { number } -- x, y, z, qx, qy, qz, qw
export type Frame = {
	joints: { Pose },
	x: number, -- where he stands: studs right of the gun and behind its axle
	z: number,
	yaw: number, -- degrees; 0 looks the way the gun points, 90 to its left
	held: Pose?, -- what he holds, its working end at -Z
	what: string?, -- staff, round (or canister), handspike, portfire
}
type Holds = { what: string, from: number, till: number }

GunClips.JOINTS = GunKeys.JOINTS :: { string }
GunClips.STAND = 3 -- a man's middle above the ground in these clips

local WIDTH = 2 * (3 + 3 * #GunKeys.JOINTS + 3 + 6) -- characters a frame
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

local cache: { [string]: { Frame } } = {}
local function frames(clip: string, man: string): { Frame }
	local key = clip .. "/" .. man
	local list = cache[key]
	if list == nil then
		local s = GunKeys.clips[clip].men[man].frames
		list = {}
		for i = 1, #s // WIDTH do
			list[i] = read(s, (i - 1) * WIDTH + 1)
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

function GunClips.seconds(clip: string): number
	return GunKeys.clips[clip].seconds
end

-- Seconds into the "fire" clip when the gun goes off.
GunClips.SHOT = GunKeys.clips.fire.shot :: number

function GunClips.has(clip: string, man: string): boolean
	local c = GunKeys.clips[clip]
	return c ~= nil and c.men[man] ~= nil
end

-- One man of a clip at t seconds (held at its ends).
function GunClips.sample(clip: string, man: string, t: number): Frame
	local list = frames(clip, man)
	local at = math.clamp(t * GunKeys.FPS, 0, #list - 1)
	local i = math.min(math.floor(at) + 1, #list)
	local a, b, k = list[i], list[math.min(i + 1, #list)], at - (i - 1)
	local joints: { Pose } = {}
	for j, pose in a.joints do
		joints[j] = mix(pose, b.joints[j], k)
	end
	local held, what = nil, nil
	local holds: Holds? = GunKeys.clips[clip].men[man].holds
	if holds and t >= holds.from and t <= holds.till and a.held then
		held, what = mix(a.held, b.held or a.held, k), holds.what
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
