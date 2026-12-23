--!strict
--[[
	KillTally (docs/lobby-panels.md "Leaderboard": "enemy soldiers killed by your regiment while you
	command it"). Fed once per battle tick by ProgressionService with each regiment's running kill count
	(Sim/Battle: regiment.killed) and who commands each regiment right then. A kill counts for the
	player commanding the regiment on the tick it happened, so a regiment that changes hands (a late
	joiner takes a bot's, a leaver gives his to a bot) credits each commander only for his own time.
	It also counts the ticks each player commanded (his share of the battle for the finish pay) and his
	last side. Pure (Lune and Roblox).
]]

export type Tally = {
	seen: { [number]: number }, -- regiment id -> kills already credited
	kills: { [number]: number }, -- user id -> kills
	ticks: { [number]: number }, -- user id -> ticks commanded
	side: { [number]: number }, -- user id -> side of the regiment last commanded
	total: number, -- ticks seen
}

local KillTally = {}

function KillTally.new(): Tally
	return { seen = {}, kills = {}, ticks = {}, side = {}, total = 0 }
end

-- regiments: { { id, side, killed? } }; ownerOf: regiment id -> user id (nil: a bot).
function KillTally.step(t: Tally, regiments: { any }, ownerOf: { [number]: number })
	t.total += 1
	for _, r in regiments do
		local now = r.killed or 0
		local before = t.seen[r.id] or 0
		if now < before then
			before = 0 -- the regiment's count started again (a fresh regiment under the same id)
		end
		local owner = ownerOf[r.id]
		if owner then
			t.ticks[owner] = (t.ticks[owner] or 0) + 1
			t.side[owner] = r.side
			if now > before then
				t.kills[owner] = (t.kills[owner] or 0) + (now - before)
			end
		end
		t.seen[r.id] = now
	end
end

function KillTally.share(t: Tally, userId: number): number
	if t.total == 0 then
		return 0
	end
	return (t.ticks[userId] or 0) / t.total
end

return KillTally
