--!strict
--[[
	Idle (Economy IDLE): a player who commands a regiment and gives no order, and whose officer doesn't
	move, for a minute. MatchService then hands the regiment to a bot and sends him back to camp. Fed
	twice a second with anything that changes when he does something (his order count, his officer's
	place). While his regiment is down and waiting to come back the clock stands still.
	Pure (Lune and Roblox).
]]

export type Watch = { since: number, orders: number, x: number, z: number }
export type Seen = { orders: number, x: number?, z: number?, down: boolean? }

local Idle = {}

Idle.MOVED = 1.5 -- studs: less than this is an officer settling on his feet, not a step

function Idle.new(now: number, seen: Seen): Watch
	return { since = now, orders = seen.orders, x = seen.x or 0, z = seen.z or 0 }
end

-- Notes what he has done by now. Returns the seconds since he last did anything.
function Idle.step(w: Watch, now: number, seen: Seen): number
	local x, z = seen.x or w.x, seen.z or w.z
	local moved = math.sqrt((x - w.x) ^ 2 + (z - w.z) ^ 2) > Idle.MOVED
	if moved or seen.orders ~= w.orders or seen.down then
		w.since, w.orders, w.x, w.z = now, seen.orders, x, z
	end
	return now - w.since
end

return table.freeze(Idle)
