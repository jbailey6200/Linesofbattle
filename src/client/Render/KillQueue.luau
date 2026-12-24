--!strict
--[[
	KillQueue (Dec 24): the men my regiment killed, waiting for their skull (Render/KillMarkers).
	Pure: Lune tests it; SoldierRenderer drives it.

	Every man marked gets exactly one pop, never dropped:
	- a man whose fall is timed (his ball's arrival: SoldierRenderer.holdShots / shotArrives) pops
	  when he falls;
	- a man with no timing yet (a melee or charge death, a volley whose record gave no timed fall)
	  pops after GRACE, the moment for a timing to come in;
	- whatever happens to the timing (moved later, cleared, his regiment redrawn), every mark pops by
	  LATE after it was made.
	Studio, Dec 24: 11 kills by the player's regiment showed 8 skulls; the timing lived in
	SoldierRenderer's fall tables and a mark could miss its pop.
]]

local KillQueue = {}

KillQueue.GRACE = 0.15 -- seconds a mark waits for a fall time before it pops anyway
KillQueue.LATE = 3 -- seconds: every mark has popped by then

export type Mark = { key: string, at: number, fallAt: number?, x: number?, y: number?, z: number? }
export type Queue = { marks: { Mark }, popped: number, marked: number }

function KillQueue.new(): Queue
	return { marks = {}, popped = 0, marked = 0 }
end

local function find(q: Queue, key: string): Mark?
	for _, m in q.marks do
		if m.key == key then
			return m
		end
	end
	return nil
end

-- A man killed by my regiment: `key` names him ("regiment:slot"); (x, y, z), if known, is where he
-- stood (used if he can't be found when he pops). `now` is the caller's clock.
function KillQueue.mark(q: Queue, key: string, now: number, x: number?, y: number?, z: number?)
	q.marked += 1
	table.insert(q.marks, { key = key, at = now, fallAt = nil, x = x, y = y, z = z })
end

-- He falls at `fallAt` (his ball arrives then). Ignored if he isn't marked.
function KillQueue.timed(q: Queue, key: string, fallAt: number)
	local m = find(q, key)
	if m then
		m.fallAt = fallAt
	end
end

-- Is the queue being drained? false when its oldest mark is well past LATE (whoever should call
-- `due` every frame isn't): a guard for "marks filled, never drained" (Studio, Dec 24).
function KillQueue.draining(q: Queue, now: number): boolean
	local oldest = q.marks[1]
	return oldest == nil or now - oldest.at <= KillQueue.LATE + 1
end

-- The marks due now, in the order they were made (each returned once, then forgotten).
function KillQueue.due(q: Queue, now: number): { Mark }
	local out: { Mark } = {}
	local i = 1
	while i <= #q.marks do
		local m = q.marks[i]
		local fallAt = m.fallAt
		local ready = (fallAt ~= nil and now >= fallAt)
			or (fallAt == nil and now - m.at >= KillQueue.GRACE)
			or now - m.at >= KillQueue.LATE
		if ready then
			table.remove(q.marks, i)
			q.popped += 1
			table.insert(out, m)
		else
			i += 1
		end
	end
	return out
end

return KillQueue
