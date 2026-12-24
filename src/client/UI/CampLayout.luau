--!strict
--[[
	CampLayout: the camp's screen as numbers, tested in Lune (CampController draws it). Pixels of the
	safe area. Top centre: the clock with a score bar each side, the line under it, the vote cards (or
	Play during a battle), "March now", and under that the last battle's result for a player who wasn't
	in it. Top right: gold, the panel buttons two by two, then Settings and Invite. Low in the middle:
	the notice that his save didn't load.
]]

local CampLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Layout = {
	k: number, -- scale: 1 on a 390 px tall phone
	clock: Rect,
	bars: { Rect },
	under: Rect,
	cards: { Rect },
	play: Rect,
	march: Rect,
	result: Rect,
	gold: Rect,
	panels: { Rect },
	settings: Rect,
	invite: Rect?,
	notice: Rect,
}

local MIN = 44 -- a thumb

function CampLayout.new(w: number, h: number, touch: boolean, cards: number, panels: number, invite: boolean): Layout
	local k = if touch then math.clamp(h / 390, 0.85, 1.6) else math.clamp(h / 560, 0.9, 1.8)
	local cx, top = w / 2, 4 * k
	-- The right hand block.
	local bw, bh, bg = 80 * k, math.max(58 * k, MIN), 6 * k
	local right = w - 8 * k
	local block = right - 2 * bw - bg
	local out: Layout = {
		k = k,
		clock = { x = cx - 52 * k, y = top, w = 104 * k, h = 44 * k },
		bars = {},
		under = { x = cx - 220 * k, y = top + 46 * k, w = 440 * k, h = 22 * k },
		cards = {},
		play = { x = cx - 112 * k, y = top + 72 * k, w = 224 * k, h = math.max(54 * k, MIN) },
		march = { x = 0, y = 0, w = 0, h = 0 },
		result = { x = 0, y = 0, w = 0, h = 0 },
		gold = { x = block, y = top, w = 2 * bw + bg, h = 36 * k },
		panels = {},
		settings = { x = 0, y = 0, w = 0, h = 0 },
		invite = nil,
		notice = { x = 0, y = 0, w = 0, h = 0 },
	}
	local barW = math.min(130 * k, (block - 12 * k - cx - 58 * k), (w / 2 - 60 * k) * 0.5)
	for side = 1, 2 do
		out.bars[side] =
			{ x = if side == 1 then cx - 58 * k - barW else cx + 58 * k, y = top + 2 * k, w = barW, h = 34 * k }
	end
	-- As wide as the rule lines want, but never under the right hand block.
	local gap = 8 * k
	local half = block - 10 * k - cx
	local uw = math.min(440 * k, 2 * half)
	out.under = { x = cx - uw / 2, y = top + 46 * k, w = uw, h = 22 * k }
	-- Two cards a row (a mode's maps); with more rows than one they are lower.
	local rows, across = math.max(1, math.ceil(cards / 2)), math.clamp(cards, 1, 2)
	local cw = math.min(204 * k, (2 * half - (across - 1) * gap) / across)
	local ch = math.max((if rows > 1 then 48 else 58) * k, MIN)
	local x0 = cx - (across * cw + (across - 1) * gap) / 2
	for i = 1, cards do
		local col, row = (i - 1) % 2, (i - 1) // 2
		table.insert(out.cards, { x = x0 + col * (cw + gap), y = top + 72 * k + row * (ch + 6 * k), w = cw, h = ch })
	end
	local my = top + 72 * k + rows * ch + (rows - 1) * 6 * k + 8 * k
	local mh = math.max(46 * k, MIN)
	out.march = { x = cx - 120 * k, y = my, w = 240 * k, h = mh }
	out.result = { x = cx - 130 * k, y = my + mh + 8 * k, w = 260 * k, h = 58 * k }
	local y = top + 42 * k
	for i = 1, panels do
		local col, row = (i - 1) % 2, (i - 1) // 2
		table.insert(out.panels, { x = block + col * (bw + bg), y = y + row * (bh + bg), w = bw, h = bh })
	end
	y += math.ceil(panels / 2) * (bh + bg)
	local sh = math.max(40 * k, MIN)
	if invite then
		out.settings = { x = block, y = y, w = bw, h = sh }
		out.invite = { x = block + bw + bg, y = y, w = bw, h = sh }
	else
		out.settings = { x = block, y = y, w = 2 * bw + bg, h = sh }
	end
	local nw = math.min(480 * k, w - (if not touch then 40 elseif h >= 600 then 460 else 300))
	out.notice = { x = cx - nw / 2, y = h - 74 * k, w = nw, h = 62 * k }
	return out
end

return CampLayout
