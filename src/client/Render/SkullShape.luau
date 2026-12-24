--!strict
--[[
	SkullShape (Dec 24): the kill marker's red skull and crossbones as plain shapes, and its pop.
	Pure (Lune tests it); Render/KillMarkers turns the shapes into Frames.

	Laid out in a unit box (0..1 both ways, y down): a big rounded cranium, a short upper-teeth
	block under it (no lower jaw), angry black eye sockets slanting down toward a small nose, and
	two bones crossed in an X below the skull with double-knobbed ends out past it. Flat blood red
	with a dark red rim; made to read at 28 to 48 pixels.
]]

local SkullShape = {}

-- Colours as { r, g, b } (0..255), so Lune can test the layout without Roblox types.
export type RGB = { number }
SkullShape.RED = { 200, 20, 20 } :: RGB
SkullShape.RIM = { 95, 0, 0 } :: RGB
SkullShape.BLACK = { 18, 6, 6 } :: RGB

SkullShape.LIFE = 0.8 -- seconds a marker shows
SkullShape.POP = 0.1 -- seconds to swell to its peak
SkullShape.SETTLE = 0.08 -- then back to full size
SkullShape.PEAK = 1.25
SkullShape.FADE = 0.3 -- the last this many seconds it fades
SkullShape.RISE = 0.8 -- studs it drifts up while fading

-- One shape: a rectangle (corner = 0..0.5 of its short side rounds it; 0.5 = ellipse ends),
-- centred at (x, y), w by h of the box, turned `rot` degrees clockwise.
export type Shape = {
	name: string,
	x: number,
	y: number,
	w: number,
	h: number,
	rot: number,
	corner: number,
	color: RGB,
	rim: boolean,
	z: number,
}

local function shape(
	name: string,
	x: number,
	y: number,
	w: number,
	h: number,
	rot: number,
	corner: number,
	color: RGB,
	rim: boolean,
	z: number
): Shape
	return { name = name, x = x, y = y, w = w, h = h, rot = rot, corner = corner, color = color, rim = rim, z = z }
end

-- The shapes, back to front.
function SkullShape.shapes(): { Shape }
	local out: { Shape } = {}
	-- The crossbones, below the skull: two bars crossing at (0.5, 0.79), each end a pair of knobs.
	local cx, cy, len, thick = 0.5, 0.79, 0.84, 0.11
	for k, deg in { 20, -20 } do
		table.insert(out, shape(`Bone{k}`, cx, cy, len, thick, deg, 0.5, SkullShape.RED, true, 1))
		local a = math.rad(deg)
		local ux, uy = math.cos(a), math.sin(a) -- along the bar (y down, clockwise turn)
		local px, py = -uy, ux -- across it
		for _, e in { -1, 1 } do
			local ex, ey = cx + ux * len / 2 * e, cy + uy * len / 2 * e
			for j, side in { -1, 1 } do
				local kx, ky = ex + px * 0.055 * side, ey + py * 0.055 * side
				table.insert(out, shape(`Knob{k}{e}{j}`, kx, ky, 0.12, 0.12, 0, 0.5, SkullShape.RED, true, 2))
			end
		end
	end
	-- The skull: cranium, cheekbones, the upper teeth.
	table.insert(out, shape("Cranium", 0.5, 0.37, 0.66, 0.56, 0, 0.5, SkullShape.RED, true, 3))
	table.insert(out, shape("Cheeks", 0.5, 0.55, 0.5, 0.2, 0, 0.35, SkullShape.RED, false, 4))
	table.insert(out, shape("Teeth", 0.5, 0.64, 0.34, 0.12, 0, 0.2, SkullShape.RED, true, 4))
	for i, tx in { 0.42, 0.5, 0.58 } do
		table.insert(out, shape(`Tooth{i}`, tx, 0.645, 0.025, 0.09, 0, 0, SkullShape.BLACK, false, 5))
	end
	-- Angry eye sockets (inner ends lower) and the nose.
	table.insert(out, shape("EyeL", 0.37, 0.41, 0.2, 0.13, 18, 0.35, SkullShape.BLACK, false, 5))
	table.insert(out, shape("EyeR", 0.63, 0.41, 0.2, 0.13, -18, 0.35, SkullShape.BLACK, false, 5))
	table.insert(out, shape("Nose", 0.5, 0.53, 0.075, 0.075, 45, 0.15, SkullShape.BLACK, false, 5))
	return out
end

-- The pop at `t` seconds: scale, transparency (0 shown .. 1 gone) and studs risen. nil past LIFE.
function SkullShape.anim(t: number): (number?, number, number)
	if t < 0 or t >= SkullShape.LIFE then
		return nil, 1, 0
	end
	local scale
	if t < SkullShape.POP then
		scale = 0.3 + (SkullShape.PEAK - 0.3) * (t / SkullShape.POP)
	elseif t < SkullShape.POP + SkullShape.SETTLE then
		scale = SkullShape.PEAK + (1 - SkullShape.PEAK) * ((t - SkullShape.POP) / SkullShape.SETTLE)
	else
		scale = 1
	end
	local fadeFrom = SkullShape.LIFE - SkullShape.FADE
	local u = math.clamp((t - fadeFrom) / SkullShape.FADE, 0, 1)
	return scale, u, u * SkullShape.RISE
end

return SkullShape
