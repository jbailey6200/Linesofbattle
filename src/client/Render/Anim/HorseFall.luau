--!strict
--[[
	HorseFall (Dec 22): how a shot horse goes down. Pure numbers, so it runs in Lune.
	It carries on for a moment at the speed it had, its nose dips as the forelegs give, then it rolls
	onto one side and lies there; after LIE seconds it sinks into the ground and is gone (the men's
	bodies lie 45 s too).
]]

local HorseFall = {}

HorseFall.STANDING = 0.95 -- seconds to go down from a halt
HorseFall.GALLOP = 1.35 -- ... from a gallop
HorseFall.FAST = 28 -- studs/s that counts as a gallop
HorseFall.SLIDE = 0.42 -- it travels this many seconds' worth of its speed while going down
HorseFall.SLIDE_MAX = 13 -- studs
HorseFall.NOSE = 0.38 -- radians the nose dips from a gallop
HorseFall.ROLL = 1.5 -- radians over onto its side
HorseFall.LIE = 45
HorseFall.SINK = 3 -- seconds to sink away
HorseFall.SINK_DEPTH = 3.5

export type Pose = {
	ahead: number, -- studs on from where it was hit
	pitch: number, -- nose down, radians
	roll: number, -- over onto its side, radians (0..ROLL, before the side's sign)
	height: number, -- the root above the ground
	legs: number, -- 1 while the legs still run, 0 once it is down
	gone: boolean,
}

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u * u * (3 - 2 * u)
end

function HorseFall.seconds(speed: number): number
	local k = math.clamp(speed / HorseFall.FAST, 0, 1)
	return HorseFall.STANDING + (HorseFall.GALLOP - HorseFall.STANDING) * k
end

-- The horse `t` seconds after the shot, hit at `speed`. rootUp is its root's height standing,
-- halfWidth half its barrel's width (its root's height once it lies on its side).
function HorseFall.at(t: number, speed: number, rootUp: number, halfWidth: number): Pose
	local k = math.clamp(speed / HorseFall.FAST, 0, 1)
	local u = math.clamp(t / HorseFall.seconds(speed), 0, 1)
	local slide = math.min(speed * HorseFall.SLIDE, HorseFall.SLIDE_MAX)
	local over = smooth((u - 0.25) / 0.75)
	-- The height follows the roll, so the lower side stays about on the ground all the way down.
	local roll = HorseFall.ROLL * over
	local height = halfWidth + (rootUp - halfWidth) * math.cos(over * math.pi / 2)
	-- The forelegs give first: the nose is lowest a third of the way down, and level once it lies.
	local dip = math.sin(math.pi * math.clamp(u / 0.7, 0, 1)) * (0.15 + (HorseFall.NOSE - 0.15) * k)
	local sunk = math.clamp((t - HorseFall.LIE) / HorseFall.SINK, 0, 1)
	return {
		ahead = slide * (1 - (1 - u) ^ 2),
		pitch = dip,
		roll = roll,
		height = height - sunk * HorseFall.SINK_DEPTH,
		legs = 1 - smooth(u / 0.6),
		gone = sunk >= 1,
	}
end

return HorseFall
