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
		if p and span > 0 then
			local vx, vz = (r.x - p.x) / span, (r.z - p.z) / span
			out[r.id] = pose(r, r.x + vx * ahead, r.z + vz * ahead, r.facing)
		else
			out[r.id] = pose(r, r.x, r.z, r.facing)
		end
	end
	return out
end

return Interpolation
