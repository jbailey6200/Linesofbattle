--!strict
--[[
	BrassLayout: the brass HUD (Jeremy's UI concept, Dec 22) as numbers and words, tested in Lune.
	- Position P, then the six orders in a row, bottom centre: Follow Z, Halt X, Fire F, Hold Fire H,
	  Charge C, and one formation plate G set by the kind of unit. While a line is laid out the row
	  is Cancel and Place (Closer and Wider went with the spacing control, Dec 24).
	- Touch: plates are at least 52 px (Jeremy's audit, Dec 24). Where a row of that size doesn't fit
	  between the thumbstick and the jump button, the last plates stand in a second row over its right
	  end. Cavalry have no Fire and Hold Fire: no plates for what a unit can't do.
	- After a gamepad was used the plates name its buttons (pad) instead of keys.
	- The settings button is left of the map; the first battles' prompt line (UI/Teach) over the hint.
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
	pad: string?, -- the gamepad button (an Enum.KeyCode name)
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
	eagle: Rect?, -- touch: the view from above, under the settings
	clock: Rect,
	ribbons: { Rect },
	counts: { Rect },
	stamina: { Rect }, -- under each side's ribbon, its outer end (only my own side's shows)
	pair: { Rect }, -- Take and Hold: the line about my pair, under my side's stamina bar
	men: Rect,
	map: Rect,
	hint: Rect,
	prompt: Rect, -- the first battles' prompt
	settings: Rect,
	lane: { left: number, right: number }, -- touch: between the thumbstick and the jump button
}

-- The concept's own measures (units): a plate, a key tab, the mouse.
local PLATE_W, PLATE_H, PLATE_GAP = 83, 74, 6
local KEY_W, KEY_H = 22, 20
local WHEEL_W, WHEEL_H = 24, 34

-- The order bar's usual number of plates (Position, Follow, Run, Halt, Fire, Hold Fire, Charge, the
-- formation): plates are sized for this many, so a shorter row (Position's four) keeps their size.
BrassLayout.PLATES = 8
BrassLayout.TOUCH_MIN = 52 -- a plate on touch, both ways

function BrassLayout.new(w: number, h: number, touch: boolean, plates: number): Layout
	local tablet = touch and math.min(w, h) >= 600
	local n = math.max(plates, BrassLayout.PLATES)
	local row = plates -- how many stand in the bottom row
	local u, pw, ph, gap, left, right, bottom
	if touch then
		-- Between Roblox's thumbstick and its jump button (70 px on a phone, 120 on a tablet).
		left, right = if tablet then 200 else 150, w - (if tablet then 184 else 106)
		gap, bottom = 5, 8
		local room = right - left
		row = math.min(plates, math.max(1, (room + gap) // (BrassLayout.TOUCH_MIN + gap)))
		pw = math.min(if tablet then 84 else 64, (room - (row - 1) * gap) / row)
		ph = math.max(pw * 58 / 64, BrassLayout.TOUCH_MIN)
		u = pw / PLATE_W
	else
		u = math.clamp(h / 1080 * 1.62, 1.4, 2.6) -- (a laptop's 768 rows: at 1.15 its words were 9 px)
		u = math.min(u, (w * 0.7) / (n * PLATE_W + (n - 1) * PLATE_GAP))
		left, right = 0, w
		gap, bottom = PLATE_GAP * u, 9 * u
		pw, ph = PLATE_W * u, PLATE_H * u
	end
	local width = row * pw + (row - 1) * gap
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
		eagle = nil,
		clock = { x = 0, y = 0, w = 0, h = 0 },
		ribbons = {},
		counts = {},
		stamina = {},
		pair = {},
		men = { x = 0, y = 0, w = 0, h = 0 },
		map = { x = 0, y = 0, w = 0, h = 0 },
		hint = { x = 0, y = 0, w = 0, h = 0 },
		prompt = { x = 0, y = 0, w = 0, h = 0 },
		settings = { x = 0, y = 0, w = 0, h = 0 },
		lane = { left = left, right = right },
	}
	for i = 1, plates do
		local x, y = x0 + (i - 1) * (pw + gap), y0
		if i > row then -- the second row: over the right end of the first
			x, y = x0 + width - (plates - i + 1) * (pw + gap) + gap, y0 - ph - gap
		end
		table.insert(out.plates, { x = x, y = y, w = pw, h = ph })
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
	-- The stamina bar (Jeremy Dec 22: "a stamina bar underneath the main red health bar"): under the
	-- ribbon's outer end, below its count plate and clear of Take and Hold's badges in the middle.
	local sh = if touch then math.max(12 * v, 12) else 14 * v
	local sw = 78 * v
	out.stamina = {
		{ x = cx - 186 * v, y = ty + 49 * v, w = sw, h = sh },
		{ x = cx + 186 * v - sw, y = ty + 49 * v, w = sw, h = sh },
	}
	local d = if touch then (if tablet then 130 else 92) else 130 * u
	out.map = { x = w - d - (if touch then 14 else 14 * u), y = if touch then 8 else 11 * u, w = d, h = d }
	out.men = if touch
		then { x = cx - 60, y = ty + 48 * v, w = 120, h = 16 }
		else { x = 11 * u, y = h - 35 * u, w = 117 * u, h = 26 * u }
	-- The line about my pair (Take and Hold, "With the 3rd: Even, firing on the 4th"): small, under
	-- the stamina bar, clear of the men count on a phone; 10 px or more (13 on a computer).
	local pairH = math.max(14 * v, 13)
	local py = ty + 49 * v + sh + 2
	if touch then
		py = math.max(py, out.men.y + out.men.h + 2)
	end
	local pairW = 200 * v
	out.pair = {
		{ x = cx - 186 * v, y = py, w = pairW, h = pairH },
		{ x = cx + 186 * v - pairW, y = py, w = pairW, h = pairH },
	}
	local hh = if touch then 18 else 15 * u
	local hy = y0 - hh - (if touch then 8 else 30 * u)
	out.hint = { x = (left + right) / 2 - 220, y = hy, w = 440, h = hh }
	local second = plates - row
	if touch then
		-- Over the plates, beside those of the second row.
		local w0 = math.min(right - left - second * (pw + gap), 440)
		local mid = if second > 0 then left + w0 / 2 else (left + right) / 2
		out.hint = { x = mid - w0 / 2, y = hy, w = w0, h = hh }
		out.prompt = { x = mid - w0 / 2, y = hy - 42, w = w0, h = 40 }
	else
		out.prompt = { x = w / 2 - 175 * u, y = hy - 32 * u, w = 350 * u, h = 27 * u }
	end
	local sd = if touch then 44 else 30 * u
	out.settings = { x = out.map.x - sd - (if touch then 6 else 8 * u), y = out.map.y, w = sd, h = sd }
	if touch then
		-- Roblox's jump button is 70 px on a phone, 120 on a tablet, in the bottom right corner.
		local s = if tablet then 84 else 62
		local mid, top = w - (if tablet then 110 else 60), h - (if tablet then 210 else 90)
		out.eagle = { x = out.settings.x, y = out.settings.y + sd + 6, w = sd, h = sd }
		out.glass = { x = mid - s / 2, y = top - s - 10, w = s, h = s }
	end
	return out
end

-- The formation each kind of unit has on its plate besides the plain line; the plate then turns
-- into Form Line. Light infantry plants stakes instead, and the plate then takes them up.
-- Under this much stamina a regiment can't run or charge (Balance.stamina.minRun).
BrassLayout.STAMINA_MIN = 25

BrassLayout.FORMATION = {
	Line = { formation = "Square", icon = "square" },
	Light = { formation = "Stakes", icon = "stakes" },
	Cavalry = { formation = "Wedge", icon = "wedge" },
} :: { [string]: { formation: string, icon: string } }

function BrassLayout.items(v: any, touch: boolean, loaded: number, strings: any): { Item }
	local s = strings.Hud
	if v.positionArmed then
		return {
			{ id = "Dial:Cancel", label = s.Cancel, icon = "cancel", key = "P", pad = "ButtonB" },
			{ id = "Dial:Place", label = s.Place, icon = "position", key = "Enter", pad = "ButtonR2", on = true },
		}
	end
	local cavalry, guns = v.role == "Cavalry", v.role == "Artillery"
	-- Locked into a charge: orders wait, so every plate is dimmed but Fall Back once it works.
	local can = v.canOrder == true and v.locked ~= true
	local out: { Item } = {}
	if touch and v.locked and v.fallBack then
		table.insert(out, { id = "Dial:FallBack", label = s.FallBack, icon = "position", on = true })
	else
		table.insert(out, {
			id = "Position",
			label = s.Position,
			icon = "position",
			key = "P",
			pad = "ButtonR2",
			dim = not can,
			tip = s.PositionTip,
		})
	end
	local muskets = can and not cavalry
	local tired = (v.stamina or 100) < BrassLayout.STAMINA_MIN
	local f = BrassLayout.FORMATION[v.role]
	local target = if f == nil
		then nil
		elseif v.role == "Light" then (if v.stakes then "NoStakes" else "Stakes")
		elseif v.formation == f.formation then "Line"
		else f.formation
	-- Guns (Jeremy Dec 24): round shot or canister, the one ordered lit, and limber up or unlimber.
	local changing = v.changing == true
	if guns then
		target = if v.formation == "Limbered" then "Unlimbered" else "Limbered"
	end
	-- (The small mortar is picked up and set down.)
	local word = if target and v.carried then (if target == "Limbered" then "Carry" else "SetDown") else target
	local aloft = v.carried == true and (v.formation == "Limbered" or changing) -- in its crew's hands
	local rest: { Item } = {
		{
			id = "Follow",
			label = s.Follow,
			icon = "follow",
			key = "Z",
			pad = "ButtonB",
			on = v.following == true,
			dim = not can,
			tip = s.FollowTip,
			arg = not v.following,
		},
		{
			-- Walk unless told to run (Jeremy Dec 22): lit while they run, dim when too tired to start.
			id = "Run",
			label = s.Run,
			icon = "run",
			key = "R",
			pad = "ButtonL3",
			on = v.running == true,
			dim = not can or (v.running ~= true and tired),
			tip = if v.running then s.RunOnTip elseif tired then s.RunTiredTip else s.RunTip,
			arg = not v.running,
		},
		{ id = "Halt", label = s.Halt, icon = "halt", key = "X", pad = "DPadDown", dim = not can, tip = s.HaltTip },
		{
			id = "FireNow",
			-- On the march with empty muskets: it says what gets them loaded.
			label = if muskets and loaded < 1 and v.marching then s.HaltToLoad else s.Fire,
			icon = "fire",
			key = "F",
			pad = "DPadUp",
			dim = not muskets or loaded < 1,
			tip = s.FireTip,
		},
		{
			id = "HoldFire",
			label = s.HoldFire,
			icon = "hold",
			key = "H",
			pad = "DPadLeft",
			on = v.holdFire == true,
			dim = not muskets,
			tip = s.HoldFireTip,
			arg = not v.holdFire,
		},
		{
			id = "Charge",
			-- Too tired: it says so (Dec 22), so a dim Charge isn't a mystery.
			label = if tired and not guns then s.Tired else s.Charge,
			icon = if cavalry then "sabres" else "charge",
			key = "C",
			pad = "DPadRight",
			on = v.chargeArmed == true,
			dim = not can or guns or v.formation == "Square" or v.chargeReady == false or tired,
			tip = if tired then s.ChargeTiredTip else s.ChargeTip,
		},
		{
			id = "Formation",
			arg = target,
			-- On a phone eight plates are narrow: "Form Square" came to 8 px, so the short name.
			label = if guns and changing
				then (if v.carried
					then (if target == "Unlimbered" then s.PickingUp else s.SettingDown)
					else (if target == "Unlimbered" then s.LimberingUp else s.Unlimbering))
				elseif touch then s["Short" .. (word or "Line")]
				else (if word then s["Form" .. word] else s.FormLine),
			on = v.staking == true or (guns and changing),
			icon = if guns
				then (if target == "Limbered" then "limber" else "unlimber")
				elseif target == nil or target == "Line" then "line"
				else (f :: any).icon,
			key = "G",
			pad = "ButtonX",
			dim = not can or target == nil,
			tip = if word then s["Form" .. word .. "Tip"] else nil,
		},
	}
	if guns then
		for i, it in rest do
			if it.id == "FireNow" or it.id == "Charge" then
				local round = it.id == "FireNow"
				rest[i] = {
					id = if round then "Round" else "Canister",
					label = if v.mortar
						then s.Bombs
						elseif round then (if touch then s.ShortRound else s.Round)
						else s.Canister,
					icon = if round then "round" else "canister",
					key = it.key,
					pad = it.pad,
					on = if v.mortar then not aloft else (v.canister == true) ~= round,
					dim = not can or aloft,
					tip = if aloft
						then s.BombsCarriedTip
						elseif v.mortar then s.BombsTip
						elseif round then s.RoundTip
						else s.CanisterTip,
				}
			end
		end
	end
	for _, it in rest do
		local gone = v.mortar -- it has one load, nobody runs with it, and all but the small one stay where they are
			and (
				it.id == "Canister"
				or it.id == "Run"
				or (not v.carried and (it.id == "Formation" or it.id == "Follow"))
			)
		if not gone and not (cavalry and (it.id == "FireNow" or it.id == "HoldFire")) then
			table.insert(out, it)
		end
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
