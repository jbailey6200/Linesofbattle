--!strict
--[[
	KillTally (docs/lobby-panels.md "Leaderboard": "enemy soldiers killed by your regiment while you
	command it"). Fed once per battle tick by ProgressionService with each regiment's running kill count
	(Sim/Battle: regiment.killed) and who commands each regiment right then. A kill counts for the
	player commanding the regiment on the tick it happened, so a regiment that changes hands (a late
	joiner takes a bot's, a leaver gives his to a bot) credits each commander only for his own time.
	It also counts the ticks each player commanded (his share of the battle for the finish pay) and his
	last side; his own men who fell, the most enemies one volley killed and the banners raised with
	his regiment in the circle (the result screen); and `discount` takes idle time back off his share.
	Pure (Lune and Roblox).
]]

local Objectives = require("../Sim/Objectives")

export type Tally = {
	seen: { [number]: number }, -- regiment id -> kills already credited
	kills: { [number]: number }, -- user id -> kills
	by: { [number]: { [string]: number } }, -- user id -> kills by what made them (KillTally.kind), which prices them
	ticks: { [number]: number }, -- user id -> ticks commanded
	side: { [number]: number }, -- user id -> side of the regiment last commanded
	total: number, -- ticks seen
	lost: { [number]: number }, -- user id -> his own men who fell
	bestVolley: { [number]: number }, -- user id -> most enemies killed in one volley
	points: { [number]: number }, -- user id -> banners raised with his regiment there
	dt: number, -- seconds a tick
}

local KillTally = {}

function KillTally.new(dt: number?): Tally
	return {
		seen = {},
		kills = {},
		by = {},
		ticks = {},
		side = {},
		total = 0,
		lost = {},
		bestVolley = {},
		points = {},
		dt = dt or 0.1,
	}
end

-- What a regiment's kills are paid as (Economy PAY.perKill): its unit type, or "Mortar" for a battery of them.
function KillTally.kind(r: any): string
	return if r.gunType == "mortar" then "Mortar" else r.role or "Line"
end

-- This tick's events (Sim/Battle state.events): who fell, the volleys, the banners raised.
local function count(t: Tally, state: any, ownerOf: { [number]: number })
	local volley: { [number]: number } = {}
	for _, e in state.events or {} do
		if e.kind == "Death" then
			-- (No `by`: the colour party going down with the last man. They are free, as in the tickets.)
			local mine = if e.by ~= nil then ownerOf[e.regiment] else nil
			if mine then
				t.lost[mine] = (t.lost[mine] or 0) + 1
			end
			local by = if e.cause == "volley" and e.by then ownerOf[e.by] else nil
			if by then
				volley[by] = (volley[by] or 0) + 1
			end
		elseif e.kind == "Banner" and e.what == "up" and state.hold then
			local node = Objectives.node(state.hold, e.node)
			for _, r in state.regiments do
				local owner = ownerOf[r.id]
				if owner and node and r.side == e.side and r.strength > 0 then
					if Objectives.inside(state.hold, node, r) then
						t.points[owner] = (t.points[owner] or 0) + 1
					end
				end
			end
		end
	end
	for owner, n in volley do
		t.bestVolley[owner] = math.max(t.bestVolley[owner] or 0, n)
	end
end

-- regiments: { { id, side, killed? } }; ownerOf: regiment id -> user id (nil: a bot). state: the
-- battle's, for its events.
function KillTally.step(t: Tally, regiments: { any }, ownerOf: { [number]: number }, state: any?)
	t.total += 1
	if state then
		count(t, state, ownerOf)
	end
	local counted: { [number]: boolean } = {} -- (a campaign player has several regiments: one tick is one tick)
	for _, r in regiments do
		local now = r.killed or 0
		local before = t.seen[r.id] or 0
		if now < before then
			before = 0 -- the regiment's count started again (a fresh regiment under the same id)
		end
		local owner = ownerOf[r.id]
		if owner then
			if not counted[owner] then
				counted[owner] = true
				t.ticks[owner] = (t.ticks[owner] or 0) + 1
			end
			t.side[owner] = r.side
			if now > before then
				t.kills[owner] = (t.kills[owner] or 0) + (now - before)
				local by, kind = t.by[owner] or {}, KillTally.kind(r)
				by[kind] = (by[kind] or 0) + (now - before)
				t.by[owner] = by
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

-- Seconds he commanded a regiment in this battle.
function KillTally.seconds(t: Tally, userId: number): number
	return (t.ticks[userId] or 0) * t.dt
end

-- Takes this much idle time back off what he commanded.
function KillTally.discount(t: Tally, userId: number, seconds: number)
	t.ticks[userId] = math.max(0, (t.ticks[userId] or 0) - math.floor(seconds / t.dt + 0.5))
end

return KillTally
