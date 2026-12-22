--!strict
--[[
	BrassLayout: the brass HUD (Jeremy's UI concept, Dec 22) as numbers and words, tested in Lune.
	- Position P, then the six orders in a row, bottom centre: Follow Z, Halt X, Fire F, Hold Fire H,
	  Charge C, and one formation plate G set by the kind of unit. While a line is laid out the row
	  is Cancel, Closer, Wider, Place; with a mouse, Closer and Wider wear a mouse with its wheel
	  turning instead of a key, so players learn the wheel (Jeremy Dec 22).
	- Touch: one button for the spyglass over the jump button (keys: hold Shift). Ribbons and clock top centre; the map
	  top right; "32 of 40 men" bottom left (touch: under the clock).
	Rects are in pixels of the safe area. BrassHud draws them.
]]

local BrassLayout = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Item = {
	id: string, -- as InputController.press knows it
	arg: any?,
	label: string,
	icon: string,
	key: string?,
	wheel: number?, -- the mouse wheel does this: 1 rolled up, -1 rolled down
	on: boolean?,
	dim: boolean?,
	tip: string?, -- the parchment's words (Strings.Hud tips)
}
export type Layout = {
	touch: boolean,
	unit: number, -- pixels per unit of the concept picture
	plates: { Rect },
	keys: { Rect }, -- empty on touch
	wheels: { Rect }, -- the mouse picture over a plate; empty on touch
	rail: Rect?,
	glass: Rect?, -- touch: the spyglass button, over Roblox's jump button
	clock: Rect,
	ribbons: { Rect },
	counts: { Rect },
	men: Rect,
	map: Rect,
	hint: Rect,
	lane: { left: number, right: number }, -- touch: between the thumbstick and the jump button
}

-- The concept's own measures (units): a plate, a key tab, the mouse.
local PLATE_W, PLATE_H, PLATE_GAP = 83, 74, 6
local KEY_W, KEY_H = 22, 20
local WHEEL_W, WHEEL_H = 24, 34

function BrassLayout.new(w: number, h: number, touch: boolean, plates: number): Layout
	local tablet = touch and math.min(w, h) >= 600
	local u, pw, ph, gap, left, right, bottom
	if touch then
		-- Between Roblox's thumbstick and its jump button (70 px on a phone, 120 on a tablet).
		left, right = if tablet then 200 else 150, w - (if tablet then 184 else 106)
		gap, bottom = 5, 8
		pw = math.min(if tablet then 84 else 64, (right - left - 6 * gap) / 7)
		ph = pw * 58 / 64
		u = pw / PLATE_W
	else
		u = math.clamp(h / 1080 * 1.62, 0.95, 2.6)
		u = math.min(u, (w * 0.7) / (7 * PLATE_W + 6 * PLATE_GAP))
		left, right = 0, w
		gap, bottom = PLATE_GAP * u, 9 * u
		pw, ph = PLATE_W * u, PLATE_H * u
	end
	local width = plates * pw + (plates - 1) * gap
	local x0 = (left + right - width) / 2
	local y0 = h - bottom - ph
	local out: Layout = {
		touch = touch,
		unit = u,
		plates = {},
		keys = {},
		wheels = {},
		rail = nil,
		glass = nil,
		clock = { x = 0, y = 0, w = 0, h = 0 },
		ribbons = {},
		counts = {},
		men = { x = 0, y = 0, w = 0, h = 0 },
		map = { x = 0, y = 0, w = 0, h = 0 },
		hint = { x = 0, y = 0, w = 0, h = 0 },
		lane = { left = left, right = right },
	}
	for i = 1, plates do
		local x = x0 + (i - 1) * (pw + gap)
		table.insert(out.plates, { x = x, y = y0, w = pw, h = ph })
		if not touch then
			table.insert(out.keys, { x = x + pw / 2 - KEY_W * u / 2, y = y0 - 12 * u, w = KEY_W * u, h = KEY_H * u })
			table.insert(
				out.wheels,
				{ x = x + pw / 2 - WHEEL_W * u / 2, y = y0 - (WHEEL_H - 8) * u, w = WHEEL_W * u, h = WHEEL_H * u }
			)
		end
	end
	if not touch then
		out.rail = { x = x0, y = y0 - 7 * u, w = width + 14 * u, h = 3 * u }
	end
	-- Top centre, hung from the edge.
	local v = if touch then (if tablet then 1 else 0.72) else u * 0.957
	local cx, ty = w / 2, if touch then 4 else 9 * u
	out.clock = { x = cx - 47 * v, y = ty, w = 94 * v, h = 40 * v }
	out.ribbons = {
		{ x = cx - 190 * v, y = ty + 6 * v, w = 143 * v, h = 34.7 * v },
		{ x = cx + 47 * v, y = ty + 6 * v, w = 143 * v, h = 34.7 * v },
	}
	out.counts = {
		{ x = cx - 126 * v, y = ty + 27 * v, w = 82 * v, h = 20 * v },
		{ x = cx + 44 * v, y = ty + 27 * v, w = 82 * v, h = 20 * v },
	}
	local d = if touch then (if tablet then 130 else 92) else 130 * u
	out.map = { x = w - d - (if touch then 14 else 14 * u), y = if touch then 8 else 11 * u, w = d, h = d }
	out.men = if touch
		then { x = cx - 60, y = ty + 48 * v, w = 120, h = 16 }
		else { x = 11 * u, y = h - 35 * u, w = 117 * u, h = 26 * u }
	local hh = if touch then 18 else 15 * u
	out.hint = { x = (left + right) / 2 - 220, y = y0 - hh - (if touch then 8 else 30 * u), w = 440, h = hh }
	if touch then
		-- Roblox's jump button is 70 px on a phone, 120 on a tablet, in the bottom right corner.
		local s = if tablet then 84 else 62
		local mid, top = w - (if tablet then 110 else 60), h - (if tablet then 210 else 90)
		out.glass = { x = mid - s / 2, y = top - s - 10, w = s, h = s }
	end
	return out
end

-- The formation each kind of unit has on its plate besides the plain line; the plate then turns
-- into Form Line. Light infantry plants stakes instead, and the plate then takes them up.
BrassLayout.FORMATION = {
	Line = { formation = "Square", icon = "square" },
	Light = { formation = "Stakes", icon = "stakes" },
	Cavalry = { formation = "Wedge", icon = "wedge" },
} :: { [string]: { formation: string, icon: string } }

function BrassLayout.items(v: any, touch: boolean, loaded: number, strings: any): { Item }
	local s = strings.Hud
	if v.positionArmed then
		return {
			{ id = "Dial:Cancel", label = s.Cancel, icon = "cancel", key = "P" },
			{ id = "Dial:Closer", label = s.Closer, icon = "column", wheel = -1 },
			{ id = "Dial:Wider", label = s.Wider, icon = "line", wheel = 1 },
			{ id = "Dial:Place", label = s.Place, icon = "position", key = "Enter", on = true },
		}
	end
	local cavalry, guns = v.role == "Cavalry", v.role == "Artillery"
	-- Locked into a charge: orders wait, so every plate is dimmed but Fall Back once it works.
	local can = v.canOrder == true and v.locked ~= true
	local out: { Item } = {}
	if touch and v.locked and v.fallBack then
		table.insert(out, { id = "Dial:FallBack", label = s.FallBack, icon = "position", on = true })
	else
		table.insert(
			out,
			{ id = "Position", label = s.Position, icon = "position", key = "P", dim = not can, tip = s.PositionTip }
		)
	end
	local muskets = can and not cavalry
	local f = BrassLayout.FORMATION[v.role]
	local target = if f == nil
		then nil
		elseif v.role == "Light" then (if v.stakes then "NoStakes" else "Stakes")
		elseif v.formation == f.formation then "Line"
		else f.formation
	local rest: { Item } = {
		{
			id = "Follow",
			label = s.Follow,
			icon = "follow",
			key = "Z",
			on = v.following == true,
			dim = not can,
			tip = s.FollowTip,
			arg = not v.following,
		},
		{ id = "Halt", label = s.Halt, icon = "halt", key = "X", dim = not can, tip = s.HaltTip },
		{
			id = "FireNow",
			-- On the march with empty muskets: it says what gets them loaded.
			label = if muskets and loaded < 1 and v.marching then s.HaltToLoad else s.Fire,
			icon = "fire",
			key = "F",
			dim = not muskets or loaded < 1,
			tip = s.FireTip,
		},
		{
			id = "HoldFire",
			label = s.HoldFire,
			icon = "hold",
			key = "H",
			on = v.holdFire == true,
			dim = not muskets,
			tip = s.HoldFireTip,
			arg = not v.holdFire,
		},
		{
			id = "Charge",
			label = s.Charge,
			icon = if cavalry then "sabres" else "charge",
			key = "C",
			on = v.chargeArmed == true,
			dim = not can or guns or v.formation == "Square" or v.chargeReady == false,
			tip = s.ChargeTip,
		},
		{
			id = "Formation",
			arg = target,
			label = if target then s["Form" .. target] else s.FormLine,
			on = v.staking == true,
			icon = if target == nil or target == "Line" then "line" else (f :: any).icon,
			key = "G",
			dim = not can or target == nil,
			tip = if target then s["Form" .. target .. "Tip"] else nil,
		},
	}
	for _, it in rest do
		table.insert(out, it)
	end
	return out
end

-- A place on the map: north (+z) up, so east is -x (what a man facing north has on his right).
-- Returns 0..1 across the map; past the rim it is held on it.
function BrassLayout.onMap(x: number, z: number, atX: number, atZ: number, range: number): (number, number)
	local dx, dy = -(x - atX) / range, -(z - atZ) / range
	local d = math.sqrt(dx * dx + dy * dy)
	if d > 0.8 then
		dx, dy = dx / d * 0.8, dy / d * 0.8
	end
	return 0.5 + dx / 2, 0.5 + dy / 2
end

return BrassLayout
