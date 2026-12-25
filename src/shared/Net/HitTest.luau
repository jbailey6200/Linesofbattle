--!strict
--[[
	HitTest (bible 9.2): which regiment is under a ground point. Pure, so Lune tests it.
	A regiment's footprint is the box round its formation's slots (from its front-rank center, z to
	the rear), grown by a margin so a tap on its edge or label still counts. Positions are in the
	snapshot's frame (relative to the map origin), like the poses.
]]

local Formations = require("../Sim/Formations")
local SnapshotCodec = require("./SnapshotCodec")

local HitTest = {}

HitTest.MARGIN = 3

export type Box = { minX: number, maxX: number, minZ: number, maxZ: number }
export type RosterEntry = { id: number, side: number, slots: number }

local cache: { [string]: Box } = {}

-- The slot bounds of a formation in local space (x along the front, z toward the rear).
function HitTest.box(formation: string, slots: number): Box
	local key = `{formation}:{slots}`
	local hit = cache[key]
	if hit then
		return hit
	end
	local name = if formation == "Column"
			or formation == "Loose"
			or Formations.fixedShape(formation)
		then formation
		else "Line"
	local strength = math.max(1, slots - Formations.BEARERS)
	local layout =
		Formations.layout(name :: any, Formations.defaultFiles(name :: any, strength), Formations.fullMask(strength))
	local b: Box = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for i = 1, slots do
		local p = layout[i]
		if p then
			local x, z = Formations.drawn(p.x, p.z) -- the men as drawn, so a click on one hits
			b.minX, b.maxX = math.min(b.minX, x), math.max(b.maxX, x)
			b.minZ, b.maxZ = math.min(b.minZ, z), math.max(b.maxZ, z)
		end
	end
	if b.minX > b.maxX then
		b = { minX = 0, maxX = 0, minZ = 0, maxZ = 0 }
	end
	cache[key] = b
	return b
end

-- Is (x, z) on the regiment standing at pose?
function HitTest.onRegiment(pose: any, slots: number, x: number, z: number): boolean
	local formation = SnapshotCodec.FORMATIONS[pose.formation] or "Line"
	local b = HitTest.box(formation, slots)
	local f = pose.facing
	local dx, dz = x - pose.x, z - pose.z
	local lx = dx * math.cos(f) - dz * math.sin(f) -- along right = (cos f, -sin f)
	local lz = -(dx * math.sin(f) + dz * math.cos(f)) -- toward the rear
	local m = HitTest.MARGIN
	return lx >= b.minX - m and lx <= b.maxX + m and lz >= b.minZ - m and lz <= b.maxZ + m
end

-- What the point hits: the own regiment first, then the nearest enemy, else the ground.
function HitTest.at(
	poses: { [number]: any },
	roster: { RosterEntry },
	ownId: number?,
	x: number,
	z: number
): { kind: "own" | "enemy" | "ground", regimentId: number? }
	local ownSide: number? = nil
	for _, r in roster do
		if r.id == ownId then
			ownSide = r.side
		end
	end
	local best: number? = nil
	local bestD = math.huge
	for _, r in roster do
		local pose = poses[r.id]
		if pose and pose.strength > 0 and HitTest.onRegiment(pose, r.slots, x, z) then
			if r.id == ownId then
				return { kind = "own", regimentId = r.id }
			end
			if ownSide ~= nil and r.side ~= ownSide then
				local d = (pose.x - x) ^ 2 + (pose.z - z) ^ 2
				if d < bestD then
					best, bestD = r.id, d
				end
			end
		end
	end
	if best then
		return { kind = "enemy", regimentId = best }
	end
	return { kind = "ground" }
end

-- Which of these regiments stands on (x, z), if any (your others, when you command several).
function HitTest.oneOf(
	poses: { [number]: any },
	roster: { RosterEntry },
	ids: { number },
	x: number,
	z: number
): number?
	for _, r in roster do
		local pose = poses[r.id]
		if table.find(ids, r.id) and pose and pose.strength > 0 and HitTest.onRegiment(pose, r.slots, x, z) then
			return r.id
		end
	end
	return nil
end

--[[
	Picking on screen (Dec 24): seen from the officer's low camera a tap on a soldier's chest lands on
	the ground many studs behind him, so the ground test above misses enemies past a few dozen studs.
	This takes each regiment's living men already projected to the screen (x, y in pixels, depth in
	studs from the camera, behind = false) and returns the regiment with a man within `pad` pixels of
	(sx, sy): the closest man on screen, the nearer one to the camera on a tie.
]]
export type ScreenMan = { x: number, y: number, depth: number }
export type ScreenRegiment = { id: number, men: { ScreenMan } }

HitTest.SCREEN_PAD_PC, HitTest.SCREEN_PAD_PHONE = 18, 30 -- pixels round a man that still count

function HitTest.pickOnScreen(regiments: { ScreenRegiment }, sx: number, sy: number, pad: number): number?
	local best: number? = nil
	local bestD, bestDepth = math.huge, math.huge
	for _, r in regiments do
		for _, man in r.men do
			if man.depth > 0 then
				local d = math.sqrt((man.x - sx) ^ 2 + (man.y - sy) ^ 2)
				if d <= pad and (d < bestD - 1 or (math.abs(d - bestD) <= 1 and man.depth < bestDepth)) then
					best, bestD, bestDepth = r.id, d, man.depth
				end
			end
		end
	end
	return best
end

return HitTest
