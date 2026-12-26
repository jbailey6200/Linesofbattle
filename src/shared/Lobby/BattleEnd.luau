--!strict
--[[
	BattleEnd: what one player gets at a battle's end, and writing it into his profile, once per
	battle (ProgressionService.matchEnded). Pure, so the whole path is tested in Lune
	(tests/BattleEnd.spec): settle() pays, counts kills and adds experience only if this battle's key
	isn't in his profile yet, and returns nil the second time.
	Under two minutes commanded (Pay.counts) gives no gold and no experience; the kills still count.
]]
local Catalog = require("../Config/Catalog")
local Experience = require("./Experience")
local Ranks = require("./Ranks")
local Lobby = require("../Config/Economy")
local Pay = require("./Pay")
local Profile = require("./Profile")

local BattleEnd = {}

export type Input = {
	key: string, -- the battle's unique id
	now: number, -- os.time()
	today: number, -- UTC day (DataService.today)
	weekId: number, -- Calendar.weekId(now)
	share: number, -- KillTally.share
	seconds: number, -- KillTally.seconds: how long he commanded
	kills: number,
	won: boolean,
	draw: boolean?,
	commanded: string?, -- the unit type he commanded in it (nil: his profile's unit)
	rate: number?, -- gold: 1, or less on a private server
	killsBy: { [string]: number }?, -- KillTally.by: the same kills by what made them
	pointsTaken: number?, -- objectives his regiment took
	offBoards: boolean?, -- a campaign battle: its kills aren't counted for the kills boards
	-- For the result screen only:
	mode: string?,
	battleSeconds: number?,
	reason: string?,
	lost: number?,
	bestVolley: number?,
}

export type Shown = {
	won: boolean?,
	draw: boolean,
	mode: string,
	seconds: number,
	reason: string,
	kills: number,
	lost: number,
	bestVolley: number?,
	pointsTaken: number?,
	starsEarned: number,
	xp: number,
	promoted: string?, -- the officer rank reached with this battle
	xpNext: number?,
	unit: string,
	lines: { { name: string, gold: number, xp: number } },
}
export type Result = {
	gold: number,
	kills: number,
	lines: { Pay.Line },
	xp: number,
	unit: string,
	result: Shown,
}

-- Is today's first win still open?
function BattleEnd.firstWinOpen(data: any, today: number): boolean
	return data.firstWin < today
end

-- Writes the battle into `data` and returns what he earned, or nil if this battle is already paid.
-- The gold is returned, not added: EconomyService grants it (so it is logged and capped there).
function BattleEnd.settle(data: any, input: Input): Result?
	if data.battles[input.key] ~= nil then
		return nil
	end
	local counts = Pay.counts(input.seconds)
	local unit = if input.commanded and Catalog.isUnit(input.commanded) then input.commanded else data.unit
	local lines = Pay.lines({
		share = input.share,
		seconds = input.seconds,
		kills = input.kills,
		killsBy = input.killsBy,
		unit = unit,
		pointsTaken = input.pointsTaken,
		won = input.won,
		firstWin = BattleEnd.firstWinOpen(data, input.today),
		rate = input.rate,
	})
	if counts and input.won then
		data.firstWin = math.max(data.firstWin, input.today)
	end
	local gold = Pay.total(lines)
	local xp = Pay.xp(lines)
	data.battles[input.key] = input.now
	Profile.trim(data.battles, Lobby.SAVE.keepBattles)
	if not input.offBoards then
		Profile.addKills(data, input.kills, input.weekId)
	end
	local before = Experience.earned(data.regiments[unit].xp, unit)
	local rank = Ranks.of(Ranks.total(data.regiments))
	data.regiments[unit].xp += xp
	local risen = Ranks.of(Ranks.total(data.regiments))
	local after, into, cost = Experience.earned(data.regiments[unit].xp, unit)
	local named = {}
	for _, l in lines do
		table.insert(named, { name = Pay.NAMES[l.reason] or l.reason, gold = l.amount, xp = l.xp })
	end
	return {
		gold = gold,
		kills = input.kills,
		lines = lines,
		xp = xp,
		unit = unit,
		result = {
			won = input.won,
			draw = input.draw == true,
			mode = input.mode or "",
			seconds = input.battleSeconds or 0,
			reason = input.reason or "",
			kills = input.kills,
			lost = input.lost or 0,
			bestVolley = input.bestVolley,
			pointsTaken = input.pointsTaken,
			starsEarned = after - before,
			promoted = if risen > rank then Ranks.get(risen).name else nil,
			xp = xp,
			xpNext = if cost then cost - into else nil,
			unit = unit,
			lines = named,
		},
	}
end

return BattleEnd
