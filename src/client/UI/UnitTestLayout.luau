--!strict
--[[
	UnitTestLayout: where the unit testing ground's panel goes (UnitTestController), as numbers,
	tested in Lune (tests/UnitTestLayout.spec.luau). The left edge of the safe area: a "Test" button
	that shows and hides it, the panel under it, both clear of everything the brass HUD draws
	(BrassLayout: the ribbons and clock at the top, the map, the order plates and the men count at
	the bottom) and, on touch, of Roblox's thumbstick in the bottom left. The panel scrolls when its
	rows don't fit.
	Rects are in pixels of the safe area, like BrassLayout's.
]]

local BrassLayout = require("./BrassLayout")

local UnitTestLayout = {}

export type Rect = BrassLayout.Rect
export type Layout = {
	toggle: Rect, -- the Test / Hide button
	panel: Rect, -- the scrolling panel under it
	row: number, -- a button's height
	text: number, -- text size
}

local EDGE = 8
local GAP = 6

local function across(r: Rect, x: number, w: number): boolean
	return r.w > 0 and r.h > 0 and r.x < x + w and r.x + r.w > x
end

-- The brass HUD's rects on this screen (every one the panel must keep clear of).
function UnitTestLayout.hud(w: number, h: number, touch: boolean): { Rect }
	local l = BrassLayout.new(w, h, touch, BrassLayout.PLATES)
	local out: { Rect } = {}
	for _, list in { l.plates, l.keys, l.wheels, l.ribbons, l.counts, l.stamina, l.pair } do
		for _, r in list do
			table.insert(out, r)
		end
	end
	for _, r in { l.rail, l.glass, l.eagle, l.clock, l.men, l.map, l.hint } do
		if r then
			table.insert(out, r)
		end
	end
	return out
end

function UnitTestLayout.new(w: number, h: number, touch: boolean): Layout
	local phone = touch and math.min(w, h) < 600
	local width = if phone then 176 elseif touch then 220 else 236
	local toggleW = if phone then 72 else 88
	local row = if touch then 44 else 34
	-- The highest each can start (below what the HUD hangs from the top edge across its width), and
	-- the lowest the panel can reach.
	local toggleTop, panelTop, bottom = EDGE, EDGE, h - EDGE
	if touch then
		-- Roblox's thumbstick takes the bottom left.
		bottom = math.min(bottom, h - math.max(150, h * 0.4))
	end
	for _, r in UnitTestLayout.hud(w, h, touch) do
		local high = r.y + r.h / 2 < h / 2
		if high and across(r, EDGE, toggleW) then
			toggleTop = math.max(toggleTop, r.y + r.h + GAP)
		end
		if across(r, EDGE, width) then
			if high then
				panelTop = math.max(panelTop, r.y + r.h + GAP)
			else
				bottom = math.min(bottom, r.y - GAP)
			end
		end
	end
	local py = math.max(panelTop, toggleTop + row + GAP)
	return {
		toggle = { x = EDGE, y = toggleTop, w = toggleW, h = row },
		panel = { x = EDGE, y = py, w = width, h = math.max(bottom - py, row) },
		row = row,
		text = 14,
	}
end

return UnitTestLayout
