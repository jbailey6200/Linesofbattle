--!strict
--[[
	Collisions (bible 7.3): friendly regiments push apart when their footprint boxes overlap, fully
	every tick, so they never pass through each other. Enemy regiments are not pushed apart: touching
	enemies are in melee (Melee.luau, 7B.11) and hold each other there. Boxes are the footprints from Targeting;
	overlap uses the separating-axis test on the two boxes' four axes and pushes along the shallowest.
	A battery in action (a mortar always) never moves: whoever walks into it takes the whole push
	(two of them share it), and one on the march slides along the guns and so round them (goRound).
	Pairs are handled in id order, so the result is deterministic.
]]

local Battery = require("./Battery")
local LineOfSight = require("./LineOfSight")
local Path = require("./Path")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState
type Box = LineOfSight.Box

local Collisions = {}

local function axes(b: Box): { { number } }
	local s, c = math.sin(b.facing), math.cos(b.facing)
	return { { c, -s }, { s, c } } -- right, forward
end

local function radius(b: Box, ax: number, az: number): number
	local s, c = math.sin(b.facing), math.cos(b.facing)
	return b.halfWidth * math.abs(c * ax - s * az) + b.halfDepth * math.abs(s * ax + c * az)
end

--[[
	Penetration of two boxes: (depth, axisX, axisZ) with the axis pointing from a to b, or depth <= 0
	when they don't overlap.
]]
function Collisions.overlap(a: Box, b: Box): (number, number, number)
	local dx, dz = b.cx - a.cx, b.cz - a.cz
	local best, bx, bz = math.huge, 0, 0
	for _, list in { axes(a), axes(b) } do
		for _, axis in list do
			local ax, az = axis[1], axis[2]
			local dist = dx * ax + dz * az
			local depth = radius(a, ax, az) + radius(b, ax, az) - math.abs(dist)
			if depth <= 0 then
				return 0, 0, 0
			end
			if depth < best then
				local sign = if dist >= 0 then 1 else -1
				best, bx, bz = depth, ax * sign, az * sign
			end
		end
	end
	return best, bx, bz
end

local function active(r: Regiment): boolean
	return r.moraleState ~= "Spent" and RegimentSim.isAlive(r)
end

-- Guns off their limbers: they stay where they were put.
local function planted(r: Regiment): boolean
	return r.role == "Artillery" and r.formation ~= Battery.LIMBERED
end

--[[
	A marching regiment that walks into its own side's guns goes round them: along their front or flank, toward the
	end it is nearer (dead behind the middle: its left, always the same). Without this it was set back as fast as it
	walked, and stood behind them for the rest of the battle (Dec 25, the Ridge deathmatch). (nx, nz) points
	from the guns to it.
]]
local function goRound(state: BattleState, r: Regiment, guns: Regiment, nx: number, nz: number, dt: number)
	local move = r.move
	if move == nil or move.wait ~= nil then
		return
	end
	local hx, hz = move.x - r.x, move.z - r.z
	if hx * nx + hz * nz >= 0 then
		return -- walking away from them already
	end
	local tx, tz = -nz, nx
	local box = Targeting.footprint(guns)
	if (r.x - box.cx) * tx + (r.z - box.cz) * tz < 0 then
		tx, tz = -tx, -tz
	end
	local step = math.max(r.pace or 0, 4) * dt
	local x, z = r.x + tx * step, r.z + tz * step
	if state.grid == nil or Path.passableAt(state.grid, x, z, state.balance) then
		r.x, r.z = x, z
	end
end

function Collisions.resolve(state: BattleState, dt: number)
	local balance = state.balance
	local regiments = state.regiments
	local soft = math.min(1, balance.collision.springPerSec * dt)
	for i = 1, #regiments do
		local a = regiments[i]
		if active(a) then
			for j = i + 1, #regiments do
				local b = regiments[j]
				-- Light infantry in Loose and friends pass through each other (7B.13, Jeremy Dec 23).
				local passes = a.formation == "Loose" or b.formation == "Loose"
				if active(b) and a.side == b.side and a.brawl == nil and b.brawl == nil and not passes then
					local depth, nx, nz = Collisions.overlap(Targeting.footprint(a), Targeting.footprint(b))
					if depth > 0 then
						local friends = a.side == b.side
						local share = if friends and balance.collision.friendlyHard then 1 else soft
						local push = depth * share
						local aStays, bStays = planted(a), planted(b)
						local mine = if aStays == bStays then 0.5 elseif aStays then 0 else 1
						a.x -= nx * push * mine
						a.z -= nz * push * mine
						b.x += nx * push * (1 - mine)
						b.z += nz * push * (1 - mine)
						if aStays and not bStays then
							goRound(state, b, a, nx, nz, dt)
						elseif bStays and not aStays then
							goRound(state, a, b, -nx, -nz, dt)
						end
					end
				end
			end
		end
	end
end

return Collisions
