--!strict
--[[
	KeyClips: plays the soldier clips made in tools/anim (DrillKeys: port, aim, fire, reload;
	FightKeys: charge, guard, thrust, parry, butt, hit). sample() returns one CFrame per joint, in
	KeyClips.JOINTS order, to write to each Motor6D.Transform, plus the ramrod and cartridge.

	Frames are turned into CFrames once per clip, on first use.
]]
local DrillKeys = require("./DrillKeys")
local FightKeys = require("./FightKeys")
local RideKeys = require("./RideKeys")

local KeyClips = {}

export type Rod = { centre: Vector3, axis: Vector3 }
type Frame = { joints: { CFrame }, rod: Rod?, cart: boolean }
type Clip = { fps: number, seconds: number, frames: { Frame } }

KeyClips.JOINTS = DrillKeys.JOINTS :: { string }
KeyClips.MUSKET_SCALE = DrillKeys.MUSKET_SCALE :: number
KeyClips.ROD_LENGTH = DrillKeys.ROD_LENGTH :: number

local cache: { [string]: Clip } = {}

local function load(name: string): Clip
	local done = cache[name]
	if done then
		return done
	end
	local raw = DrillKeys.clips[name] or FightKeys.clips[name] or RideKeys.clips[name]
	assert(raw, "no clip called " .. name)
	local frames: { Frame } = {}
	for i, row in raw.frames do
		local joints: { CFrame } = {}
		for k, v in row.j do
			joints[k] = CFrame.new(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
		end
		local r = row.rod
		frames[i] = {
			joints = joints,
			rod = if r then { centre = Vector3.new(r[1], r[2], r[3]), axis = Vector3.new(r[4], r[5], r[6]) } else nil,
			cart = row.cart,
		}
	end
	local clip: Clip = { fps = raw.fps, seconds = raw.seconds, frames = frames }
	cache[name] = clip
	return clip
end

-- The mounted clips (RideKeys) drive the sabre on its own joint in the last slot, not the musket.
function KeyClips.isRide(name: string): boolean
	return string.sub(name, 1, 5) == "ride_"
end

function KeyClips.seconds(name: string): number
	return load(name).seconds
end

--[[
	Fills `out` with the joint CFrames at `u` (0 to 1 through the clip) and returns the ramrod (in the
	Musket root's space, nil when stowed) and whether the cartridge shows in the right hand. The
	reload is played with u = share of the real reload time done, so it always ends when they are loaded.
]]
function KeyClips.sample(name: string, u: number, out: { CFrame }): (Rod?, boolean)
	local frames = load(name).frames
	local at = math.clamp(u, 0, 1) * (#frames - 1)
	local i = math.min(math.floor(at) + 1, #frames)
	local a, b = frames[i], frames[math.min(i + 1, #frames)]
	local k = at - (i - 1)
	for j, cf in a.joints do
		out[j] = cf:Lerp(b.joints[j], k)
	end
	local rod = a.rod
	if rod and b.rod then
		rod = { centre = rod.centre:Lerp(b.rod.centre, k), axis = rod.axis:Lerp(b.rod.axis, k).Unit }
	end
	return rod, a.cart
end

return KeyClips
