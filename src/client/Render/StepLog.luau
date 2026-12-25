--!strict
--[[
	StepLog (Dec 25): for Studio checks and the specs, every step of a living man (or one whose death a scene
	shows) longer than `least` studs from one frame to the next, and what he was in: his slot before and after,
	whether he was in sight, and how long he had not been drawn. A man out of sight is moved only now and then
	(SoldierRenderer.OFF_SCREEN_INTERVAL), so his steps are long and nobody sees them: `seen` tells them apart.
	SoldierRenderer keeps one while the client's workspace attribute DevSteps is a number (studs).
]]

local StepLog = {}

export type Step = {
	regiment: number,
	slot: number,
	was: number, -- his slot the frame before
	studs: number,
	time: number,
	still: number, -- seconds since his body was last moved
	seen: boolean, -- in sight before or after
	state: string, -- ranks, brawl, scene or dying; "a > b" when it changed in this step
}
type Mark = { x: number, z: number, slot: number, state: string, moved: number }
export type Log = { least: number, frames: number, steps: { Step }, marks: { [any]: Mark } }

function StepLog.new(least: number): Log
	return { least = least, frames = 0, steps = {}, marks = {} }
end

local function stateOf(v: any, slot: number): string
	local key = v.id * 1000 + slot
	if v.dying[slot] then
		return "dying"
	elseif v.brawl == nil then
		return "ranks"
	end
	return if (v.bouts and v.bouts.of[key]) or (v.rides and v.rides.of[key]) then "scene" else "brawl"
end

-- One frame, after everybody has been moved. sees: is this spot in sight?
function StepLog.frame(log: Log, views: { any }, now: number, sees: (at: Vector3) -> boolean)
	log.frames += 1
	for _, v in views do
		for slot, rig in v.rigs do
			local at: Vector3 = rig.root.Position
			-- (Below the ground: parked. Fallen: the ragdoll's, or a body.)
			if at.Y < -100 or v.fallen[slot] or not (v.mask[slot] or v.dying[slot]) then
				log.marks[rig] = nil
				continue
			end
			local state = stateOf(v, slot)
			local m = log.marks[rig]
			if m == nil then
				log.marks[rig] = { x = at.X, z = at.Z, slot = slot, state = state, moved = now }
				continue
			end
			local dx, dz = at.X - m.x, at.Z - m.z
			local studs = math.sqrt(dx * dx + dz * dz)
			if studs > log.least then
				table.insert(log.steps, {
					regiment = v.id,
					slot = slot,
					was = m.slot,
					studs = studs,
					time = now,
					still = now - m.moved,
					seen = sees(at) or sees(Vector3.new(m.x, at.Y, m.z)),
					state = if m.state == state then state else `{m.state} > {state}`,
				})
			end
			if studs > 0 then
				m.moved = now
			end
			m.x, m.z, m.slot, m.state = at.X, at.Z, slot, state
		end
	end
end

-- The log in words: how many in sight and out of it, then the longest of those in sight.
function StepLog.report(log: Log): string
	local seen: { Step } = {}
	local hidden, longest = 0, 0
	for _, s in log.steps do
		if s.seen then
			table.insert(seen, s)
		else
			hidden += 1
			longest = math.max(longest, s.studs)
		end
	end
	table.sort(seen, function(a: Step, b: Step): boolean
		return a.studs > b.studs
	end)
	local lines = {
		string.format(
			"%d frames, steps over %.1f studs: %d in sight, %d out of sight (longest %.2f)",
			log.frames,
			log.least,
			#seen,
			hidden,
			longest
		),
	}
	for i = 1, math.min(#seen, 30) do
		local s = seen[i]
		table.insert(
			lines,
			string.format(
				"%.2f studs  %d:%d%s  %s  not drawn for %.2f s  at %.1f",
				s.studs,
				s.regiment,
				s.slot,
				if s.was ~= s.slot then ` (was slot {s.was})` else "",
				s.state,
				s.still,
				s.time
			)
		)
	end
	return table.concat(lines, "\n")
end

return StepLog
