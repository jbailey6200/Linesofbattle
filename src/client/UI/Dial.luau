--!strict
--[[
	Dial (phone HUD, Dec 22 design: docs/ui/phone-dial/SPEC.md): the corner dial's geometry, its
	hit test and what each segment is in each mode. Pure, so Lune specs check it at every screen
	size; DialHud draws it and InputController acts on it.

	- A disc hanging off the bottom right corner: centre 96 px in from the right edge and 64 px up
	  from the bottom, radius 152 at 844 x 390; 0.92 under 380 px high, at most 1.25 on tablets.
	- Heart (radius 52): Fire (Place in Position mode). Ring: equal segments from 203 to 68 degrees,
	  counter-clockwise from screen right, between the heart and the rim.
	- Hit test by angle and distance from the centre, never by boxes.
	- Modes: Orders (Position, Follow or Halt, formation, Hold fire, Charge), Position (Cancel,
	  Closer, Wider; heart Place), Formation (Line, Column, Square), Locked (ring dim; Fall back
	  after 3 s of fighting).
]]

local Dial = {}

Dial.CX, Dial.CY = 96, 64 -- from the right and bottom screen edges at scale 1
Dial.RI, Dial.RO = 52, 152
Dial.A0, Dial.A1 = 203, 68 -- the ring's arc, degrees counter-clockwise from screen right
Dial.SHORT = 380 -- screens under this many px high draw the dial smaller
Dial.SHORT_SCALE = 0.92 -- (the design says 0.9; 0.92 keeps five segments 44 px wide at mid depth)
Dial.MAX_SCALE = 1.25
Dial.TEXT = 14 -- label size in real px (13 or more)
Dial.FORMATION_SECONDS = 4 -- the formation choice closes after this

export type Layout = { cx: number, cy: number, s: number, ri: number, ro: number, w: number, h: number }
export type Item = { id: string, label: string, on: boolean?, dim: boolean? }
export type Mode = "Orders" | "Position" | "Formation" | "Locked"

-- The dial for a screen w x h px (the safe area's size; the dial hangs off its bottom right).
function Dial.layout(w: number, h: number): Layout
	local s = 1
	if h < Dial.SHORT then
		s = Dial.SHORT_SCALE
	elseif h > 600 then
		s = math.min(Dial.MAX_SCALE, h / 600)
	end
	return {
		cx = w - Dial.CX * s,
		cy = h - Dial.CY * s,
		s = s,
		ri = Dial.RI * s,
		ro = Dial.RO * s,
		w = w,
		h = h,
	}
end

-- The angle (degrees, counter-clockwise from screen right, 0..360) and distance of a screen point
-- from the dial's centre.
function Dial.polar(l: Layout, x: number, y: number): (number, number)
	local dx, dy = x - l.cx, l.cy - y -- screen y runs down
	local a = math.deg(math.atan2(dy, dx)) % 360
	return a, math.sqrt(dx * dx + dy * dy)
end

-- What a touch at (x, y) is on: "heart", a ring segment index 1..n (from the A0 end), "disc"
-- (inside the dial but between segments' arc ends), or nil (off the dial).
function Dial.hit(l: Layout, x: number, y: number, n: number): (string | number)?
	local a, d = Dial.polar(l, x, y)
	if d <= l.ri then
		return "heart"
	end
	if d > l.ro then
		return nil
	end
	if a <= Dial.A0 and a >= Dial.A1 then
		local step = (Dial.A0 - Dial.A1) / n
		return math.clamp(math.floor((Dial.A0 - a) / step) + 1, 1, n)
	end
	return "disc"
end

-- Is (x, y) on the dial at all (the disc, which sinks the touch so the camera doesn't turn)?
function Dial.inside(l: Layout, x: number, y: number): boolean
	local _, d = Dial.polar(l, x, y)
	return d <= l.ro
end

-- The middle of segment i of n (for its icon and label), as a screen point.
function Dial.segmentCentre(l: Layout, i: number, n: number): (number, number)
	local step = (Dial.A0 - Dial.A1) / n
	local a = math.rad(Dial.A0 - step * (i - 0.5))
	local r = (l.ri + l.ro) / 2 + 4 * l.s
	return l.cx + r * math.cos(a), l.cy - r * math.sin(a)
end

-- The smaller side of a segment's touch area where the thumb lands: its width along the ring at
-- mid depth, and the ring's depth. (Wedges narrow toward the heart: 28 px at its inner edge.)
function Dial.segmentMinSide(l: Layout, n: number): number
	local step = math.rad((Dial.A0 - Dial.A1) / n)
	return math.min((l.ri + l.ro) / 2 * step, l.ro - l.ri)
end

export type View = {
	mode: Mode,
	formation: string, -- the current one
	following: boolean,
	marching: boolean,
	holdFire: boolean,
	chargeReady: boolean,
	inRange: boolean,
	fallBack: boolean, -- locked and 3 s into the fight
}

-- The ring's items for a view.
function Dial.items(v: View): { Item }
	if v.mode == "Position" then
		return {
			{ id = "Cancel", label = "Cancel" },
			{ id = "Closer", label = "Closer" },
			{ id = "Wider", label = "Wider" },
		}
	elseif v.mode == "Formation" then
		local out: { Item } = {}
		for _, f in { "Line", "Column", "Square" } do
			table.insert(out, { id = "Formation:" .. f, label = f, on = f == v.formation })
		end
		return out
	end
	local locked = v.mode == "Locked"
	local halt = v.following or v.marching
	local items: { Item } = {
		{ id = "Position", label = "Position" },
		{ id = if halt then "Halt" else "Follow", label = if halt then "Halt" else "Follow", on = v.following },
		{ id = "Formation", label = v.formation },
		{ id = "HoldFire", label = "Hold fire", on = v.holdFire },
		{ id = "Charge", label = "Charge", dim = not v.chargeReady },
	}
	if locked then
		for _, it in items do
			it.dim = true
		end
		if v.fallBack then
			items[1] = { id = "FallBack", label = "Fall back" }
		end
	end
	return items
end

-- The heart: what it does and says.
function Dial.heart(v: View, loadedShare: number, secondsLeft: number): (string, string, boolean)
	if v.mode == "Position" then
		return "Place", "Place", false
	elseif v.mode == "Locked" then
		return "None", "Engaged", true
	elseif loadedShare < 1 then
		return "None", string.format("%d s", math.max(1, math.ceil(secondsLeft))), true
	end
	return "FireNow", "Fire", not v.inRange
end

-- The men tab on the dial's left foot, and the one hint line above it (screen rects).
function Dial.menTab(l: Layout): { x: number, y: number, w: number, h: number }
	local w, h = 120 * l.s, 34 * l.s
	return { x = l.cx - l.ro - w + 14 * l.s, y = l.h - h, w = w, h = h }
end

function Dial.hintLine(l: Layout): { x: number, y: number, w: number, h: number }
	local tab = Dial.menTab(l)
	local w = 300
	return { x = math.max(8, tab.x + tab.w - w), y = tab.y - 26, w = w, h = 22 }
end

-- Jump (Jeremy Dec 22: keep jump): our own button in the dial's style, hugging the top of the dial,
-- 24 px right of its centre and 188 px above it at scale 1, 54 px across. Roblox's own stays hidden.
Dial.JUMP_DX, Dial.JUMP_DY, Dial.JUMP_R = 24, 188, 27
function Dial.jump(l: Layout): (number, number, number)
	return l.cx + Dial.JUMP_DX * l.s, l.cy - Dial.JUMP_DY * l.s, Dial.JUMP_R * l.s
end

-- Room kept for a later bar of three slots (pistol, sword, spyglass), 58 x 52 px each (50 wide on
-- short phones), along the
-- bottom edge against the left end of the men tab. Reserved only: nothing is drawn there yet.
Dial.SLOT_W, Dial.SLOT_H, Dial.SLOTS = 58, 52, 3
function Dial.weaponBar(l: Layout): { x: number, y: number, w: number, h: number }
	local tab = Dial.menTab(l)
	-- On short phones (the dial below full size) the slots narrow to 50 px, so the bar stays out
	-- of the room a thumb drags the stick at 667 x 375.
	local w = (if l.s < 1 then 50 else Dial.SLOT_W) * Dial.SLOTS
	return { x = tab.x - w, y = l.h - Dial.SLOT_H, w = w, h = Dial.SLOT_H }
end

return Dial
