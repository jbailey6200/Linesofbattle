--!strict
--[[
	FrozenLake: the fifth Take and Hold map (Jeremy, Dec 24: cavalry's map, in snow). Open country with
	little cover round a frozen lake. A chapel on the island in the ice is the primary node; a hamlet at
	each end of the lake and a manor on each side's own ground the others. The ice is crossed anywhere,
	at a ford's slow pace and in plain sight; horse rides round it.

	Fair by mirror, as Millfield (tests/Maps.spec.luau).
]]

local MapTools = require("./MapTools")

local FrozenLake = {}

FrozenLake.NAME = "FrozenLake"
FrozenLake.HALF = 600
FrozenLake.DEPLOY_LINE = 440
FrozenLake.Y_MAX = 32
FrozenLake.THEME = table.freeze({
	top = "Snow", -- the ground's material where it isn't bare
	snow = { 232, 238, 244 },
	ground = { 150, 140, 128 },
	ice = { 160, 196, 216 },
	clock = 11,
	haze = { density = 0.4, color = { 214, 222, 232 }, haze = 2.6 },
	clouds = 0.85,
})

type Building = MapTools.Building
type Line = MapTools.Line
type Road = MapTools.Road

local NORTH, SOUTH, WEST, EAST = MapTools.NORTH, MapTools.SOUTH, MapTools.WEST, MapTools.EAST
local flipAngle, rect, mirrored = MapTools.flipAngle, MapTools.rect, MapTools.mirrored
local node, both, smooth = MapTools.node, MapTools.both, MapTools.smooth

local SOUTH_BUILDINGS: { Building } = {
	rect("farmhouse", -110, -70, -310, -280, NORTH, 3), -- the manor and its barn
	rect("barn", 80, 100, -310, -270, NORTH, 1),
	rect("cottage", -480, -450, -70, -50, NORTH, 1), -- the hamlets
	rect("house", -500, -480, -30, -10, WEST, 2),
	rect("cottage", 450, 480, -70, -50, NORTH, 3),
	rect("house", 480, 500, -30, -10, EAST, 1),
}
local LINE_BUILDINGS: { Building } = {
	rect("chapel", 60, 90, -10, 10, EAST, 1),
}
FrozenLake.BUILDINGS = table.freeze(mirrored(SOUTH_BUILDINGS, LINE_BUILDINGS, function(b: Building): Building
	return { kind = b.kind, x = b.x, z = -b.z, w = b.w, d = b.d, yaw = flipAngle(b.yaw), look = b.look % 3 + 1 }
end))

local SOUTH_LINES: { Line } = {
	{ kind = "wall", x1 = -470, z1 = -95, x2 = -380, z2 = -95, out = SOUTH },
	{ kind = "wall", x1 = 380, z1 = -95, x2 = 470, z2 = -95, out = SOUTH },
	{ kind = "fence", x1 = -110, z1 = -195, x2 = -30, z2 = -195, out = NORTH },
	{ kind = "fence", x1 = 30, z1 = -195, x2 = 110, z2 = -195, out = NORTH },
	{ kind = "fence", x1 = -330, z1 = -305, x2 = -230, z2 = -305, out = NORTH },
	{ kind = "fence", x1 = 230, z1 = -315, x2 = 330, z2 = -315, out = NORTH },
}
FrozenLake.LINES = table.freeze(mirrored(SOUTH_LINES, {}, function(l: Line): Line
	return { kind = l.kind, x1 = l.x1, z1 = -l.z1, x2 = l.x2, z2 = -l.z2, out = flipAngle(l.out) }
end))

local islandS, islandN = both(0, -25)
local eastS, eastN = both(-400, -45)
local westS, westN = both(400, -45)
local MANOR_OWN: MapTools.Spot = { x = 0, z = -290, facing = NORTH }
local MANOR_TAKEN: MapTools.Spot = { x = 0, z = -215, facing = SOUTH }
FrozenLake.NODES = table.freeze({
	node(1, "Island chapel", 0, 0, islandS, islandN, true),
	node(2, "East hamlet", -400, 0, eastS, eastN),
	node(3, "West hamlet", 400, 0, westS, westN),
	node(4, "South manor", 0, -250, MANOR_OWN, MANOR_TAKEN),
	node(5, "North manor", 0, 250, MapTools.flipSpot(MANOR_TAKEN), MapTools.flipSpot(MANOR_OWN)),
})
FrozenLake.ROW = table.freeze({ 4, 3, 1, 2, 5 })
FrozenLake.ICONS = table.freeze({ "church", "house", "house", "star", "star" })
FrozenLake.CAMPS = table.freeze(MapTools.sides(MapTools.camps()))
FrozenLake.STARTS = table.freeze(MapTools.sides(MapTools.startLines()))

-- ── The lake ─────────────────────────────────────────────────────────────────────────────────

local ICE = 2 -- the ice's height; its shore stands a stud and a half over it
-- Studs from (x, z) out to the shore, under 0 on the lake; and to the island's edge, under 0 on it.
local function toShore(x: number, z: number): number
	local az = math.abs(z)
	local wander = 1 + 0.06 * math.cos(3 * math.atan2(az, x)) + 0.03 * math.cos(5 * math.atan2(az, x))
	return (math.sqrt((x / 250) ^ 2 + (az / 130) ^ 2) / wander - 1) * 130
end
local function toIsland(x: number, z: number): number
	return (math.sqrt((x / 105) ^ 2 + (z / 48) ^ 2) - 1) * 48
end
function FrozenLake.onIce(x: number, z: number): boolean
	return toShore(x, z) < 0 and toIsland(x, z) > 0
end

local HILLS = {
	{ x = -430, z = -270, top = 30, foot = 180, h = 9 }, -- where horse gathers for its charge
	{ x = 430, z = -270, top = 30, foot = 180, h = 9 },
	{ x = 0, z = -300, top = 70, foot = 200, h = 5 },
}
function FrozenLake.height(x: number, z: number): number
	local az = math.abs(z)
	local h = 7
		+ 2 * math.sin(x / 135 + 0.8) * math.cos(az / 115)
		+ 1.1 * math.sin(x / 70) * math.cos(az / 80)
		+ MapTools.hills(HILLS, x, z)
	local shore = toShore(x, z)
	h = 3.5 + (h - 3.5) * smooth((shore - 10) / 90)
	local land = smooth(shore / 14)
	local island = smooth(-toIsland(x, z) / 14)
	return ICE + (h - ICE) * land + 2.4 * island
end

local ROADS: { Road } = {
	{ width = 14, points = { { 0, -600 }, { 0, -230 } } },
	{ width = 12, points = { { 0, -230 }, { -170, -195 }, { -330, -130 }, { -400, -60 }, { -400, 0 } } },
	{ width = 12, points = { { 0, -230 }, { 170, -195 }, { 330, -130 }, { 400, -60 }, { 400, 0 } } },
	{ width = 10, points = { { -600, -260 }, { -330, -130 } } },
	{ width = 10, points = { { 600, -260 }, { 330, -130 } } },
}
function FrozenLake.dirt(x: number, z: number): number
	if MapTools.toRoad(ROADS, x, z) < 0 then
		return 1
	end
	return 0
end
-- The material of the ground's top, where it is another than snow or bare earth (MapService).
function FrozenLake.surface(x: number, z: number): string?
	return if toShore(x, z) < -2 and toIsland(x, z) > 2 then "Ice" else nil
end

FrozenLake.WOODS = table.freeze({
	{ x = -545, z = -130, rx = 32, rz = 46 },
	{ x = 545, z = -130, rx = 32, rz = 46 },
	{ x = -240, z = -400, rx = 46, rz = 24 },
	{ x = 240, z = -400, rx = 46, rz = 24 },
})

MapTools.finish(FrozenLake, {
	buildings = SOUTH_BUILDINGS,
	lines = SOUTH_LINES,
	roads = ROADS,
	woods = FrozenLake.WOODS :: any,
	lone = {
		{ x = -75, z = -16, s = 0.8 }, -- the island's
		{ x = -130, z = -235, s = 1.0 },
		{ x = 125, z = -240, s = 1.0 },
		{ x = -300, z = -160, s = 1.1 },
		{ x = 290, z = -165, s = 1.0 },
		{ x = -390, z = -390, s = 1.0 },
		{ x = 400, z = -385, s = 1.1 },
		{ x = 520, z = -350, s = 1.0 },
		{ x = -530, z = -360, s = 1.0 },
	},
	copses = { { -190, -165, 3 }, { 200, -170, 3 }, { 540, -420, 4 }, { -545, -425, 4 } },
	gardens = function(_: Building): boolean
		return true
	end,
	looks = { 5, 5, 8 },
	plants = { grass = false, flowers = false, fern = "snowbush", bush = "snowbush" },
	wet = function(x: number, z: number): boolean
		return toShore(x, z) < 6 and toIsland(x, z) > -4
	end,
	terrain = function(x: number, z: number): any
		return if FrozenLake.onIce(x, z) then "ford" else nil
	end,
})

return FrozenLake
