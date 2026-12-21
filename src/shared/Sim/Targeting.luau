--!strict
--[[
	Targeting (bible 7B.1, 7B.2, 7B.3): who a regiment may shoot, line of sight with a 1 s cache, and
	auto-face.

	Target choice, first pass: keep the current target while it is alive, not Broken or Spent, in
	range, inside the arc and visible; otherwise the nearest such enemy. Assigned targets, charging
	enemies and the 3 s arc grace come with Charge and the HUD.

	Auto-face: when the nearest visible enemy in range is outside the ±35° arc, a standing regiment
	turns toward it at wheel speed, unless it is set to Hold facing or its player gave a facing in the
	last 10 s.
]]

local Arcs = require("./Arcs")
local Formations = require("./Formations")
local Grid = require("./Grid")
local LineOfSight = require("./LineOfSight")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local Targeting = {}

function Targeting.canBeTargeted(target: Regiment): boolean
	return target.moraleState ~= "Broken" and target.moraleState ~= "Spent" and RegimentSim.isAlive(target)
end

-- The regiment's footprint on the ground (for friendly regiments blocking fire).
function Targeting.footprint(r: Regiment): LineOfSight.Box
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
		halfWidth = maxX + Formations.FILE_SPACING / 2,
		halfDepth = halfDepth,
		facing = r.facing,
	}
end

local function groundAt(state: BattleState, x: number, z: number): number
	return if state.grid then Grid.heightAt(state.grid, x, z) else 0
end

-- Line of sight from a's front center to b's center, cached for 1 s per pair.
function Targeting.sight(state: BattleState, a: Regiment, b: Regiment): LineOfSight.Result
	local key = `{a.id}:{b.id}`
	local cached = state.losCache[key]
	local balance = state.balance
	if cached and state.time - cached.at < balance.los.cacheSeconds then
		return cached.result :: LineOfSight.Result
	end
	local blockers: { LineOfSight.Box } = {}
	local myGround = groundAt(state, a.x, a.z)
	for _, f in state.regiments do
		if f ~= a and f.side == a.side and RegimentSim.isAlive(f) then
			local over = a.role == "Artillery"
				and myGround - groundAt(state, f.x, f.z) >= balance.los.gunOverFriendHeight
			if not over then
				table.insert(blockers, Targeting.footprint(f))
			end
		end
	end
	local cx, cz = RegimentSim.center(b)
	local result = LineOfSight.check(
		state.grid,
		a.x,
		a.z,
		balance.los.eye[a.role],
		cx,
		cz,
		balance.los.eye[b.role],
		balance,
		blockers
	)
	state.losCache[key] = { result = result, at = state.time }
	return result
end

-- Nearest visible enemy within maxRange of r whose center passes `accept` (nil: any angle).
function Targeting.nearest(
	state: BattleState,
	r: Regiment,
	maxRange: number,
	accept: ((number, number) -> boolean)?
): Regiment?
	local best: Regiment? = nil
	local bestDist = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and Targeting.canBeTargeted(e) then
			local cx, cz = RegimentSim.center(e)
			local d = RegimentSim.distance(r.x, r.z, cx, cz)
			if d <= maxRange and d < bestDist and (accept == nil or accept(cx, cz)) then
				if Targeting.sight(state, r, e) ~= "blocked" then
					best, bestDist = e, d
				end
			end
		end
	end
	return best
end

-- Keeps or picks the infantry target for this tick (sets r.targetId) and returns it.
function Targeting.update(state: BattleState, r: Regiment, maxRange: number): Regiment?
	local balance = state.balance
	local function arc(px: number, pz: number): boolean
		return Arcs.inArc(r, px, pz, balance)
	end
	local target: Regiment? = nil
	for _, e in state.regiments do
		if e.id == r.targetId then
			target = e
		end
	end
	if target then
		local cx, cz = RegimentSim.center(target)
		local ok = Targeting.canBeTargeted(target)
			and RegimentSim.distance(r.x, r.z, cx, cz) <= maxRange
			and arc(cx, cz)
			and Targeting.sight(state, r, target) ~= "blocked"
		if not ok then
			target = nil
		end
	end
	target = target or Targeting.nearest(state, r, maxRange, arc)
	r.targetId = if target then target.id else nil
	return target
end

-- Auto-face toward the nearest visible enemy outside the arc (call when there is no target).
function Targeting.autoFace(state: BattleState, r: Regiment, maxRange: number, dt: number)
	local balance = state.balance
	if r.holdFacing or r.marching or r.move ~= nil then
		return
	end
	if state.time - r.lastFacingOrderAt < balance.facing.autoFaceAfterOrder then
		return
	end
	local enemy = Targeting.nearest(state, r, maxRange, nil)
	if enemy == nil then
		return
	end
	local cx, cz = RegimentSim.center(enemy)
	local heading = RegimentSim.headingTo(r.x, r.z, cx, cz)
	local diff = RegimentSim.angleDiff(heading, r.facing)
	local stepMax = balance.movement.wheelDegPerSec * math.pi / 180 * dt
	r.facing = (r.facing + math.clamp(diff, -stepMax, stepMax)) % (2 * math.pi)
end

return Targeting
