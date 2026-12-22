--!strict
--[[
	FightPairs (item 19): which fight clip a man plays in hand to hand, so the two front ranks pair
	off: while one man thrusts (or clubs with the butt) the man facing him parries or is hit, then
	they swap. Pure, so Lune tests it.
	- Men facing each other share a key: their file along the fight's front, from the world position
	  projected on a fixed axis (so both sides agree without talking).
	- Each pair runs a cycle of CYCLE seconds from its own offset: side 1 strikes in the first half,
	  side 2 in the second, a short guard between. The key picks thrust or butt, and parry or hit.
	- Men behind the front rank stand on guard.
]]

local FightPairs = {}

FightPairs.CYCLE = 3.2
FightPairs.STRIKE = 1.3 -- seconds of the striking window (the butt stroke is the longest clip)
FightPairs.FILE = 2.5 -- studs per pairing file
FightPairs.CONTACT = 0.47 -- seconds into the thrust (and the butt stroke) the blow lands
FightPairs.SECONDS = (
	{ charge = 0.62, guard = 2.0, thrust = 1.05, parry = 0.72, butt = 1.3, hit = 0.85 } :: any
) :: { [string]: number }

-- The pairing key of a man at world (x, z) in a regiment facing `facing` (radians, forward =
-- (sin, cos)): his position along the front, on an axis both facing regiments share.
function FightPairs.key(x: number, z: number, facing: number): number
	local rx, rz = math.cos(facing), -math.sin(facing)
	-- One direction for both sides: flip the axis so its larger component is positive.
	if (math.abs(rx) >= math.abs(rz) and rx < 0) or (math.abs(rz) > math.abs(rx) and rz < 0) then
		rx, rz = -rx, -rz
	end
	return math.floor((x * rx + z * rz) / FightPairs.FILE + 0.5)
end

local function hash(n: number): number
	local h = (n * 2654435761) % 4294967296
	return (h % 1000) / 1000
end

-- The clip and its u (0..1) for a man: side, pairing key, front rank or not, the clock.
function FightPairs.clip(side: number, key: number, front: boolean, now: number): (string, number)
	local function loop(name: string, t: number): (string, number)
		local s = FightPairs.SECONDS[name]
		return name, (t % s) / s
	end
	if not front then
		return loop("guard", now + hash(key) * 2)
	end
	local t = (now + hash(key) * FightPairs.CYCLE) % FightPairs.CYCLE
	local half = FightPairs.CYCLE / 2
	local striking = if side == 1 then t < half else t >= half
	local inHalf = t % half
	if inHalf >= FightPairs.STRIKE then
		return loop("guard", inHalf)
	end
	local round = math.floor((now + hash(key) * FightPairs.CYCLE) / FightPairs.CYCLE)
	local r = hash(key * 31 + round * 7 + (if t < half then 0 else 1))
	if striking then
		local name = if r < 0.7 then "thrust" else "butt"
		return name, math.clamp(inHalf / FightPairs.SECONDS[name], 0, 1)
	end
	-- Timed to the blow: the thrust and the butt land about 0.47 s in; the hit reaction starts
	-- then, and the parry's block (0.2-0.4 s into it) meets the blade.
	local name = if r < 0.55 then "parry" else "hit"
	local start = if name == "hit" then FightPairs.CONTACT else FightPairs.CONTACT - 0.3
	if inHalf < start then
		return loop("guard", inHalf)
	end
	return name, math.clamp((inHalf - start) / FightPairs.SECONDS[name], 0, 1)
end

return FightPairs
