--!strict
--[[
	BattleEnd: what one player gets at a battle's end, and writing it into his profile, once per
	battle (ProgressionService.matchEnded). Pure, so the whole path is tested in Lune
	(tests/BattleEnd.spec): settle() pays, counts kills and adds experience only if this battle's key
	isn't in his profile yet, and returns nil the second time.
]]
local Catalog = require("../Config/Catalog")
local Experience = require("./Experience")
local Lobby = require("../Config/Economy")
local Pay = require("./Pay")
local Profile = require("./Profile")

local BattleEnd = {}

export type Input = {
	key: string, -- the battle's unique id
	now: number, -- os.time()
	weekId: number, -- Calendar.weekId(now)
	share: number, -- KillTally.share
	kills: number,
	pointsHeld: number, -- points his side holds at the end
	won: boolean,
	commanded: string?, -- the unit type he commanded in it (nil: his profile's unit)
}

export type Result = { gold: number, kills: number, lines: { Pay.Line }, xp: number, unit: string }

-- Writes the battle into `data` and returns what he earned, or nil if this battle is already paid.
-- The gold is returned, not added: EconomyService grants it (so it is logged and capped there).
function BattleEnd.settle(data: any, input: Input): Result?
	if data.battles[input.key] ~= nil then
		return nil
	end
	local lines = Pay.lines({
		share = input.share,
		kills = input.kills,
		pointsHeld = input.pointsHeld,
		won = input.won,
	})
	local gold = Pay.total(lines)
	local xp = Experience.battle(input.share, input.kills, input.won)
	local unit = if input.commanded and Catalog.isUnit(input.commanded) then input.commanded else data.unit
	data.battles[input.key] = input.now
	Profile.trim(data.battles, Lobby.SAVE.keepBattles)
	Profile.addKills(data, input.kills, input.weekId)
	data.regiments[unit].xp += xp
	return { gold = gold, kills = input.kills, lines = lines, xp = xp, unit = unit }
end

return BattleEnd
