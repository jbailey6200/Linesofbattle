--!strict
--[[
	Pinewood: the fourth Take and Hold map (Jeremy, Dec 24: light infantry's map, misty pines). Deep
	woods with wide lanes cut through them, where a line can march and fire, between five clearings: the
	crossroads (primary), a sawmill, a shrine, and a lodge on each side's own ground. Men in the woods go
	at half speed, unseen from far off; footpaths cross them.

	Fair by mirror, as Millfield (tests/Maps.spec.luau).
]]

local MapTools = require("./MapTools")

local Pinewood = {}

Pinewood.NAME = "Pinewood"
Pinewood.HALF = 600
Pinewood.DEPLOY_LINE = 440
Pinewood.Y_MAX = 32
Pinewood.THEME = table.freeze({
	grass = { 78, 98, 58 },
	ground = { 92, 78, 60 },
	clock = 8.2,
	haze = { density = 0.46, color = { 190, 200, 200 }, haze = 3 },
	clouds = 0.9,
})

type Building = MapTools.Building
type Line = MapTools.Line
type Road = MapTools.Road

local NORTH, WEST, EAST = MapTools.NORTH, MapTools.WEST, MapTools.EAST
local flipAngle, rect, mirrored, node, both =
	MapTools.flipAngle, MapTools.rect, MapTools.mirrored, MapTools.node, MapTools.both

local SOUTH_BUILDINGS: { Building } = {
	rect("cottage", -90, -60, -360, -340, NORTH, 3), -- the lodge
	rect("barn", 70, 90, -350, -320, NORTH, 1),
	rect("logs", -400, -380, -50, -40, NORTH, 1), -- the sawmill's
	rect("logs", -400, -380, -70, -60, NORTH, 1),
}
local LINE_BUILDINGS: { Building } = {
	rect("barn", -410, -390, -20, 20, WEST, 1), -- the sawmill
	rect("shrine", 390, 400, -10, 10, EAST, 1),
	rect("shrine", 60, 70, -10, 10, EAST, 1),
}
Pinewood.BUILDINGS = table.freeze(mirrored(SOUTH_BUILDINGS, LINE_BUILDINGS, function(b: Building): Building
	return { kind = b.kind, x = b.x, z = -b.z, w = b.w, d = b.d, yaw = flipAngle(b.yaw), look = b.look % 3 + 1 }
end))

local SOUTH_LINES: { Line } = {
	{ kind = "fence", x1 = -110, z1 = -225, x2 = -50, z2 = -225, out = NORTH }, -- the lodge's clearing
	{ kind = "fence", x1 = 50, z1 = -225, x2 = 110, z2 = -225, out = NORTH },
	{ kind = "wall", x1 = -80, z1 = -75, x2 = -40, z2 = -75, out = MapTools.SOUTH }, -- the crossroads'
	{ kind = "wall", x1 = 40, z1 = -75, x2 = 80, z2 = -75, out = MapTools.SOUTH },
}
Pinewood.LINES = table.freeze(mirrored(SOUTH_LINES, {}, function(l: Line): Line
	return { kind = l.kind, x1 = l.x1, z1 = -l.z1, x2 = l.x2, z2 = -l.z2, out = flipAngle(l.out) }
end))

local crossS, crossN = both(0, -45)
local sawS, sawN = both(-330, -40)
local shrineS, shrineN = both(330, -40)
local LODGE_OWN: MapTools.Spot = { x = 0, z = -320, facing = NORTH }
local LODGE_TAKEN: MapTools.Spot = { x = 0, z = -250, facing = MapTools.SOUTH }
Pinewood.NODES = table.freeze({
	node(1, "Crossroads", 0, 0, crossS, crossN, true),
	node(2, "Sawmill", -330, 0, sawS, sawN),
	node(3, "Old shrine", 330, 0, shrineS, shrineN),
	node(4, "South lodge", 0, -285, LODGE_OWN, LODGE_TAKEN),
	node(5, "North lodge", 0, 285, MapTools.flipSpot(LODGE_TAKEN), MapTools.flipSpot(LODGE_OWN)),
})
Pinewood.ROW = table.freeze({ 4, 3, 1, 2, 5 })
Pinewood.ICONS = table.freeze({ "star", "mill", "church", "house", "house" })
Pinewood.CAMPS = table.freeze(MapTools.sides(MapTools.camps()))
Pinewood.STARTS = table.freeze(MapTools.sides(MapTools.startLines()))

local HILLS = {
	{ x = -160, z = -150, top = 15, foot = 120, h = 7 }, -- wooded knolls over the lanes
	{ x = 170, z = -140, top = 15, foot = 120, h = 6 },
	{ x = -480, z = -220, top = 20, foot = 150, h = 8 },
	{ x = 470, z = -200, top = 20, foot = 150, h = 8 },
}
function Pinewood.height(x: number, z: number): number
	local az = math.abs(z)
	return 5
		+ 2.6 * math.sin(x / 125 + 0.3) * math.cos(az / 110)
		+ 1.8 * math.sin(x / 66 + 1.4) * math.cos(az / 72)
		+ 0.7 * math.sin(x / 34) * math.cos(az / 44)
		+ MapTools.hills(HILLS, x, z)
end

local ROADS: { Road } = {
	{ width = 14, points = { { 0, -600 }, { 0, 0 } } },
	{ width = 14, points = { { -330, 0 }, { 330, 0 } } },
	{ width = 12, points = { { 0, -285 }, { -300, -295 }, { -330, -240 }, { -330, 0 } } },
	{ width = 12, points = { { 0, -285 }, { 300, -295 }, { 330, -240 }, { 330, 0 } } },
}
-- Narrow ways through the woods: a cell or two of open ground, quick for men in loose order.
local PATHS: { Road } = {
	{ width = 14, points = { { -70, -240 }, { -165, -150 }, { -290, -45 } } },
	{ width = 14, points = { { 70, -240 }, { 165, -150 }, { 290, -45 } } },
	{ width = 14, points = { { -330, -200 }, { -470, -150 }, { -480, -20 }, { -380, 0 } } },
	{ width = 14, points = { { 330, -200 }, { 470, -150 }, { 480, -20 }, { 380, 0 } } },
}
local CLEARINGS =
	{ { x = 0, z = 0, r = 112 }, { x = -330, z = 0, r = 92 }, { x = 330, z = 0, r = 92 }, { x = 0, z = -285, r = 100 } }
local LANE = 58 -- half a lane's width: a 40-man line and a little over
local WOOD_TOP = -425 -- the woods' edge toward each side's camp

-- How deep in the woods (x, z) is, in studs from their edge; under 0 outside.
local function depth(x: number, z: number): number
	local az = -math.abs(z)
	local d = az - WOOD_TOP
	for _, c in CLEARINGS do
		d = math.min(d, math.sqrt((x - c.x) ^ 2 + (az - c.z) ^ 2) - c.r)
	end
	for _, r in ROADS do
		d = math.min(d, MapTools.toRoad({ r }, x, z) + r.width / 2 - LANE)
	end
	return math.min(d, MapTools.toRoad(PATHS, x, z))
end
Pinewood.depth = depth

function Pinewood.dirt(x: number, z: number): number
	local az = math.abs(z)
	if MapTools.toRoad(ROADS, x, z) < 0 or MapTools.toRoad(PATHS, x, z) < -4 then
		return 1
	end
	local n = math.sin(x / 27) * math.cos(az / 33) + math.sin(x / 39 + 1) * math.cos(az / 21)
	return if n > (if depth(x, z) > 0 then 0.9 else 1.5) then 1 else 0
end

MapTools.finish(Pinewood, {
	buildings = SOUTH_BUILDINGS,
	lines = SOUTH_LINES,
	roads = ROADS,
	woods = {},
	-- Thick along the edges, where they are seen, and thinner inside.
	wooded = function(x: number, z: number): number
		local d = depth(x, z)
		if d <= 0 then
			return -1
		end
		return if d < 55 then 1 else 0.38
	end,
	woodStep = 26,
	lone = {
		{ x = -75, z = -300, s = 0.9 },
		{ x = 85, z = -262, s = 1.0 },
		{ x = -270, z = -62, s = 0.9 },
		{ x = 272, z = -64, s = 1.0 },
		{ x = 200, z = -470, s = 1.0 },
		{ x = -230, z = -455, s = 1.1 },
	},
	copses = {},
	gardens = function(b: Building): boolean
		return b.kind == "cottage"
	end,
	looks = { 4, 4, 4 },
	plants = { flowers = "fern" },
})

return Pinewood
