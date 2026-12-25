--!strict
--[[
	CampaignRules: who may play which campaign battle, and what a result does to his record
	(Config/Campaigns; the doc "Lines of Battle: paid campaigns"). Pure, so Lune tests it.

	- Battle 1 of a campaign is free. Every later one needs the campaign's game pass and the battle
	  before it won.
	- The record keeps, per battle, whether it was ever won and its best stars.
	- The first win of a battle pays as an ordinary battle; a replay pays REPLAY_RATE of that (the doc:
	  half, as a private server, so campaigns don't become the best gold farm).
	The record is { [campaignId]: { [battleId]: { won: boolean, stars: number } } }. Not saved yet: the
	profile's campaigns key and the pass check come with the server hook-up.
]]

local CampaignRules = {}

CampaignRules.REPLAY_RATE = 0.5

export type Entry = { won: boolean, stars: number }
export type Record = { [string]: { [string]: Entry } }
export type Why = "ok" | "planned" | "pass" | "previous" | "unknown"

-- May he start battle number `index` of `campaign`, and if not, why: "planned" (not built yet),
-- "pass" (needs the campaign's pass), "previous" (win the one before first).
function CampaignRules.canPlay(campaign: any, index: number, record: Record?, ownsPass: boolean): (boolean, Why)
	local battle = campaign and campaign.battles[index]
	if battle == nil then
		return false, "unknown"
	end
	if battle.planned then
		return false, "planned"
	end
	if battle.free then
		return true, "ok"
	end
	if not ownsPass then
		return false, "pass"
	end
	local before = campaign.battles[index - 1]
	local mine = record and record[campaign.id]
	local entry = if before and mine then mine[before.id] else nil
	if before and not (entry and entry.won) then
		return false, "previous"
	end
	return true, "ok"
end

-- As canPlay, but every built battle is open to a tester (Economy.TESTER_FREE, server Util/Tester: anyone in
-- Studio, the place's owner live). Nothing is sold yet, so everyone else gets only the free ones.
function CampaignRules.open(campaign: any, index: number, tester: boolean): (boolean, Why)
	local ok, why = CampaignRules.canPlay(campaign, index, nil, false)
	if tester and (why == "pass" or why == "previous") then
		return true, "ok"
	end
	return ok, why
end

-- The record after a result (a new table; the old one is left alone), whether this was the first win
-- of that battle, and the share of an ordinary battle's pay it earns.
function CampaignRules.record(
	record: Record?,
	campaignId: string,
	battleId: string,
	won: boolean,
	stars: number
): (Record, boolean, number)
	local out: Record = {}
	for c, battles in record or {} do
		out[c] = table.clone(battles)
	end
	local battles = out[campaignId] or {}
	out[campaignId] = battles
	local old = battles[battleId]
	local first = won and not (old and old.won)
	battles[battleId] = {
		won = won or (old ~= nil and old.won),
		stars = math.max(if won then stars else 0, if old then old.stars else 0),
	}
	local rate = if not won then 1 elseif first then 1 else CampaignRules.REPLAY_RATE
	return out, first, rate
end

-- Stars won in a campaign, of the most there are (3 a built battle).
function CampaignRules.stars(campaign: any, record: Record?): (number, number)
	local got, most = 0, 0
	local mine: { [string]: Entry } = (record and record[campaign.id]) or {}
	for _, b in campaign.battles do
		if not b.planned then
			most += 3
			local e = mine[b.id]
			got += if e then e.stars else 0
		end
	end
	return got, most
end

return CampaignRules
