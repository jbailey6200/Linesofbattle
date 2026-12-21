--!strict
--[[
	Smoke (bible 7B.6)
	Every volley leaves a cloud: centered 15 studs in front of the firing line, as wide as the line,
	20 studs deep. It lasts 12 s (8 s in wind or rain) and drifts with the wind at 1 stud/s.
	A shot passing through clouds has ×0.85 accuracy per cloud, down to ×0.6. At most 40 clouds at
	once; the oldest goes first. Smoke never blocks sight.
]]

local LineOfSight = require("./LineOfSight")
local SimTypes = require("./SimTypes")

type Balance = SimTypes.Balance

local Smoke = {}

export type Cloud = {
	cx: number,
	cz: number,
	halfWidth: number,
	halfDepth: number,
	facing: number,
	bornAt: number,
	life: number,
}

export type Weather = { windX: number, windZ: number, shortSmoke: boolean }

-- A new cloud in front of a line whose front center is (x, z), facing `facing`, `width` studs wide.
function Smoke.add(
	clouds: { Cloud },
	x: number,
	z: number,
	facing: number,
	width: number,
	now: number,
	weather: Weather?,
	balance: Balance
)
	local s = balance.smoke
	local fx, fz = math.sin(facing), math.cos(facing)
	table.insert(clouds, {
		cx = x + fx * s.ahead,
		cz = z + fz * s.ahead,
		halfWidth = math.max(width, 2) / 2,
		halfDepth = s.depth / 2,
		facing = facing,
		bornAt = now,
		life = if weather and weather.shortSmoke then s.lifeShort else s.life,
	})
	while #clouds > s.maxClouds do
		table.remove(clouds, 1) -- oldest first (clouds are kept in birth order)
	end
end

-- Drift and expire, once per tick.
function Smoke.update(clouds: { Cloud }, dt: number, now: number, weather: Weather?, balance: Balance)
	local wx, wz = 0, 0
	if weather then
		local len = math.sqrt(weather.windX ^ 2 + weather.windZ ^ 2)
		if len > 0 then
			wx, wz = weather.windX / len * balance.smoke.drift, weather.windZ / len * balance.smoke.drift
		end
	end
	local i = 1
	while i <= #clouds do
		local c = clouds[i]
		if now - c.bornAt >= c.life then
			table.remove(clouds, i)
		else
			c.cx += wx * dt
			c.cz += wz * dt
			i += 1
		end
	end
end

-- Accuracy multiplier for a shot from a to b through the clouds.
function Smoke.factor(clouds: { Cloud }, ax: number, az: number, bx: number, bz: number, balance: Balance): number
	local n = 0
	for _, c in clouds do
		if LineOfSight.segmentHitsBox(ax, az, bx, bz, c) then
			n += 1
		end
	end
	return math.max(balance.smoke.perCloud ^ n, balance.smoke.floor)
end

return Smoke
