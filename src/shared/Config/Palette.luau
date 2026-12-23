--!strict
--[[
	Palette (bible 9B.2, docs/lobby-panels.md "Unit designer"): the 24 period dyes, fixed indices 1 to 24
	(append-only: a saved look stores the index). 12 are free; the others are sold as dyes (Catalog
	"dye_<n>", Config/Economy DYE_PRICE). `family` is the colour family the flag blocklist matches on, so
	two reds are treated alike.
	Pure data: runs in Lune and in Roblox (colours are plain RGB triples, not Color3).
]]

export type Dye = { name: string, rgb: { number }, free: boolean, family: string }

local DYES: { Dye } = {
	{ name = "Madder red", rgb = { 176, 34, 38 }, free = true, family = "red" },
	{ name = "Scarlet", rgb = { 204, 48, 36 }, free = true, family = "red" },
	{ name = "Crimson", rgb = { 140, 24, 44 }, free = false, family = "red" },
	{ name = "Brick", rgb = { 152, 72, 48 }, free = false, family = "red" },
	{ name = "Orange", rgb = { 204, 112, 40 }, free = false, family = "orange" },
	{ name = "Buff", rgb = { 214, 182, 122 }, free = true, family = "yellow" },
	{ name = "Yellow", rgb = { 222, 182, 52 }, free = true, family = "yellow" },
	{ name = "Primrose", rgb = { 232, 220, 152 }, free = false, family = "yellow" },
	{ name = "Dark green", rgb = { 40, 74, 46 }, free = true, family = "green" },
	{ name = "Rifle green", rgb = { 30, 58, 40 }, free = true, family = "green" },
	{ name = "Grass green", rgb = { 72, 132, 62 }, free = false, family = "green" },
	{ name = "Sea green", rgb = { 50, 130, 112 }, free = false, family = "green" },
	{ name = "Sky blue", rgb = { 110, 162, 212 }, free = false, family = "blue" },
	{ name = "Royal blue", rgb = { 40, 72, 172 }, free = false, family = "blue" },
	{ name = "Dark blue", rgb = { 44, 60, 122 }, free = true, family = "blue" },
	{ name = "Prussian blue", rgb = { 30, 60, 92 }, free = true, family = "blue" },
	{ name = "Purple", rgb = { 100, 60, 132 }, free = false, family = "purple" },
	{ name = "Pink", rgb = { 212, 132, 152 }, free = false, family = "pink" },
	{ name = "White", rgb = { 236, 234, 226 }, free = true, family = "white" },
	{ name = "Off-white", rgb = { 220, 214, 196 }, free = true, family = "white" },
	{ name = "Grey", rgb = { 130, 132, 134 }, free = true, family = "grey" },
	{ name = "Brown", rgb = { 92, 62, 40 }, free = false, family = "brown" },
	{ name = "Black", rgb = { 34, 34, 37 }, free = true, family = "black" },
	{ name = "Drab", rgb = { 130, 118, 80 }, free = false, family = "brown" },
}

for _, d in DYES do
	table.freeze(d.rgb)
	table.freeze(d)
end

local Palette = {}

Palette.COUNT = #DYES
Palette.DYES = table.freeze(DYES)

-- Is n a palette index (a whole number 1..24)?
function Palette.valid(n: any): boolean
	return type(n) == "number" and n == math.floor(n) and n >= 1 and n <= #DYES
end

function Palette.get(n: number): Dye?
	return DYES[n]
end

function Palette.family(n: number): string
	local d = DYES[n]
	return if d then d.family else ""
end

-- The Catalog id of a dye ("dye_14").
function Palette.itemId(n: number): string
	return `dye_{n}`
end

return table.freeze(Palette)
