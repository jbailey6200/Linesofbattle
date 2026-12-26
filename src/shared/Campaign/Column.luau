--!strict
--[[
	Column: who is where on a road at a moment (Config/SceneCasts, Render/SceneCast): the army's wagons, wounded
	and townspeople going away behind the battle, and anything else that follows a path in a scene. Pure.
]]

local Column = {}

export type Path = { points: { { number } }, from: { number }, long: number }

Column.BEND = 7 -- studs either side of a corner that are walked as a curve

function Column.path(points: { { number } }): Path
	local from, long = { 0 }, 0
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		long += math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		from[i] = long
	end
	return { points = points, from = from, long = long }
end

local function on(p: Path, d: number): (number, number)
	local n = #p.points
	for i = 2, n do
		if d <= p.from[i] or i == n then
			local a, b = p.points[i - 1], p.points[i]
			local u = (d - p.from[i - 1]) / math.max(p.from[i] - p.from[i - 1], 1e-6)
			if i > 2 then
				u = math.max(u, 0)
			end
			return a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u
		end
	end
	return p.points[1][1], p.points[1][2]
end

-- d studs along it: where, and the way it goes there (radians, 0 = +z). side: studs to the right of its middle.
function Column.at(p: Path, d: number, side: number?): (number, number, number)
	local ax, az = on(p, d - Column.BEND)
	local bx, bz = on(p, d + Column.BEND)
	local x, z = on(p, d)
	local yaw = math.atan2(bx - ax, bz - az)
	x, z = (x * 2 + ax + bx) / 4, (z * 2 + az + bz) / 4
	local s = side or 0
	-- (to the right of +z is -x)
	return x - math.cos(yaw) * s, z + math.sin(yaw) * s, yaw
end

--[[
	How far along the path unit k of a column is, t seconds after the start; nil: not on the road.
	They come round again until `till`: whoever has gone off its end by then doesn't come back.
	start: studs the first of them has gone at t = 0; units: { back: studs behind the first, pace: times the
	column's speed }; every: studs from one coming of a unit to its next.
]]
export type Spec = {
	speed: number,
	start: number,
	every: number,
	till: number,
	units: { { back: number, pace: number? } },
}
function Column.along(spec: any, p: Path, k: number, t: number): number?
	local u = spec.units[k]
	local speed = spec.speed * (u.pace or 1)
	local d = spec.start - u.back + speed * t
	local round = math.max(spec.every, p.long + 1)
	local turns = math.floor(d / round)
	if turns > 0 and t - (d - turns * round) / speed > spec.till then
		return nil
	end
	if d < 0 then
		return nil
	end
	d -= turns * round
	return if d <= p.long then d else nil
end

return Column
