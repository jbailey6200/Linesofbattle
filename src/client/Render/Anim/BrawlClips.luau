--!strict
--[[
	BrawlClips (Jeremy Dec 22: the clash): which fight clip a man plays in a brawl, from the
	drawn brawl (Brawl fighters). Pure, so Lune tests it.
	- A man whose move is under way plays it: thrust, or the butt stroke (picked from the blow).
	- A man someone is striking reacts to it: the parry's block meets the blade as it lands
	  (CONTACT), or the hit reaction starts as it lands.
	- Otherwise he stands on guard (looped).
	- A horseman (ride): sabre up as he comes at his man, then he leans out of the saddle and hacks
	  down on the side the man is on; level cuts at another horseman.
]]

local BrawlClips = {}

BrawlClips.SECONDS = ({ charge = 0.62, guard = 2.0, thrust = 1.05, parry = 0.72, butt = 1.3, hit = 0.85 } :: any) :: {
	[string]: number,
}
BrawlClips.CONTACT = 0.47 -- seconds into the thrust (and the butt stroke) the blow lands

local function hash01(a: number, b: number): number
	local h = (math.floor(a) * 73856093 + math.floor(b * 1000) * 19349663 + 83492791) % 2147483647
	h = (h * 48271) % 2147483647
	return (h % 100003) / 100003
end

export type FighterLike = { key: number, target: number?, blowStart: number? }

-- Who is striking whom now: defender key -> attacker (the first found).
function BrawlClips.struck(fighters: { FighterLike }): { [number]: FighterLike }
	local out: { [number]: FighterLike } = {}
	for _, f in fighters do
		local t = f.target
		if t and f.blowStart and out[t] == nil then
			out[t] = f
		end
	end
	return out
end

-- The clip and u (0..1) for fighter f at `now`.
function BrawlClips.clip(f: FighterLike, struck: { [number]: FighterLike }, now: number): (string, number)
	local S = BrawlClips.SECONDS
	local bs = f.blowStart
	if bs then
		local name = if hash01(f.key, bs) < 0.7 then "thrust" else "butt"
		return name, math.clamp((now - bs) / S[name], 0, 1)
	end
	local a = struck[f.key]
	if a and a.blowStart then
		local r = hash01(a.key, a.blowStart :: number)
		local name = if r < 0.55 then "parry" else "hit"
		local start = if name == "hit" then BrawlClips.CONTACT else BrawlClips.CONTACT - 0.3
		local t = now - (a.blowStart :: number)
		if t >= start then
			return name, math.clamp((t - start) / S[name], 0, 1)
		end
	end
	return "guard", ((now + hash01(f.key, 1) * 2) % S.guard) / S.guard
end

-- Seconds of each mounted clip (RideKeys); the hacks land at CONTACT.
BrawlClips.RIDE = (
	{
		ride_raise = 0.6,
		ride_hack_right = 1.1,
		ride_hack_left = 1.1,
		ride_cut_right = 1.0,
		ride_cut_left = 1.05,
		ride_hit = 0.75,
	} :: any
) :: { [string]: number }
BrawlClips.RAISE = 24 -- studs from his man a horseman's sabre goes up
BrawlClips.PASSING = 0.34 -- a cut in passing starts this far in: the sabre is already up, and it lands at once

export type RiderLike = {
	key: number,
	target: number?,
	blowStart: number?,
	mounted: boolean?,
	through: any?,
	lastCut: number?,
	pos: { x: number, z: number, yaw: number },
	prey: { right: boolean, dist: number, mounted: boolean }?, -- set by aim()
	cut: { at: number, name: string, from: number }?, -- the cut under way, picked as it starts
}

-- Where each horseman's man is (every frame, after the brawl has moved): right or left, how far.
function BrawlClips.aim(fighters: { RiderLike })
	local byKey: { [number]: RiderLike } = {}
	for _, f in fighters do
		byKey[f.key] = f
	end
	for _, f in fighters do
		if f.mounted then
			local key = if f.through then f.lastCut else f.target
			local e = if key then byKey[key] else nil
			if e then
				local dx, dz = e.pos.x - f.pos.x, e.pos.z - f.pos.z
				local yaw = f.pos.yaw
				f.prey = {
					right = dz * math.sin(yaw) - dx * math.cos(yaw) >= 0, -- (facing +Z, his right is -X)
					dist = math.sqrt(dx * dx + dz * dz),
					mounted = e.mounted == true,
				}
			else
				f.prey = nil
			end
		end
	end
end

-- The mounted clip and u for horseman f at `now`, or nil to ride with his horse's gait.
function BrawlClips.ride(f: RiderLike, struck: { [number]: FighterLike }, now: number): (string?, number)
	local bs = f.blowStart
	local prey = f.prey
	if bs then
		local cut = f.cut
		if cut == nil or cut.at ~= bs then
			-- One side for the whole cut, even as he rides on past the man.
			local right = prey == nil or prey.right
			local kind = if prey and prey.mounted then "ride_cut_" else "ride_hack_"
			cut = {
				at = bs,
				name = kind .. (if right then "right" else "left"),
				from = if f.through then BrawlClips.PASSING else 0,
			}
			f.cut = cut
		end
		local c = cut :: { at: number, name: string, from: number }
		return c.name, math.clamp((now - bs + c.from) / BrawlClips.RIDE[c.name], 0, 1)
	end
	local a = struck[f.key]
	if a and a.blowStart and hash01(a.key, a.blowStart :: number) >= 0.55 then
		local t = now - (a.blowStart :: number) - BrawlClips.CONTACT
		if t >= 0 then
			return "ride_hit", math.clamp(t / BrawlClips.RIDE.ride_hit, 0, 1)
		end
	end
	if prey and f.through == nil and prey.dist <= BrawlClips.RAISE then
		local s = BrawlClips.RIDE.ride_raise
		return "ride_raise", ((now + hash01(f.key, 1) * s) % s) / s
	end
	return nil, 0
end

return BrawlClips
