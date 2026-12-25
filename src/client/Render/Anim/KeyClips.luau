--!strict
--[[
	KeyClips: plays the soldier clips made in tools/anim (DrillKeys: port, aim, fire, reload;
	FightKeys: charge, guard, thrust, parry, butt, hit; KneelKeys: light infantry on one knee; RideKeys:
	riders with a sabre; LanceKeys: the same with a lance; PistolKeys: on foot and mounted; HandKeys: the
	infantry sabre on foot; SceneKeys: the paired melee scenes, one clip a role). sample() returns one CFrame per joint, in
	KeyClips.JOINTS order, to write to each Motor6D.Transform, plus the ramrod and cartridge.

	Frames are turned into CFrames once per clip, on first use.
]]
local DrillKeys = require("./DrillKeys")
local FightKeys = require("./FightKeys")
local HandKeys = require("./HandKeys")
local KneelKeys = require("./KneelKeys")
local LanceKeys = require("./LanceKeys")
local PistolKeys = require("./PistolKeys")
local RideKeys = require("./RideKeys")
local SceneKeys1 = require("./SceneKeys1")
local SceneKeys2 = require("./SceneKeys2")
local SceneKeys3 = require("./SceneKeys3")
local SceneKeys4 = require("./SceneKeys4")
local SceneKeys5 = require("./SceneKeys5")
local SceneKeys6 = require("./SceneKeys6")
local SceneKeys7 = require("./SceneKeys7")
local SceneKeys8 = require("./SceneKeys8")

local SOURCES = {
	DrillKeys,
	FightKeys,
	KneelKeys,
	RideKeys,
	LanceKeys,
	PistolKeys,
	HandKeys,
	SceneKeys1,
	SceneKeys2,
	SceneKeys3,
	SceneKeys4,
	SceneKeys5,
	SceneKeys6,
	SceneKeys7,
	SceneKeys8,
}

local KeyClips = {}

local SCENE: { [string]: boolean } = {}
for i = #SOURCES - 7, #SOURCES do -- (the SceneKeys)
	for name in SOURCES[i].clips do
		SCENE[name] = true
	end
end

export type Rod = { centre: Vector3, axis: Vector3 }
type Frame = { joints: { CFrame }, rod: Rod?, cart: boolean }
type Clip = { fps: number, seconds: number, frames: { Frame }, falls: number? }

KeyClips.JOINTS = DrillKeys.JOINTS :: { string }
KeyClips.MUSKET_SCALE = DrillKeys.MUSKET_SCALE :: number
KeyClips.ROD_LENGTH = DrillKeys.ROD_LENGTH :: number

local cache: { [string]: Clip } = {}

--[[
	A clip written as one string (tools/anim/export_scenes.py): per frame, per joint in JOINTS order, position
	then quaternion, two letters a number in base 91 ("#" to "~" without the backslash); a position is a share of
	SPAN studs. Returns the frames.
]]
local BASE, SPAN = 91, 7
function KeyClips.unpack(text: string, joints: number): { Frame }
	local at = 1
	local function number(span: number): number
		local a, b = string.byte(text, at, at + 1)
		at += 2
		a, b = if a > 92 then a - 36 else a - 35, if b > 92 then b - 36 else b - 35
		return ((a * BASE + b) / (BASE * BASE - 1) * 2 - 1) * span
	end
	local frames: { Frame } = {}
	for i = 1, #text // (joints * 14) do
		local row: { CFrame } = {}
		for k = 1, joints do
			local x, y, z = number(SPAN), number(SPAN), number(SPAN)
			row[k] = CFrame.new(x, y, z, number(1), number(1), number(1), number(1))
		end
		frames[i] = { joints = row, rod = nil, cart = false }
	end
	return frames
end

local function load(name: string): Clip
	local done = cache[name]
	if done then
		return done
	end
	local raw = nil
	for _, keys in SOURCES do
		raw = raw or keys.clips[name]
	end
	assert(raw, "no clip called " .. name)
	local frames: { Frame } = if raw.packed then KeyClips.unpack(raw.packed, #KeyClips.JOINTS) else {}
	for i, row in raw.frames or {} do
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
	local clip: Clip = { fps = raw.fps, seconds = raw.seconds, frames = frames, falls = raw.falls }
	cache[name] = clip
	return clip
end

-- A rider's clip (he sits: SoldierFactory sets his legs).
function KeyClips.isRide(name: string): boolean
	return string.sub(name, 1, 5) == "ride_" or string.sub(name, 1, 6) == "lance_"
end

-- How far a rider's legs are his seat's (1) or the clip's own (0: he is falling out of the saddle).
function KeyClips.seated(name: string, u: number): number
	local clip = load(name)
	local falls = clip.falls
	return if falls then 1 - math.clamp((u * clip.seconds - falls) / 0.25, 0, 1) else 1
end

-- One half of a paired melee scene (Bouts): the whole body, legs and all.
function KeyClips.isScene(name: string): boolean
	return SCENE[name] == true
end

function KeyClips.isPistol(name: string): boolean
	return string.find(name, "pistol_", 1, true) ~= nil
end

-- An infantry sabre on foot, the musket slung.
function KeyClips.isHand(name: string): boolean
	return string.sub(name, 1, 5) == "hand_"
end

-- These drive a sabre, lance or pistol on its own joint in the last slot, not the musket.
function KeyClips.isOneHanded(name: string): boolean
	return KeyClips.isRide(name) or KeyClips.isPistol(name) or KeyClips.isHand(name)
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
