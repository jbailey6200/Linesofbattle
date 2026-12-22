--!strict
--[[
	Millfield: the first Take and Hold map. A village round an open square in the middle, a church to
	the east (-x), a windmill on its knoll to the west, and a farm on each side's own ground. Side 1 comes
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
	rect("house", -170, -140, -90, -70, NORTH, 2),
	rect("house", 150, 180, -90, -70, NORTH, 3),
	rect("cottage", -110, -90, -150, -130, EAST, 2),
	rect("cottage", 80, 100, -150, -130, WEST, 1),
	-- The farm.
	rect("farmhouse", 130, 160, -330, -310, NORTH, 1),
	rect("barn", 40, 60, -340, -310, NORTH, 1),
}
local LINE_BUILDINGS: { Building } = {
	rect("church", -430, -360, -10, 10, WEST, 1), -- its tower end faces the village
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

local function bump(x: number, z: number, cx: number, cz: number, radius: number): number
	local dx, dz = x - cx, z - cz
	return math.exp(-(dx * dx + dz * dz) / (2 * radius * radius))
end

--[[
	Ground height (studs) at (x, z), the same on both halves: a low roll, a ridge in front of each
	side's camps that hides them, the mill's knoll, a rise under the church, level ground in the
	village and the farms.
]]
function Millfield.height(x: number, z: number): number
	local az = math.abs(z)
	local ridge = (az - 430) / 50
	local h = 1.8 * math.sin(x / 90 + 0.6) * math.cos(z / 75) + 1.1 * math.sin(x / 41) * math.cos(z / 58)
	local level = math.max(bump(x, z, 0, 0, 130), bump(x, az, 100, 300, 60))
	h *= 1 - math.min(level * 1.4, 1)
	return h + 7 * math.exp(-ridge * ridge / 2) + 9 * bump(x, z, 370, 0, 75) + 3 * bump(x, z, -390, 0, 70)
end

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

-- ── Woods and trees ──────────────────────────────────────────────────────────────────────────

-- Woods are ellipses on the southern half (and their mirror).
Millfield.WOODS = table.freeze({
	{ x = -500, z = -230, rx = 65, rz = 85 },
	{ x = 490, z = -220, rx = 60, rz = 80 },
	{ x = -120, z = -350, rx = 48, rz = 34 },
	{ x = 440, z = -100, rx = 34, rz = 30 },
})

local function inWood(x: number, z: number, grow: number): boolean
	local az = -math.abs(z)
	for _, w in Millfield.WOODS do
		local dx, dz = (x - w.x) / (w.rx + grow), (az - w.z) / (w.rz + grow)
		if dx * dx + dz * dz <= 1 then
			return true
		end
	end
	return false
end

local LONE_TREES = {
	{ x = -52, z = -58, s = 0.8 }, -- the square's corners
	{ x = 52, z = -58, s = 0.8 },
	{ x = -400, z = -45, s = 1.1 }, -- the churchyard's
	{ x = -440, z = -30, s = 1.2 },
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

-- The woods' trees stand on a loose lattice, shifted by a hash of their place, clear of the roads.
local function plant(): { { x: number, z: number, s: number } }
	local south: { { x: number, z: number, s: number } } = {}
	for _, t in LONE_TREES do
		table.insert(south, t)
	end
	local STEP = 22
	for i = -26, 26 do
		for j = -20, -1 do
			local a = math.abs(math.sin(i * 12.9898 + j * 78.233) * 43758.5453) % 1
			local b = math.abs(math.sin(i * 39.346 + j * 11.135) * 24634.6345) % 1
			local x, z = (i + (a - 0.5) * 0.7) * STEP, (j + (b - 0.5) * 0.7) * STEP
			if inWood(x, z, -4) and toRoad(x, z) > 6 then
				table.insert(south, { x = x, z = z, s = 0.85 + 0.5 * a })
			end
		end
	end
	return mirrored(south, {}, function(t: any): any
		return { x = t.x, z = -t.z, s = t.s }
	end)
end
Millfield.TREES = table.freeze(plant())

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
	for _, z in { 24, 36, 48 } do
		for x = -424, -376, 12 do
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
			elseif inWood(x, z, 0) then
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
