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
	  pressed           his friends' regiment (a named man's, Config/Campaigns) is under half with the enemy at
	                    them, and he is far off. Once
	  relieved          he has come to them after that, and they still stand. Once
	  lastStand         a later stage's last minute and a bit: everybody is where he will stay. Once
	  twoMinutes        two minutes are left. Once; in a later stage "twoMinutes stage2"
]]

local Moments = {}

Moments.HALF = 0.5 -- of his regiment's men (Scenario.REFIT)
Moments.LAST = 120 -- seconds
Moments.STAND = 80 -- seconds
Moments.AT_THEM, Moments.FAR, Moments.THERE = 95, 220, 110 -- studs

export type Now = {
	wave: number?,
	fallen: string?, -- the place the enemy holds
	regiment: number?, -- the one he commands
	men: number,
	full: number,
	left: number, -- seconds on the clock
	friend: { men: number, full: number, foe: number, me: number }?, -- studs to its nearest enemy, and to him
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
	local f = now.friend
	if f and f.men > 0 and f.foe < Moments.AT_THEM then
		if f.men < f.full * Moments.HALF and f.me > Moments.FAR then
			once("pressed")
		elseif m.said.pressed and f.me < Moments.THERE and now.men > 0 then
			once("relieved")
		end
	end
	if m.stage > 1 and was.left > Moments.STAND and now.left <= Moments.STAND and not turned then
		once("lastStand")
	end
	if was.left > Moments.LAST and now.left <= Moments.LAST then
		once(if m.stage == 1 then "twoMinutes" else `twoMinutes stage{m.stage}`)
	end
	return out
end

return Moments
