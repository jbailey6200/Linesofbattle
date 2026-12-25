--!strict
--[[
	Interpolation (bible 6.2 time sync): clients draw the battle 200 ms behind the newest snapshot,
	blending between the two snapshots around that time. Past the newest snapshot (packets late or
	lost) a regiment is extrapolated along its last velocity for at most 300 ms, then held.
	Pure Luau: the client's SnapshotController and the Lune specs use the same code.
]]

local SnapshotCodec = require("./SnapshotCodec")

local Interpolation = {}

Interpolation.DELAY = 0.2
Interpolation.MAX_EXTRAPOLATION = 0.3
Interpolation.CLOCK_FOLLOW = 0.1 -- how fast the battle clock follows snapshots that arrive later
Interpolation.PAUSED = 3 -- seconds later than the last snapshot promised: no lag, the server held the battle

--[[
	The battle clock (audit fix 4): render time comes from the snapshots' own battle time, not the
	wall clock, since the server drops time after a hitch (at most 3 catch-up ticks a frame).
	`offset` is local clock minus battle time. A snapshot that arrives early (smaller offset) is
	taken at once; a later one is followed slowly, so the clock walks back after a server hitch
	without jumping on one late packet. Render at localNow - offset - DELAY.
]]
function Interpolation.clockOffset(offset: number?, localNow: number, serverTime: number): number
	local sample = localNow - serverTime
	if offset == nil or sample < offset then
		return sample
	end
	if sample - offset > Interpolation.PAUSED then
		return sample -- the battle stood still (a campaign battle waits for its opening scene)
	end
	return offset + (sample - offset) * Interpolation.CLOCK_FOLLOW
end

local JUMP = 60 -- studs between two snapshots: more is a new place, not a walk (Respawn)

export type Pose = {
	x: number,
	z: number,
	facing: number,
	strength: number,
	formation: number,
	moraleState: number,
	morale: number,
	flags: number,
	speed: number,
	files: number?, -- the regiment's width (0/nil: its formation's default)
	spacing: number?, -- open order (item 10); nil = 1
	stamina: number?, -- 0..100 (Stamina; nil = 100)
	targetId: number,
	reloadPhase: number,
}

local function lerpAngle(a: number, b: number, t: number): number
	local d = (b - a + math.pi) % (2 * math.pi) - math.pi
	return a + d * t
end

local function byId(snap: SnapshotCodec.Snapshot): { [number]: SnapshotCodec.RegimentSnap }
	local out: { [number]: SnapshotCodec.RegimentSnap } = {}
	for _, r in snap.regiments do
		out[r.id] = r
	end
	return out
end

local function pose(r: SnapshotCodec.RegimentSnap, x: number, z: number, facing: number): Pose
	return {
		x = x,
		z = z,
		facing = facing,
		strength = r.strength,
		formation = r.formation,
		moraleState = r.moraleState,
		morale = r.morale,
		flags = r.flags,
		speed = r.speed,
		targetId = r.targetId,
		reloadPhase = r.reloadPhase,
		files = r.files,
		spacing = r.spacing,
		stamina = r.stamina,
	}
end

--[[
	Poses of every regiment at `renderTime` (battle seconds), from snapshots in arrival order.
	Returns nil when there is no snapshot yet.
]]
function Interpolation.sample(history: { SnapshotCodec.Snapshot }, renderTime: number): { [number]: Pose }?
	local n = #history
	if n == 0 then
		return nil
	end
	-- Find the pair a <= renderTime < b.
	local a, b = nil :: SnapshotCodec.Snapshot?, nil :: SnapshotCodec.Snapshot?
	for i = 1, n - 1 do
		if history[i].serverTime <= renderTime and renderTime < history[i + 1].serverTime then
			a, b = history[i], history[i + 1]
		end
	end
	local out: { [number]: Pose } = {}
	if a and b then
		local t = (renderTime - a.serverTime) / (b.serverTime - a.serverTime)
		local bs = byId(b)
		for _, ra in a.regiments do
			local rb = bs[ra.id] or ra
			if math.abs(rb.x - ra.x) + math.abs(rb.z - ra.z) > JUMP then
				ra = rb -- it came back at its camp: no sliding across the field
			end
			out[ra.id] =
				pose(rb, ra.x + (rb.x - ra.x) * t, ra.z + (rb.z - ra.z) * t, lerpAngle(ra.facing, rb.facing, t))
		end
		return out
	end

	local newest = history[n]
	if renderTime < history[1].serverTime then
		for _, r in history[1].regiments do
			out[r.id] = pose(r, r.x, r.z, r.facing)
		end
		return out
	end
	-- Past the newest: extrapolate from the last two, capped, then hold.
	local ahead = math.min(renderTime - newest.serverTime, Interpolation.MAX_EXTRAPOLATION)
	local prev: { [number]: SnapshotCodec.RegimentSnap } = if n >= 2 then byId(history[n - 1]) else {}
	local span = if n >= 2 then newest.serverTime - history[n - 1].serverTime else 0
	for _, r in newest.regiments do
		local p = prev[r.id]
		if p and span > 0 and math.abs(r.x - p.x) + math.abs(r.z - p.z) <= JUMP then
			local vx, vz = (r.x - p.x) / span, (r.z - p.z) / span
			out[r.id] = pose(r, r.x + vx * ahead, r.z + vz * ahead, r.facing)
		else
			out[r.id] = pose(r, r.x, r.z, r.facing)
		end
	end
	return out
end

return Interpolation
