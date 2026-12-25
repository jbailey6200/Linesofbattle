--!strict
--[[
	GunTrain: a limbered gun on the road (Jeremy Dec 24: "they move weird"). The battery's spot moves and
	turns as one stiff block, which dragged horses, limber and gun sideways. Here each is pulled by the one
	ahead: the leaders by a point ahead of them, the wheelers by the leaders, the limber by the wheelers and
	the gun by the limber's pintle, so each only ever goes the way it points. Standing, they draw up onto
	the places the drill (GunDrill) has for them. Pure, so Lune tests it.
]]
local GunDrill = require("./GunDrill")

local GunTrain = {}

-- yaw in the world, radians, 0 = +Z; slack: how much further than its length it stands behind the one ahead.
export type Point = { x: number, z: number, yaw: number, slack: number? }
export type Train = {
	leaders: Point, -- the middle of each pair
	wheelers: Point,
	limber: Point, -- axle
	gun: Point, -- axle; its yaw is the way it is pulled
	x: number, -- the battery's own spot last frame
	z: number,
	facing: number,
	weight: number, -- 1 on the road; falls to 0 as the drill takes over
}

GunTrain.AHEAD = 6 -- studs: the point the leaders follow, ahead of their place
GunTrain.DRAW_UP = 5 -- studs/s onto their places once the battery stands
GunTrain.HAND_OVER = 1 -- seconds from the road to the drill's places
local JUMP = 60 -- studs in a frame: put somewhere else

local function ahead(p: Point, far: number): (number, number)
	return p.x + math.sin(p.yaw) * far, p.z + math.cos(p.yaw) * far
end

-- p drawn along to `long_` studs behind (x, z), looking at it, any slack being taken up in half a second.
local function pull(p: Point, x: number, z: number, long_: number, dt: number)
	local slack = (p.slack or 0) * math.max(0, 1 - dt * 5)
	p.slack = slack
	local long = long_ + slack
	local dx, dz = x - p.x, z - p.z
	local d = math.sqrt(dx * dx + dz * dz)
	if d > 1e-3 then
		dx, dz = dx / d, dz / d
		p.yaw = math.atan2(dx, dz)
		p.x, p.z = x - dx * long, z - dz * long
	end
end

local function straight(x: number, z: number, facing: number, behind: number): Train
	local function at(far: number): Point
		return { x = x + math.sin(facing) * far, z = z + math.cos(facing) * far, yaw = facing }
	end
	return {
		leaders = at(behind + GunDrill.LEADERS),
		wheelers = at(behind + GunDrill.WHEELERS),
		limber = at(behind),
		gun = at(0),
		x = x,
		z = z,
		facing = facing,
		weight = 1,
	}
end

--[[
	The train this frame, the gun's spot being (x, z) and the battery facing `facing`. behind: the limber's
	axle to the gun's; pintle: the limber's axle back to its pintle.
]]
function GunTrain.step(
	train: Train?,
	x: number,
	z: number,
	facing: number,
	behind: number,
	pintle: number,
	dt: number
): Train
	if train == nil or train.weight < 1 or math.abs(x - train.x) + math.abs(z - train.z) > JUMP then
		return straight(x, z, facing, behind)
	end
	local turn = math.atan2(math.sin(facing - train.facing), math.cos(facing - train.facing))
	local moved = math.sqrt((x - train.x) ^ 2 + (z - train.z) ^ 2) + math.abs(turn) * behind
	train.x, train.z, train.facing = x, z, facing
	local home = straight(x, z, facing, behind)
	local leadX, leadZ = ahead(home.leaders, GunTrain.AHEAD)
	if moved > dt * 0.5 then
		pull(train.leaders, leadX, leadZ, GunTrain.AHEAD, dt)
		pull(train.wheelers, train.leaders.x, train.leaders.z, GunDrill.LEADERS - GunDrill.WHEELERS, dt)
		pull(train.limber, train.wheelers.x, train.wheelers.z, GunDrill.WHEELERS, dt)
		local px, pz = ahead(train.limber, -pintle)
		pull(train.gun, px, pz, behind - pintle, dt)
	else
		-- Standing: each draws up onto its place.
		for _, name in { "leaders", "wheelers", "limber", "gun" } do
			local p: Point, to: Point = (train :: any)[name], (home :: any)[name]
			local dx, dz = to.x - p.x, to.z - p.z
			local d = math.sqrt(dx * dx + dz * dz)
			local k = if d > 1e-3 then math.min(1, math.min(GunTrain.DRAW_UP, d * 2 + 0.2) * dt / d) else 1
			p.x += dx * k
			p.z += dz * k
			p.yaw += math.atan2(math.sin(to.yaw - p.yaw), math.cos(to.yaw - p.yaw)) * k
		end
		local px, pz = ahead(train.limber, -pintle)
		local function slack(p: Point, x1: number, z1: number, long: number)
			p.slack = math.sqrt((x1 - p.x) ^ 2 + (z1 - p.z) ^ 2) - long
		end
		slack(train.leaders, leadX, leadZ, GunTrain.AHEAD)
		slack(train.wheelers, train.leaders.x, train.leaders.z, GunDrill.LEADERS - GunDrill.WHEELERS)
		slack(train.limber, train.wheelers.x, train.wheelers.z, GunDrill.WHEELERS)
		slack(train.gun, px, pz, behind - pintle)
	end
	return train
end

-- Off the road: the drill has them now; the train's last places fade out of it.
function GunTrain.release(train: Train, dt: number): Train?
	train.weight -= dt / GunTrain.HAND_OVER
	return if train.weight > 0 then train else nil
end

-- (x, z, yaw) as the drill has it, moved over to where the train has it by the train's weight.
function GunTrain.mix(train: Train, x: number, z: number, yaw: number, to: Point): (number, number, number)
	local w = train.weight
	w = w * w * (3 - 2 * w)
	local turn = math.atan2(math.sin(to.yaw - yaw), math.cos(to.yaw - yaw))
	return x + (to.x - x) * w, z + (to.z - z) * w, yaw + turn * w
end

-- A horse of the team (1 near wheeler, 2 off wheeler, 3 near leader, 4 off leader), beside the pole.
function GunTrain.horse(train: Train, i: number): Point
	local p = if i <= 2 then train.wheelers else train.leaders
	-- To the right of the way he goes for the off side; looking along +Z the right is -X.
	local side = if i % 2 == 1 then -GunDrill.TEAM_X else GunDrill.TEAM_X
	return { x = p.x - math.cos(p.yaw) * side, z = p.z + math.sin(p.yaw) * side, yaw = p.yaw }
end

return GunTrain
