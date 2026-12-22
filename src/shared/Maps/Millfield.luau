--!strict
--[[
	Millfield: the first Take and Hold map. A village round an open square in the middle, a church to
	the east (-x), a windmill on its rise to the west, and a farm on each side's own ground. Side 1 comes
	from the south (-z), side 2 from the north (+z).

	Fair by mirror: everything south of the middle line is written once and flipped to the north
	(tests/Millfield.spec.luau checks the grid cell by cell). Things on the line itself mirror onto
	themselves.

	Pure Luau with HillField's interface (HALF, TREES, obstacles, height, dirt, CAMPS), plus NODES,
	STARTS, grid and what the server builds from parts (BUILDINGS, LINES; Maps/BuildingKit).
	A building's rectangle is the grid cells nobody walks through, so its sides sit on whole tens.
]]

local Grid = require("../Sim/Grid")

local Millfield = {}

Millfield.NAME = "Millfield"
Millfield.HALF = 600 -- the ground covers ±HALF studs on x and z
local CELL = 10
Millfield.DEPLOY_LINE = 440 -- before the battle a side stays this far from the middle, behind its ridge

export type Building = {
	kind: string, -- a BuildingKit builder
	x: number,
	z: number,
	w: number, -- along x
	d: number, -- along z
	yaw: number, -- radians: which way the front looks (0 looks along +z)
	look: number, -- which of the kit's colours
}
-- A hedge, wall or fence. out: the direction it protects against (radians, as a facing), for men
-- standing on the other side of it.
export type Line = { kind: "hedge" | "wall" | "fence", x1: number, z1: number, x2: number, z2: number, out: number }
type Spot = { x: number, z: number, facing: number }

local NORTH, SOUTH, WEST, EAST = 0, math.pi, math.pi / 2, -math.pi / 2 -- north is +z, so east is -x

local function flipAngle(a: number): number
	return math.atan2(math.sin(a), -math.cos(a))
end

local function flipSpot(s: Spot): Spot
	return { x = s.x, z = -s.z, facing = flipAngle(s.facing) }
end

-- ── Buildings ────────────────────────────────────────────────────────────────────────────────

local function rect(kind: string, x1: number, x2: number, z1: number, z2: number, yaw: number, look: number): Building
	return { kind = kind, x = (x1 + x2) / 2, z = (z1 + z2) / 2, w = x2 - x1, d = z2 - z1, yaw = yaw, look = look }
end

local SOUTH_BUILDINGS: { Building } = {
	-- Round the square: 120 studs clear between the fronts, so a 40-man line passes in line.
	rect("house", -110, -70, -90, -70, NORTH, 1),
	rect("townhall", 70, 120, -100, -70, NORTH, 1),
	rect("house", -170, -130, -90, -70, NORTH, 2),
	rect("house", 140, 180, -90, -70, NORTH, 3),
	rect("cottage", -110, -90, -170, -130, EAST, 2),
	rect("cottage", 80, 100, -170, -130, WEST, 1),
	-- The farm.
	rect("farmhouse", 130, 170, -340, -310, NORTH, 1),
	rect("barn", 40, 60, -340, -310, NORTH, 1),
}
local LINE_BUILDINGS: { Building } = {
	rect("church", -440, -360, -30, 30, WEST, 1), -- its tower end faces the village
	rect("windmill", 360, 380, -10, 10, EAST, 1),
	rect("cottage", 430, 450, -10, 10, EAST, 3), -- the miller's
}

local function mirrored<T>(south: { T }, line: { T }, flip: (T) -> T): { T }
	local out: { T } = {}
	for _, v in south do
		table.insert(out, v)
	end
	for _, v in south do
		table.insert(out, flip(v))
	end
	for _, v in line do
		table.insert(out, v)
	end
	return out
end

Millfield.BUILDINGS = table.freeze(mirrored(SOUTH_BUILDINGS, LINE_BUILDINGS, function(b: Building): Building
	-- (only its place and size must match: an inn stands across from the town hall, in other colours)
	local kind = if b.kind == "townhall" then "inn" else b.kind
	return { kind = kind, x = b.x, z = -b.z, w = b.w, d = b.d, yaw = flipAngle(b.yaw), look = b.look % 3 + 1 }
end))

-- ── Hedges, walls and fences ─────────────────────────────────────────────────────────────────

local SOUTH_LINES: { Line } = {
	-- The village's back gardens: whoever holds it lines the wall against an attack from outside.
	{ kind = "wall", x1 = -180, z1 = -115, x2 = -70, z2 = -115, out = SOUTH },
	{ kind = "wall", x1 = 70, z1 = -115, x2 = 180, z2 = -115, out = SOUTH },
	-- The churchyard.
	{ kind = "wall", x1 = -380, z1 = -65, x2 = -260, z2 = -65, out = SOUTH },
	{ kind = "wall", x1 = -245, z1 = -60, x2 = -245, z2 = -20, out = WEST },
	-- The mill's paddock.
	{ kind = "hedge", x1 = 265, z1 = -65, x2 = 385, z2 = -65, out = SOUTH },
	{ kind = "fence", x1 = 255, z1 = -60, x2 = 255, z2 = -20, out = EAST },
	-- The farm's yard, against the enemy's side.
	{ kind = "fence", x1 = 40, z1 = -225, x2 = 160, z2 = -225, out = NORTH },
	-- Fields.
	{ kind = "hedge", x1 = -330, z1 = -175, x2 = -200, z2 = -175, out = NORTH },
	{ kind = "hedge", x1 = -150, z1 = -245, x2 = -40, z2 = -245, out = NORTH },
	{ kind = "hedge", x1 = 220, z1 = -195, x2 = 330, z2 = -195, out = NORTH },
	{ kind = "hedge", x1 = 215, z1 = -300, x2 = 215, z2 = -200, out = WEST },
	{ kind = "hedge", x1 = -205, z1 = -290, x2 = -205, z2 = -180, out = EAST },
}

Millfield.LINES = table.freeze(mirrored(SOUTH_LINES, {}, function(l: Line): Line
	return { kind = l.kind, x1 = l.x1, z1 = -l.z1, x2 = l.x2, z2 = -l.z2, out = flipAngle(l.out) }
end))

-- ── Nodes, camps, starts ─────────────────────────────────────────────────────────────────────

-- The flagpole stands at a node's centre. musters: per side, where its regiments come back there.
local function node(id: number, name: string, x: number, z: number, south: Spot, north: Spot, primary: boolean?): any
	return { id = id, name = name, x = x, z = z, primary = primary, musters = { { south }, { north } } }
end
local function both(x: number, z: number): (Spot, Spot)
	local south = { x = x, z = z, facing = NORTH }
	return south, flipSpot(south)
end

local FARM_OWN: Spot = { x = 100, z = -365, facing = NORTH } -- behind its buildings
local FARM_TAKEN: Spot = { x = 100, z = -205, facing = SOUTH } -- outside the yard, for the other side

local squareS, squareN = both(0, -45)
local churchS, churchN = both(-310, -40)
local millS, millN = both(310, -40)

Millfield.NODES = table.freeze({
	node(1, "Town square", 0, 0, squareS, squareN, true),
	node(2, "Church", -310, 0, churchS, churchN),
	node(3, "Windmill", 310, 0, millS, millN),
	node(4, "South farm", 100, -275, FARM_OWN, FARM_TAKEN),
	node(5, "North farm", 100, 275, flipSpot(FARM_TAKEN), flipSpot(FARM_OWN)),
})

local SOUTH_CAMPS: { Spot } = {
	{ x = 0, z = -530, facing = NORTH },
	{ x = -300, z = -520, facing = NORTH },
	{ x = 300, z = -520, facing = NORTH },
}
-- Where a side's regiments stand at the start, the middle first: room for eight 40-man lines.
local SOUTH_STARTS: { Spot } = {}
for _, x in { -60, 60, -180, 180, -300, 300, -420, 420 } do
	table.insert(SOUTH_STARTS, { x = x, z = -500, facing = NORTH })
end

local function sides(south: { Spot }): { { Spot } }
	local north: { Spot } = {}
	for _, s in south do
		table.insert(north, flipSpot(s))
	end
	return { south, north }
end

Millfield.CAMPS = table.freeze(sides(SOUTH_CAMPS))
Millfield.STARTS = table.freeze(sides(SOUTH_STARTS))

-- ── Ground ───────────────────────────────────────────────────────────────────────────────────

local function smooth(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

-- Hills on the southern half (and their mirror): level out to `top` studs from the middle, down to
-- nothing at `foot`. Broad and low: none is steep enough to slow a march (Balance.paths.uphillDeg).
local HILLS = {
	{ x = 365, z = 0, top = 40, foot = 245, h = 20 }, -- the windmill's: the highest ground
	{ x = -385, z = 0, top = 70, foot = 230, h = 14 }, -- the church's
	{ x = -228, z = -298, top = 20, foot = 150, h = 10 }, -- looks down on the farm and the church road
	{ x = 268, z = -315, top = 15, foot = 120, h = 7 }, -- between the farm and the mill
	{ x = -455, z = -330, top = 20, foot = 150, h = 8 },
}

--[[
	Ground height (studs) at (x, z), the same on both halves: light rolling country. Long swells run
	over the whole field and through the village, the windmill and the church look down
	on it from either side, and a low ridge with saddles in it hides each side's camps.
]]
function Millfield.height(x: number, z: number): number
	local sz = -math.abs(z)
	local h = 4.2 * math.sin(x / 130 + 0.6) * math.cos(sz / 115)
		+ 2.8 * math.sin(x / 71 + 2.1) * math.cos(sz / 83)
		+ 1.0 * math.sin(x / 37) * math.cos(sz / 45)
	local ridge, swell = (sz + 432) / 55, (sz + 215) / 32
	h += (8 - 3 * math.cos(x / 95)) * math.exp(-ridge * ridge / 2)
	h += 4 * math.exp(-swell * swell / 2) * (1 - smooth((math.abs(x) - 110) / 80))
	for _, hill in HILLS do
		local d = math.sqrt((x - hill.x) ^ 2 + (sz - hill.z) ^ 2)
		h += hill.h * smooth((hill.foot - d) / (hill.foot - hill.top))
	end
	return h
end
Millfield.Y_MAX = 32 -- the terrain is built up to here (MapService)

-- ── Roads ────────────────────────────────────────────────────────────────────────────────────

type Road = { width: number, points: { { number } } } -- {x, z} points on the southern half
local ROADS: { Road } = {
	{ width = 14, points = { { 0, 0 }, { 0, -190 }, { -14, -320 }, { 0, -430 }, { 0, -600 } } },
	{ width = 14, points = { { -355, 0 }, { 350, 0 } } },
	{ width = 10, points = { { 0, -200 }, { 60, -262 }, { 100, -275 }, { 200, -330 }, { 300, -430 }, { 300, -600 } } },
	{ width = 10, points = { { -310, 0 }, { -345, -100 }, { -350, -260 }, { -300, -420 }, { -300, -600 } } },
	{ width = 10, points = { { 310, 0 }, { 345, -110 }, { 360, -230 }, { 300, -430 } } },
}

-- Distance from (x, z) to the nearest road's edge; under 0 on the road.
local function toRoad(x: number, z: number): number
	local az = -math.abs(z)
	local best = math.huge
	for _, road in ROADS do
		for i = 1, #road.points - 1 do
			local a, b = road.points[i], road.points[i + 1]
			local dx, dz = b[1] - a[1], b[2] - a[2]
			local t = math.clamp(((x - a[1]) * dx + (az - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
			local ex, ez = x - (a[1] + dx * t), az - (a[2] + dz * t)
			best = math.min(best, math.sqrt(ex * ex + ez * ez) - road.width / 2)
		end
	end
	return best
end

-- Bare earth, 0 or 1: the roads, the square, the farmyards and worn patches in the fields.
function Millfield.dirt(x: number, z: number): number
	local az = math.abs(z)
	if toRoad(x, z) < 0 or (math.abs(x) < 48 and az < 48) then
		return 1
	end
	if math.abs(x - 100) < 38 and math.abs(az - 285) < 26 then
		return 1
	end
	local n = math.sin(x / 27) * math.cos(z / 33) + math.sin(x / 39 + 1) * math.cos(z / 21)
	return if n > 1.5 then 1 else 0
end

-- ── Woods, trees and what grows under them ───────────────────────────────────────────────────

-- Woods are ellipses on the southern half (and their mirror); their edges wander in and out.
Millfield.WOODS = table.freeze({
	{ x = -500, z = -230, rx = 65, rz = 85 },
	{ x = 490, z = -220, rx = 60, rz = 80 },
	{ x = -120, z = -350, rx = 48, rz = 34 },
	{ x = 440, z = -100, rx = 34, rz = 30 },
})

-- How deep (x, z) is in a wood: 1 at its middle, 0 at its edge, under 0 outside.
local function woodDepth(x: number, z: number): number
	local az = -math.abs(z)
	local best = -math.huge
	for k, w in Millfield.WOODS do
		local dx, dz = x - w.x, az - w.z
		local wander = 1 + 0.16 * math.sin(math.atan2(dz, dx) * 3 + k * 1.7)
		local ex, ez = dx / (w.rx * wander), dz / (w.rz * wander)
		best = math.max(best, 1 - math.sqrt(ex * ex + ez * ez))
	end
	return best
end

-- Two numbers from 0 to 1 that stay the same for a place.
local function hash(i: number, j: number): (number, number)
	return math.abs(math.sin(i * 12.9898 + j * 78.233) * 43758.5453) % 1,
		math.abs(math.sin(i * 39.346 + j * 11.135) * 24634.6345) % 1
end

export type Tree = { x: number, z: number, s: number, look: number } -- look: which of three kinds
export type Plant = {
	kind: "bush" | "fern" | "grass" | "flowers" | "rock",
	x: number,
	z: number,
	s: number,
	turn: number,
}

local LONE_TREES = {
	{ x = -52, z = -58, s = 0.8 }, -- the square's corners
	{ x = 52, z = -58, s = 0.8 },
	{ x = -432, z = -50, s = 1.1 }, -- the churchyard's
	{ x = -458, z = -22, s = 1.2 },
	{ x = -210, z = -60, s = 1.0 },
	{ x = 215, z = -120, s = 1.1 },
	{ x = 180, z = -250, s = 1.0 },
	{ x = 20, z = -290, s = 1.1 },
	{ x = -260, z = -330, s = 1.2 },
	{ x = -390, z = -390, s = 1.1 },
	{ x = 400, z = -350, s = 1.2 },
	{ x = 90, z = -430, s = 1.0 },
	{ x = -560, z = -80, s = 1.3 },
	{ x = 550, z = -60, s = 1.2 },
	{ x = -120, z = -440, s = 1.0 },
}
-- Small stands of trees out in the fields: x, z, how many.
local COPSES = {
	{ -305, -128, 4 },
	{ 150, -400, 3 },
	{ 525, -385, 5 },
	{ -540, -410, 4 },
	{ 330, -262, 3 },
	{ -60, -215, 3 },
	{ -215, -300, 3 }, -- on the hill over the farm
}
local ORCHARD = { x1 = 232, x2 = 280, z1 = -284, z2 = -236, step = 16 } -- the farm's apple trees

-- Regiments form up on these, so nothing is planted on them.
local function formsUp(x: number, z: number): boolean
	local az = -math.abs(z)
	for _, n in Millfield.NODES :: { any } do
		if (x - n.x) ^ 2 + (z - n.z) ^ 2 < 40 ^ 2 then
			return true
		end
		for _, side in n.musters do
			for _, m in side do
				if math.abs(x - m.x) < 42 and math.abs(z - m.z) < 9 then
					return true
				end
			end
		end
	end
	return az < -470 and az > -545 -- the camps and where a side starts
end

local function built(x: number, z: number, grow: number): boolean
	for _, b in Millfield.BUILDINGS do
		if math.abs(x - b.x) < b.w / 2 + grow and math.abs(z - b.z) < b.d / 2 + grow then
			return true
		end
	end
	return false
end

-- The woods' trees stand on a loose lattice, shifted by a hash of their place, clear of the roads.
local function plant(): { Tree }
	local south: { Tree } = {}
	local function add(x: number, z: number, s: number, look: number?)
		local a = hash(math.round(x), math.round(z))
		table.insert(south, { x = x, z = z, s = s, look = look or 1 + math.floor(a * 2.999) })
	end
	local function free(x: number, z: number): boolean
		return z < -6 and toRoad(x, z) > 6 and not formsUp(x, z) and not built(x, z, 8)
	end
	for _, t in LONE_TREES do
		add(t.x, t.z, t.s)
	end
	local STEP = 21
	for i = -28, 28 do
		for j = -22, -1 do
			local a, b = hash(i, j)
			local x, z = (i + (a - 0.5) * 0.8) * STEP, (j + (b - 0.5) * 0.8) * STEP
			-- (thinner towards the edge)
			if woodDepth(x, z) > 0.04 + 0.25 * b * b and toRoad(x, z) > 6 then
				add(x, z, 0.8 + 0.6 * a)
			end
		end
	end
	for k, c in COPSES do
		for n = 1, c[3] do
			local a, b = hash(k * 7 + n, n * 3 - k)
			local x, z = c[1] + (a - 0.5) * 44, c[2] + (b - 0.5) * 36
			if free(x, z) then
				add(x, z, 0.85 + 0.45 * b)
			end
		end
	end
	-- Hedgerow trees grow in the hedge itself, so they are in nobody's way.
	for k, l in SOUTH_LINES do
		if l.kind == "hedge" then
			local len = math.sqrt((l.x2 - l.x1) ^ 2 + (l.z2 - l.z1) ^ 2)
			for n = 0, math.floor(len / 36) do
				local a, b = hash(k * 5 + n, k - n * 2)
				local at = math.clamp((n * 36 + 8 + a * 16) / len, 0, 1)
				if b > 0.3 then
					add(l.x1 + (l.x2 - l.x1) * at, l.z1 + (l.z2 - l.z1) * at, 0.75 + 0.35 * a)
				end
			end
		end
	end
	for x = ORCHARD.x1, ORCHARD.x2, ORCHARD.step do
		for z = ORCHARD.z1, ORCHARD.z2, ORCHARD.step do
			if toRoad(x, z) > 6 then
				add(x, z, 0.5, 2)
			end
		end
	end
	return mirrored(south, {}, function(t: Tree): Tree
		return { x = t.x, z = -t.z, s = t.s, look = t.look }
	end)
end
Millfield.TREES = table.freeze(plant())

--[[
	Bushes, ferns, long grass, flowers and stones: for the eye only. Nobody bumps into them, they hide
	nobody and the battle never reads them.
]]
local function grow(): { Plant }
	local south: { Plant } = {}
	local function add(kind: any, x: number, z: number, s: number, turn: number)
		if z < -3 and toRoad(x, z) > 3 and not built(x, z, 2) and Millfield.dirt(x, z) == 0 then
			table.insert(south, { kind = kind, x = x, z = z, s = s, turn = turn * math.pi * 2 })
		end
	end
	local STEP = 15
	for i = -39, 39 do
		for j = -39, -1 do
			local a, b = hash(i * 3 + 1, j * 5 - 2)
			local c, d = hash(j - 11, i * 2 + 7)
			local x, z = (i + (a - 0.5) * 0.9) * STEP, (j + (b - 0.5) * 0.9) * STEP
			local depth = woodDepth(x, z)
			local s = 0.75 + 0.6 * c
			if depth > 0.1 then
				if d < 0.3 then
					add("fern", x, z, s, a) -- under the trees
				end
			elseif depth > -0.22 then
				if d < 0.45 then
					add(if c < 0.7 then "bush" else "fern", x, z, s, a) -- a wood's ragged edge
				end
			elseif not formsUp(x, z) then
				-- Meadow: long grass and flowers grow in patches, a stone here and there.
				local patch = math.sin(x / 61 + 1.3) * math.cos(z / 47) + 0.6 * math.sin(x / 23 - z / 31)
				if patch > 0.55 and d < 0.5 then
					add(if c < 0.72 then "grass" else "flowers", x, z, s, a)
				elseif d > 0.985 then
					add("rock", x, z, s, a)
				elseif d < 0.012 then
					add("bush", x, z, s, a)
				end
			end
		end
	end
	-- Bushes at the foot of the hedges and round every tree out in the open.
	for k, l in SOUTH_LINES do
		if l.kind == "hedge" then
			local len = math.sqrt((l.x2 - l.x1) ^ 2 + (l.z2 - l.z1) ^ 2)
			for n = 0, math.floor(len / 22) do
				local a, b = hash(k * 9 + n, n - k * 4)
				local at = math.clamp((n * 22 + a * 14) / len, 0, 1)
				local side = if b < 0.5 then -1 else 1
				local nx, nz = -(l.z2 - l.z1) / len, (l.x2 - l.x1) / len
				add(
					if b > 0.25 and b < 0.75 then "grass" else "bush",
					l.x1 + (l.x2 - l.x1) * at + nx * 4 * side,
					l.z1 + (l.z2 - l.z1) * at + nz * 4 * side,
					0.7 + 0.4 * a,
					b
				)
			end
		end
	end
	for k, c in COPSES do
		for n = 1, 4 do
			local a, b = hash(k * 13 + n, n * 5 + k)
			add(if n < 3 then "bush" else "fern", c[1] + (a - 0.5) * 50, c[2] + (b - 0.5) * 42, 0.8 + 0.4 * a, b)
		end
	end
	-- Cottage gardens, behind the village's houses.
	for _, b in SOUTH_BUILDINGS do
		if b.z > -120 then
			for n = 1, 3 do
				local a, c = hash(b.x + n, b.z - n * 3)
				add(
					if n == 2 then "flowers" else "bush",
					b.x + (a - 0.5) * b.w,
					b.z - b.d / 2 - 6 - c * 8,
					0.7 + 0.3 * a,
					c
				)
			end
		end
	end
	return mirrored(south, {}, function(p: Plant): Plant
		return { kind = p.kind, x = p.x, z = -p.z, s = p.s, turn = -p.turn }
	end)
end
Millfield.FOLIAGE = table.freeze(grow())

-- Round things men walk round (Steer): the trunks, the flagpoles' steps and the well.
Millfield.WELL = table.freeze({ x = -26, z = 0, r = 3.5 })
Millfield.POLE_RADIUS = 2
function Millfield.obstacles(): { { x: number, z: number, r: number } }
	local out = {}
	for _, t in Millfield.TREES do
		table.insert(out, { x = t.x, z = t.z, r = 1.1 * t.s })
	end
	for _, n in Millfield.NODES :: { any } do
		table.insert(out, { x = n.x, z = n.z, r = Millfield.POLE_RADIUS })
	end
	table.insert(out, { x = Millfield.WELL.x, z = Millfield.WELL.z, r = Millfield.WELL.r })
	return out
end

-- Looks only: men walk between them.
local function graves(): { { x: number, z: number } }
	local out = {}
	for _, z in { 40, 48, 56 } do
		for x = -416, -376, 10 do
			table.insert(out, { x = x, z = z })
			table.insert(out, { x = x, z = -z })
		end
	end
	return out
end
Millfield.GRAVES = table.freeze(graves())

-- ── The Sim's grid ───────────────────────────────────────────────────────────────────────────

-- Heights, terrain and cover on 10-stud cells. A new one each call: the battle owns it.
function Millfield.grid(): Grid.Grid
	local n = Millfield.HALF * 2 / CELL
	local grid = Grid.new(n, n, CELL, -Millfield.HALF, -Millfield.HALF)
	Grid.setHeights(grid, Millfield.height)
	for j = 0, n - 1 do
		for i = 0, n - 1 do
			local x, z = Grid.cellCenter(grid, i, j)
			if toRoad(x, z) < 0 then
				Grid.setCell(grid, i, j, "road")
			elseif woodDepth(x, z) > 0 then
				Grid.setCell(grid, i, j, "wood", "woods")
			end
		end
	end
	for _, l in Millfield.LINES :: { Line } do
		local cover: Grid.CoverType = if l.kind == "wall" then "wall" else "hedge"
		local length = math.max(math.abs(l.x2 - l.x1), math.abs(l.z2 - l.z1))
		for k = 0, length / CELL - 1 do
			local t = (k + 0.5) * CELL / length
			local i, j = Grid.cellAt(grid, l.x1 + (l.x2 - l.x1) * t, l.z1 + (l.z2 - l.z1) * t)
			if i and j then
				Grid.setCell(grid, i, j, nil, cover, l.out)
			end
		end
	end
	for _, b in Millfield.BUILDINGS :: { Building } do
		for j = 0, b.d / CELL - 1 do
			for i = 0, b.w / CELL - 1 do
				local ci, cj = Grid.cellAt(grid, b.x - b.w / 2 + (i + 0.5) * CELL, b.z - b.d / 2 + (j + 0.5) * CELL)
				if ci and cj then
					Grid.setCell(grid, ci, cj, "building", "none")
				end
			end
		end
	end
	return grid
end

return Millfield
