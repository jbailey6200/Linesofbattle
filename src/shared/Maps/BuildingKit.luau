--!strict
--[[
	BuildingKit: the houses, church, windmill, walls and hedges of a map, from plain Roblox parts (no
	assets, nothing uploaded). Pure Luau: it only says which parts go where, so Lune can count and
	check them and draw pictures of the map; server/Util/MapBuilder makes them (and puts a ready-made
	model in a building's place where there is one).

	A building is made in its own space: x along its front, y up from the ground, its front looking
	along +z; then turned by its yaw and set down. Its walls stand a stud inside its footprint, which
	is whole grid cells nobody can enter, so the houses are solid.
]]

local BuildingKit = {}

export type Part = {
	name: string,
	shape: "Block" | "Wedge" | "Cylinder" | "Ball", -- a cylinder's long side is x; a wedge's high side is +z
	size: { number },
	at: { number }, -- the centre
	rot: { number }, -- 3 x 3, row by row, as CFrame.new takes it
	color: { number }, -- 0-255
	material: string, -- an Enum.Material name
	solid: boolean, -- officers bump into it
}
type Placed = { kind: string, x: number, z: number, w: number, d: number, yaw: number, look: number }
type Color = { number }

local STONE: Color = { 142, 138, 128 }
local PALE_STONE: Color = { 176, 170, 154 }
local TIMBER: Color = { 84, 62, 44 }
local GLASS: Color = { 58, 68, 78 }
local IRON: Color = { 50, 48, 46 }
local LEAF: Color = { 66, 92, 48 }
local WOOD: Color = { 116, 90, 62 }

local LOOKS = {
	{ wall = { 222, 210, 178 }, roof = { 88, 90, 98 }, trim = { 74, 88, 72 }, brick = false }, -- cream, slate
	{ wall = { 230, 226, 214 }, roof = { 146, 64, 46 }, trim = { 66, 84, 104 }, brick = false }, -- white, red tile
	{ wall = { 158, 98, 76 }, roof = { 104, 76, 58 }, trim = { 226, 218, 200 }, brick = true }, -- brick, brown
}

-- ── Building space ───────────────────────────────────────────────────────────────────────────

local function times(a: { number }, b: { number }): { number }
	local out = table.create(9, 0)
	for i = 0, 2 do
		for j = 0, 2 do
			out[i * 3 + j + 1] = a[i * 3 + 1] * b[j + 1] + a[i * 3 + 2] * b[3 + j + 1] + a[i * 3 + 3] * b[6 + j + 1]
		end
	end
	return out
end

local function turnX(a: number): { number }
	local c, s = math.cos(a), math.sin(a)
	return { 1, 0, 0, 0, c, -s, 0, s, c }
end
local function turnY(a: number): { number }
	local c, s = math.cos(a), math.sin(a)
	return { c, 0, s, 0, 1, 0, -s, 0, c }
end
local function turnZ(a: number): { number }
	local c, s = math.cos(a), math.sin(a)
	return { c, -s, 0, s, c, 0, 0, 0, 1 }
end
local NONE = turnY(0)

type Maker = {
	parts: { Part },
	x: number,
	y: number,
	z: number,
	yaw: number,
}

-- One part, in the maker's space.
local function add(
	m: Maker,
	name: string,
	shape: "Block" | "Wedge" | "Cylinder" | "Ball",
	size: { number },
	at: { number },
	color: Color,
	material: string,
	rot: { number }?,
	solid: boolean?
)
	local c, s = math.cos(m.yaw), math.sin(m.yaw)
	table.insert(m.parts, {
		name = name,
		shape = shape,
		size = size,
		at = { m.x + at[1] * c + at[3] * s, m.y + at[2], m.z - at[1] * s + at[3] * c },
		rot = times(turnY(m.yaw), rot or NONE),
		color = color,
		material = material,
		solid = solid == true,
	})
end

local function maker(parts: { Part }, x: number, y: number, z: number, yaw: number): Maker
	return { parts = parts, x = x, y = y, z = z, yaw = yaw }
end

-- The body: walls on a stone footing that goes 4 studs down, for sloping ground.
local function body(m: Maker, w: number, d: number, h: number, z: number, wall: Color, material: string)
	add(m, "Walls", "Block", { w, h, d }, { 0, h / 2, z }, wall, material, nil, true)
	add(m, "Footing", "Block", { w + 0.6, 5.5, d + 0.6 }, { 0, -1.25, z }, STONE, "Cobblestone", nil, true)
end

--[[
	A pitched roof over w x d at height y, its ridge along x, or along z with `along`. The gable ends
	are in the wall's colour, the two slopes are slabs that hang over a little.
]]
local function roof(
	m: Maker,
	w: number,
	d: number,
	y: number,
	rise: number,
	z: number,
	wall: Color,
	wallMaterial: string,
	color: Color,
	material: string,
	along: boolean?,
	middle: number? -- its centre's x
)
	local cx = middle or 0
	local turn = if along then math.pi / 2 else 0
	local span, run = (if along then d else w), (if along then w else d) / 2
	local pitch = math.atan2(rise, run)
	local slope = math.sqrt(rise * rise + run * run) + 2
	for _, side in { 1, -1 } do
		local face = turn + (if side == 1 then 0 else math.pi)
		local function at(out: number, up: number): { number }
			return { cx + math.sin(face) * out, y + up, z + math.cos(face) * out }
		end
		-- (a wedge is high at its +z side, so it looks back over the ridge)
		add(m, "Gable", "Wedge", { span, rise, run }, at(run / 2, rise / 2), wall, wallMaterial, turnY(face + math.pi))
		local mid = slope / 2 - 0.15 -- down the slope from the ridge
		add(
			m,
			"Roof",
			"Block",
			{ span + 2, 0.7, slope },
			at(math.cos(pitch) * mid, rise - math.sin(pitch) * mid + 0.35),
			color,
			material,
			times(turnY(face), turnX(pitch))
		)
	end
	add(m, "Ridge", "Block", if along then { 0.9, 0.7, span + 2.2 } else { span + 2.2, 0.7, 0.9 }, {
		cx,
		y + rise + 0.45,
		z,
	}, color, material)
end

-- A window with its sill (and shutters) on the front or back wall: z is the wall's outer face.
local function window(m: Maker, x: number, y: number, z: number, trim: Color, shutters: boolean)
	local out = if z >= 0 then 1 else -1
	add(m, "Frame", "Block", { 2.6, 3.4, 0.3 }, { x, y, z + out * 0.1 }, PALE_STONE, "Concrete")
	add(m, "Pane", "Block", { 2, 2.8, 0.3 }, { x, y, z + out * 0.2 }, GLASS, "SmoothPlastic")
	if shutters then
		for _, side in { -1, 1 } do
			add(m, "Shutter", "Block", { 1.1, 3.2, 0.3 }, { x + side * 1.95, y, z + out * 0.2 }, trim, "WoodPlanks")
		end
	end
end

local function door(m: Maker, x: number, z: number, w: number, h: number, color: Color)
	add(m, "DoorFrame", "Block", { w + 1, h + 0.6, 0.4 }, { x, h / 2 + 0.3, z + 0.1 }, PALE_STONE, "Concrete")
	add(m, "Door", "Block", { w, h, 0.4 }, { x, h / 2, z + 0.25 }, color, "WoodPlanks")
end

local function chimney(m: Maker, x: number, y: number, z: number, h: number)
	add(m, "Chimney", "Block", { 2.4, h, 2.4 }, { x, y + h / 2, z }, { 128, 82, 66 }, "Brick")
	add(m, "ChimneyTop", "Block", { 3, 0.6, 3 }, { x, y + h, z }, STONE, "Slate")
end

-- ── The buildings ────────────────────────────────────────────────────────────────────────────

local KINDS: { [string]: (m: Maker, w: number, d: number, look: number) -> () } = {}

local function dwelling(m: Maker, w: number, d: number, look: number, floors: number)
	local l = LOOKS[look]
	local wallMaterial = if l.brick then "Brick" else "Plaster"
	local bw, bd = w - 2, d - 2
	local h = 9 * floors
	body(m, bw, bd, h, 0, l.wall, wallMaterial)
	roof(m, bw, bd, h, bd * 0.42, 0, l.wall, wallMaterial, l.roof, "RoofShingles")
	local face = bd / 2
	local every = 7
	local count = math.max(2, math.floor((bw - 2) / every))
	for floor = 1, floors do
		local y = (floor - 1) * 9 + 5
		for k = 1, count do
			local x = (k - (count + 1) / 2) * every
			local isDoor = floor == 1 and k == math.ceil(count / 2)
			if isDoor then
				door(m, x, face, 3.2, 6.4, l.trim)
			else
				window(m, x, y, face, l.trim, true)
			end
			window(m, x, y, -face, l.trim, false)
		end
	end
	if not l.brick then
		for _, sx in { -1, 1 } do -- corner posts
			for _, sz in { -1, 1 } do
				add(m, "Post", "Block", { 0.9, h, 0.9 }, { sx * bw / 2, h / 2, sz * face }, TIMBER, "Wood")
			end
		end
	end
	chimney(m, bw / 2 - 3, h + 1, -bd * 0.12, bd * 0.42 + 2.5)
end

KINDS.house = function(m: Maker, w: number, d: number, look: number)
	dwelling(m, w, d, look, 2)
end
KINDS.cottage = function(m: Maker, w: number, d: number, look: number)
	dwelling(m, w, d, look, 1)
end

KINDS.inn = function(m: Maker, w: number, d: number, look: number)
	dwelling(m, w, d, look, 2)
	-- Three dormers, and the sign over the street.
	local bd = d - 2
	for k = -1, 1, 2 do
		add(m, "Dormer", "Block", { 5, 5, 6 }, { k * 13, 21.5, bd * 0.3 }, LOOKS[look].wall, "Plaster")
		window(m, k * 13, 21.6, bd * 0.3 + 3, LOOKS[look].trim, false)
		roof(m, 5, 6, 24, 2.4, bd * 0.3, LOOKS[look].wall, "Plaster", LOOKS[look].roof, "RoofShingles", true, k * 13)
	end
	add(m, "SignArm", "Block", { 0.4, 0.4, 5 }, { 6, 11, bd / 2 + 2.5 }, IRON, "Metal")
	add(m, "Sign", "Block", { 0.3, 3, 3.4 }, { 6, 9, bd / 2 + 3 }, { 150, 44, 36 }, "WoodPlanks")
end

KINDS.farmhouse = function(m: Maker, w: number, d: number, look: number)
	dwelling(m, w, d, look, 2)
	-- A lean-to porch over the door.
	add(m, "Porch", "Block", { 9, 0.5, 4 }, { -3.5, 8, d / 2 - 0.2 }, TIMBER, "WoodPlanks", turnX(math.rad(12)))
end

KINDS.barn = function(m: Maker, w: number, d: number, _look: number)
	local bw, bd = w - 2, d - 2
	local plank: Color = { 112, 82, 58 }
	body(m, bw, bd, 11, 0, plank, "WoodPlanks")
	roof(m, bw, bd, 11, 7, 0, plank, "WoodPlanks", { 120, 104, 70 }, "Grass", true) -- thatch
	for _, side in { -1, 1 } do
		add(m, "Door", "Block", { 4.4, 9, 0.4 }, { side * 2.3, 4.5, bd / 2 + 0.2 }, TIMBER, "WoodPlanks")
		add(
			m,
			"Brace",
			"Block",
			{ 0.6, 9.2, 0.3 },
			{ side * 2.3, 4.5, bd / 2 + 0.45 },
			WOOD,
			"Wood",
			turnZ(side * math.rad(24))
		)
		for _, z in { -bd / 4, bd / 4 } do
			add(m, "Buttress", "Block", { 0.8, 11, 1.2 }, { side * bw / 2, 5.5, z }, TIMBER, "Wood")
		end
	end
	add(m, "Loft", "Block", { 3, 3, 0.4 }, { 0, 13.4, bd / 2 + 0.1 }, TIMBER, "WoodPlanks")
end

KINDS.townhall = function(m: Maker, w: number, d: number, _look: number)
	local bw, bd = w - 2, d - 2
	local wall: Color = { 198, 186, 160 }
	local slate: Color = { 78, 82, 92 }
	body(m, bw, bd, 20, 0, wall, "Limestone")
	add(m, "Band", "Block", { bw + 0.8, 0.8, bd + 0.8 }, { 0, 10, 0 }, PALE_STONE, "Concrete")
	add(m, "Cornice", "Block", { bw + 1.6, 1, bd + 1.6 }, { 0, 20, 0 }, PALE_STONE, "Concrete")
	roof(m, bw, bd, 20.5, 9, 0, wall, "Limestone", slate, "Slate")
	local face = bd / 2
	for k = -3, 3 do
		window(m, k * 6.4, 15, face, wall, false)
		window(m, k * 6.4, 15, -face, wall, false)
		window(m, k * 6.4, 5.5, -face, wall, false)
		if math.abs(k) > 1 then
			window(m, k * 6.4, 5.5, face, wall, false)
		end
	end
	door(m, 0, face, 5, 7.6, { 96, 54, 40 })
	for _, side in { -1, 1 } do
		add(
			m,
			"Column",
			"Cylinder",
			{ 9, 1.3, 1.3 },
			{ side * 5, 4.5, face + 0.7 },
			PALE_STONE,
			"Concrete",
			turnZ(math.pi / 2)
		)
	end
	add(m, "Lintel", "Block", { 12.5, 1, 1.8 }, { 0, 9.2, face + 0.6 }, PALE_STONE, "Concrete")
	-- The bell turret.
	add(m, "Turret", "Block", { 7, 12, 7 }, { 0, 32, 0 }, wall, "Limestone")
	add(
		m,
		"Clock",
		"Cylinder",
		{ 0.4, 4.4, 4.4 },
		{ 0, 33, 3.6 },
		{ 236, 230, 212 },
		"SmoothPlastic",
		turnY(math.pi / 2)
	)
	add(m, "HourHand", "Block", { 0.35, 1.3, 0.2 }, { 0, 33.6, 3.9 }, IRON, "Metal")
	add(m, "MinuteHand", "Block", { 1.8, 0.25, 0.2 }, { 0.8, 33, 3.9 }, IRON, "Metal")
	roof(m, 7, 7, 38, 4.5, 0, wall, "Limestone", slate, "Slate")
end

KINDS.church = function(m: Maker, w: number, d: number, _look: number)
	-- d is its length: the tower stands at the front (+z), the nave behind it.
	local wall: Color = { 156, 150, 136 }
	local slate: Color = { 74, 78, 86 }
	local tower = 18
	local nave = d - tower - 2
	local nz = -d / 2 + 1 + nave / 2
	local tz = d / 2 - 1 - tower / 2
	body(m, w - 3, nave, 15, nz, wall, "Cobblestone")
	roof(m, w - 3, nave, 15, 10, nz, wall, "Cobblestone", slate, "Slate", true)
	for k = 0, 3 do
		local z = nz - nave / 2 + (k + 0.5) * nave / 4
		for _, side in { -1, 1 } do
			local x = side * (w - 3) / 2
			add(m, "Light", "Block", { 0.4, 7.4, 2.4 }, { x, 8, z }, PALE_STONE, "Concrete")
			add(m, "Pane", "Block", { 0.6, 6.8, 1.7 }, { x, 8, z }, { 62, 74, 98 }, "SmoothPlastic")
			if k > 0 then
				add(m, "Buttress", "Block", { 1.6, 11, 1.4 }, { x, 5.5, z - nave / 8 }, wall, "Cobblestone")
			end
		end
	end
	add(m, "Tower", "Block", { tower, 40, tower }, { 0, 20, tz }, wall, "Cobblestone", nil, true)
	add(m, "Footing", "Block", { tower + 1, 7, tower + 1 }, { 0, -1.5, tz }, STONE, "Cobblestone", nil, true)
	for _, y in { 14, 27, 40 } do
		add(m, "Band", "Block", { tower + 0.9, 0.8, tower + 0.9 }, { 0, y, tz }, PALE_STONE, "Concrete")
	end
	for k = 0, 3 do -- a bell opening on each side
		local a = k * math.pi / 2
		add(
			m,
			"Belfry",
			"Block",
			{ 4.4, 7, 0.5 },
			{ math.sin(a) * tower / 2, 33, tz + math.cos(a) * tower / 2 },
			{ 44, 42, 40 },
			"WoodPlanks",
			turnY(a)
		)
		for j = -1, 1 do -- battlements
			local out = tower / 2 - 0.6
			add(m, "Merlon", "Block", { 3.6, 2.6, 1.2 }, {
				math.sin(a) * out + math.cos(a) * j * 7,
				41.6,
				tz + math.cos(a) * out - math.sin(a) * j * 7,
			}, wall, "Cobblestone", turnY(a))
		end
	end
	door(m, 0, tz + tower / 2, 5, 8.4, { 78, 52, 38 })
	window(m, 0, 20, tz + tower / 2, wall, false)
end

KINDS.windmill = function(m: Maker, w: number, _d: number, _look: number)
	local wall: Color = { 224, 218, 202 }
	local upright = turnZ(math.pi / 2)
	local base = w - 2
	for k = 0, 9 do
		local across = base * (1 - 0.038 * k)
		add(m, "Tower", "Cylinder", { 3.5, across, across }, { 0, 1.75 + k * 3.5, 0 }, wall, "Plaster", upright, true)
	end
	add(m, "Footing", "Cylinder", { 6, base + 1, base + 1 }, { 0, -1.5, 0 }, STONE, "Cobblestone", upright, true)
	add(m, "Gallery", "Cylinder", { 0.6, base + 3, base + 3 }, { 0, 12, 0 }, TIMBER, "WoodPlanks", upright)
	add(m, "Cap", "Cylinder", { 3, 13, 13 }, { 0, 36.5, 0 }, TIMBER, "WoodPlanks", upright)
	roof(m, 12, 13, 38, 6, 0, TIMBER, "WoodPlanks", { 82, 64, 50 }, "WoodPlanks", true)
	local front = base * 0.36
	door(m, 0, base / 2 - 0.2, 3.4, 6.4, { 86, 60, 42 })
	window(m, 0, 18.5, base * 0.42, wall, false)
	window(m, 0, 28, base * 0.36, wall, false)
	-- The sails, all named "Sail": they turn round the Hub, facing the front.
	local hubY, hubZ = 37, front + 4.5
	add(m, "Shaft", "Cylinder", { 7, 1.2, 1.2 }, { 0, hubY, hubZ - 3 }, TIMBER, "Wood", turnY(math.pi / 2))
	add(m, "Hub", "Cylinder", { 1.6, 2.4, 2.4 }, { 0, hubY, hubZ }, IRON, "Metal", turnY(math.pi / 2))
	for k = 0, 3 do
		local a = math.rad(28) + k * math.pi / 2
		local turn = turnZ(-a)
		local function out(along: number, aside: number): { number }
			return {
				math.sin(a) * along + math.cos(a) * aside,
				hubY + math.cos(a) * along - math.sin(a) * aside,
				hubZ + 0.6,
			}
		end
		add(m, "Sail", "Block", { 0.7, 25, 0.5 }, out(12.5, 0), TIMBER, "Wood", turn)
		add(m, "Sail", "Block", { 4.4, 19, 0.2 }, out(15, 2.5), { 226, 216, 190 }, "Fabric", turn)
		add(m, "Sail", "Block", { 0.3, 19.4, 0.4 }, out(15, 4.8), TIMBER, "Wood", turn)
		for j = 0, 3 do
			add(m, "Sail", "Block", { 5, 0.3, 0.4 }, out(6 + j * 6, 2.4), TIMBER, "Wood", turn)
		end
	end
end

-- An old round watch tower, its top fallen in.
KINDS.tower = function(m: Maker, w: number, _d: number, _look: number)
	local upright = turnZ(math.pi / 2)
	local base = w - 3
	add(m, "Tower", "Cylinder", { 24, base, base }, { 0, 10, 0 }, STONE, "Cobblestone", upright, true)
	add(m, "Band", "Cylinder", { 1, base + 1, base + 1 }, { 0, 12, 0 }, PALE_STONE, "Slate", upright)
	for k = 0, 6 do
		local a = k * math.pi / 4
		local h = 5.5 - k * 0.7
		add(
			m,
			"Broken",
			"Block",
			{ base * 0.36, h, 2 },
			{ math.sin(a) * (base / 2 - 1), 22 + h / 2, math.cos(a) * (base / 2 - 1) },
			STONE,
			"Cobblestone",
			turnY(a)
		)
	end
	door(m, 0, base / 2 - 0.1, 3.2, 6.2, { 70, 52, 38 })
	add(m, "Rubble", "Block", { 3, 2, 2.4 }, { base * 0.45, 0.6, base * 0.4 }, STONE, "Cobblestone", turnY(0.5))
end

-- A signal beacon: a fire basket on a tall frame.
KINDS.beacon = function(m: Maker, w: number, _d: number, _look: number)
	local out = w / 2 - 2
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			add(m, "Leg", "Block", { 0.9, 20, 0.9 }, { x * out, 9, z * out }, TIMBER, "Wood", nil, true)
		end
	end
	for _, y in { 6, 13, 18.6 } do
		add(m, "Floor", "Block", { w - 2.6, 0.5, w - 2.6 }, { 0, y, 0 }, WOOD, "WoodPlanks", nil, y < 7)
	end
	add(m, "Basket", "Cylinder", { 2.6, 4.4, 4.4 }, { 0, 20.4, 0 }, IRON, "Metal", turnZ(math.pi / 2))
	for k = 0, 3 do
		add(m, "Wood", "Block", { 4.6, 0.8, 0.8 }, { 0, 21.8 + k * 0.3, 0 }, WOOD, "Wood", turnY(k * 0.8))
	end
end

-- A wayside shrine: a stone pillar with a little roofed niche.
KINDS.shrine = function(m: Maker, w: number, d: number, _look: number)
	w = math.min(w, d)
	add(m, "Step", "Block", { w - 1.5, 1.6, w - 1.5 }, { 0, 0.2, 0 }, STONE, "Cobblestone", nil, true)
	add(m, "Pillar", "Block", { 3.4, 9, 3 }, { 0, 5, 0 }, PALE_STONE, "Slate", nil, true)
	add(m, "Niche", "Block", { 2, 2.8, 0.3 }, { 0, 7, 1.5 }, { 52, 60, 78 }, "SmoothPlastic")
	roof(m, 4.6, 4.2, 9.5, 2, 0, PALE_STONE, "Slate", { 104, 76, 58 }, "WoodPlanks", true)
	add(m, "Cross", "Block", { 0.4, 2.4, 0.4 }, { 0, 12.6, 0 }, IRON, "Metal")
	add(m, "Cross", "Block", { 1.4, 0.4, 0.4 }, { 0, 13, 0 }, IRON, "Metal")
end

-- Sawn trunks in a stack.
KINDS.logs = function(m: Maker, w: number, d: number, _look: number)
	local thick = 2.6
	local row = math.floor((d - 2) / thick)
	for y = 0, 2 do
		for k = 1, row - y do
			local z = (k - (row - y + 1) / 2) * thick
			local tone = 6 * ((k + y) % 3)
			add(
				m,
				"Log",
				"Cylinder",
				{ w - 2, thick, thick },
				{ 0, 1.1 + y * 2.2, z },
				{ 112 + tone, 86 + tone, 60 + tone },
				"Wood",
				nil,
				true
			)
		end
	end
end

-- A small stone chapel with a bell gable.
KINDS.chapel = function(m: Maker, w: number, d: number, _look: number)
	body(m, w - 2, d - 2, 11, 0, PALE_STONE, "Cobblestone")
	roof(m, w - 2, d - 2, 11, 7, 0, PALE_STONE, "Cobblestone", { 70, 72, 80 }, "Slate", true)
	add(m, "Bellcote", "Block", { 4, 7, 2 }, { 0, 19, d / 2 - 2 }, PALE_STONE, "Cobblestone")
	add(m, "Bell", "Block", { 1.6, 2, 2.2 }, { 0, 20, d / 2 - 2 }, { 150, 118, 58 }, "Metal")
	add(m, "Cross", "Block", { 0.4, 3, 0.4 }, { 0, 24, d / 2 - 2 }, IRON, "Metal")
	add(m, "Cross", "Block", { 1.6, 0.4, 0.4 }, { 0, 24.4, d / 2 - 2 }, IRON, "Metal")
	door(m, 0, d / 2 - 1, 3.6, 6.8, { 78, 52, 38 })
	for _, side in { -1, 1 } do
		add(m, "Pane", "Block", { 0.4, 5, 1.8 }, { side * (w / 2 - 1), 6, 0 }, { 62, 74, 98 }, "SmoothPlastic")
	end
end

-- Every part of one building, standing on ground of this height.
function BuildingKit.building(b: Placed, ground: number): { Part }
	local parts: { Part } = {}
	local sideways = math.abs(math.sin(b.yaw)) > 0.5
	local w, d = if sideways then b.d else b.w, if sideways then b.w else b.d
	KINDS[b.kind](maker(parts, b.x, ground, b.z, b.yaw), w, d, b.look)
	return parts
end

-- ── Hedges, walls and fences ─────────────────────────────────────────────────────────────────

BuildingKit.LINE_HEIGHT = 3.2 -- low enough to fire over

-- One line in ten-stud lengths, each at its own ground's height and slope.
type Line = { kind: string, x1: number, z1: number, x2: number, z2: number }
function BuildingKit.line(l: Line, height: (x: number, z: number) -> number): { Part }
	local parts: { Part } = {}
	local dx: number, dz: number = l.x2 - l.x1, l.z2 - l.z1
	local length: number = math.sqrt(dx * dx + dz * dz)
	local count = math.max(1, math.round(length / 10))
	local step = length / count
	local yaw = math.atan2(-dz, dx) -- its own x runs along it
	local ux, uz = dx / length, dz / length
	for k = 0, count - 1 do
		local ax, az = l.x1 + ux * k * step, l.z1 + uz * k * step
		local bx, bz = ax + ux * step, az + uz * step
		local ya, yb = height(ax, az), height(bx, bz)
		local m = maker(parts, (ax + bx) / 2, (ya + yb) / 2, (az + bz) / 2, yaw)
		local tilt = turnZ(math.atan2(yb - ya, step))
		if l.kind == "wall" then
			add(m, "Wall", "Block", { step + 0.3, 4.4, 1.6 }, { 0, 0.6, 0 }, STONE, "Cobblestone", tilt, true)
			add(m, "Coping", "Block", { step + 0.3, 0.4, 2 }, { 0, 3, 0 }, PALE_STONE, "Slate", tilt)
		elseif l.kind == "earthwork" then
			-- A bank of earth with turf on it, and stakes toward the enemy.
			add(m, "Bank", "Block", { step + 0.4, 4.6, 4.4 }, { 0, 0.6, 0 }, { 104, 82, 58 }, "Ground", tilt, true)
			add(m, "Turf", "Block", { step + 0.4, 0.6, 5 }, { 0, 3, 0 }, { 112, 122, 62 }, "Grass", tilt)
			for _, x in { -step / 4, step / 4 } do
				add(
					m,
					"Gabion",
					"Cylinder",
					{ 3, 2.6, 2.6 },
					{ x, 3.6, 0 },
					{ 138, 108, 70 },
					"WoodPlanks",
					turnZ(math.pi / 2)
				)
			end
		elseif l.kind == "hedge" then
			local wide = 2.6 + 0.5 * math.sin(k * 2.4)
			add(m, "Hedge", "Block", { step + 0.6, 4, wide }, { 0, 0.8, 0 }, LEAF, "Grass", tilt)
			local lump: Color = { LEAF[1] + 8, LEAF[2] + 8, LEAF[3] + 4 }
			local at = { math.sin(k * 1.7) * 2, 2.4, 0 }
			add(m, "Hedge", "Block", { step * 0.55, 1.6, wide + 0.7 }, at, lump, "Grass", tilt)
		else
			for _, y in { 1.3, 2.6 } do
				add(m, "Rail", "Block", { step + 0.2, 0.4, 0.3 }, { 0, y, 0 }, WOOD, "Wood", tilt, true)
			end
			for _, x in { -step / 2, 0 } do
				add(m, "Post", "Block", { 0.6, 4.4, 0.6 }, { x, 1, 0 }, WOOD, "Wood")
			end
		end
	end
	return parts
end

-- ── Flagpoles, the well, gravestones ─────────────────────────────────────────────────────────

-- A node's pole. The banner hangs from BANNER_LOW at the bottom to BANNER_HIGH at the top (studs
-- over the ground, to the middle of the cloth): the client moves it (docs/take-and-hold.md).
BuildingKit.POLE_HEIGHT = 34
BuildingKit.BANNER_LOW = 7
BuildingKit.BANNER_HIGH = 29

function BuildingKit.flagpole(id: number, x: number, z: number, ground: number): { Part }
	local parts: { Part } = {}
	local m = maker(parts, x, ground, z, 0)
	local upright = turnZ(math.pi / 2)
	add(m, "Step", "Block", { 4, 1.6, 4 }, { 0, 0, 0 }, STONE, "Cobblestone", nil, true)
	add(m, "Step", "Block", { 2.6, 1.2, 2.6 }, { 0, 1.2, 0 }, PALE_STONE, "Cobblestone", nil, true)
	local h = BuildingKit.POLE_HEIGHT
	add(m, `Flagpole{id}`, "Cylinder", { h, 0.7, 0.7 }, { 0, h / 2, 0 }, { 206, 196, 172 }, "Wood", upright, true)
	add(m, "Finial", "Block", { 1, 1, 1 }, { 0, h + 0.4, 0 }, { 196, 156, 72 }, "Metal", turnY(math.pi / 4))
	return parts
end

local function well(x: number, z: number, ground: number): { Part }
	local parts: { Part } = {}
	local m = maker(parts, x, ground, z, 0)
	local upright = turnZ(math.pi / 2)
	add(m, "Well", "Cylinder", { 4, 6.4, 6.4 }, { 0, 1, 0 }, STONE, "Cobblestone", upright, true)
	add(m, "Water", "Cylinder", { 0.2, 4.8, 4.8 }, { 0, 3, 0 }, { 40, 56, 64 }, "SmoothPlastic", upright)
	for _, side in { -1, 1 } do
		add(m, "Post", "Block", { 0.6, 8, 0.6 }, { side * 2.8, 4, 0 }, TIMBER, "Wood")
	end
	add(m, "Windlass", "Cylinder", { 5.6, 0.7, 0.7 }, { 0, 6, 0 }, WOOD, "Wood")
	roof(m, 7, 5, 8, 2.4, 0, TIMBER, "WoodPlanks", { 104, 76, 58 }, "WoodPlanks")
	return parts
end

local function grave(k: number, x: number, z: number, ground: number): { Part }
	local parts: { Part } = {}
	local m = maker(parts, x, ground, z, math.pi / 2 + 0.12 * math.sin(k * 5))
	local h = 2.4 + 0.6 * math.sin(k * 3)
	add(m, "Grave", "Block", { 1.8, h + 1, 0.4 }, { 0, h / 2 - 0.5, 0 }, STONE, "Slate", turnX(0.07 * math.sin(k * 7)))
	return parts
end

-- ── Trees and plants ─────────────────────────────────────────────────────────────────────────

local BARK: Color = { 88, 66, 46 }
local LEAVES: { Color } = { { 58, 90, 44 }, { 78, 108, 50 }, { 50, 78, 46 } }
-- Crowns, as balls: x, y, z, width. An oak, an apple or thorn, a tall elm.
local CROWNS = {
	{ { 0, 18, 0, 13 }, { 4, 15, 2, 9 }, { -3.5, 15.5, -2.5, 9 }, { 1, 21, -1, 9 } },
	{ { 0, 14, 0, 12 }, { 3, 12.5, -2, 8 }, { -3, 13, 2, 8 } },
	{ { 0, 13, 0, 10 }, { 0.5, 18, 0.4, 8.5 }, { -0.3, 22.5, 0, 6 } },
}
local TRUNKS = { 16, 12, 18 }
-- Looks 4 and up have no pack model: a fir, a fir with snow on it, autumn oaks (rust, gold) and a bare tree.
local FIR = { { 5.5, 11 }, { 10, 9 }, { 14.5, 7 }, { 19, 4.4 } } -- a skirt's height and width
local AUTUMN: { [number]: Color } = { [6] = { 168, 92, 40 }, [7] = { 196, 146, 52 } }

-- A tree from parts, for a map's { x, z, s, look }: used until a pack's model stands in for it.
function BuildingKit.tree(t: { x: number, z: number, s: number, look: number? }, ground: number): { Part }
	local parts: { Part } = {}
	local look = t.look or 1
	local s = t.s
	local m = maker(parts, t.x, ground, t.z, (t.x * 0.37 + t.z * 0.61) % (math.pi * 2))
	if look == 4 or look == 5 then
		add(m, "Trunk", "Block", { 1.8 * s, 18 * s, 1.8 * s }, { 0, 8 * s, 0 }, BARK, "Wood")
		for k, c in FIR do
			local dark: Color = { 34 + k * 5, 62 + k * 6, 42 + k * 3 }
			local color: Color = if look == 5 and k > 1 then { 226, 232, 236 } else dark
			add(m, "Leaves", "Ball", { c[2] * s, 6.6 * s, c[2] * s }, { 0, c[1] * s, 0 }, color, "Grass")
		end
		return parts
	elseif look == 8 then
		add(m, "Trunk", "Block", { 1.6 * s, 15 * s, 1.6 * s }, { 0, 6.5 * s, 0 }, BARK, "Wood")
		for k = 0, 3 do
			local a = k * 1.7
			add(
				m,
				"Branch",
				"Block",
				{ 0.7 * s, 9 * s, 0.7 * s },
				{ math.sin(a) * 2.6 * s, (12 + k * 1.4) * s, math.cos(a) * 2.6 * s },
				BARK,
				"Wood",
				times(turnY(a), turnX(0.7))
			)
		end
		return parts
	end
	local autumn = AUTUMN[look]
	if autumn then
		look = 1
	end
	local tall = TRUNKS[look] * s
	add(m, "Trunk", "Block", { 2.2 * s, tall, 2.2 * s }, { 0, tall / 2 - 1, 0 }, BARK, "Wood")
	local k = math.floor(math.abs(t.x * 3 + t.z)) % 3
	local base = autumn or LEAVES[look]
	local leaf: Color = { base[1] + k * 5, base[2] + k * 4, base[3] }
	for _, c in CROWNS[look] do
		add(m, "Leaves", "Ball", { c[4] * s, c[4] * s, c[4] * s }, { c[1] * s, c[2] * s, c[3] * s }, leaf, "Grass")
	end
	return parts
end

-- A bush, fern, tuft of long grass, flowers or a stone from parts (a map's FOLIAGE).
function BuildingKit.plant(p: { kind: string, x: number, z: number, s: number, turn: number }, ground: number): { Part }
	local parts: { Part } = {}
	local m = maker(parts, p.x, ground, p.z, p.turn)
	local s = p.s
	if p.kind == "wheat" then
		for _, z in { -3.75, 3.75 } do
			add(m, "Wheat", "Block", { 15, 2.8, 5.4 }, { 0, 1, z }, { 214, 176, 82 }, "Grass")
		end
	elseif p.kind == "snowbush" then
		add(m, "Bush", "Ball", { 5 * s, 3.6 * s, 5 * s }, { 0, 0.8 * s, 0 }, { 74, 84, 66 }, "Grass")
		add(m, "Snow", "Ball", { 4.4 * s, 2.4 * s, 4.4 * s }, { 0, 1.9 * s, 0 }, { 238, 242, 246 }, "Snow")
	elseif p.kind == "bush" then
		add(m, "Bush", "Ball", { 6 * s, 5 * s, 6 * s }, { 0, 1.6 * s, 0 }, { 60, 88, 46 }, "Grass")
		add(m, "Bush", "Ball", { 4 * s, 4 * s, 4 * s }, { 2.4 * s, 1.2 * s, 1 * s }, { 70, 98, 50 }, "Grass")
	elseif p.kind == "fern" then
		add(m, "Fern", "Ball", { 5 * s, 2.2 * s, 5 * s }, { 0, 0.5 * s, 0 }, { 52, 96, 54 }, "Grass")
	elseif p.kind == "grass" then
		for k = -1, 1, 2 do
			local lean = turnZ(k * 0.3)
			add(
				m,
				"Grass",
				"Wedge",
				{ 0.2, 1.5 * s, 0.8 * s },
				{ k * 0.45 * s, 0.6 * s, k * 0.3 },
				{ 132, 158, 78 },
				"Grass",
				lean
			)
		end
	elseif p.kind == "flowers" then
		add(m, "Stalks", "Ball", { 3.6 * s, 1.4 * s, 3.6 * s }, { 0, 0.3 * s, 0 }, { 84, 120, 58 }, "Grass")
		local bloom: Color = if p.turn % 2 < 1 then { 226, 196, 72 } else { 214, 214, 226 }
		for k = 0, 2 do
			local a = k * 2.1
			add(
				m,
				"Flowers",
				"Ball",
				{ 0.8, 0.8, 0.8 },
				{ math.cos(a) * 1.1 * s, 1.1 * s, math.sin(a) * 1.1 * s },
				bloom,
				"Fabric"
			)
		end
	else
		add(m, "Stone", "Ball", { 4.5 * s, 2.6 * s, 3.4 * s }, { 0, 0.5 * s, 0 }, STONE, "Slate", turnX(0.2))
	end
	return parts
end

--[[
	A bridge over a river that runs along x (Maps/Rivercross.CROSSINGS): c.x1..c.x2 wide, from bank to
	bank, its roadway's top at `deck`, its feet in the bed. Men stand on the roadway; the rails stop
	an officer walking off it.
]]
function BuildingKit.bridge(c: any, deck: number, bed: number): { Part }
	local parts: { Part } = {}
	local m = maker(parts, (c.x1 + c.x2) / 2, 0, 0, 0)
	local w, reach = c.x2 - c.x1, 27 -- half its length: a little on to each bank
	local tall = deck - bed
	if c.kind == "stone" then
		add(m, "Roadway", "Block", { w, 1.6, reach * 2 }, { 0, deck - 0.8, 0 }, PALE_STONE, "Cobblestone", nil, true)
		for _, z in { -8, 8 } do
			-- Piers, with a cutwater up and down the stream.
			add(m, "Pier", "Block", { w - 1, tall - 1.6, 5 }, { 0, bed + (tall - 1.6) / 2, z }, STONE, "Slate")
			for _, side in { -1, 1 } do
				add(
					m,
					"Cutwater",
					"Block",
					{ 3.5, tall - 3, 3.5 },
					{ side * (w / 2 - 0.5), bed + (tall - 3) / 2, z },
					STONE,
					"Slate",
					turnY(math.pi / 4)
				)
			end
		end
		for _, z in { -reach + 2, reach - 2 } do
			add(m, "Abutment", "Block", { w + 2, tall - 1.6, 8 }, { 0, bed + (tall - 1.6) / 2, z }, STONE, "Slate")
		end
		for _, side in { -1, 1 } do
			local x = side * (w / 2 - 0.6)
			-- The arches' haunches, on the outside under the roadway.
			for _, z in { -16, 0, 16 } do
				for _, to in { -1, 1 } do
					add(
						m,
						"Arch",
						"Wedge",
						{ 1.2, 4, 4 },
						{ x, deck - 3.6, z + to * 3.5 },
						STONE,
						"Slate",
						times(turnY(if to == 1 then 0 else math.pi), turnZ(math.pi))
					)
				end
			end
			add(m, "Parapet", "Block", { 1.2, 3, reach * 2 }, { x, deck + 1.5, 0 }, STONE, "Slate", nil, true)
			add(m, "Coping", "Block", { 1.8, 0.5, reach * 2 + 0.6 }, { x, deck + 3.2, 0 }, PALE_STONE, "Slate")
			for _, z in { -reach, reach } do
				add(m, "Pillar", "Block", { 2.4, 4.6, 2.4 }, { x, deck + 2.3, z }, PALE_STONE, "Slate")
			end
		end
	else
		add(m, "Roadway", "Block", { w, 0.8, reach * 2 }, { 0, deck - 0.4, 0 }, WOOD, "WoodPlanks", nil, true)
		for _, side in { -1, 1 } do
			local x = side * (w / 2 - 0.5)
			add(m, "Beam", "Block", { 1, 1.2, reach * 2 }, { x, deck - 1.4, 0 }, TIMBER, "Wood")
			add(m, "Rail", "Block", { 0.5, 0.5, reach * 2 }, { x, deck + 3, 0 }, TIMBER, "Wood", nil, true)
			add(m, "Rail", "Block", { 0.4, 0.4, reach * 2 }, { x, deck + 1.6, 0 }, TIMBER, "Wood", nil, true)
			for z = -24, 24, 12 do
				local down = if math.abs(z) < 20 then tall else 3
				add(
					m,
					"Post",
					"Block",
					{ 0.9, down + 3.2, 0.9 },
					{ x, deck + 3.2 - (down + 3.2) / 2, z },
					TIMBER,
					"Wood"
				)
			end
		end
	end
	return parts
end

-- What stands on a map's ground besides its buildings and trees, by group.
function BuildingKit.rest(map: any): { [string]: { Part } }
	local groups: { [string]: { Part } } = {}
	local function put(group: string, list: { Part })
		local parts = groups[group] or {}
		groups[group] = parts
		for _, p in list do
			table.insert(parts, p)
		end
	end
	for _, l in map.LINES do
		put("Lines", BuildingKit.line(l, map.height))
	end
	for _, n in map.NODES do
		put(`Node{n.id}`, BuildingKit.flagpole(n.id, n.x, n.z, map.height(n.x, n.z)))
	end
	for _, c in map.CROSSINGS or {} do
		if c.kind ~= "ford" then
			put("Bridges", BuildingKit.bridge(c, map.DECK, map.BED))
		end
	end
	if map.WELL then
		put("Well", well(map.WELL.x, map.WELL.z, map.height(map.WELL.x, map.WELL.z)))
	end
	for k, g in map.GRAVES or {} do
		put("Graves", grave(k, g.x, g.z, map.height(g.x, g.z)))
	end
	return groups
end

-- Every part of a map, trees aside.
function BuildingKit.map(map: any): { Part }
	local parts: { Part } = {}
	for _, b in map.BUILDINGS do
		for _, p in BuildingKit.building(b, map.height(b.x, b.z)) do
			table.insert(parts, p)
		end
	end
	for _, list in BuildingKit.rest(map) do
		for _, p in list do
			table.insert(parts, p)
		end
	end
	return parts
end

-- The kit's own tools, for other pieces built the same way (Maps/Camp): a maker at a place and yaw,
-- one part in its space, a pitched roof (from the ground up it is a ridge tent), turns.
BuildingKit.tools = table.freeze({
	maker = maker,
	add = add,
	roof = roof,
	turnX = turnX,
	turnY = turnY,
	turnZ = turnZ,
	times = times,
})

return BuildingKit
