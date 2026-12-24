--!strict
--[[
	Ridge: the third Take and Hold map (Jeremy, Dec 24: line infantry's map, at harvest time). One long
	hill across the middle hides each side from the other. Its three nodes all stand on the crest: a
	redoubt in the middle (primary), an old tower and a beacon at its ends; the two ends together are
	worth the middle. Wheat fields and farms lie below.

	Fair by mirror, as Millfield (tests/Maps.spec.luau).
]]

local MapTools = require("./MapTools")

local Ridge = {}

Ridge.NAME = "Ridge"
Ridge.HALF = 600
Ridge.DEPLOY_LINE = 440
Ridge.Y_MAX = 44
-- The ground's and the sky's looks (MapService).
Ridge.THEME = table.freeze({
	grass = { 142, 138, 66 },
	ground = { 128, 98, 64 },
	clock = 16.6,
	haze = { density = 0.3, color = { 224, 208, 178 }, haze = 1.6 },
	clouds = 0.45,
})

type Building = MapTools.Building
type Line = MapTools.Line
type Road = MapTools.Road

local NORTH, SOUTH, WEST, EAST = MapTools.NORTH, MapTools.SOUTH, MapTools.WEST, MapTools.EAST
local flipAngle, rect, mirrored = MapTools.flipAngle, MapTools.rect, MapTools.mirrored
local node, both, smooth = MapTools.node, MapTools.both, MapTools.smooth

local SOUTH_BUILDINGS: { Building } = {
	rect("farmhouse", -160, -120, -350, -320, NORTH, 1),
	rect("barn", 120, 140, -360, -330, NORTH, 1),
	rect("cottage", 150, 180, -350, -330, NORTH, 2),
}
local LINE_BUILDINGS: { Building } = {
	rect("tower", 360, 380, -10, 10, EAST, 1),
	rect("beacon", -380, -360, -10, 10, WEST, 1),
}
Ridge.BUILDINGS = table.freeze(mirrored(SOUTH_BUILDINGS, LINE_BUILDINGS, function(b: Building): Building
	return { kind = b.kind, x = b.x, z = -b.z, w = b.w, d = b.d, yaw = flipAngle(b.yaw), look = b.look % 3 + 1 }
end))

local SOUTH_LINES: { Line } = {
	-- The redoubt: a bank on each side, open at its middle for the road.
	{ kind = "earthwork", x1 = -80, z1 = -55, x2 = -20, z2 = -55, out = SOUTH },
	{ kind = "earthwork", x1 = 20, z1 = -55, x2 = 80, z2 = -55, out = SOUTH },
	{ kind = "wall", x1 = 250, z1 = -55, x2 = 350, z2 = -55, out = SOUTH },
	{ kind = "wall", x1 = -350, z1 = -55, x2 = -250, z2 = -55, out = SOUTH },
	-- Half way up, where an attack gathers itself.
	{ kind = "hedge", x1 = -300, z1 = -195, x2 = -210, z2 = -195, out = NORTH },
	{ kind = "hedge", x1 = -160, z1 = -195, x2 = -110, z2 = -195, out = NORTH },
	{ kind = "hedge", x1 = 110, z1 = -205, x2 = 150, z2 = -205, out = NORTH },
	{ kind = "hedge", x1 = 210, z1 = -205, x2 = 300, z2 = -205, out = NORTH },
	{ kind = "fence", x1 = -520, z1 = -175, x2 = -380, z2 = -175, out = NORTH },
	{ kind = "fence", x1 = 380, z1 = -185, x2 = 520, z2 = -185, out = NORTH },
}
Ridge.LINES = table.freeze(mirrored(SOUTH_LINES, {}, function(l: Line): Line
	return { kind = l.kind, x1 = l.x1, z1 = -l.z1, x2 = l.x2, z2 = -l.z2, out = flipAngle(l.out) }
end))

local redoubtS, redoubtN = both(0, -35)
local beaconS, beaconN = both(-300, -35)
local towerS, towerN = both(300, -35)
Ridge.NODES = table.freeze({
	node(1, "Redoubt", 0, 0, redoubtS, redoubtN, true),
	node(2, "Beacon", -300, 0, beaconS, beaconN),
	node(3, "Old tower", 300, 0, towerS, towerN),
})
Ridge.ROW = table.freeze({ 3, 1, 2 })
Ridge.ICONS = table.freeze({ "star", "mill", "church" })
Ridge.CAMPS = table.freeze(MapTools.sides(MapTools.camps()))
Ridge.STARTS = table.freeze(MapTools.sides(MapTools.startLines()))

local HILLS = {
	{ x = 0, z = 0, top = 55, foot = 190, h = 4 }, -- the redoubt's
	{ x = -300, z = 0, top = 50, foot = 140, h = 3 },
	{ x = 300, z = 0, top = 50, foot = 140, h = 3 },
	{ x = -190, z = -400, top = 20, foot = 130, h = 5 },
	{ x = 430, z = -380, top = 20, foot = 150, h = 6 },
}
-- The long hill: level along its crest for men to stand in line, down to the fields over 150 studs, and
-- sinking toward the map's edges, where a way round it is longer but easier.
function Ridge.height(x: number, z: number): number
	local az = math.abs(z)
	local h = 5
		+ 2.4 * math.sin(x / 118 + 1) * math.cos(az / 105)
		+ 1.5 * math.sin(x / 61) * math.cos(az / 75)
		+ 0.6 * math.sin(x / 33) * math.cos(az / 41)
	local crest = smooth((200 - az) / 170)
	local ends = 0.35 + 0.65 * smooth((560 - math.abs(x)) / 170)
	return h + 19 * crest * ends + MapTools.hills(HILLS, x, z)
end

local ROADS: { Road } = {
	{ width = 14, points = { { 0, -600 }, { 0, 0 } } },
	{ width = 10, points = { { 0, -330 }, { 160, -230 }, { 215, -160 }, { 300, -80 }, { 300, 0 } } },
	{ width = 10, points = { { 0, -330 }, { -160, -230 }, { -215, -160 }, { -300, -80 }, { -300, 0 } } },
	{ width = 10, points = { { -600, -300 }, { -330, -330 }, { 0, -330 }, { 330, -320 }, { 600, -300 } } },
	{ width = 8, points = { { -300, 0 }, { 300, 0 } } },
}
local CROPS = {
	{ x1 = -320, x2 = -200, z1 = -300, z2 = -225 },
	{ x1 = 190, x2 = 310, z1 = -305, z2 = -230 },
	{ x1 = -510, x2 = -390, z1 = -280, z2 = -205 },
	{ x1 = 390, x2 = 510, z1 = -290, z2 = -215 },
}
Ridge.CROPS = CROPS

function Ridge.dirt(x: number, z: number): number
	if
		MapTools.toRoad(ROADS, x, z) < 0
		or (math.abs(x) < 70 and math.abs(z) < 52)
		or MapTools.inFields(CROPS, x, z)
	then
		return 1
	end
	local n = math.sin(x / 27) * math.cos(math.abs(z) / 33) + math.sin(x / 39 + 1) * math.cos(math.abs(z) / 21)
	return if n > 1.5 then 1 else 0
end

Ridge.WOODS = table.freeze({
	{ x = -540, z = -90, rx = 34, rz = 50 },
	{ x = 545, z = -95, rx = 34, rz = 50 },
	{ x = -60, z = -410, rx = 40, rz = 24 },
	{ x = 230, z = -400, rx = 44, rz = 26 },
	{ x = -400, z = -400, rx = 44, rz = 30 },
})

MapTools.finish(Ridge, {
	buildings = SOUTH_BUILDINGS,
	lines = SOUTH_LINES,
	roads = ROADS,
	woods = Ridge.WOODS :: any,
	lone = {
		{ x = -120, z = -95, s = 1.1 },
		{ x = 130, z = -100, s = 1.0 },
		{ x = -410, z = -60, s = 1.2 },
		{ x = 420, z = -65, s = 1.2 },
		{ x = 60, z = -260, s = 1.1 },
		{ x = -80, z = -270, s = 1.0 },
		{ x = -190, z = -365, s = 1.1 },
		{ x = 205, z = -350, s = 1.0 },
		{ x = 470, z = -140, s = 1.0 },
		{ x = -460, z = -130, s = 1.1 },
	},
	copses = { { -345, -140, 3 }, { 345, -150, 3 }, { 530, -400, 4 }, { -540, -390, 4 } },
	gardens = function(b: Building): boolean
		return b.kind ~= "barn"
	end,
	looks = { 6, 7, 1 },
	crops = CROPS,
})

return Ridge
