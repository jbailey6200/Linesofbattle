--!strict
--[[
	MapTools: what every Take and Hold map (Millfield, Rivermeet) is made with. A map writes its
	southern half once: buildings, hedges, roads, woods. `finish` mirrors it to the north, plants it and
	gives it the interface the game reads (TREES, FOLIAGE, obstacles, grid).
	Pure Luau.
]]

local Grid = require("../Sim/Grid")

local MapTools = {}

local CELL = 10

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
export type Line = {
	kind: "hedge" | "wall" | "fence" | "earthwork",
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	out: number,
}
export type Spot = { x: number, z: number, facing: number }

MapTools.NORTH, MapTools.SOUTH, MapTools.WEST, MapTools.EAST = 0, math.pi, math.pi / 2, -math.pi / 2 -- north is +z, so east is -x

function MapTools.flipAngle(a: number): number
	return math.atan2(math.sin(a), -math.cos(a))
end

function MapTools.flipSpot(s: Spot): Spot
	return { x = s.x, z = -s.z, facing = MapTools.flipAngle(s.facing) }
end

export type Road = { width: number, points: { { number } } } -- {x, z} points on the southern half
export type Wood = { x: number, z: number, rx: number, rz: number } -- an ellipse; its edge wanders in and out

export type Tree = { x: number, z: number, s: number, look: number } -- look: which of three kinds
export type Plant = {
	kind: "bush" | "fern" | "grass" | "flowers" | "rock" | "wheat" | "snowbush",
	x: number,
	z: number,
	s: number,
	turn: number,
}

-- What a map gives `finish`, all of it on the southern half.
export type Spec = {
	buildings: { Building }, -- the southern half's, for their gardens
	lines: { Line }, -- the southern half's
	roads: { Road },
	woods: { Wood },
	lone: { { x: number, z: number, s: number } },
	copses: { { number } }, -- x, z, how many trees
	orchard: { x1: number, x2: number, z1: number, z2: number, step: number }?,
	gardens: (b: Building) -> boolean, -- bushes and flowers behind this house?
	wet: ((x: number, z: number) -> boolean)?, -- nothing grows here
	looks: { number }?, -- the tree looks (BuildingKit.tree) this map has for 1, 2 and 3
	plants: { [string]: any }?, -- another plant for a kind, or false for none
	crops: { { x1: number, x2: number, z1: number, z2: number } }?, -- wheat fields: looks only, on whole tens
	wooded: ((x: number, z: number) -> number)?, -- instead of `woods`: over 0 in a wood, the share of its trees
	woodStep: number?, -- studs between a wood's trees (21)
	terrain: ((x: number, z: number) -> Grid.Terrain?)?, -- a cell's ground, before roads and woods
}

function MapTools.rect(
	kind: string,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	yaw: number,
	look: number
): Building
	return { kind = kind, x = (x1 + x2) / 2, z = (z1 + z2) / 2, w = x2 - x1, d = z2 - z1, yaw = yaw, look = look }
end

function MapTools.mirrored<T>(south: { T }, line: { T }, flip: (T) -> T): { T }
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

function MapTools.sides(south: { Spot }): { { Spot } }
	local north: { Spot } = {}
	for _, s in south do
		table.insert(north, MapTools.flipSpot(s))
	end
	return { south, north }
end

-- The flagpole stands at a node's centre. musters: per side, where its regiments come back there.
function MapTools.node(id: number, name: string, x: number, z: number, south: Spot, north: Spot, primary: boolean?): any
	return { id = id, name = name, x = x, z = z, primary = primary, musters = { { south }, { north } } }
end
function MapTools.both(x: number, z: number): (Spot, Spot)
	local south = { x = x, z = z, facing = MapTools.NORTH }
	return south, MapTools.flipSpot(south)
end

function MapTools.smooth(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

-- Is (x, z) in one of the southern half's fields, or its mirror?
function MapTools.inFields(fields: any, x: number, z: number): boolean
	local az = -math.abs(z)
	for _, f in fields or {} do
		if x > f.x1 and x < f.x2 and az > f.z1 and az < f.z2 then
			return true
		end
	end
	return false
end

-- Hills on the southern half (and their mirror): level out to `top` studs, down to nothing at `foot`.
export type Hill = { x: number, z: number, top: number, foot: number, h: number }
function MapTools.hills(hills: { Hill }, x: number, z: number): number
	local sz = -math.abs(z)
	local h = 0
	for _, hill in hills do
		local d = math.sqrt((x - hill.x) ^ 2 + (sz - hill.z) ^ 2)
		h += hill.h * MapTools.smooth((hill.foot - d) / (hill.foot - hill.top))
	end
	return h
end

-- Where a side's regiments stand at the start, the middle first (room for eight 40-man lines), and its
-- camps: the same on every map.
function MapTools.startLines(): { Spot }
	local out: { Spot } = {}
	for _, x in { -60, 60, -180, 180, -300, 300, -420, 420 } do
		table.insert(out, { x = x, z = -500, facing = MapTools.NORTH })
	end
	return out
end
function MapTools.camps(): { Spot }
	return {
		{ x = 0, z = -530, facing = MapTools.NORTH },
		{ x = -300, z = -520, facing = MapTools.NORTH },
		{ x = 300, z = -520, facing = MapTools.NORTH },
	}
end

-- Distance from (x, z) to the nearest road's edge; under 0 on the road.
function MapTools.toRoad(roads: { Road }, x: number, z: number): number
	local az = -math.abs(z)
	local best = math.huge
	for _, road in roads do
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

-- How deep (x, z) is in a wood: 1 at its middle, 0 at its edge, under 0 outside.
function MapTools.woodDepth(woods: { Wood }, x: number, z: number): number
	local az = -math.abs(z)
	local best = -math.huge
	for k, w in woods do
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

-- Plants the map and gives it TREES, FOLIAGE, obstacles and grid. `map` has HALF, BUILDINGS, LINES,
-- NODES, height and dirt by now (and WELL, if it has one).
function MapTools.finish(map: any, spec: Spec)
	local HALF: number = map.HALF
	local function toRoad(x: number, z: number): number
		return MapTools.toRoad(spec.roads, x, z)
	end
	local function woodDepth(x: number, z: number): number
		if spec.wooded then
			return spec.wooded(x, z)
		end
		return MapTools.woodDepth(spec.woods, x, z)
	end
	local function wet(x: number, z: number): boolean
		return spec.wet ~= nil and spec.wet(x, z)
	end

	-- Regiments form up on these, so nothing is planted on them.
	local function formsUp(x: number, z: number): boolean
		local az = -math.abs(z)
		for _, n in map.NODES :: { any } do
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
		for _, b in map.BUILDINGS do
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
			local l = look or 1 + math.floor(a * 2.999)
			table.insert(south, { x = x, z = z, s = s, look = if spec.looks then spec.looks[l] else l })
		end
		local function free(x: number, z: number): boolean
			return z < -6 and not wet(x, z) and toRoad(x, z) > 6 and not formsUp(x, z) and not built(x, z, 8)
		end
		for _, t in spec.lone do
			add(t.x, t.z, t.s)
		end
		local STEP = spec.woodStep or 21
		for i = -588 // STEP, 588 // STEP do
			for j = -462 // STEP, -1 do
				local a, b = hash(i, j)
				local x, z = (i + (a - 0.5) * 0.8) * STEP, (j + (b - 0.5) * 0.8) * STEP
				-- (thinner towards the edge)
				local least = if spec.wooded then b * 0.999 else 0.04 + 0.25 * b * b
				if woodDepth(x, z) > least and not wet(x, z) and toRoad(x, z) > 6 then
					add(x, z, 0.8 + 0.6 * a)
				end
			end
		end
		for k, c in spec.copses do
			for n = 1, c[3] do
				local a, b = hash(k * 7 + n, n * 3 - k)
				local x, z = c[1] + (a - 0.5) * 44, c[2] + (b - 0.5) * 36
				if free(x, z) then
					add(x, z, 0.85 + 0.45 * b)
				end
			end
		end
		-- Hedgerow trees grow in the hedge itself, so they are in nobody's way.
		for k, l in spec.lines do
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
		local o = spec.orchard
		if o then
			for x = o.x1, o.x2, o.step do
				for z = o.z1, o.z2, o.step do
					if toRoad(x, z) > 6 then
						add(x, z, 0.5, 2)
					end
				end
			end
		end
		return MapTools.mirrored(south, {}, function(t: Tree): Tree
			return { x = t.x, z = -t.z, s = t.s, look = t.look }
		end)
	end
	map.TREES = table.freeze(plant())

	--[[
	Bushes, ferns, long grass, flowers and stones: for the eye only. Nobody bumps into them, they hide
	nobody and the battle never reads them.
]]
	local function grow(): { Plant }
		local south: { Plant } = {}
		local function add(kind: any, x: number, z: number, s: number, turn: number)
			if spec.plants and spec.plants[kind] ~= nil then
				kind = spec.plants[kind]
				if not kind then
					return
				end
			end
			if MapTools.inFields(spec.crops, x, z) then
				return
			end
			if z < -3 and not wet(x, z) and toRoad(x, z) > 3 and not built(x, z, 2) and map.dirt(x, z) == 0 then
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
		for k, l in spec.lines do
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
		for k, c in spec.copses do
			for n = 1, 4 do
				local a, b = hash(k * 13 + n, n * 5 + k)
				add(if n < 3 then "bush" else "fern", c[1] + (a - 0.5) * 50, c[2] + (b - 0.5) * 42, 0.8 + 0.4 * a, b)
			end
		end
		-- Cottage gardens, behind the village's houses.
		for _, b in spec.buildings do
			if spec.gardens(b) then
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
		for _, f in spec.crops or {} do
			for x = f.x1 + 7.5, f.x2 - 7.5, 15 do
				for z = f.z1 + 7.5, f.z2 - 7.5, 15 do
					table.insert(south, { kind = "wheat", x = x, z = z, s = 1, turn = 0 } :: Plant)
				end
			end
		end
		return MapTools.mirrored(south, {}, function(p: Plant): Plant
			return { kind = p.kind, x = p.x, z = -p.z, s = p.s, turn = -p.turn }
		end)
	end
	map.FOLIAGE = table.freeze(grow())

	-- Round things men walk round (Steer): the trunks, the flagpoles' steps and the well.
	map.POLE_RADIUS = 2
	function map.obstacles(): { { x: number, z: number, r: number } }
		local out = {}
		for _, t in map.TREES do
			table.insert(out, { x = t.x, z = t.z, r = 1.1 * t.s })
		end
		for _, n in map.NODES :: { any } do
			table.insert(out, { x = n.x, z = n.z, r = map.POLE_RADIUS })
		end
		if map.WELL then
			table.insert(out, { x = map.WELL.x, z = map.WELL.z, r = map.WELL.r })
		end
		return out
	end

	-- Heights, terrain and cover on 10-stud cells. A new one each call: the battle owns it.
	function map.grid(): Grid.Grid
		local n = HALF * 2 / CELL
		local terrain = spec.terrain
		local grid = Grid.new(n, n, CELL, -HALF, -HALF)
		Grid.setHeights(grid, map.height)
		for j = 0, n - 1 do
			for i = 0, n - 1 do
				local x, z = Grid.cellCenter(grid, i, j)
				local ground = if terrain then terrain(x, z) else nil
				if ground then
					Grid.setCell(grid, i, j, ground)
				elseif toRoad(x, z) < 0 then
					Grid.setCell(grid, i, j, "road")
				elseif woodDepth(x, z) > 0 then
					Grid.setCell(grid, i, j, "wood", "woods")
				end
			end
		end
		for _, l in map.LINES :: { Line } do
			local cover: Grid.CoverType = if l.kind == "wall"
				then "wall"
				elseif l.kind == "earthwork" then "earthwork"
				else "hedge"
			local length = math.max(math.abs(l.x2 - l.x1), math.abs(l.z2 - l.z1))
			for k = 0, length / CELL - 1 do
				local t = (k + 0.5) * CELL / length
				local i, j = Grid.cellAt(grid, l.x1 + (l.x2 - l.x1) * t, l.z1 + (l.z2 - l.z1) * t)
				if i and j then
					Grid.setCell(grid, i, j, nil, cover, l.out)
				end
			end
		end
		for _, b in map.BUILDINGS :: { Building } do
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
end

return MapTools
