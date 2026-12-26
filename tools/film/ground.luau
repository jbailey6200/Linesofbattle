--!strict
--[[
	A map for the film tool: its ground (heights and what covers it, 4 studs apart, as MapService writes the
	terrain), its water and every part of its houses, lines, bridges and trees (Maps/BuildingKit).
	    lune run tools/film/ground Rivercross <out.json>
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local name, out = process.args[1], process.args[2]
local map = (require :: any)(`../../src/shared/Maps/{name}`)
local BuildingKit = require("../../src/shared/Maps/BuildingKit") :: any

local STEP = 4
local n = map.HALF * 2 // STEP + 1
local heights, covers, water = table.create(n * n, 0), table.create(n * n, 0), table.create(n * n, 0)
local COVERS = { "Grass", "Ground" }
local function cover(c: string): number
	local k = table.find(COVERS, c)
	if k == nil then
		table.insert(COVERS, c)
		k = #COVERS
	end
	return (k :: number) - 1
end
local ground = map.ground or map.height
local theme = map.THEME or {}
for k = 0, n - 1 do
	for i = 0, n - 1 do
		local x, z = -map.HALF + i * STEP, -map.HALF + k * STEP
		local at = k * n + i + 1
		heights[at] = math.round(ground(x, z) * 100) / 100
		local other = if map.surface then map.surface(x, z) else nil
		covers[at] = cover(other or (if map.dirt(x, z) > 0.5 then "Ground" else theme.top or "Grass"))
		water[at] = if map.WATER and map.inRiver(x, z) then 1 else 0
	end
end
local parts = BuildingKit.map(map)
for _, t in map.TREES do
	for _, p in BuildingKit.tree(t, map.height(t.x, t.z)) do
		p.name = "Tree"
		table.insert(parts, p)
	end
end
for _, t in map.FOLIAGE or {} do
	for _, p in BuildingKit.plant(t, map.height(t.x, t.z)) do
		p.name = "Plant"
		table.insert(parts, p)
	end
end
fs.writeFile(
	out,
	serde.encode("json", {
		name = name,
		half = map.HALF,
		step = STEP,
		n = n,
		heights = heights,
		covers = covers,
		names = COVERS,
		water = water,
		level = map.WATER,
		theme = theme,
		parts = parts,
	})
)
print(name, n, #parts, "parts")
