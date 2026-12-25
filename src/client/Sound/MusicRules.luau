--!strict
-- MusicRules: which mood the music is in, and which tune comes next. Pure (Lune tests it).

local MusicRules = {}

MusicRules.CLOSING = 60 -- the battle's last seconds, with music of their own
MusicRules.AFTER = 50 -- seconds the victory's or the defeat's music goes on, back in camp too
MusicRules.UNDER_DRUM = 0.35 -- the music's share while a regiment's own drum is heard
MusicRules.UNDER_SPEECH = 0.3 -- ... and while somebody speaks (a campaign's lines)

export type View = {
	state: any, -- Workspace MatchState
	fielded: boolean, -- I have a regiment
	campaign: boolean?, -- a campaign battle: its result comes while it still stands there
	left: number?, -- seconds to the end of the battle, if there is a clock
	result: string?, -- "victory" or "defeat", mine
	since: number, -- seconds since that result
}

-- A key of MusicBank.MOODS.
function MusicRules.mood(v: View): string
	-- (A new battle with me in it ends the last one's music.)
	local fighting = v.state == "Deploy" or (v.state == "Battle" and v.fielded and not v.campaign)
	if v.result and v.since < MusicRules.AFTER and not fighting then
		return v.result
	end
	if v.state == "Deploy" then
		return "muster"
	elseif v.state == "Battle" and v.fielded then
		return if v.left and v.left > 0 and v.left <= MusicRules.CLOSING then "closing" else "battle"
	end
	return "camp"
end

-- The next tune of `count`, never the last one again if there is another. roll: 0 to 1.
function MusicRules.next(count: number, last: number?, roll: number): number?
	if count == 0 then
		return nil
	end
	if last == nil or count == 1 then
		return math.min(math.floor(roll * count) + 1, count)
	end
	local k = math.min(math.floor(roll * (count - 1)) + 1, count - 1)
	return if k >= last then k + 1 else k
end

return MusicRules
