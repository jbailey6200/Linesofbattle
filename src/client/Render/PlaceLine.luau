--!strict
--[[
	Place line (Take and Hold): a faint line on the grass where my regiment's front should stand in
	the AI's line of battle, from the MyPlace remote (docs/take-and-hold.md). Short ticks at both
	ends point the way the line faces. It fades out while my regiment already stands there, facing
	about the right way, and is gone when I have no place.
	Pure layout and the "on my place" test in PlaceLine.segments / onPlace / width (tested in Lune);
	PlaceLine.draw lays the parts.
]]

local PlaceLine = {}

PlaceLine.NEAR = 6 -- studs from the place within which I count as on it
PlaceLine.TURN = math.rad(30) -- ... and how far off its facing
PlaceLine.TICK = 2 -- studs, the ticks at the ends
PlaceLine.STEP = 6 -- studs per strip (follows the ground)
PlaceLine.MIN_WIDTH = 8 -- a regiment of a handful still gets a line you can see

export type Segment = { ax: number, az: number, bx: number, bz: number, tick: boolean }

-- My regiment's drawn width, as the charge lines have it: a file per two men, fileSpacing
-- (Formations.FILE_SPACING) apart, opened by `spacing`.
function PlaceLine.width(strength: number, spacing: number?, fileSpacing: number): number
	local files = math.max(1, math.ceil(strength / 2))
	return math.max(PlaceLine.MIN_WIDTH, (files - 1) * fileSpacing * (spacing or 1))
end

-- The line across a front centred at (x, z) facing `facing` (radians, +z at 0), and its two ticks.
function PlaceLine.segments(x: number, z: number, facing: number, width: number): { Segment }
	local fx, fz = math.sin(facing), math.cos(facing)
	local rx, rz = fz, -fx
	local half = width / 2
	local ax, az = x - rx * half, z - rz * half
	local bx, bz = x + rx * half, z + rz * half
	local t = PlaceLine.TICK
	return {
		{ ax = ax, az = az, bx = bx, bz = bz, tick = false },
		{ ax = ax, az = az, bx = ax + fx * t, bz = az + fz * t, tick = true },
		{ ax = bx, az = bz, bx = bx + fx * t, bz = bz + fz * t, tick = true },
	}
end

-- The smallest angle between two facings, 0 to pi.
function PlaceLine.turn(a: number, b: number): number
	local d = (a - b) % (2 * math.pi)
	return if d > math.pi then 2 * math.pi - d else d
end

-- Does my regiment at (x, z) facing `facing` already stand on the place?
function PlaceLine.onPlace(x: number, z: number, facing: number, px: number, pz: number, pfacing: number): boolean
	local d = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
	return d <= PlaceLine.NEAR and PlaceLine.turn(facing, pfacing) <= PlaceLine.TURN
end

local pool: { Part } = {}
local laid = 0

local function part(i: number): Part
	local p = pool[i]
	if p == nil then
		p = Instance.new("Part")
		p.Name = "PlaceLine"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		pool[i] = p
	end
	return p
end

-- Lays the line (or hides it when `segments` is empty). groundY gives the grass height.
function PlaceLine.draw(segments: { Segment }, colour: Color3, groundY: (number, number) -> number)
	local used = 0
	for _, s in segments do
		local length = math.sqrt((s.bx - s.ax) ^ 2 + (s.bz - s.az) ^ 2)
		local steps = math.max(1, math.ceil(length / PlaceLine.STEP))
		local prev = Vector3.new(s.ax, groundY(s.ax, s.az) + 0.2, s.az)
		for i = 1, steps do
			local t = i / steps
			local px, pz = s.ax + (s.bx - s.ax) * t, s.az + (s.bz - s.az) * t
			local cur = Vector3.new(px, groundY(px, pz) + 0.2, pz)
			local len = (cur - prev).Magnitude
			if len > 0.05 then
				used += 1
				local p = part(used)
				p.Size = Vector3.new(0.3, 0.08, len)
				p.CFrame = CFrame.lookAt((prev + cur) / 2, cur)
				p.Color = colour
				p.Parent = workspace
			end
			prev = cur
		end
	end
	for i = used + 1, #pool do
		pool[i].Parent = nil
	end
	laid = used
end

-- How see-through the laid line is (1: gone). Cheap: call it every frame to fade.
function PlaceLine.fade(transparency: number)
	for i = 1, laid do
		pool[i].Transparency = transparency
	end
end

return PlaceLine
