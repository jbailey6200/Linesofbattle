--!strict
--[[
	Pay (docs/lobby-panels.md "Gold"): what a player gets for one battle, gold and experience, worked out on the
	server at the end (ProgressionService.matchEnded). Mostly the enemies his regiment killed, priced by unit type;
	then finishing and winning (by the share of the battle he commanded a regiment) and each objective he took. Under
	two minutes commanded pays nothing. The first win of the UTC day pays its extra whole. A private server halves the
	gold (`rate`), not the experience. Pure (Lune and Roblox). Numbers in Config/Economy PAY.
]]

local Lobby = require("../Config/Economy")

export type Line = { reason: string, amount: number, xp: number } -- amount: gold
export type Input = {
	share: number, -- of the battle, commanded (0..1)
	seconds: number, -- commanded
	kills: number,
	killsBy: { [string]: number }?, -- the same kills by what made them (KillTally.kind); left out: all by `unit`
	unit: string?, -- the type he commanded (default Line)
	pointsTaken: number?,
	won: boolean,
	firstWin: boolean?, -- today's first win is still open
	rate: number?, -- 1, or PAY.privateRate
}

local Pay = {}

-- The lines in words, for the result screen.
Pay.NAMES = table.freeze({
	finish = "Finishing",
	kills = "Enemies down",
	points = "Points taken",
	win = "Victory",
	firstWin = "First win today",
}) :: { [string]: string }

-- Did he command long enough for this battle to count?
function Pay.counts(seconds: number, pay: any?): boolean
	return seconds >= (pay or Lobby.PAY).minSeconds -- (false for NaN)
end

local function count(v: number?): number
	return if v and v == v then math.max(0, math.floor(v)) else 0
end

function Pay.lines(input: Input, pay: any?): { Line }
	local p = pay or Lobby.PAY
	local lines: { Line } = {}
	if not Pay.counts(input.seconds, p) then
		return lines
	end
	local rate = input.rate or 1
	local share = math.clamp(if input.share == input.share then input.share else 0, 0, 1)
	local function line(reason: string, whole: number, xp: number?)
		local amount = math.floor(whole * rate + 0.5)
		local got = math.floor((xp or whole) + 0.5)
		if amount > 0 or got > 0 then
			table.insert(lines, { reason = reason, amount = amount, xp = got })
		end
	end
	local worth = 0
	for kind, n in input.killsBy or { [input.unit or "Line"] = input.kills } do
		worth += count(n) * (p.perKill[kind] or p.perKill.Line)
	end
	line("kills", math.min(p.killCap, worth))
	line("points", math.min(p.pointsCap, count(input.pointsTaken) * p.perPointTaken))
	line("finish", p.finish * share)
	if input.won then
		line("win", p.win * share)
		if input.firstWin then
			line("firstWin", p.firstWin, p.firstWinXp)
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

function Pay.xp(lines: { Line }): number
	local sum = 0
	for _, l in lines do
		sum += l.xp
	end
	return sum
end

return Pay
