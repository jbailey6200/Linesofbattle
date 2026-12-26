--!strict
--[[
	FirstVolley: the quiet before the first volley of a campaign battle, and what comes after it
	(docs/campaigns.md, "Music and moments"). The enemy comes within range of sight and the music stops; the
	muskets are heard alone; a second later the music comes in, full. Pure (tests/Scenes.spec.luau).
	step() a few times a second gives "hush", then "crash", each once.
]]

local FirstVolley = {}

FirstVolley.NEAR = 235 -- studs from my regiment to the nearest enemy
FirstVolley.AFTER = 1 -- seconds of the muskets alone
FirstVolley.PATIENCE = 30 -- they may turn away: the music doesn't wait for ever

export type Memory = { stage: number, since: number, shots: number }

function FirstVolley.new(): Memory
	return { stage = 0, since = 0, shots = 0 }
end

-- near: studs to the nearest enemy (nil: none in the field); shots: volleys heard in this battle so far.
function FirstVolley.step(m: Memory, now: number, near: number?, shots: number): string?
	if m.stage == 0 then
		if near and near < FirstVolley.NEAR then
			m.stage, m.since, m.shots = 1, now, shots
			return "hush"
		end
	elseif m.stage == 1 then
		if shots > m.shots or now - m.since > FirstVolley.PATIENCE then
			m.stage, m.since = 2, now
		end
	elseif m.stage == 2 and now - m.since >= FirstVolley.AFTER then
		m.stage = 3
		return "crash"
	end
	return nil
end

return FirstVolley
