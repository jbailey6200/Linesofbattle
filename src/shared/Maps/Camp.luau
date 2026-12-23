--!strict
--[[
	Camp: the field camp, the lobby (docs/lobby-design.md, docs/pics/lobby/lobby-camp-above.jpg). Pure
	Luau, built like the village: BuildingKit's parts (plain Roblox parts, no assets, nothing
	uploaded); LobbyService makes them in Workspace.Camp, and lights the fire.

	A clearing at its own origin (Config/Lobby), far off the battlefield, ringed by trees. North (+z)
	is the big tent. Players arrive at the fire and face it, so what they see on their left is at +x.
	1 map table under the big tent (the vote), 2 your tent (unit designer) with a stand for your
	soldier and your flag, 3 the quartermaster (shop), 4 the pay chest (login reward), 5 the battle
	board, 6 the most kills board, 7 the gate to the battle (Play). Rows of tents on both flanks, a
	wagon, stands of muskets, drums, barrels, the two sides' colours.
	Named parts the client finds: MapTable, YourTent, SoldierStand, Quartermaster, PayChest,
	BattleBoard, KillsBoard, Gate, Embers (each a part's name; boards look along their front face).
]]

local BuildingKit = require("./BuildingKit")
local Lobby = require("../Config/Lobby")

local T = BuildingKit.tools
local add, maker, roof = T.add, T.maker, T.roof
local turnX, turnY, turnZ = T.turnX, T.turnY, T.turnZ

type Part = BuildingKit.Part
type Color = { number }

local Camp = {}

Camp.X, Camp.Z = Lobby.originX, Lobby.originZ
Camp.HALF = 230 -- the camp's grass reaches this far from its middle

local CANVAS: Color = { 226, 216, 190 }
local CANVAS_DARK: Color = { 196, 184, 156 }
local POLE: Color = { 96, 72, 50 }
local WOOD: Color = { 116, 90, 62 }
local DARK_WOOD: Color = { 74, 54, 38 }
local DIRT: Color = { 132, 102, 70 }
local STONE: Color = { 128, 124, 118 }
local PARCHMENT: Color = { 232, 220, 186 }
local RED: Color = { 151, 48, 43 }
local BLUE: Color = { 43, 68, 118 }
local BRASS: Color = { 196, 156, 72 }
local UPRIGHT = turnZ(math.pi / 2) -- a cylinder standing up

-- A maker at a place in the camp (x, z from its middle), turned by yaw.
local function at(parts: { Part }, x: number, z: number, yaw: number): any
	return maker(parts, Camp.X + x, 0, Camp.Z + z, yaw)
end

-- The yaw that turns a piece's front (-z of its own, as a part's front face) toward (tx, tz).
local function facing(x: number, z: number, tx: number, tz: number): number
	return math.atan2(-(tx - x), -(tz - z))
end

-- The yaw that turns a tent's door end (+x of its own) toward (tx, tz).
local function doorTo(x: number, z: number, tx: number, tz: number): number
	return math.atan2(-(tz - z), tx - x)
end

-- A ridge tent, its ridge w long (along x), d across, rise high, a pole at each end, its door in
-- the +x end.
local function tent(
	parts: { Part },
	x: number,
	z: number,
	yaw: number,
	w: number,
	d: number,
	rise: number,
	name: string?
)
	local m = at(parts, x, z, yaw)
	roof(m, w, d, 0, rise, 0, CANVAS, "SmoothPlastic", CANVAS_DARK, "SmoothPlastic") -- (Fabric read as grey slate)
	for _, side in { -1, 1 } do
		add(
			m,
			"TentPole",
			"Cylinder",
			{ rise + 1.5, 0.5, 0.5 },
			{ side * (w / 2 + 0.6), (rise + 1.5) / 2, 0 },
			POLE,
			"Wood",
			UPRIGHT
		)
	end
	-- The way in: a dark triangle in the +x end, from two wedges back to back.
	local up, half = rise * 0.74, d * 0.2
	for _, side in { -1, 1 } do
		add(
			m,
			if side == -1 and name then name else "TentDoor",
			"Wedge",
			{ 0.3, up, half },
			{ w / 2 + 0.1, up / 2, side * half / 2 },
			{ 62, 52, 42 },
			"Fabric",
			if side == -1 then nil else turnY(math.pi)
		)
	end
	-- A solid block inside, so nobody walks through the canvas.
	add(
		m,
		"TentBody",
		"Block",
		{ w - 1, rise * 0.6, d * 0.36 },
		{ 0, rise * 0.3, 0 },
		CANVAS_DARK,
		"SmoothPlastic",
		nil,
		true
	)
end

local function fire(parts: { Part })
	local m = at(parts, 0, 0, 0)
	for k = 0, 7 do
		local a = k * math.pi / 4
		add(
			m,
			"Stone",
			"Ball",
			{ 2.2, 1.4, 1.8 },
			{ math.cos(a) * 3.6, 0.4, math.sin(a) * 3.6 },
			STONE,
			"Slate",
			turnY(a),
			true
		)
	end
	add(m, "Log", "Cylinder", { 5.5, 0.9, 0.9 }, { 0, 0.6, 0 }, DARK_WOOD, "Wood", turnY(0.5) :: any)
	add(m, "Log", "Cylinder", { 5.5, 0.9, 0.9 }, { 0, 0.9, 0 }, DARK_WOOD, "Wood", turnY(-0.7) :: any)
	add(m, "Embers", "Ball", { 3, 1.2, 3 }, { 0, 0.5, 0 }, { 255, 140, 50 }, "Neon")
	-- Benches: logs lying round it.
	for _, b in { { -9, 6, 0.6 }, { 9, 6, -0.6 }, { -8, -8, -0.5 } } do
		add(m, "Bench", "Cylinder", { 8, 1.6, 1.6 }, { b[1], 0.8, b[2] }, WOOD, "Wood", turnY(b[3]), true)
	end
end

-- A notice board on two posts, its front toward the fire. name: the board's face (a SurfaceGui
-- goes on its Front).
local function board(parts: { Part }, x: number, z: number, name: string)
	local m = at(parts, x, z, facing(x, z, 0, 0))
	for _, side in { -1, 1 } do
		add(m, "Post", "Block", { 0.8, 11, 0.8 }, { side * 7.4, 5.5, 0 }, DARK_WOOD, "Wood", nil, true)
	end
	add(m, name, "Block", { 14, 7, 0.4 }, { 0, 6.6, 0 }, PARCHMENT, "SmoothPlastic", nil, true)
	add(m, "Frame", "Block", { 15, 0.6, 0.8 }, { 0, 10.3, 0 }, DARK_WOOD, "Wood")
	add(m, "Frame", "Block", { 15, 0.6, 0.8 }, { 0, 2.9, 0 }, DARK_WOOD, "Wood")
end

local function table_(
	parts: { Part },
	x: number,
	z: number,
	yaw: number,
	w: number,
	d: number,
	name: string,
	top: Color
)
	local m = at(parts, x, z, yaw)
	add(m, name, "Block", { w, 0.5, d }, { 0, 3.2, 0 }, top, "Wood", nil, true)
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		add(m, "Leg", "Block", { 0.5, 3, 0.5 }, { c[1] * (w / 2 - 0.5), 1.5, c[2] * (d / 2 - 0.5) }, DARK_WOOD, "Wood")
	end
	return m
end

local function flag(parts: { Part }, x: number, z: number, color: Color, h: number)
	local m = at(parts, x, z, 0)
	add(m, "FlagPole", "Cylinder", { h, 0.45, 0.45 }, { 0, h / 2, 0 }, POLE, "Wood", UPRIGHT, true)
	add(m, "Finial", "Ball", { 0.9, 0.9, 0.9 }, { 0, h + 0.3, 0 }, BRASS, "Metal")
	add(m, "Colours", "Block", { 6, 4, 0.15 }, { 3.2, h - 2.4, 0 }, color, "Fabric")
end

local function wagon(parts: { Part }, x: number, z: number, yaw: number)
	local m = at(parts, x, z, yaw)
	add(m, "Wagon", "Block", { 6, 1, 12 }, { 0, 3, 0 }, WOOD, "WoodPlanks", nil, true)
	for _, side in { -1, 1 } do
		add(m, "Wagon", "Block", { 0.4, 1.6, 12 }, { side * 2.8, 4.2, 0 }, WOOD, "WoodPlanks")
		for _, end_ in { -4, 4 } do
			add(m, "Wheel", "Cylinder", { 0.5, 4.6, 4.6 }, { side * 3.4, 2.3, end_ }, DARK_WOOD, "Wood")
		end
	end
	add(m, "Cover", "Cylinder", { 10, 6, 6 }, { 0, 4.4, 0.5 }, CANVAS, "SmoothPlastic", turnY(math.pi / 2))
	add(m, "Shaft", "Block", { 0.4, 0.4, 7 }, { 0, 2.4, -9 }, DARK_WOOD, "Wood")
end

local function times3(a: { number }, b: { number }): { number }
	return T.times(a, b)
end

-- A stand of arms: three muskets leant together.
local function muskets(parts: { Part }, x: number, z: number)
	local m = at(parts, x, z, x * 0.3)
	for k = 0, 2 do
		local a = k * math.pi * 2 / 3
		local lean = times3(turnY(a), turnX(-0.32))
		add(
			m,
			"Musket",
			"Block",
			{ 0.25, 6, 0.25 },
			{ math.sin(a) * 0.9, 2.9, math.cos(a) * 0.9 },
			DARK_WOOD,
			"Wood",
			lean
		)
	end
end

local function drum(parts: { Part }, x: number, z: number, color: Color)
	local m = at(parts, x, z, 0)
	add(m, "Drum", "Cylinder", { 1.8, 2.4, 2.4 }, { 0, 0.9, 0 }, color, "SmoothPlastic", UPRIGHT)
	add(m, "Drumhead", "Cylinder", { 0.1, 2.5, 2.5 }, { 0, 1.85, 0 }, PARCHMENT, "SmoothPlastic", UPRIGHT)
end

local function barrel(parts: { Part }, x: number, z: number)
	local m = at(parts, x, z, 0)
	add(m, "Barrel", "Cylinder", { 3.2, 2.6, 2.6 }, { 0, 1.6, 0 }, WOOD, "Wood", UPRIGHT, true)
end

local function crate(parts: { Part }, x: number, z: number, s: number)
	local m = at(parts, x, z, x * 0.21)
	add(m, "Crate", "Block", { s, s, s }, { 0, s / 2, 0 }, { 140, 108, 70 }, "WoodPlanks", nil, true)
end

-- The ground, the clearing, the path and every piece, in groups (LobbyService makes a model of each).
function Camp.groups(): { [string]: { Part } }
	local g: { [string]: { Part } } = {}
	local function group(name: string): { Part }
		g[name] = g[name] or {}
		return g[name]
	end
	local ground = group("Ground")
	local gm = at(ground, 0, 0, 0)
	add(gm, "Grass", "Block", { Camp.HALF * 2, 4, Camp.HALF * 2 }, { 0, -2, 0 }, { 92, 124, 60 }, "Grass", nil, true)
	add(gm, "Clearing", "Cylinder", { 0.2, 118, 118 }, { 0, 0.1, 6 }, DIRT, "Ground", UPRIGHT)
	add(gm, "Path", "Block", { 20, 0.2, 80 }, { 0, 0.1, -86 }, DIRT, "Ground")

	fire(group("Fire"))

	-- 1 The big tent and the map table under its front.
	local big = group("BigTent")
	tent(big, 0, 58, doorTo(0, 58, 0, 0), 24, 34, 17)
	table_(big, 0, 38, 0, 10, 6, "MapTable", { 90, 70, 50 })
	local mt = at(big, 0, 38, 0)
	add(mt, "Map", "Block", { 8.4, 0.1, 4.6 }, { 0, 3.5, 0 }, PARCHMENT, "SmoothPlastic")
	flag(big, 21, 50, RED, 22)
	flag(big, -21, 50, BLUE, 22)

	-- 5 and 6 The boards either side of it.
	board(group("BattleBoard"), 30, 36, "BattleBoard")
	board(group("KillsBoard"), -30, 36, "KillsBoard")

	-- 2 Your tent, on the left as you arrive. Your soldier stands on the stand, your bearer beside
	-- the door (Camp.people).
	local yours = group("YourTent")
	tent(yours, 50, -6, doorTo(50, -6, 0, 0), 16, 20, 11, "YourTent")
	local stand = at(yours, 38, -16, 0)
	add(stand, "SoldierStand", "Cylinder", { 0.6, 4, 4 }, { 0, 0.3, 0 }, WOOD, "WoodPlanks", UPRIGHT, true)

	-- 3 The quartermaster, on the right: his tent, his counter and his stores.
	local qm = group("Quartermaster")
	tent(qm, -54, -6, doorTo(-54, -6, 0, 0), 16, 20, 11)
	local counter = table_(qm, -40, -8, math.pi / 2, 12, 4, "Quartermaster", WOOD)
	for k, cloth in { RED, BLUE, { 62, 84, 58 }, { 212, 170, 62 } } :: { Color } do
		add(counter, "Cloth", "Block", { 2, 0.8, 2.4 }, { -6.6 + k * 2.6, 3.85, 0 }, cloth, "Fabric", turnY(k * 0.13))
	end
	for _, c in { { -44, -22, 3 }, { -47, -19, 2.4 }, { -58, 10, 3 }, { -54, 13, 2.2 } } do
		crate(qm, c[1], c[2], c[3])
	end
	for _, b in { { -61, -22 }, { -64, -19 }, { -61, -16 } } do
		barrel(qm, b[1], b[2])
	end

	-- 4 The pay chest on the paymaster's table, left of the fire.
	local pay = group("PayChest")
	local chest = table_(pay, 20, -18, facing(20, -18, 0, 0), 8, 4, "PayTable", WOOD)
	add(chest, "PayChest", "Block", { 3.6, 1.6, 2.2 }, { 0.6, 4.25, 0 }, { 104, 66, 36 }, "Wood", nil, true)
	add(chest, "Lid", "Cylinder", { 3.6, 2.2, 2.2 }, { 0.6, 5.05, 0 }, { 92, 58, 32 }, "Wood")
	add(chest, "Lock", "Block", { 0.7, 0.9, 0.2 }, { 0.6, 4.9, -1.15 }, BRASS, "Metal")
	add(chest, "Ledger", "Block", { 1.4, 0.2, 1.8 }, { -2.6, 3.55, 0 }, PARCHMENT, "SmoothPlastic", turnY(0.2))

	-- The rows of tents on both flanks, doors toward the middle.
	local rows = group("Tents")
	for k = 0, 4 do
		local x, z = -64 - k * 8, 30 + k * 18
		tent(rows, x, z, doorTo(x, z, 0, z), 12, 12, 9)
		tent(rows, -x, z, doorTo(-x, z, 0, z), 12, 12, 9)
	end

	-- Props.
	local props = group("Props")
	wagon(props, -34, -36, -0.4)
	muskets(props, 28, -30)
	muskets(props, 33, -26)
	muskets(props, -26, 22)
	drum(props, 14, -28, RED)
	drum(props, 11, -30, BLUE)

	-- 7 The gate, and a rail fence either side of it.
	local gate = group("Gate")
	local gt = at(gate, 0, -122, 0)
	for _, side in { -1, 1 } do
		add(gt, "GatePost", "Block", { 1.4, 12, 1.4 }, { side * 11, 6, 0 }, DARK_WOOD, "Wood", nil, true)
	end
	add(gt, "Gate", "Block", { 24, 1.4, 1.4 }, { 0, 11.5, 0 }, DARK_WOOD, "Wood")
	local flat = function(_x: number, _z: number): number
		return 0
	end
	for _, l in { { -80, -12 }, { 12, 80 } } do
		for _, p in
			BuildingKit.line(
				{ kind = "fence", x1 = Camp.X + l[1], z1 = Camp.Z - 122, x2 = Camp.X + l[2], z2 = Camp.Z - 122 },
				flat
			)
		do
			table.insert(gate, p)
		end
	end

	-- A ring of trees round the clearing, so the camp is a camp in the woods (and hides the field).
	local trees = group("Trees")
	for k = 0, 33 do
		local a = k * math.pi * 2 / 34 + 0.07 * math.sin(k * 3.1)
		local r = 150 + 30 * math.sin(k * 1.7) + 14 * math.sin(k * 4.3)
		local x, z = math.sin(a) * r, math.cos(a) * r
		if math.abs(x) > 28 or z > 0 then -- the way out past the gate stays open
			for _, p in
				BuildingKit.tree(
					{ x = Camp.X + x, z = Camp.Z + z, s = 1.3 + 0.35 * math.sin(k * 2.3), look = k % 3 + 1 },
					0
				)
			do
				table.insert(trees, p)
			end
		end
	end
	return g
end

export type Person = {
	role: "soldier" | "bearer" | "sentry" | "clerk",
	mine: boolean, -- wears this player's own look
	side: number,
	x: number,
	y: number, -- what he stands on
	z: number,
	facing: number,
}

-- The men who stand in the camp (Controllers/CampPeople draws them): your own soldier and flag bearer
-- by your tent, two sentries at the big tent, the quartermaster and the paymaster at their tables.
function Camp.people(): { Person }
	local out: { Person } = {}
	local function man(role: any, mine: boolean, side: number, x: number, y: number, z: number)
		table.insert(out, {
			role = role,
			mine = mine,
			side = side,
			x = Camp.X + x,
			y = y,
			z = Camp.Z + z,
			facing = math.atan2(-x, -z),
		})
	end
	man("soldier", true, 1, 38, 0.6, -16)
	man("bearer", true, 1, 39, 0, 3)
	man("sentry", false, 1, 15, 0, 39)
	man("sentry", false, 2, -15, 0, 39)
	man("clerk", false, 1, -43.6, 0, -8.7)
	man("clerk", false, 2, 22.6, 0, -20.3)
	return out
end

-- Where players arrive: round the fire's south side, looking at it (and the big tent behind it).
function Camp.spawns(): { { x: number, z: number, facing: number } }
	local out = {}
	for k = 0, 7 do
		local a = math.pi + (k - 3.5) * 0.28
		local x, z = math.sin(a) * 15, math.cos(a) * 15
		table.insert(out, { x = Camp.X + x, z = Camp.Z + z, facing = math.atan2(-x, -z) })
	end
	return out
end

return Camp
