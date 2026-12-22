--!strict
--[[
	PhoneSmall (phone layout v3, Dec 22: docs/ui/phone-small/SPEC.md): small round buttons by the
	right thumb instead of the dial (Jeremy: the dial was too screen heavy). Pure layout and items,
	tested in Lune; PhoneSmallHud draws them.
	- Fire (r 36): red with a brass ring when loaded; dark with the ring filling and the seconds left
	  while loading; Place while laying out a line; Engaged while locked.
	- Jump (r 25), Position (r 22, a planted flag), Orders (r 22, three bars; open: an X).
	- Orders open: a row left of the Orders button (Follow / Halt, the formation, Hold fire, Charge),
	  58 px apart (50 on short phones), 13 px labels under. Laying out a line the row is Cancel,
	  Closer, Wider.
	- "32 men" under Fire. Everything from the right and bottom edges, in safe-area px.
]]

local PhoneSmall = {}

-- What the layout draws from (the same view the dial had; BeltHud builds it).
export type Mode = "Orders" | "Position" | "Formation" | "Locked"
export type View = {
	mode: Mode,
	formation: string,
	following: boolean,
	marching: boolean,
	holdFire: boolean,
	chargeReady: boolean,
	inRange: boolean,
	fallBack: boolean,
}
export type Item = { id: string, label: string, icon: string?, on: boolean?, dim: boolean? }

export type Circle = { x: number, y: number, r: number }
export type Layout = {
	w: number,
	h: number,
	s: number,
	fire: Circle,
	jump: Circle,
	position: Circle,
	orders: Circle,
	men: { x: number, y: number },
	rowY: number,
	rowStep: number,
	rowR: number,
}

PhoneSmall.TABLET = 1.25 -- scale on a tablet (shorter side 600 px or more)
PhoneSmall.LABEL = 13

function PhoneSmall.layout(w: number, h: number): Layout
	local s = if math.min(w, h) >= 600 then PhoneSmall.TABLET else 1
	local function at(fromRight: number, fromBottom: number, r: number): Circle
		return { x = w - fromRight * s, y = h - fromBottom * s, r = r * s }
	end
	return {
		w = w,
		h = h,
		s = s,
		fire = at(62, 68, 36),
		jump = at(58, 144, 25),
		position = at(122, 120, 22),
		orders = at(136, 62, 22),
		men = { x = w - 62 * s, y = h - 11 * s },
		rowY = h - 68 * s,
		rowStep = (if w < 700 then 50 else 58) * s,
		rowR = 22 * s,
	}
end

-- The row's buttons (n of them), right to left ending 72 px left of the Orders button.
function PhoneSmall.row(l: Layout, n: number): { Circle }
	local out: { Circle } = {}
	for k = 1, n do
		table.insert(out, { x = l.orders.x - 72 * l.s - (n - k) * l.rowStep, y = l.rowY, r = l.rowR })
	end
	return out
end

-- The row's items for a view (nil: the row is shut).
function PhoneSmall.items(v: View, open: boolean): { Item }?
	if v.mode == "Position" then
		return {
			{ id = "Cancel", label = "Cancel" },
			{ id = "Closer", label = "Closer" },
			{ id = "Wider", label = "Wider" },
		}
	end
	if not open then
		return nil
	end
	local locked = v.mode == "Locked"
	local halt = v.following or v.marching
	local items: { Item } = {
		{ id = if halt then "Halt" else "Follow", label = if halt then "Halt" else "Follow", on = v.following },
		{ id = "Formation:" .. PhoneSmall.nextFormation(v.formation), label = v.formation, icon = v.formation },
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

-- The Fire button: what it does and says (as the dial's heart did).
function PhoneSmall.fire(v: View, loadedShare: number, secondsLeft: number): (string, string, boolean)
	if v.mode == "Position" then
		return "Place", "Place", false
	elseif v.mode == "Locked" then
		return "None", "Engaged", true
	elseif loadedShare < 1 then
		return "None", string.format("%d", math.max(1, math.ceil(secondsLeft))), true
	end
	return "FireNow", "Fire", not v.inRange
end

-- Line, Column, Square in turn (the row's formation button cycles and the row stays open).
function PhoneSmall.nextFormation(f: string): string
	if f == "Line" then
		return "Column"
	elseif f == "Column" then
		return "Square"
	end
	return "Line"
end

-- Every hit circle of a layout with a row of n open (for specs): name -> circle.
function PhoneSmall.hits(l: Layout, n: number): { [string]: Circle }
	local out: { [string]: Circle } = {
		fire = l.fire,
		jump = l.jump,
		position = l.position,
		orders = l.orders,
	}
	for k, c in PhoneSmall.row(l, n) do
		out["row" .. k] = c
	end
	return out
end

return PhoneSmall
