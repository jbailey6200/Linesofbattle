--!strict
--[[
	RiderFall (Jeremy Dec 25: "riders should basically ragdoll off their horse when killed by anything"):
	which way a dead horseman leaves the saddle, and how fast. He goes off to one side, hard enough to be
	clear of the horse before he is down (a body doesn't collide with a horse, it would drop through it),
	and keeps some of the horse's speed. Pure, so Lune tests it.
]]

local RiderFall = {}

RiderFall.OFF = 13 -- studs/s to the side
RiderFall.UP = 9 -- studs/s: lifted out of the saddle
RiderFall.BACK = 3 -- studs/s: knocked back
RiderFall.CARRY = 0.45 -- the share of the horse's speed he keeps
RiderFall.RANGE = 260 -- studs from the camera: as far as the horses are drawn, the riders ragdoll
RiderFall.CLEAR = 2.5 -- studs beside the horse a man too far off to ragdoll is laid

-- 1: off to his left, -1: to his right. horseSide: the side a horse shot under him rolls to (Horses, 1 its
-- left): he goes off the other. nil: it lives, and either will do.
function RiderFall.side(seed: number, horseSide: number?): number
	if horseSide then
		return -horseSide
	end
	return if (seed * 0.618) % 1 < 0.5 then 1 else -1
end

-- (lookX, lookZ): the way the horse faces; speed: the horse's.
function RiderFall.velocity(lookX: number, lookZ: number, side: number, speed: number): (number, number, number)
	local along = speed * RiderFall.CARRY - RiderFall.BACK
	-- (Facing +Z, his left is +X.)
	return lookX * along + lookZ * side * RiderFall.OFF, RiderFall.UP, lookZ * along - lookX * side * RiderFall.OFF
end

return RiderFall
