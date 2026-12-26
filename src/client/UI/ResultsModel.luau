--!strict
--[[
	ResultsModel: the card at the end of a battle as numbers and words, tested in Lune (ResultsCard draws
	it). From the server's BattlePay (docs/remotes.md "BattlePay.result") and what the workspace says of
	the last battle; any field may be missing: its row is left out.
	- view: title, why it ended, my share, the pay lines with their total, the experience bar, stars.
	- layout: design pixels, W x H, for LobbyPanels' way of scaling; no part over another. It must fit a
	  390 px tall phone at a readable size, so it is wide and low.
]]

local ResultsModel = {}

ResultsModel.W, ResultsModel.H = 640, 384
ResultsModel.SECONDS = 20 -- it closes by itself after this

export type Rect = { x: number, y: number, w: number, h: number }
export type Row = { name: string, value: string }
export type View = {
	title: string,
	won: boolean?, -- nil: a draw or not known
	mode: string, -- "Take and Hold, 14:20"
	reason: string,
	unit: string,
	rows: { Row },
	pay: { Row },
	total: string?,
	noPay: boolean, -- commanded too short a time to be paid
	xp: { gain: string, share: number, note: string }?,
	stars: number, -- earned in this battle
	starWords: string,
	promoted: boolean, -- starWords says so
	packs: boolean, -- gold enough for a weapon pack
}
export type Last = { -- the workspace's word on the battle, for what the payload leaves out
	winner: number?, -- 0 a draw
	side: number?,
	mode: string?,
	seconds: number?,
	reason: string?,
}

local MAX_ROWS = 4
local MAX_PAY = 5

local function num(v: any): number?
	return if type(v) == "number" and v == v and math.abs(v) < math.huge then v else nil
end

local function comma(n: number): string
	local out = tostring(math.floor(n))
	local k
	repeat
		out, k = string.gsub(out, "^(-?%d+)(%d%d%d)", "%1,%2")
	until k == 0
	return out
end

local function clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- strings: Strings. sideName(side): "Red", "Blue". starCost: what the next star costs in all, for the
-- bar (Lobby/Experience), nil when not known. packs: he has the gold for a weapon pack.
function ResultsModel.view(
	pay: any,
	last: Last,
	sideName: (number) -> string,
	starCost: number?,
	strings: any,
	packs: boolean?
): View
	local s = strings.Results
	local r: any = if type(pay) == "table" and type(pay.result) == "table" then pay.result else {}
	local p: any = if type(pay) == "table" then pay else {}
	local draw = r.draw == true or (r.draw == nil and last.winner == 0)
	local won: boolean? = nil
	if not draw then
		if type(r.won) == "boolean" then
			won = r.won
		elseif last.winner and last.side then
			won = last.winner == last.side
		end
	end
	local title = if draw then s.Draw elseif won == true then s.Victory elseif won == false then s.Defeat else s.Over
	local mode = r.mode or last.mode or ""
	local seconds = num(r.seconds) or num(last.seconds)
	local modeName = strings.Lobby.Modes[mode] or tostring(mode)
	-- Why, from the winner's side. Without the winner's number: from mine.
	local winner = num(last.winner)
	if (winner == nil or winner == 0) and won ~= nil and last.side then
		winner = if won then last.side else 3 - last.side
	end
	local key = tostring(r.reason or last.reason or "")
	if key == "time" and not draw and winner and winner > 0 then
		key = "timeWon"
	end
	local template = s.Reasons[key]
	local reason = ""
	if template and (key == "time" or (winner and winner > 0)) then
		local w = winner or 0
		reason = strings.format(template, { winner = sideName(w), loser = sideName(3 - w) })
	end
	local rows: { Row } = {}
	local function row(name: string, v: any)
		local n = num(v)
		if n and #rows < MAX_ROWS then
			table.insert(rows, { name = name, value = comma(n) })
		end
	end
	row(s.Kills, r.kills or p.kills)
	row(s.Lost, r.lost)
	row(s.BestVolley, r.bestVolley)
	row(s.PointsTaken, r.pointsTaken)
	-- The pay: the server's own words, or its reasons in ours.
	local lines: { Row } = {}
	local sum, extra = 0, 0
	local raw: any = if type(r.lines) == "table" then r.lines elseif type(p.lines) == "table" then p.lines else {}
	for _, l in raw do
		if type(l) == "table" then
			local gold = num(l.gold) or num(l.amount) or 0
			local name = if type(l.name) == "string" then l.name else s.Lines[l.reason] or tostring(l.reason or "")
			sum += gold
			if #lines < MAX_PAY then
				table.insert(lines, { name = name, value = "+" .. comma(gold) })
			else
				extra += gold -- (five kinds of pay exist; a sixth still counts in the total)
			end
		end
	end
	local total = num(p.gold) or (if #lines > 0 then sum else nil)
	-- The bar: how far into the next star he is.
	local xp: { gain: string, share: number, note: string }? = nil
	local gain = num(r.xp) or num(p.xp)
	if gain then
		local need = num(r.xpNext)
		local share = if need == nil
			then 1
			elseif starCost and starCost > 0 then math.clamp(1 - need / starCost, 0, 1)
			else math.clamp(gain / math.max(gain + need, 1), 0, 1)
		xp = {
			gain = strings.format(s.XpGain, { n = comma(gain) }),
			share = share,
			note = if need
				then strings.format(s.XpNext, { n = comma(need) })
				elseif type(pay.result) == "table" then s.XpFull
				else "",
		}
	end
	local stars = math.max(0, math.floor(num(r.starsEarned) or 0))
	local unit = r.unit or p.unit
	local starWords = if stars == 0 then "" elseif stars == 1 then s.Star else strings.format(s.Stars, { n = stars })
	local rank = if type(r.promoted) == "string" then r.promoted else nil
	if rank then
		starWords = strings.format(if stars > 0 then s.PromotedStar else s.Promoted, { rank = rank, star = starWords })
	end
	return {
		title = title,
		won = won,
		mode = if seconds and seconds > 0
			then strings.format(s.ModeTime, { mode = modeName, time = clock(seconds) })
			else modeName,
		reason = reason,
		unit = strings.Roles[unit] or s.YourRegiment,
		rows = rows,
		pay = lines,
		total = if total then "+" .. comma(total) else nil,
		noPay = #lines == 0 and (total or 0) == 0,
		xp = xp,
		stars = stars,
		packs = packs == true,
		promoted = rank ~= nil,
		starWords = starWords,
	}
end

export type Layout = {
	title: Rect,
	reason: Rect,
	mode: Rect,
	leftHead: Rect,
	rows: { Rect },
	rightHead: Rect,
	pay: { Rect },
	total: Rect,
	xpName: Rect,
	xpBar: Rect,
	xpNote: Rect,
	star: Rect?,
	packs: Rect?, -- the way to the shop's packs (with the gold for one, and no star or rank to show)
	place: Rect?, -- the way to the Regiment window (only with a star earned)
	close: Rect,
}

function ResultsModel.layout(v: View): Layout
	local W, H = ResultsModel.W, ResultsModel.H
	local left, col, gap = 34, 272, 28
	local right = left + col + gap
	local rowH, top = 28, 98
	local rows: { Rect } = {}
	for i = 1, #v.rows do
		table.insert(rows, { x = left, y = top + 26 + (i - 1) * rowH, w = col, h = rowH })
	end
	local payN = math.max(#v.pay, 1)
	local payH = math.min(rowH, 112 / payN)
	local pay: { Rect } = {}
	for i = 1, payN do
		table.insert(pay, { x = right, y = top + 26 + (i - 1) * payH, w = col, h = payH })
	end
	-- Under the columns: the experience on the left, the star on the right.
	local xy = top + 26 + 4 * rowH + 8
	local buttonY = H - 74
	local star = v.stars > 0
	return {
		title = { x = W / 2 - 150, y = 8, w = 300, h = 44 },
		reason = { x = left, y = 60, w = W - 2 * left - 190, h = 28 },
		mode = { x = W - left - 180, y = 60, w = 180, h = 28 },
		leftHead = { x = left, y = top, w = col, h = 24 },
		rows = rows,
		rightHead = { x = right, y = top, w = col, h = 24 },
		pay = pay,
		total = { x = right, y = top + 26 + 114, w = col, h = 30 },
		xpName = { x = left, y = xy, w = col, h = 22 },
		xpBar = { x = left, y = xy + 24, w = col, h = 12 },
		xpNote = { x = left, y = xy + 38, w = col, h = 20 },
		star = if star or v.promoted then { x = right, y = xy + 26, w = col, h = 32 } else nil,
		packs = if v.packs
				and not star
				and not v.promoted
			then { x = right + 4, y = buttonY, w = 220, h = 54 }
			else nil,
		place = if star then { x = right + 4, y = buttonY, w = 220, h = 54 } else nil,
		close = if star or (v.packs and not v.promoted)
			then { x = left + col - 224, y = buttonY, w = 220, h = 54 }
			else { x = W / 2 - 120, y = buttonY, w = 240, h = 54 },
	}
end

return ResultsModel
