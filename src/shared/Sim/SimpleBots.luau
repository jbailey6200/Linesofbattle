--!strict
--[[
	SimpleBots (docs/lobby-design.md, step 1): the bots of the field camp's 5 v 5, not the shelved AI
	tree. Line infantry only. Once a second each bot (a regiment no player commands):
	- an enemy within musket range (0.9 of it): halts and stands; the Sim's own targeting faces it
	  and fires until it is gone;
	- else walks in line to the nearest point its side doesn't hold, the bots of a side spread over
	  those points (each point taken costs the next bot `spread` studs), and stands in its circle;
	- every point held: walks at the nearest enemy and halts at musket range.
	No charges, pairs or roles. Morale is the Sim's own (a broken bot runs as anyone's does).
]]

local Battle = require("./Battle")
local Objectives = require("./Objectives")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local SimpleBots = {}

SimpleBots.EVERY = 10 -- ticks between looks (1 s at 10 Hz)
SimpleBots.STAND = 0.9 -- of musket range: an enemy this near, the bot halts
SimpleBots.SPREAD = 400 -- studs a point already sent a bot costs the next one
SimpleBots.AGAIN = 25 -- studs: a goal this near the last one is the same, no new order
SimpleBots.RETRY = 10 -- seconds: a bot standing short of its goal is sent again after this
SimpleBots.ARRIVED = 30 -- studs from its goal: there

export type Bots = {
	isHuman: (number) -> boolean,
	goals: { [number]: { x: number, z: number, at: number } }, -- last move sent, by regiment
}

function SimpleBots.new(isHuman: (number) -> boolean): Bots
	return { isHuman = isHuman, goals = {} }
end

local function able(r: Regiment): boolean
	return RegimentSim.isAlive(r) and r.goneAt == nil and r.moraleState ~= "Broken" and r.moraleState ~= "Spent"
end

local function nearestEnemy(state: BattleState, r: Regiment): (Regiment?, number)
	local best: Regiment? = nil
	local bestD = math.huge
	for _, e in state.regiments do
		if e.side ~= r.side and able(e) then
			local d = RegimentSim.distance(r.x, r.z, e.x, e.z)
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	return best, bestD
end

local function send(bots: Bots, state: BattleState, r: Regiment, x: number, z: number)
	local goal = bots.goals[r.id]
	local far = RegimentSim.distance(r.x, r.z, x, z)
	if far <= SimpleBots.ARRIVED then
		return -- there
	end
	local same = goal ~= nil and RegimentSim.distance(goal.x, goal.z, x, z) <= SimpleBots.AGAIN
	if same and (r.move ~= nil or state.time - (goal :: any).at < SimpleBots.RETRY) then
		return -- on its way (or just told)
	end
	bots.goals[r.id] = { x = x, z = z, at = state.time }
	Battle.order(state, r.id, { kind = "Move", x = x, z = z, facing = math.atan2(x - r.x, z - r.z) })
end

-- One side's bots: who goes to which point.
local function plan(bots: Bots, state: BattleState, side: number, list: { Regiment })
	local range = (state.balance :: any).weapons.musket.effectiveRange * SimpleBots.STAND
	local hold = state.hold
	local sent: { [number]: number } = {} -- node id -> bots sent there this look
	for _, r in list do
		local enemy, d = nearestEnemy(state, r)
		if enemy and d <= range then
			if r.move ~= nil then
				Battle.order(state, r.id, { kind = "Halt" })
			end
			bots.goals[r.id] = nil
			continue
		end
		local best, bestCost = nil :: any, math.huge
		for _, n in if hold then hold.nodes else {} do
			if Objectives.holder(n) ~= side then
				local cost = RegimentSim.distance(r.x, r.z, n.x, n.z) + (sent[n.id] or 0) * SimpleBots.SPREAD
				if cost < bestCost then
					best, bestCost = n, cost
				end
			end
		end
		if best then
			local k = sent[best.id] or 0
			sent[best.id] = k + 1
			-- Two at one point stand side by side in its circle.
			local off = if k == 0 then 0 else (if k % 2 == 1 then 1 else -1) * 30
			send(bots, state, r, best.x + off, best.z)
		elseif enemy then
			-- Every point is ours: at the nearest enemy, to musket range.
			local away = math.max(d, 1)
			local stop = math.max(0, d - range * 0.95)
			send(bots, state, r, r.x + (enemy.x - r.x) * stop / away, r.z + (enemy.z - r.z) * stop / away)
		end
	end
end

function SimpleBots.step(bots: Bots, state: BattleState)
	if state.tick % SimpleBots.EVERY ~= 0 then
		return
	end
	local sides: { { Regiment } } = { {}, {} }
	for _, r in state.regiments do
		local list = sides[r.side]
		if list and not bots.isHuman(r.id) and able(r) and r.charge == nil and r.brawl == nil then
			table.insert(list, r)
		elseif not able(r) or bots.isHuman(r.id) then
			bots.goals[r.id] = nil -- a player has it, or it is down: forget its march
		end
	end
	for side = 1, 2 do
		plan(bots, state, side, sides[side])
	end
end

-- The Sim's ai hook (Battle config.ai).
function SimpleBots.hook(bots: Bots): (state: BattleState) -> ()
	return function(state: BattleState)
		SimpleBots.step(bots, state)
	end
end

return SimpleBots
