--!strict
--[[
	MatchRules (bible 10.1, 7.6): the match loop's timings and how a battle ends. Pure, so Lune
	tests it; MatchService runs it.
	M1 loop (no camp yet): Deploy (45 s, or early once every player is Ready) → Battle (up to 15:00)
	→ Results (20 s) → the next Deploy.
	A battle ends when a side's tickets run out, or when none of a side's regiments can fight (all
	Broken or Spent) for 10 s, or at 15:00 (most tickets left wins; equal is a draw).
	Take and Hold ends on victory points instead (Objectives).
]]

local Objectives = require("./Objectives")
local SimTypes = require("./SimTypes")

type BattleState = SimTypes.BattleState

local MatchRules = {}

MatchRules.DEPLOY_SECONDS = 45
MatchRules.BATTLE_SECONDS = 15 * 60
MatchRules.RESULTS_SECONDS = 20
MatchRules.ROUTED_SECONDS = 10
MatchRules.CAMP_LIVES = 2 -- the camp's deathmatch: each side may lose this many times its full strength (5 until Dec 24)

export type MatchState = "Deploy" | "Battle" | "Results" | "Camp" -- Camp: the field camp (LobbyRules)
export type Reason = "tickets" | "routed" | "time" | "points"
export type Outcome = { winner: number, reason: Reason } -- winner 0 = draw

-- downSince: per side, when it stopped being able to fight; startTime: the Sim time the fighting began.
export type Watch = { downSince: { [number]: number }, startTime: number, battleSeconds: number }

function MatchRules.newWatch(): Watch
	return { downSince = {}, startTime = 0, battleSeconds = MatchRules.BATTLE_SECONDS }
end

-- The camp's deathmatch loss limit: CAMP_LIVES times a side of nothing but line infantry (2 x 5 x 40 =
-- 400 men), the same whatever unit types players bring.
function MatchRules.campLosses(regimentsPerSide: number, lineMen: number): number
	return MatchRules.CAMP_LIVES * regimentsPerSide * lineMen
end

local function canFight(state: BattleState, side: number): boolean
	for _, r in state.regiments do
		if r.side == side and r.strength > 0 and r.moraleState ~= "Broken" and r.moraleState ~= "Spent" then
			return true
		end
	end
	return false
end

-- The outcome once the battle is over, else nil. Call it every tick.
function MatchRules.outcome(state: BattleState, watch: Watch): Outcome?
	if state.hold then -- Take and Hold: only points and the clock end it
		return Objectives.outcome(state.hold, state.time - watch.startTime >= watch.battleSeconds) :: any
	end
	local t1, t2 = state.tickets[1], state.tickets[2]
	if t1 <= 0 or t2 <= 0 then
		return { winner = if t1 <= 0 and t2 <= 0 then 0 elseif t1 <= 0 then 2 else 1, reason = "tickets" }
	end
	local down: { boolean } = {}
	for side = 1, 2 do
		-- With camps a wiped-out side comes back: only losses and the clock end the battle.
		if state.camps or canFight(state, side) then
			watch.downSince[side] = nil
		elseif watch.downSince[side] == nil then
			watch.downSince[side] = state.time
		end
		local since = watch.downSince[side]
		down[side] = since ~= nil and state.time - since >= MatchRules.ROUTED_SECONDS
	end
	if down[1] or down[2] then
		return { winner = if down[1] and down[2] then 0 elseif down[1] then 2 else 1, reason = "routed" }
	end
	if state.time - watch.startTime >= watch.battleSeconds then
		return { winner = if t1 > t2 then 1 elseif t2 > t1 then 2 else 0, reason = "time" }
	end
	return nil
end

-- Soldiers each side has lost (for the Results screen).
function MatchRules.losses(state: BattleState): { number }
	return { state.lost[1], state.lost[2] }
end

return MatchRules
