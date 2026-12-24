--!strict
--[[
	Rivercross: the second Take and Hold map (Jeremy, Dec 24: "4 river crossings ... Two large
	crossings and two small with the large ones and a small point on either side being the control
	points"). A river runs across the middle from the east edge (-x) to the west (+x), too deep to
	wade but at its crossings:
	- large, both primary nodes: a stone bridge (quick, but a regiment crosses it in column) and a
	  broad ford (a whole line passes, at the ford's slow pace);
	- small, no node: a plank bridge beyond the broad ford and a narrow ford beyond the stone bridge.
	A hamlet on each bank, between the large crossings and behind them, is that side's secondary node.

	Fair by mirror, as Millfield (tests/Rivercross.spec.luau). The river's edges lie on whole tens, so
	the grid's cells, the drawn water and the barriers agree.
]]

local MapTools = require("./MapTools")

local Rivercross = {}

Rivercross.NAME = "Rivercross"
Rivercross.HALF = 600 -- the ground covers ±HALF studs on x and z
Rivercross.DEPLOY_LINE = 440 -- before the battle a side stays this far from the middle, behind its ridge
Rivercross.Y_MAX = 32 -- the terrain is built up to here (MapService)
Rivercross.WATER = 0.6 -- the water's surface

type Building = MapTools.Building
type Line = MapTools.Line
type Spot = MapTools.Spot
type Road = MapTools.Road

local NORTH, SOUTH, WEST, EAST = MapTools.NORTH, MapTools.SOUTH, MapTools.WEST, MapTools.EAST
local flipAngle, flipSpot, rect, mirrored = MapTools.flipAngle, MapTools.flipSpot, MapTools.rect, MapTools.mirrored
local node, both, smooth = MapTools.node, MapTools.both, MapTools.smooth

-- ── The river ────────────────────────────────────────────────────────────────────────────────

local BANK = 3 -- the ground's height along the river
local BED = -7 -- the river's bottom
local FORD_BED = -0.6 -- a ford's: a little over a stud of water
local DECK = 4.2 -- a bridge's roadway

export type Crossing = { kind: "stone" | "plank" | "ford", x1: number, x2: number }
Rivercross.CROSSINGS = table.freeze({
	{ kind = "stone", x1 = -210, x2 = -170 },
	{ kind = "ford", x1 = 130, x2 = 250 },
	{ kind = "ford", x1 = -450, x2 = -430 },
	{ kind = "plank", x1 = 430, x2 = 450 },
} :: { Crossing })
Rivercross.DECK = DECK
Rivercross.BED = BED

-- Half the river's width at x: it narrows at its crossings.
local function halfWidth(x: number): number
	for _, c in Rivercross.CROSSINGS do
		if x > c.x1 - 40 and x < c.x2 + 40 then
			return 20
		end
	end
	return 30
end
Rivercross.halfWidth = halfWidth

local function crossingAt(x: number): Crossing?
	for _, c in Rivercross.CROSSINGS do
		if x >= c.x1 and x <= c.x2 then
			return c
		end
	end
	return nil
end

-- Studs from (x, z) out to the river's edge, 0 or less in it: halfWidth with its corners
-- rounded off.
local function toWater(x: number, z: number): number
	local near = math.huge
	for _, c in Rivercross.CROSSINGS do
		near = math.min(near, math.max(c.x1 - x, x - c.x2, 0))
	end
	return math.abs(z) - 20 - 10 * smooth((near - 15) / 45)
end

-- Where the water is laid (MapService); the banks stand out of it.
function Rivercross.inRiver(x: number, z: number): boolean
	return toWater(x, z) < 8
end

local function inFord(x: number, slack: number): number
	local best = 0
	for _, c in Rivercross.CROSSINGS do
		if c.kind == "ford" then
			local out = math.max(c.x1 - x, x - c.x2, 0)
			best = math.max(best, 1 - smooth(out / slack))
		end
	end
	return best
end

-- ── Buildings ────────────────────────────────────────────────────────────────────────────────

local SOUTH_BUILDINGS: { Building } = {
	-- The hamlet, round its green.
	rect("cottage", -90, -70, -260, -230, EAST, 1),
	rect("house", 70, 100, -260, -240, WEST, 2),
	rect("cottage", -60, -30, -330, -310, NORTH, 2),
	rect("barn", 40, 60, -340, -310, NORTH, 1),
	-- The toll house by the stone bridge, and the ferryman's by the plank bridge.
	rect("house", -290, -250, -80, -60, NORTH, 3),
	rect("cottage", 480, 500, -80, -60, NORTH, 3),
}
Rivercross.BUILDINGS = table.freeze(mirrored(SOUTH_BUILDINGS, {}, function(b: Building): Building
	return { kind = b.kind, x = b.x, z = -b.z, w = b.w, d = b.d, yaw = flipAngle(b.yaw), look = b.look % 3 + 1 }
end))

-- ── Hedges, walls and fences ─────────────────────────────────────────────────────────────────

local SOUTH_LINES: { Line } = {
	-- The bank beside the stone bridge: whoever holds it fires on the far end from behind the wall.
	{ kind = "wall", x1 = -160, z1 = -45, x2 = -90, z2 = -45, out = NORTH },
	-- The broad ford is open; hedges stand back from it on both hands.
	{ kind = "hedge", x1 = 30, z1 = -85, x2 = 110, z2 = -85, out = NORTH },
	{ kind = "hedge", x1 = 280, z1 = -85, x2 = 360, z2 = -85, out = NORTH },
	-- The hamlet's front, with the road through it.
	{ kind = "wall", x1 = -110, z1 = -185, x2 = -30, z2 = -185, out = NORTH },
	{ kind = "wall", x1 = 30, z1 = -185, x2 = 110, z2 = -185, out = NORTH },
	-- Fields.
	{ kind = "hedge", x1 = -330, z1 = -215, x2 = -210, z2 = -215, out = NORTH },
	{ kind = "hedge", x1 = 210, z1 = -225, x2 = 330, z2 = -225, out = NORTH },
	{ kind = "hedge", x1 = -165, z1 = -330, x2 = -165, z2 = -240, out = EAST },
	{ kind = "hedge", x1 = 165, z1 = -330, x2 = 165, z2 = -240, out = WEST },
	{ kind = "fence", x1 = -420, z1 = -145, x2 = -340, z2 = -145, out = NORTH },
	{ kind = "fence", x1 = 370, z1 = -165, x2 = 450, z2 = -165, out = NORTH },
}
Rivercross.LINES = table.freeze(mirrored(SOUTH_LINES, {}, function(l: Line): Line
	return { kind = l.kind, x1 = l.x1, z1 = -l.z1, x2 = l.x2, z2 = -l.z2, out = flipAngle(l.out) }
end))

-- ── Nodes, camps, starts ─────────────────────────────────────────────────────────────────────

local HAMLET_OWN: Spot = { x = 0, z = -285, facing = NORTH }
local HAMLET_TAKEN: Spot = { x = 0, z = -205, facing = SOUTH } -- for the other side

local bridgeS, bridgeN = both(-190, -95)
local fordS, fordN = both(190, -60)

Rivercross.NODES = table.freeze({
	node(1, "Stone bridge", -190, 0, bridgeS, bridgeN, true),
	node(2, "Broad ford", 190, 0, fordS, fordN, true),
	node(3, "South hamlet", 0, -245, HAMLET_OWN, HAMLET_TAKEN),
	node(4, "North hamlet", 0, 245, flipSpot(HAMLET_TAKEN), flipSpot(HAMLET_OWN)),
})
-- The HUD's badges from left to right, and each node's sign, by its id (UI/HoldModel).
Rivercross.ROW = table.freeze({ 3, 1, 2, 4 })
Rivercross.ICONS = table.freeze({ "star", "star", "house", "house" })

Rivercross.CAMPS = table.freeze(MapTools.sides({
	{ x = 0, z = -530, facing = NORTH },
	{ x = -300, z = -520, facing = NORTH },
	{ x = 300, z = -520, facing = NORTH },
}))
-- Where a side's regiments stand at the start, the middle first: room for eight 40-man lines.
local SOUTH_STARTS: { Spot } = {}
for _, x in { -60, 60, -180, 180, -300, 300, -420, 420 } do
	table.insert(SOUTH_STARTS, { x = x, z = -500, facing = NORTH })
end
Rivercross.STARTS = table.freeze(MapTools.sides(SOUTH_STARTS))

-- ── Ground ───────────────────────────────────────────────────────────────────────────────────

-- Hills on the southern half (and their mirror): level out to `top` studs, down to nothing at `foot`.
local HILLS = {
	{ x = -340, z = -120, top = 20, foot = 130, h = 9 }, -- looks down on the stone bridge and the narrow ford
	{ x = 345, z = -150, top = 20, foot = 140, h = 10 }, -- ... on the broad ford and the plank bridge
	{ x = 0, z = -250, top = 60, foot = 170, h = 8 }, -- the hamlet's
	{ x = -470, z = -320, top = 20, foot = 150, h = 8 },
	{ x = 480, z = -350, top = 20, foot = 140, h = 7 },
}

-- The dry land's height: rolling, and level along the river.
local function land(x: number, z: number): number
	local sz = -math.abs(z)
	local h = 7
		+ 3.6 * math.sin(x / 120 + 1.1) * math.cos(sz / 105)
		+ 2.4 * math.sin(x / 67 + 0.4) * math.cos(sz / 77)
		+ 0.9 * math.sin(x / 35) * math.cos(sz / 43)
	local ridge = (sz + 432) / 55
	h += (8 - 3 * math.cos(x / 90)) * math.exp(-ridge * ridge / 2)
	for _, hill in HILLS do
		local d = math.sqrt((x - hill.x) ^ 2 + (sz - hill.z) ^ 2)
		h += hill.h * smooth((hill.foot - d) / (hill.foot - hill.top))
	end
	return BANK + (h - BANK) * smooth((toWater(x, z) - 14) / 90)
end

-- The way up to a bridge: its roadway's height to 6 studs from the water, the ground's from 30.
local function ramp(h: number, out: number): number
	return h + (DECK - h) * (1 - smooth((out - 6) / 24))
end

-- The ground without the bridges, as the terrain is made: the river's bed runs under them.
function Rivercross.ground(x: number, z: number): number
	local out = toWater(x, z)
	local h = land(x, z)
	local ford = inFord(x, 10)
	-- A ford's banks go down gently, over 26 studs; elsewhere the bank is steep.
	local slope = 8 + 18 * ford
	local bed = BED + (FORD_BED - BED) * ford
	h = bed + (h - bed) * smooth((out + 4) / slope)
	local c = crossingAt(x)
	if c and c.kind ~= "ford" and out > 4 then
		h = math.max(h, ramp(h, out)) -- the banked up earth at its ends
	end
	return h
end

-- Ground height (studs) men stand on at (x, z), the same on both halves: Rivercross.ground, and a bridge's
-- roadway with its ramps.
function Rivercross.height(x: number, z: number): number
	local h = Rivercross.ground(x, z)
	local c = crossingAt(x)
	if c and c.kind ~= "ford" then
		local out = toWater(x, z)
		if out <= 4 then
			return DECK
		end
	end
	return h
end

-- ── Roads ────────────────────────────────────────────────────────────────────────────────────

local ROADS: { Road } = {
	{ width = 14, points = { { 0, -600 }, { 0, -430 }, { 0, -190 }, { -60, -140 }, { -190, -80 }, { -190, 0 } } },
	{ width = 14, points = { { 0, -190 }, { 60, -140 }, { 190, -70 }, { 190, 0 } } },
	{ width = 10, points = { { -300, -600 }, { -300, -430 }, { -390, -250 }, { -440, -110 }, { -440, 0 } } },
	{ width = 10, points = { { 300, -600 }, { 300, -430 }, { 400, -260 }, { 440, -110 }, { 440, 0 } } },
	{ width = 10, points = { { -390, -250 }, { -200, -270 }, { 0, -245 }, { 200, -275 }, { 400, -260 } } },
}

-- Bare earth, 0 or 1: the roads, the green, the shingle at the fords and worn patches in the fields.
function Rivercross.dirt(x: number, z: number): number
	local az = math.abs(z)
	if MapTools.toRoad(ROADS, x, z) < 0 or (math.abs(x) < 34 and math.abs(az - 245) < 30) then
		return 1
	end
	if toWater(x, z) < 6 then
		return 1 -- the bed and the banks' lip
	end
	if toWater(x, z) < 24 and inFord(x, 12) > 0.3 then
		return 1
	end
	local n = math.sin(x / 27) * math.cos(z / 33) + math.sin(x / 39 + 1) * math.cos(z / 21)
	return if n > 1.5 then 1 else 0
end

-- ── Woods and trees ──────────────────────────────────────────────────────────────────────────

Rivercross.WOODS = table.freeze({
	{ x = -530, z = -170, rx = 45, rz = 75 }, -- near the narrow ford: light infantry's way round
	{ x = 540, z = -190, rx = 40, rz = 70 },
	{ x = -120, z = -385, rx = 44, rz = 26 },
	{ x = 130, z = -390, rx = 44, rz = 26 },
	{ x = -20, z = -95, rx = 40, rz = 24 }, -- between the large crossings
})
local LONE_TREES = {
	{ x = -45, z = -215, s = 0.9 }, -- the green's
	{ x = 48, z = -288, s = 0.9 },
	{ x = -120, z = -62, s = 1.1 },
	{ x = -335, z = -42, s = 1.2 }, -- along the river
	{ x = -375, z = -48, s = 1.0 },
	{ x = 60, z = -46, s = 1.2 },
	{ x = 300, z = -44, s = 1.1 },
	{ x = 345, z = -50, s = 0.9 },
	{ x = -520, z = -52, s = 1.2 },
	{ x = 560, z = -56, s = 1.1 },
	{ x = -240, z = -160, s = 1.0 },
	{ x = 250, z = -170, s = 1.0 },
	{ x = -400, z = -390, s = 1.2 },
	{ x = 400, z = -390, s = 1.1 },
}
local COPSES = {
	{ -260, -330, 4 },
	{ 250, -350, 4 },
	{ -520, -400, 5 },
	{ 540, -400, 5 },
	{ -350, -90, 3 },
	{ 100, -150, 3 },
}

-- ── What the server builds and nobody walks through ──────────────────────────────────────────

-- The deep water's edges, as spans along x at z and at -z (MapBuilder's unseen walls), and across the
-- river at a crossing's sides: `cross`, at x from -z to z.
Rivercross.BARRIERS = table.freeze((function()
	local out = { along = {}, cross = {} }
	local x1: number? = nil
	local HALF = Rivercross.HALF
	for x = -HALF, HALF, 10 do
		local mid = x + 5
		local dry = x >= HALF or crossingAt(mid) ~= nil
		if x1 and (dry or halfWidth(mid) ~= halfWidth(x1 + 5)) then
			table.insert(out.along, { x1 = x1, x2 = x, z = halfWidth(x1 + 5) })
			x1 = nil
		end
		if not dry and x1 == nil then
			x1 = x
		end
	end
	for _, c in Rivercross.CROSSINGS do
		table.insert(out.cross, { x = c.x1, z = 20 })
		table.insert(out.cross, { x = c.x2, z = 20 })
	end
	return out
end)())

MapTools.finish(Rivercross, {
	buildings = SOUTH_BUILDINGS,
	lines = SOUTH_LINES,
	roads = ROADS,
	woods = Rivercross.WOODS :: any,
	lone = LONE_TREES,
	copses = COPSES,
	gardens = function(_: Building): boolean
		return true
	end,
	wet = function(x: number, z: number): boolean
		return toWater(x, z) < 8 or (crossingAt(x) ~= nil and toWater(x, z) < 40)
	end,
	terrain = function(x: number, z: number): any
		if math.abs(z) >= halfWidth(x) then
			return nil
		end
		local c = crossingAt(x)
		return if c == nil then "river" elseif c.kind == "ford" then "ford" else "bridge"
	end,
})

return Rivercross
