--!strict
--[[
	Pay (docs/lobby-panels.md "Gold", bible 11.1): a player's gold for one battle, worked out on the
	server at the end (ProgressionService.matchEnded). About 200 a battle: finishing (scaled by the
	share of the battle the player commanded a regiment), kills, points held at the end, and winning.
	Pure (Lune and Roblox). Numbers in Config/Economy PAY.
]]

local Lobby = require("../Config/Economy")

export type Line = { reason: string, amount: number }
export type Input = { share: number, kills: number, pointsHeld: number, won: boolean }

local Pay = {}

function Pay.lines(input: Input, pay: any?): { Line }
	local p = pay or Lobby.PAY
	local lines: { Line } = {}
	local share = math.clamp(if input.share == input.share then input.share else 0, 0, 1)
	share = math.max(share, p.minShare)
	table.insert(lines, { reason = "finish", amount = math.floor(p.finish * share + 0.5) })
	local kills = math.max(0, math.floor(input.kills))
	if kills > 0 then
		table.insert(lines, { reason = "kills", amount = math.min(p.killCap, kills * p.perKill) })
	end
	local held = math.max(0, math.floor(input.pointsHeld))
	if held > 0 then
		table.insert(lines, { reason = "points", amount = held * p.perPointHeld })
	end
	if input.won then
		table.insert(lines, { reason = "win", amount = p.win })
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
