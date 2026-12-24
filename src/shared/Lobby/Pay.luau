--!strict
--[[
	Pay (docs/lobby-panels.md "Gold", bible 11.1): a player's gold for one battle, worked out on the
	server at the end (ProgressionService.matchEnded). About 200 for a whole battle: finishing, kills,
	points held at the end, and winning, every line scaled by the share of the battle he commanded a
	regiment. Under two minutes commanded pays nothing. The first win of the UTC day pays its extra
	whole. A private server pays half (`rate`). Pure (Lune and Roblox). Numbers in Config/Economy PAY.
]]

local Lobby = require("../Config/Economy")

export type Line = { reason: string, amount: number }
export type Input = {
	share: number, -- of the battle, commanded (0..1)
	seconds: number, -- commanded
	kills: number,
	pointsHeld: number,
	won: boolean,
	firstWin: boolean?, -- today's first win is still open
	rate: number?, -- 1, or PAY.privateRate
}

local Pay = {}

-- The lines in words, for the result screen.
Pay.NAMES = table.freeze({
	finish = "Finishing",
	kills = "Enemies down",
	points = "Points held",
	win = "Victory",
	firstWin = "First win today",
}) :: { [string]: string }

-- Did he command long enough for this battle to count?
function Pay.counts(seconds: number, pay: any?): boolean
	return seconds >= (pay or Lobby.PAY).minSeconds -- (false for NaN)
end

function Pay.lines(input: Input, pay: any?): { Line }
	local p = pay or Lobby.PAY
	local lines: { Line } = {}
	if not Pay.counts(input.seconds, p) then
		return lines
	end
	local rate = input.rate or 1
	local share = math.clamp(if input.share == input.share then input.share else 0, 0, 1)
	local function line(reason: string, whole: number)
		local amount = math.floor(whole * rate + 0.5)
		if amount > 0 then
			table.insert(lines, { reason = reason, amount = amount })
		end
	end
	line("finish", p.finish * share)
	line("kills", math.min(p.killCap, math.max(0, math.floor(input.kills)) * p.perKill) * share)
	line("points", math.max(0, math.floor(input.pointsHeld)) * p.perPointHeld * share)
	if input.won then
		line("win", p.win * share)
		if input.firstWin then
			line("firstWin", p.firstWin)
		end
	end
	return lines
end

function Pay.total(lines: { Line }): number
	local sum = 0
	for _, l in lines do
		sum += l.amount
	end
	return sum
end

return Pay
