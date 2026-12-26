--!strict
--[[
	FreshMen: what a player is told about the men who join his regiment at its camp (Sim/Respawn.REFILL), as
	words, tested in Lune; HudController shows them. Each is said once: that few men are left and where to
	go, that fresh men are joining, and that the regiment is whole.
]]

local FreshMen = {}

FreshMen.HALF = 0.5 -- share of its men: under this he is told to go back
FreshMen.HURT = 0.75 -- ... and with more than this at camp nothing is said (a stray ball)

-- half: the regiment (its id) has been under half; joining: he was told that fresh men are.
export type State = { id: number?, half: boolean, joining: boolean }
export type Now = {
	id: number, -- the regiment I command
	men: number, -- standing now
	full: number, -- at full strength
	joining: boolean, -- it is at its camp and men are joining
	fixed: boolean, -- a battery that never moves: it can't go back
}

function FreshMen.new(): State
	return { id = nil, half = false, joining = false }
end

-- The key of the line to say now (Strings.FreshMen), or nil.
function FreshMen.step(s: State, now: Now): string?
	if s.id ~= now.id then
		s.id, s.half, s.joining = now.id, false, false
	end
	if now.men <= 0 then -- wiped out: it comes back by itself
		s.half, s.joining = false, false
		return nil
	end
	local wasHalf = s.half
	s.half = now.men < FreshMen.HALF * now.full
	if s.joining then
		if now.men >= now.full then
			s.joining = false
			return "Whole"
		end
		s.joining = now.joining -- (he marched off before it was whole)
		return nil
	elseif now.joining and now.men < FreshMen.HURT * now.full then
		s.joining = true
		return "Joining"
	elseif s.half and not wasHalf and not now.fixed then
		return "GoBack"
	end
	return nil
end

return FreshMen
