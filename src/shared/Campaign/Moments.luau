--!strict
--[[
	Moments: what has just happened in a campaign battle that somebody would speak of, from what the
	client sees a few times a second. Pure (tests/Scenes.spec.luau). Config/CampaignScenes says which
	line, if any, belongs to each:
	  wave2, wave3 ...  that attack has set out (the first one is the opening's)
	  fell <place>      the enemy has taken it, each time
	  retaken           ... and lost it again, each time
	  worn, filled      his regiment fell under half; it was filled up. Once each
	  stage2 ...        the battle's next stage has begun. A place that stopped counting then isn't retaken
	  twoMinutes        two minutes are left. Once; in a later stage "twoMinutes stage2"
]]

local Moments = {}

Moments.HALF = 0.5 -- of his regiment's men (Scenario.REFIT)
Moments.LAST = 120 -- seconds

export type Now = {
	wave: number?,
	fallen: string?, -- the place the enemy holds
	regiment: number?, -- the one he commands
	men: number,
	full: number,
	left: number, -- seconds on the clock
	goal: string?, -- another one: the battle's next stage has begun
}
export type Memory = { last: Now?, said: { [string]: boolean }, stage: number }

function Moments.new(): Memory
	return { last = nil, said = {}, stage = 1 }
end

function Moments.step(m: Memory, now: Now): { string }
	local was = m.last
	m.last = now
	local out: { string } = {}
	if was == nil then
		return out
	end
	local function once(name: string)
		if not m.said[name] then
			m.said[name] = true
			table.insert(out, name)
		end
	end
	local turned = now.goal ~= was.goal
	if turned then
		m.stage += 1
		once(`stage{m.stage}`)
	end
	if now.wave and now.wave >= 2 and now.wave ~= was.wave then
		once(`wave{now.wave}`)
	end
	if now.fallen ~= was.fallen and not (turned and now.fallen == nil) then
		table.insert(out, if now.fallen then `fell {now.fallen}` else "retaken")
	end
	if now.regiment == was.regiment and now.full > 0 and was.men > 0 and now.men > 0 then
		local half = now.full * Moments.HALF
		if was.men >= half and now.men < half then
			once("worn")
		elseif was.men < half and now.men >= half then
			once("filled")
		end
	end
	if was.left > Moments.LAST and now.left <= Moments.LAST then
		once(if m.stage == 1 then "twoMinutes" else `twoMinutes stage{m.stage}`)
	end
	return out
end

return Moments
