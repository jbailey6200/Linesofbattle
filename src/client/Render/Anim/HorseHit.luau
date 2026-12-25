--!strict
--[[
	HorseHit (Jeremy Dec 25: "we need to handle artillery hitting horse mounted"): what a gun does to a horseman
	who dies of it. The rules only say that he is out of the fight; which of the two was struck is drawing.
	- Round shot flies low: mostly it takes the horse's legs away and he is flung on over it; now and then it
	  takes him out of the saddle and the horse is left.
	- A bomb throws whoever is beside it high and far, horse down; at its edge it is mostly the man who is hit.
	- Canister knocks him back from the gun, and more often than not the horse is hit too.
	A horse whose legs are knocked away goes over toward where the shot came from, so its rider, thrown the
	way the shot flies, never lies under it. One that is not hit wheels away from it and runs.
	Pure, so Lune tests it.
]]

local RiderFall = require("./RiderFall")

local HorseHit = {}

-- (dirX, dirZ): the way the shot flew, or away from the burst; near: a bomb's, 1 beside it to 0 at REACH.
export type Hit = { cause: "ball" | "shell" | "canister", dirX: number, dirZ: number, near: number }
export type Fate = {
	down: boolean, -- the horse too
	side: number, -- a horse that goes down rolls to: 1 its left, -1 its right (Horses)
	vx: number, -- the rider's velocity
	vy: number,
	vz: number,
	shove: number, -- studs a horse that goes down is pushed the way the shot flew
}

HorseHit.REACH = 13 -- studs from a burst at which it only just reaches (Balance.mortar.radius)
HorseHit.CLEAR = 10 -- studs/s sideways off the horse at the least: a body doesn't collide with it (RiderFall)
HorseHit.CARRY = 0.45 -- the share of the horse's speed the rider keeps
-- How hard each throws the rider (studs/s along the shot, and up), and how many horses in ten go down.
HorseHit.LOW = { along = 20, up = 13 } -- a ball through the horse
HorseHit.HIGH = { along = 34, up = 12 } -- ... through him
HorseHit.LOW_SHARE = 0.7
HorseHit.BURST = { along = { 13, 27 }, up = { 9, 24 } } -- at its edge, and beside it
HorseHit.CANISTER = { along = 14, up = 8 }
HorseHit.CANISTER_DOWN = 0.6

-- 0..1, the same on every client.
local function roll(seed: number, salt: number): number
	return (seed * 0.618 + salt * 0.377) % 1
end

-- (lookX, lookZ): the way the horse faces; speed: how fast it goes; seed: the man's slot.
function HorseHit.fate(hit: Hit, lookX: number, lookZ: number, speed: number, seed: number): Fate
	local along, up, down, shove
	if hit.cause == "ball" then
		down = roll(seed, 1) < HorseHit.LOW_SHARE
		local how = if down then HorseHit.LOW else HorseHit.HIGH
		along, up, shove = how.along, how.up, 3
	elseif hit.cause == "shell" then
		local k = math.clamp(hit.near, 0, 1)
		down = roll(seed, 1) < 0.25 + k
		local b = HorseHit.BURST
		along, up = b.along[1] + (b.along[2] - b.along[1]) * k, b.up[1] + (b.up[2] - b.up[1]) * k
		shove = 5 * k
	else
		down = roll(seed, 1) < HorseHit.CANISTER_DOWN
		along, up, shove = HorseHit.CANISTER.along, HorseHit.CANISTER.up, 1
	end
	-- (Facing +Z, its left is +X.) Which way across the horse he goes: with the shot, or, shot straight from
	-- ahead or behind, either.
	local leftX, leftZ = lookZ, -lookX
	local across = hit.dirX * leftX + hit.dirZ * leftZ
	local goes = if math.abs(across) > 0.2 then math.sign(across) else RiderFall.side(seed)
	local vx = hit.dirX * along + lookX * speed * HorseHit.CARRY
	local vz = hit.dirZ * along + lookZ * speed * HorseHit.CARRY
	local off = (vx * leftX + vz * leftZ) * goes
	if off < HorseHit.CLEAR then
		vx += leftX * goes * (HorseHit.CLEAR - off)
		vz += leftZ * goes * (HorseHit.CLEAR - off)
	end
	return { down = down, side = -goes, vx = vx, vy = up, vz = vz, shove = shove }
end

return HorseHit
