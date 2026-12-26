--!strict
--[[
	Teach: the first battles' prompts, one at a time (TutorialController draws them), tested in Lune.
	- Who is taught: a player whose regiments together have less experience than about three battles
	  give (Teach.isNew). Nothing extra is saved.
	- First his side and the goal for GOAL_SECONDS. Then the order that matters now: Fire with an enemy
	  in range, Charge with one in reach; otherwise Follow, Position, Run and the eagle view in turn.
	- A step goes once the player has done it (Teach.did), or after GIVE_UP seconds on screen: it comes
	  back in the next battle. After a step done a short "Good.", then a pause.
	- Words per input: pc, touch, pad. A step without words for an input is never shown there.
]]

local Teach = {}

Teach.BATTLES = 3
Teach.XP_A_BATTLE = 200 -- Config/Experience: about this much a battle
Teach.GOAL_SECONDS = 9
Teach.GIVE_UP = 45
Teach.GOOD_SECONDS = 1.5
Teach.PAUSE = 2

export type Input = "pc" | "touch" | "pad"
export type Step = "Follow" | "Position" | "Fire" | "Charge" | "Run" | "Spyglass" | "Eagle"
export type Now = {
	role: string,
	canOrder: boolean,
	loaded: boolean,
	inRange: boolean, -- an enemy within musket range
	chargeReady: boolean, -- an enemy within the charge's reach
	tired: boolean,
	placing: boolean, -- laying out a line: its own hint is up
}
export type State = {
	done: { [string]: boolean }, -- for as long as he plays, not only this battle
	skipped: { [string]: boolean }, -- given up this battle
	startedAt: number,
	step: Step?,
	stepAt: number,
	goodUntil: number,
	quietUntil: number,
}

local IN_TURN: { Step } = { "Follow", "Position", "Run", "Eagle", "Spyglass" }

function Teach.isNew(regiments: any): boolean
	local xp = 0
	for _, r in if type(regiments) == "table" then regiments else {} do
		if type(r) == "table" and type(r.xp) == "number" then
			xp += r.xp
		end
	end
	return xp < Teach.BATTLES * Teach.XP_A_BATTLE
end

function Teach.new(now: number, done: { [string]: boolean }?): State
	return {
		done = done or {},
		skipped = {},
		startedAt = now,
		step = nil,
		stepAt = now,
		goodUntil = 0,
		quietUntil = 0,
	}
end

-- He gave an order (or used the eagle view): that step is learned, shown or not.
function Teach.did(s: State, step: string, now: number)
	if s.done[step] then
		return
	end
	s.done[step] = true
	if s.step == step then
		s.step = nil
		s.goodUntil = now + Teach.GOOD_SECONDS
		s.quietUntil = s.goodUntil + Teach.PAUSE
	end
end

local function fits(step: Step, v: Now): boolean
	if not v.canOrder then
		return false
	elseif step == "Fire" then
		return v.role ~= "Cavalry" and v.loaded and v.inRange
	elseif step == "Charge" then
		return v.role ~= "Artillery" and v.chargeReady and not v.tired
	elseif step == "Run" then
		return not v.tired
	end
	return true
end

-- The step to show now, or nil.
function Teach.choose(s: State, v: Now, words: any, input: Input): Step?
	local function open(step: Step): boolean
		return not s.done[step] and not s.skipped[step] and words[step][input] ~= nil and fits(step, v)
	end
	for _, step in { "Charge", "Fire" } :: { Step } do
		if open(step) then
			return step
		end
	end
	for _, step in IN_TURN do
		if open(step) then
			return step
		end
	end
	return nil
end

-- The goal in Take and Hold: this map's main places by name. words: Strings.Teach; format: Strings.format.
function Teach.holdGoal(nodes: { any }, side: string, words: any, format: (string, any) -> string): string
	local names: { string } = {}
	for _, n in nodes do
		if n.primary then
			table.insert(names, format(words.Place, { name = string.lower(n.name) }))
		end
	end
	return format(
		words.GoalHold,
		{ side = side, places = table.concat(names, words.And), it = if #names == 1 then words.It else words.Them }
	)
end

-- What the prompt line says now ("" hides it) and whether it is the "Good." after a step. goal: the
-- words for his side and the mode. words: Strings.Teach.
function Teach.line(s: State, v: Now?, goal: string, words: any, input: Input, now: number): (string, boolean)
	if now < s.goodUntil then
		return words.Done, true
	end
	if now - s.startedAt < Teach.GOAL_SECONDS then
		return goal, false
	end
	if v == nil or v.placing or now < s.quietUntil then
		return "", false
	end
	if s.step and now - s.stepAt >= Teach.GIVE_UP then
		s.skipped[s.step] = true
	end
	local step = Teach.choose(s, v, words, input)
	if step ~= s.step then
		s.step, s.stepAt = step, now
	end
	return if step then words[step][input] else "", false
end

return Teach
