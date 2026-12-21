--!strict
--[[
	Vec2
	The plain 2D vector the Sim uses (x along the ground, z depth). A plain table, not Roblox Vector2,
	so the same code runs in Lune and in Roblox. Sim modules require it as `require("./Vec2")`.
]]

export type Vec2 = { x: number, z: number }

local Vec2 = {}

function Vec2.new(x: number, z: number): Vec2
	return { x = x, z = z }
end

function Vec2.distance(a: Vec2, b: Vec2): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

return table.freeze(Vec2)
