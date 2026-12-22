--!strict
--[[
	PhoneLayout (item 20): where every piece of the battle HUD goes on a touch screen, in real
	pixels inside the safe area (CoreUISafeInsets, notch included). Pure, so a spec can check every
	size for overlaps, off-screen pieces and buttons under 56 px. The PC layout is BeltHud's own.

	- Bottom left is the thumbstick's; the jump button (Roblox's TouchGui: 70 px on small screens,
	  120 on big ones) is left free.
	- The order plates sit in two short rows just left of the jump button, under the right thumb;
	  Position is the biggest and nearest the thumb. Each plate holder includes its 12 px label.
	- Regiment card top left (under Roblox's buttons), tickets and clock top centre, Line/Column/
	  Square top right, the hint line above the plates.
]]

local PhoneLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Layout = {
	jump: Rect,
	stick: Rect,
	plates: { [string]: Rect }, -- plate holders (button + label)
	plateSize: { [string]: number }, -- the button's own size
	card: Rect,
	top: Rect,
	strip: Rect,
	hint: Rect,
	spacing: Rect, -- the − / + pair over Position
}

PhoneLayout.PLATE = 58
PhoneLayout.POSITION = 66
PhoneLayout.GAP = 8
PhoneLayout.LABEL = 16 -- label line under a plate (12 px text)
PhoneLayout.TOP_BAR = 40 -- Roblox's own buttons along the top left

-- Plate ids in the order they are placed: bottom row right to left, then the top row.
PhoneLayout.ORDER = { "Position", "FireNow", "HoldFire", "Charge", "Follow", "Halt" }

-- Roblox's touch jump button for a screen (its TouchGui rules).
function PhoneLayout.jump(w: number, h: number): Rect
	local small = math.min(w, h) <= 500
	if small then
		return { x = w - 95, y = h - 90, w = 70, h = 70 }
	end
	return { x = w - 170, y = h - 210, w = 120, h = 120 }
end

function PhoneLayout.compute(w: number, h: number): Layout
	local gap, label = PhoneLayout.GAP, PhoneLayout.LABEL
	local jump = PhoneLayout.jump(w, h)
	local stick = { x = 0, y = h * 0.45, w = w * 0.4, h = h * 0.55 }
	local plates: { [string]: Rect } = {}
	local sizes: { [string]: number } = {}
	-- Bottom row: Position nearest the jump button, then two more to its left; the top row above.
	local bottom = jump.y + jump.h -- align the row's bottom with the jump button's
	local x = jump.x - gap
	local rows = { { "Position", "FireNow", "HoldFire" }, { "Charge", "Follow", "Halt" } }
	local rowTop = bottom
	for r, row in rows do
		local rowH = 0
		x = jump.x - gap
		for _, id in row do
			local size = if id == "Position" then PhoneLayout.POSITION else PhoneLayout.PLATE
			local hw, hh = size, size + label
			x -= hw
			plates[id] = { x = x, y = rowTop - hh, w = hw, h = hh }
			sizes[id] = size
			x -= gap
			rowH = math.max(rowH, hh)
		end
		-- The top row sits above the bottom one (and above the jump button's top if that is higher).
		rowTop = rowTop - rowH - gap
		if r == 1 then
			rowTop = math.min(rowTop, jump.y + jump.h)
		end
	end
	local platesTop = math.huge
	for _, p in plates do
		platesTop = math.min(platesTop, p.y)
	end
	local pos = plates.Position
	local spacing = { x = pos.x - 6, y = platesTop - gap - 40, w = pos.w + 12, h = 40 }
	local topW = math.min(300, w * 0.36)
	local top = { x = (w - topW) / 2, y = 4, w = topW, h = 40 }
	local cardW = math.min(220, (w - topW) / 2 - 2 * gap)
	local card = { x = gap, y = PhoneLayout.TOP_BAR + 4, w = cardW, h = 84 }
	local stripW = math.min(210, (w - topW) / 2 - 2 * gap)
	local strip = { x = w - stripW - gap, y = 4, w = stripW, h = 34 }
	local hintW = math.min(320, w * 0.45)
	local hint = {
		x = math.max(w * 0.42, jump.x + jump.w - hintW),
		y = spacing.y - gap - 22,
		w = hintW,
		h = 22,
	}
	hint.x = math.min(hint.x, w - hintW - gap)
	return {
		jump = jump,
		stick = stick,
		plates = plates,
		plateSize = sizes,
		card = card,
		top = top,
		strip = strip,
		hint = hint,
		spacing = spacing,
	}
end

-- Every rect by name (for checks).
function PhoneLayout.rects(l: Layout): { [string]: Rect }
	local out: { [string]: Rect } = {
		jump = l.jump,
		stick = l.stick,
		card = l.card,
		top = l.top,
		strip = l.strip,
		hint = l.hint,
		spacing = l.spacing,
	}
	for id, r in l.plates do
		out["plate:" .. id] = r
	end
	return out
end

function PhoneLayout.overlap(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return PhoneLayout
