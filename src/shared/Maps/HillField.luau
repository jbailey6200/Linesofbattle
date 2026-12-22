--!strict
--[[
	HillField: the first real ground (Jeremy Dec 21, the one-scene build). One gentle grassy hill
	where the player's regiment stands (side 1, around z = -110), a shallow fold, then rolling grass
	to the enemy at z = +110. Pure Luau: the server builds Terrain from it (MapService) and clients
	stand soldiers on it (RegimentView), so both agree without raycasts.
	The Sim still fights on flat rules (no height, no line-of-sight over the crest); only the
	drawing follows this ground.
]]

local HillField = {}

HillField.HALF = 520 -- terrain covers ±HALF studs on x and z
HillField.HILL = { x = 0, z = -150, height = 11, radius = 110 }

-- A few trees on the hill's flanks and in the distance (x, z, scale).
HillField.TREES = table.freeze({
	{ x = -95, z = -175, s = 1.1 },
	{ x = -112, z = -150, s = 0.9 },
	{ x = 98, z = -185, s = 1.0 },
	{ x = 120, z = -140, s = 1.2 },
	{ x = 60, z = -250, s = 1.0 },
	{ x = -40, z = -265, s = 1.15 },
	{ x = -230, z = 40, s = 1.2 },
	{ x = -255, z = 70, s = 1.0 },
	{ x = 240, z = 20, s = 1.1 },
	{ x = 270, z = 210, s = 1.3 },
	{ x = -180, z = 300, s = 1.2 },
	{ x = 30, z = 360, s = 1.0 },
})

-- The tree trunks as round obstacles men walk round (Steer, item 11): a trunk is 2.2 × s wide.
function HillField.obstacles(): { { x: number, z: number, r: number } }
	local out = {}
	for _, t in HillField.TREES do
		table.insert(out, { x = t.x, z = t.z, r = 1.1 * t.s })
	end
	return out
end

-- Ground height (studs) at world (x, z): the hill plus a gentle roll, 0 at the battle's middle.
function HillField.height(x: number, z: number): number
	local h = HillField.HILL
	local dx, dz = x - h.x, z - h.z
	local hill = h.height * math.exp(-(dx * dx + dz * dz) / (2 * h.radius * h.radius))
	local roll = 1.6 * math.sin(x / 73 + 0.4) * math.cos(z / 91) + 1.0 * math.sin((x + z) / 47)
	-- Keep the fighting ground between the lines nearly flat.
	local flat = math.clamp((math.abs(z) - 40) / 120, 0, 1)
	return hill + roll * (0.35 + 0.65 * flat)
end

-- Each side's camps (Jeremy Dec 22: a few a side, far enough from the fighting that nobody is shot
-- as he forms up): where a wiped-out regiment comes back. Side 1 in the south, side 2 in the north.
HillField.CAMPS = table.freeze({
	table.freeze({
		{ x = 0, z = -420, facing = 0 },
		{ x = -260, z = -400, facing = 0 },
		{ x = 260, z = -400, facing = 0 },
	}),
	table.freeze({
		{ x = 0, z = 420, facing = math.pi },
		{ x = 260, z = 400, facing = math.pi },
		{ x = -260, z = 400, facing = math.pi },
	}),
})

-- Bare earth patches (worn ground) and the track, as a 0..1 share at (x, z).
function HillField.dirt(x: number, z: number): number
	local road = math.abs(x - 40 * math.sin(z / 160) - 150) < 7 -- a track running north-south
	if road then
		return 1
	end
	local n = math.sin(x / 23) * math.cos(z / 29) + math.sin((x - z) / 37)
	return if n > 1.45 then 1 else 0
end

return HillField
