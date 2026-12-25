--!strict
--[[
	FreshMen: what a player is told about filling up a worn regiment at his camp (Sim/Respawn.REFILL), as
	words, tested in Lune; HudController shows them. Each is said once: that few men are left and where to
	go, that the wait has begun, that it was broken off, and that the regiment is whole.
]]

local FreshMen = {}

-- half: the regiment (its id) has been under half; waiting: it was standing at its camp.
export type State = { id: number?, half: boolean, waiting: boolean }
export type Now = {
	id: number, -- the regiment I command
	men: number, -- standing now
	full: number, -- at full strength
	under: number, -- share of its men it must be under (Respawn.REFILL.under)
	left: number?, -- seconds until it is whole, while it waits
	fixed: boolean, -- a battery that never moves: it can't go back
}

function FreshMen.new(): State
	return { id = nil, half = false, waiting = false }
end

-- The key of the line to say now (Strings.FreshMen), or nil.
function FreshMen.step(s: State, now: Now): string?
	if s.id ~= now.id then
		s.id, s.half, s.waiting = now.id, false, false
	end
	if now.men <= 0 then -- wiped out: it comes back by itself
		s.half, s.waiting = false, false
		return nil
	end
	local half = now.men < now.under * now.full
	local wasHalf, wasWaiting = s.half, s.waiting
	s.half, s.waiting = half, half and now.left ~= nil
	if s.waiting then
		return if wasWaiting then nil else "Wait"
	elseif wasWaiting then
		return if half then "Broken" else "Whole"
	elseif half and not wasHalf and not now.fixed then
		return "GoBack"
	end
	return nil
end

return FreshMen
