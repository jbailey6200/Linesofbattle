--!strict
--[[
	SimpleBots (docs/lobby-design.md, step 1): the bots of the field camp's 5 v 5, not the shelved AI
	tree. Line infantry only. Once a second each bot (a regiment no player commands):
	- an enemy within ENGAGE studs by man (Targeting.reach): targets it (a Target order), closes to about CLOSE studs of it by
	  man, facing it, and halts once half its firing men can reach it (Fire.reachShare); the Sim's
	  own targeting then faces it and fires until it is gone. Its auto-fire waits for the same half
	  (r.cautiousFire, Dec 24: a bot off on a flank stood at 135 studs and hit nothing);
	- else walks in line to the nearest point its side doesn't hold, the bots of a side spread over
	  those points (each point taken costs the next bot `spread` studs), and stands in its circle;
	- every point held: walks at the nearest enemy and closes in the same way.
	No charges, pairs or roles. Morale is the Sim's own (a broken bot runs as anyone's does).
]]

local Battle = require("./Battle")
local Charge = require("./Charge")
local Fire = require("./Fire")
local Formations = require("./Formations")
local Objectives = require("./Objectives")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")
local Targeting = require("./Targeting")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

local SimpleBots = {}

SimpleBots.EVERY = 10 -- ticks between looks (1 s at 10 Hz)
SimpleBots.ENGAGE = 170 -- studs by man: an enemy this near, the bot goes for it
SimpleBots.CLOSE = 100 -- studs by man: it closes to about this
SimpleBots.STEP = 35 -- studs: the least it steps in when it can't yet reach (so it turns and moves)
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
		if
			e.side ~= r.side
			and able(e)
			and Targeting.canBeTargeted(e)
			and not Targeting.inFriendlyMelee(state, r.side, e)
		then
			local d = Targeting.reach(r, e)
			if d < bestD and (d > SimpleBots.ENGAGE or Targeting.sight(state, r, e) ~= "blocked") then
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

-- Closes on `enemy` (d studs off by man) to about CLOSE studs, straight at its centre and facing
-- it, so a bot off on its flank comes round in front of it; at least STEP studs a time, so a bot
-- near enough but facing badly still turns and steps in.
-- Where r steps to, closing on `enemy` (d studs off by man), and the facing (toward its centre).
function SimpleBots.stepToward(r: Regiment, enemy: Regiment, d: number): (number, number, number)
	local cx, cz = RegimentSim.center(enemy)
	local away = math.max(RegimentSim.distance(r.x, r.z, cx, cz), 1)
	local step = math.min(math.max(d - SimpleBots.CLOSE * 0.95, SimpleBots.STEP), math.max(away - 40, 0))
	return r.x + (cx - r.x) * step / away, r.z + (cz - r.z) * step / away, math.atan2(cx - r.x, cz - r.z)
end

--[[
	Is r, standing loaded, waiting on a target it can't yet hit (Dec 24)? The target within ENGAGE
	studs by man, beyond CLOSE_ANYWAY, and beyond effective range or with under half its firing men
	able to reach it. The AI generals (AIPlanner) step their foot in on this too.
]]
function SimpleBots.outOfReach(state: BattleState, r: Regiment, t: Regiment): (boolean, number)
	local d = Targeting.reach(r, t)
	local weapon = state.balance.weapons[r.weapon]
	local waiting = d <= SimpleBots.ENGAGE
		and d > Fire.CLOSE_ANYWAY
		and (d > weapon.effectiveRange or Fire.reachShare(state, r, t) < 0.5)
	return waiting, d
end

local function approach(bots: Bots, state: BattleState, r: Regiment, enemy: Regiment, d: number)
	local x, z, facing = SimpleBots.stepToward(r, enemy, d)
	local goal = bots.goals[r.id]
	if goal and RegimentSim.distance(goal.x, goal.z, x, z) <= SimpleBots.AGAIN and r.move ~= nil then
		return -- on its way
	end
	bots.goals[r.id] = { x = x, z = z, at = state.time }
	Battle.order(state, r.id, { kind = "Move", x = x, z = z, facing = facing })
end

-- What a player left it with that a bot never uses: hold fire, Square, Follow, a kept facing
-- (Dec 24: a regiment left holding its fire stood silent for the rest of the battle).
local function takeOver(state: BattleState, r: Regiment)
	r.following = false
	r.holdFacing = false
	if r.holdFire then
		Battle.order(state, r.id, { kind = "FireMode", holdFire = false })
	end
	if (r.formingTo or r.formation) == "Square" then
		Battle.order(state, r.id, { kind = "Formation", formation = Formations.openFor(r.role) })
	end
end

-- One side's bots: who goes to which point.
local function plan(bots: Bots, state: BattleState, side: number, list: { Regiment })
	local hold = state.hold
	local sent: { [number]: number } = {} -- node id -> bots sent there this look
	for _, r in list do
		local enemy, d = nearestEnemy(state, r)
		if enemy and d <= SimpleBots.ENGAGE then
			-- It shoots at the one it closes on (Dec 24, the stare: a bot halted for its nearest
			-- enemy while its sticky target stood 190 studs off, out of range, and never fired).
			if r.assignedTargetId ~= enemy.id then
				Battle.order(state, r.id, { kind = "Target", targetId = enemy.id })
			end
			-- Horse a player left can't shoot: in reach it charges, or it would stand there (Dec 24).
			if r.role == "Cavalry" and Charge.check(state, r, enemy) then
				bots.goals[r.id] = nil
				Battle.order(state, r.id, { kind = "Charge", targetId = enemy.id })
				continue
			end
			local near = d <= Fire.CLOSE_ANYWAY -- this close it fires anyway; no closer (no walking into them)
			if d <= SimpleBots.CLOSE and (near or Fire.reachShare(state, r, enemy) >= 0.5) then
				if r.move ~= nil then
					Battle.order(state, r.id, { kind = "Halt" })
				end
				bots.goals[r.id] = nil
			else
				approach(bots, state, r, enemy, d)
			end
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
			approach(bots, state, r, enemy, d) -- every point is ours: at the nearest enemy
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
		r.cautiousFire = not bots.isHuman(r.id) or nil
		if list and not bots.isHuman(r.id) and able(r) and r.charge == nil and r.brawl == nil then
			takeOver(state, r)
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
