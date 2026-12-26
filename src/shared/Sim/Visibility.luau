--!strict
--[[
	Visibility (bible 7B.3, 7B.23): line of sight between regiments with the 1 s cache, friendly
	footprints that block fire, per-man partial defilade, and ground heights. Split from Targeting.
]]

local Formations = require("./Formations")
local Grid = require("./Grid")
local LineOfSight = require("./LineOfSight")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Visibility = {}

-- The regiment's footprint on the ground (for friendly regiments blocking fire).
function Visibility.footprint(r: Regiment): LineOfSight.Box
	local layout = RegimentSim.layout(r)
	local maxX, maxZ = 0, 0
	for i = 1, #r.alive do
		local p = layout[i]
		if p then
			maxX = math.max(maxX, math.abs(p.x))
			maxZ = math.max(maxZ, p.z)
		end
	end
	local halfDepth = maxZ / 2 + 1
	local fx, fz = RegimentSim.forward(r.facing)
	return {
		cx = r.x - fx * (halfDepth - 1),
		cz = r.z - fz * (halfDepth - 1),
		halfWidth = maxX + Formations.FILE_SPACING * r.spacing / 2, -- (Loose: its men stand in this much)
		halfDepth = halfDepth,
		facing = r.facing,
	}
end

local function groundAt(state: BattleState, x: number, z: number): number
	return if state.grid then Grid.heightAt(state.grid, x, z) else 0
end

-- Does the line from (x, z) to b's middle cross a camp's circle that neither end is in (SpawnZone)?
local function across(state: BattleState, x: number, z: number, b: Regiment): boolean
	local radius = state.spawnZone
	if radius == nil or state.camps == nil then
		return false
	end
	local cx, cz = RegimentSim.center(b)
	local dx, dz = cx - x, cz - z
	local long = math.max(dx * dx + dz * dz, 1e-6)
	for _, camps in state.camps do
		for _, c in camps do
			local t = ((c.x - x) * dx + (c.z - z) * dz) / long
			if
				t > 0
				and t < 1
				and RegimentSim.distance(c.x, c.z, x + dx * t, z + dz * t) < radius
				and RegimentSim.distance(c.x, c.z, x, z) >= radius
				and RegimentSim.distance(c.x, c.z, cx, cz) >= radius
			then
				return true
			end
		end
	end
	return false
end

--[[
	Line of sight from a point of regiment a (its front center, or a gun) to b's center, cached for 1 s
	per (a, point, b). Returns the result, what blocked it and the crest distance (LineOfSight.detail).
]]
function Visibility.sightFrom(
	state: BattleState,
	a: Regiment,
	fromX: number,
	fromZ: number,
	pointKey: string,
	b: Regiment
): (LineOfSight.Result, LineOfSight.Reason, number)
	local key = `{a.id}:{pointKey}:{b.id}`
	local cached = state.losCache[key]
	local balance = state.balance
	if cached and state.time - cached.at < balance.los.cacheSeconds then
		return cached.result :: LineOfSight.Result, (cached :: any).reason, (cached :: any).crest
	end
	if across(state, fromX, fromZ, b) then
		state.losCache[key] = { result = "blocked", at = state.time, reason = "friend", crest = 0 } :: any
		return "blocked", "friend", 0
	end
	local blockers: { LineOfSight.Box } = {}
	local myGround = groundAt(state, fromX, fromZ)
	for _, f in state.regiments do
		-- Skirmishers in Loose never block a friend's fire (7B.13): it goes through their gaps.
		if f ~= a and f.side == a.side and f.formation ~= "Loose" and RegimentSim.isAlive(f) then
			local over = a.role == "Artillery"
				and myGround - groundAt(state, f.x, f.z) >= balance.los.gunOverFriendHeight
			if not over then
				table.insert(blockers, Visibility.footprint(f))
			end
		end
	end
	local cx, cz = RegimentSim.center(b)
	local result, reason, crest = LineOfSight.detail(
		state.grid,
		fromX,
		fromZ,
		balance.los.eye[a.role],
		cx,
		cz,
		balance.los.eye[b.role],
		balance,
		blockers
	)
	state.losCache[key] = { result = result, at = state.time, reason = reason, crest = crest } :: any
	return result, reason, crest
end

-- Line of sight from a's front center to b's center.
function Visibility.sight(state: BattleState, a: Regiment, b: Regiment): LineOfSight.Result
	local result = Visibility.sightFrom(state, a, a.x, a.z, "front", b)
	return result
end

-- Can regiment a see b at all? As sight, but friends in the way only stop fire, not eyes. Cached the same.
function Visibility.sees(state: BattleState, a: Regiment, b: Regiment): boolean
	local key = `{a.id}:eyes:{b.id}`
	local balance = state.balance
	local cached = state.losCache[key]
	if cached and state.time - cached.at < balance.los.cacheSeconds then
		return cached.result ~= "blocked"
	end
	local cx, cz = RegimentSim.center(b)
	local eye = balance.los.eye
	local result, reason, crest =
		LineOfSight.detail(state.grid, a.x, a.z, eye[a.role], cx, cz, eye[b.role], balance, nil)
	state.losCache[key] = { result = result, at = state.time, reason = reason, crest = crest } :: any
	return result ~= "blocked"
end

--[[
	Who spots enemy e for regiment r (Jeremy Dec 25, mortars: "spotted by friendly units"): "own" if r sees it
	itself, "friend" if another regiment of its side with men left does, nil if nobody can.
]]
function Visibility.spotted(state: BattleState, r: Regiment, e: Regiment): ("own" | "friend")?
	if Visibility.sees(state, r, e) then
		return "own"
	end
	for _, f in state.regiments do
		if f ~= r and f.side == r.side and RegimentSim.isAlive(f) and Visibility.sees(state, f, e) then
			return "friend"
		end
	end
	return nil
end

-- Ground height at a point (0 without a grid).
function Visibility.ground(state: BattleState, x: number, z: number): number
	return groundAt(state, x, z)
end

--[[
	Share of the target's front-rank men (every 4th file) whose own sight line from the shooter is
	only partial or blocked (7B.23 partial defilade). Not cached: it runs once per volley.
]]
function Visibility.partialShare(state: BattleState, a: Regiment, b: Regiment): number
	if state.grid == nil then
		return 0
	end
	local balance = state.balance
	local layout = RegimentSim.layout(b)
	local positions = RegimentSim.worldPositions(b)
	local checked, hidden = 0, 0
	local file = 0
	for i = 1, b.startingStrength do
		local p = layout[i]
		if p and p.z == 0 then
			file += 1
			if file % 4 == 1 then
				local w = positions[i]
				local result = LineOfSight.check(
					state.grid,
					a.x,
					a.z,
					balance.los.eye[a.role],
					w.x,
					w.z,
					balance.los.eye[b.role],
					balance
				)
				checked += 1
				if result ~= "clear" then
					hidden += 1
				end
			end
		end
	end
	return if checked > 0 then hidden / checked else 0
end

return Visibility
