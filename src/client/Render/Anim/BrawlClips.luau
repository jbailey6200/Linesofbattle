--!strict
--[[
	BrawlClips (Jeremy Dec 22: the clash): which fight clip a man plays in a brawl, from the
	drawn brawl (Brawl fighters). Pure, so Lune tests it.
	- A man whose move is under way plays it: thrust, or the butt stroke (picked from the blow).
	- A man someone is striking reacts to it: the parry's block meets the blade as it lands
	  (CONTACT), or the hit reaction starts as it lands.
	- Otherwise he stands on guard (looped).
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

return BrawlClips
