--!strict
--[[
	SpawnZone: spawn protection (Jeremy Dec 25: "a wider circular border around all camps that enemies can't walk
	or shoot thru. Gives an error 'spawn protection' so they can go back and refill at a standard rate").
	- Every camp has a circle of RADIUS studs. No enemy regiment or man gets into it: marches go round it
	  (SpawnZone.grid), an order into it ends at its edge, and whoever is pushed in is set back outside (hold).
	- A regiment whose middle is inside one of its own circles is sheltered: nobody can shoot, bomb or charge it, and it
	  can't shoot out either. It gets its fresh men there (Respawn.REFILL). Charging out ends the shelter at once.
	- No aimed fire crosses a circle (Visibility); bombs and shells fly over it and hurt nobody sheltered inside.
	- In a deathmatch (state.shelterSeconds) the shelter lapses for a regiment that has stood whole in its circles that
	  long, until it has been outside them: the side ahead could sit there until the clock ran out (Dec 25). Enemies
	  still can't walk in, but they may shoot it from the edge, and it may shoot back.
	Every match has them (BattleMode), and every campaign battle (Scenario).
	Pure: the clients draw the circles and say "spawn protection" from the same functions (say, read).
]]

local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Visibility = require("./Visibility")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local SpawnZone = {}

SpawnZone.RADIUS = 110 -- studs: every point's own circle, on every map and in every campaign battle, stays clear of it
SpawnZone.EDGE = 15 -- studs outside the circle where a march into it ends
SpawnZone.LINGER = 45 -- seconds a whole regiment stays sheltered in a deathmatch
SpawnZone.NEAR = 45 -- studs from the end of its march: a regiment held off the circle this near it halts there

-- The camp in this list whose circle (x, z) is in, or nil.
function SpawnZone.at(camps: { any }?, radius: number, x: number, z: number): any
	for _, c in camps or {} do
		if RegimentSim.distance(c.x, c.z, x, z) < radius then
			return c
		end
	end
	return nil
end

-- The nearest place to (x, z) that lies at least `gap` studs outside these circles.
function SpawnZone.outside(camps: { any }?, radius: number, x: number, z: number, gap: number): (number, number)
	local c = SpawnZone.at(camps, radius + gap, x, z)
	if c == nil then
		return x, z
	end
	local dx, dz = x - c.x, z - c.z
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 1 then
		dx, dz, d = 0, if c.z > 0 then -1 else 1, 1 -- (its very middle: toward the field)
	end
	local k = (radius + gap) / d
	return c.x + dx * k, c.z + dz * k
end

-- The circles in one line for the clients (the workspace attribute "SpawnZone"): "110;1,0,-530;2,0,530"; nil: none.
function SpawnZone.say(state: BattleState): string?
	if state.spawnZone == nil or state.camps == nil then
		return nil
	end
	local parts = { tostring(state.spawnZone) }
	for side = 1, 2 do
		for _, c in state.camps[side] or {} do
			table.insert(parts, `{side},{c.x},{c.z}`)
		end
	end
	return table.concat(parts, ";")
end

export type Zones = { radius: number, camps: { { { x: number, z: number } } } }

function SpawnZone.read(text: any): Zones?
	if type(text) ~= "string" then
		return nil
	end
	local parts = string.split(text, ";")
	local radius = tonumber(parts[1])
	if radius == nil then
		return nil
	end
	local camps: { { { x: number, z: number } } } = { {}, {} }
	for i = 2, #parts do
		local v = string.split(parts[i], ",")
		local side, x, z = tonumber(v[1]), tonumber(v[2]), tonumber(v[3])
		if side and x and z and camps[side] then
			table.insert(camps[side], { x = x, z = z })
		end
	end
	return { radius = radius, camps = camps }
end

-- The camps whose circles this side may not enter.
local function enemyCamps(state: BattleState, side: number): { any }?
	return if state.spawnZone and state.camps then state.camps[3 - side] else nil
end

-- Where a march of this side to (x, z) ends: there, or at the edge of the circle it is in.
function SpawnZone.goal(state: BattleState, side: number, x: number, z: number): (number, number)
	return SpawnZone.outside(enemyCamps(state, side), state.spawnZone or 0, x, z, SpawnZone.EDGE)
end

-- The ground as this side may walk it: the enemy's circles are solid.
function SpawnZone.grid(state: BattleState, side: number): any
	local grid = state.grid
	local camps = enemyCamps(state, side)
	if grid == nil or camps == nil then
		return grid
	end
	local grids = state.sideGrids or {}
	state.sideGrids = grids
	if grids[side] == nil then
		local own = table.clone(grid)
		own.terrain = table.clone(grid.terrain)
		local radius = state.spawnZone :: number
		for j = 0, grid.rows - 1 do
			for i = 0, grid.cols - 1 do
				local x, z = grid.originX + (i + 0.5) * grid.cell, grid.originZ + (j + 0.5) * grid.cell
				if SpawnZone.at(camps, radius, x, z) then
					own.terrain[j * grid.cols + i + 1] = "building"
				end
			end
		end
		grids[side] = own
	end
	return grids[side]
end

-- Every tick, and before the first: who is sheltered.
function SpawnZone.mark(state: BattleState)
	local radius = state.spawnZone
	if radius == nil or state.camps == nil then
		return
	end
	for _, r in state.regiments do
		local x, z = RegimentSim.center(r)
		local inside = SpawnZone.at(state.camps[r.side], radius, x, z) ~= nil
		local limit = state.shelterSeconds
		if not inside or r.goneAt ~= nil then
			r.wholeSince, r.lapsed = nil, nil
		elseif limit then
			if r.strength < r.startingStrength and not r.lapsed then
				r.wholeSince = nil -- (still filling up)
			else
				r.wholeSince = r.wholeSince or state.time
				r.lapsed = r.lapsed or state.time - (r.wholeSince :: number) >= limit or nil
			end
		end
		local safe = inside and r.charge == nil and r.brawl == nil and not r.lapsed
		r.sheltered = safe or nil
	end
end

-- Every tick, after everyone has moved: no enemy stands in a circle.
function SpawnZone.hold(state: BattleState)
	local radius = state.spawnZone
	if radius == nil then
		return
	end
	for _, r in state.regiments do
		if r.goneAt ~= nil or not RegimentSim.isAlive(r) then
			continue
		end
		for _, c in enemyCamps(state, r.side) or {} do
			if RegimentSim.distance(r.x, r.z, c.x, c.z) > radius + 100 then
				continue
			end
			if r.brawl == nil then
				-- The point of its block nearest the camp has to be outside.
				local box = Visibility.footprint(r)
				local rx, rz = RegimentSim.right(box.facing)
				local fx, fz = RegimentSim.forward(box.facing)
				local dx, dz = c.x - box.cx, c.z - box.cz
				local u = math.clamp(dx * rx + dz * rz, -box.halfWidth, box.halfWidth)
				local v = math.clamp(dx * fx + dz * fz, -box.halfDepth, box.halfDepth)
				local px, pz = box.cx + rx * u + fx * v, box.cz + rz * u + fz * v
				if RegimentSim.distance(px, pz, c.x, c.z) < radius then
					local ox, oz = SpawnZone.outside({ c }, radius, px, pz, 0)
					r.x += ox - px
					r.z += oz - pz
					local move = r.move
					if move and RegimentSim.distance(r.x, r.z, move.x, move.z) <= SpawnZone.NEAR then
						r.move, r.path, r.pace, r.marching = nil, nil, 0, false
					end
				end
			end
			for _, m in r.men or {} do
				if RegimentSim.distance(m.x, m.z, c.x, c.z) < radius then
					m.x, m.z = SpawnZone.outside({ c }, radius, m.x, m.z, 0)
				end
			end
		end
	end
	SpawnZone.mark(state)
end

-- Of these men of `target`, those a ball can reach: nobody of a sheltered regiment, nor one who stands inside his
-- side's circle while the rest of his regiment is outside.
function SpawnZone.exposed(state: BattleState, target: Regiment, victims: { number }): { number }
	local radius = state.spawnZone
	if radius == nil or state.camps == nil or #victims == 0 then
		return victims
	elseif target.sheltered then
		return {}
	elseif target.lapsed or target.men == nil or target.brawl ~= nil or target.charge ~= nil then
		return victims
	end
	local out: { number } = {}
	for _, slot in victims do
		local m = target.men[slot]
		if m == nil or SpawnZone.at(state.camps[target.side], radius, m.x, m.z) == nil then
			table.insert(out, slot)
		end
	end
	return out
end

return SpawnZone
