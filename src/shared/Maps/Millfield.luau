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

local MapTools = require("./MapTools")

local Millfield = {}

Millfield.NAME = "Millfield"
Millfield.HALF = 600 -- the ground covers ±HALF studs on x and z
Millfield.DEPLOY_LINE = 440 -- before the battle a side stays this far from the middle, behind its ridge

type Building = MapTools.Building
type Line = MapTools.Line
type Spot = MapTools.Spot
type Road = MapTools.Road

local NORTH, SOUTH, WEST, EAST = MapTools.NORTH, MapTools.SOUTH, MapTools.WEST, MapTools.EAST
local flipAngle, flipSpot, rect, mirrored = MapTools.flipAngle, MapTools.flipSpot, MapTools.rect, MapTools.mirrored
local node, both, sides, smooth = MapTools.node, MapTools.both, MapTools.sides, MapTools.smooth

-- ── Buildings ────────────────────────────────────────────────────────────────────────────────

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

-- The HUD's badges from left to right (the farm of the south, the mill, the square, the church, the
-- farm of the north), and each node's sign, by its id (UI/HoldModel).
Millfield.ROW = table.freeze({ 4, 3, 1, 2, 5 })
Millfield.ICONS = table.freeze({ "star", "church", "mill", "house", "house" })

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

Millfield.CAMPS = table.freeze(sides(SOUTH_CAMPS))
Millfield.STARTS = table.freeze(sides(SOUTH_STARTS))

-- ── Ground ───────────────────────────────────────────────────────────────────────────────────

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

local ROADS: { Road } = {
	{ width = 14, points = { { 0, 0 }, { 0, -190 }, { -14, -320 }, { 0, -430 }, { 0, -600 } } },
	{ width = 14, points = { { -355, 0 }, { 350, 0 } } },
	{ width = 10, points = { { 0, -200 }, { 60, -262 }, { 100, -275 }, { 200, -330 }, { 300, -430 }, { 300, -600 } } },
	{ width = 10, points = { { -310, 0 }, { -345, -100 }, { -350, -260 }, { -300, -420 }, { -300, -600 } } },
	{ width = 10, points = { { 310, 0 }, { 345, -110 }, { 360, -230 }, { 300, -430 } } },
}

-- Bare earth, 0 or 1: the roads, the square, the farmyards and worn patches in the fields.
function Millfield.dirt(x: number, z: number): number
	local az = math.abs(z)
	if MapTools.toRoad(ROADS, x, z) < 0 or (math.abs(x) < 48 and az < 48) then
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

Millfield.WELL = table.freeze({ x = -26, z = 0, r = 3.5 })

MapTools.finish(Millfield, {
	buildings = SOUTH_BUILDINGS,
	lines = SOUTH_LINES,
	roads = ROADS,
	woods = Millfield.WOODS :: any,
	lone = LONE_TREES,
	copses = COPSES,
	orchard = ORCHARD,
	gardens = function(b: Building): boolean
		return b.z > -120 -- the village's houses, not the farms'
	end,
})

return Millfield
