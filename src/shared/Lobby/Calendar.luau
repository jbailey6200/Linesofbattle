--!strict
--[[
	Calendar (docs/lobby-panels.md "Login reward", "Leaderboard"): UTC days and weeks, and the login
	reward. Pure (Lune and Roblox): the caller passes the time.
	- Day 1 to 7 (Config/Economy CALENDAR), then again from day 1. One claim per UTC day.
	- A missed day waits: the next claim is simply the next day of the seven, never a reset.
	- An item already owned (or none left to give) becomes OWNED_GOLD gold instead.
	- Weeks start on Monday, 00:00 UTC (the weekly kills board).
]]

local Lobby = require("../Config/Economy")

local Calendar = {}

local DAY = 86400

-- Days since 1970-01-01, UTC.
function Calendar.utcDay(unixTime: number): number
	return math.floor(unixTime / DAY)
end

-- Weeks since the Monday before 1970-01-01 (a Thursday): day 4 (Monday Jan 5 1970) starts week 1.
function Calendar.weekId(unixTime: number): number
	return math.floor((Calendar.utcDay(unixTime) + 3) / 7)
end

-- Unix time the week after `weekId` starts (for "resets in" text).
function Calendar.weekEnds(weekId: number): number
	return ((weekId + 1) * 7 - 3) * DAY
end

export type State = { day: number, lastClaim: number }

-- Can this calendar claim on `today` (a UTC day number)?
function Calendar.canClaim(cal: State, today: number): boolean
	return cal.lastClaim < today
end

-- The day of the seven the next claim gives (1..7).
function Calendar.nextDay(cal: State): number
	return if cal.day >= 7 then 1 else cal.day + 1
end

export type Reward = { day: number, gold: number, item: string? }

-- What a claim gives, without changing anything. owns(id) says whether an item is already owned.
function Calendar.rewardFor(day: number, owns: (string) -> boolean): Reward
	local spec = Lobby.CALENDAR[day]
	if spec.gold then
		return { day = day, gold = spec.gold }
	end
	local list = if spec.item == "emblem" then Lobby.REWARD_EMBLEMS else Lobby.REWARD_DYES
	for _, id in list do
		if not owns(id) then
			return { day = day, gold = 0, item = id }
		end
	end
	return { day = day, gold = Lobby.OWNED_GOLD }
end

-- Claims today's reward into the calendar. Returns the reward, or nil and "claimed".
-- The caller grants the gold or item (EconomyService); the calendar changes only here.
function Calendar.claim(cal: State, today: number, owns: (string) -> boolean): (Reward?, string?)
	if not Calendar.canClaim(cal, today) then
		return nil, "claimed"
	end
	local day = Calendar.nextDay(cal)
	local reward = Calendar.rewardFor(day, owns)
	cal.day = day
	cal.lastClaim = today
	return reward, nil
end

return Calendar
