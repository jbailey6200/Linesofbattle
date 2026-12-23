--!strict
--[[
	Place line (Take and Hold): a bright line on the grass where my regiment's front should stand
	beside my partner in the AI's pair, from the MyPlace remote (docs/take-and-hold.md). Short ticks
	at both ends point the way the line faces, and a small "Your place" label floats over its middle.
	It shows through musket smoke from the eagle's view and on the ground: the line is lit (Neon),
	raised a little off the grass, outlined by a Highlight drawn on top of everything, and the label
	is always on top. It fades out while my regiment already stands there, facing about the right
	way, and is gone when I have no place.
	Pure layout and the "on my place" test in PlaceLine.segments / onPlace / width (tested in Lune);
	PlaceLine.draw lays the parts.
]]

local PlaceLine = {}

PlaceLine.NEAR = 6 -- studs from the place within which I count as on it
PlaceLine.TURN = math.rad(30) -- ... and how far off its facing
PlaceLine.TICK = 5 -- studs, the ticks at the ends (end posts: they mark the ends from the eagle's view)
PlaceLine.STEP = 6 -- studs per strip (follows the ground)
PlaceLine.MIN_WIDTH = 8 -- a regiment of a handful still gets a line you can see
PlaceLine.THICK = 3 -- studs across the strip (1 was about 2 px from the eagle's view, 280 studs up)
PlaceLine.RAISE = 0.5 -- studs above the grass
PlaceLine.LABEL_UP = 5 -- studs: the label over the line's middle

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
local model: Model? = nil
local highlight: Highlight? = nil
local anchor: Part? = nil
local label: TextLabel? = nil

-- The model the strips go in, its Highlight (drawn over smoke and men) and the label's anchor.
local function holder(): Model
	if model then
		return model
	end
	local m = Instance.new("Model")
	m.Name = "PlaceLine"
	local h = Instance.new("Highlight")
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.FillTransparency = 0.4
	h.OutlineTransparency = 0.2
	h.Adornee = m
	h.Parent = m
	local a = Instance.new("Part")
	a.Name = "LabelAnchor"
	a.Anchored = true
	a.CanCollide = false
	a.CanQuery = false
	a.CanTouch = false
	a.Transparency = 1
	a.Size = Vector3.new(0.2, 0.2, 0.2)
	local gui = Instance.new("BillboardGui")
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(110, 26)
	gui.StudsOffsetWorldSpace = Vector3.new(0, PlaceLine.LABEL_UP, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 2000
	gui.Parent = a
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	t.BackgroundTransparency = 0.35
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.4
	t.Font = Enum.Font.GothamBold
	t.TextSize = 15
	t.Text = PlaceLine.LABEL
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = t
	t.Parent = gui
	model, highlight, anchor, label = m, h, a, t
	return m
end

PlaceLine.LABEL = "Your place" -- HoldController sets it from Strings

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
		p.Material = Enum.Material.Neon
		pool[i] = p
	end
	return p
end

-- Lays the line (or hides it when `segments` is empty). groundY gives the grass height.
function PlaceLine.draw(segments: { Segment }, colour: Color3, groundY: (number, number) -> number)
	local used = 0
	local m = holder()
	local up = PlaceLine.RAISE
	for _, s in segments do
		local length = math.sqrt((s.bx - s.ax) ^ 2 + (s.bz - s.az) ^ 2)
		local steps = math.max(1, math.ceil(length / PlaceLine.STEP))
		local prev = Vector3.new(s.ax, groundY(s.ax, s.az) + up, s.az)
		for i = 1, steps do
			local t = i / steps
			local px, pz = s.ax + (s.bx - s.ax) * t, s.az + (s.bz - s.az) * t
			local cur = Vector3.new(px, groundY(px, pz) + up, pz)
			local len = (cur - prev).Magnitude
			if len > 0.05 then
				used += 1
				local p = part(used)
				p.Size = Vector3.new(PlaceLine.THICK, 0.25, len + PlaceLine.THICK * 0.5)
				p.CFrame = CFrame.lookAt((prev + cur) / 2, cur)
				p.Color = colour
				p.Parent = m
			end
			prev = cur
		end
	end
	for i = used + 1, #pool do
		pool[i].Parent = nil
	end
	laid = used
	local h, a = highlight :: Highlight, anchor :: Part
	h.FillColor, h.OutlineColor = colour, colour
	local line = segments[1]
	if line and used > 0 then
		local mx, mz = (line.ax + line.bx) / 2, (line.az + line.bz) / 2
		a.Position = Vector3.new(mx, groundY(mx, mz) + up, mz)
		a.Parent = m
		local text = label :: TextLabel
		text.Text = PlaceLine.LABEL
		m.Parent = workspace
	else
		a.Parent = nil
		m.Parent = nil
	end
end

-- How see-through the laid line is (1: gone). Cheap: call it every frame to fade.
function PlaceLine.fade(transparency: number)
	for i = 1, laid do
		pool[i].Transparency = transparency
	end
	local h, t = highlight, label
	if h and t then
		local shown = 1 - transparency -- 0 gone .. 1 fully shown
		h.FillTransparency = 1 - shown * 0.6
		h.OutlineTransparency = 1 - shown * 0.8
		t.TextTransparency = transparency
		t.TextStrokeTransparency = 1 - shown * 0.6
		t.BackgroundTransparency = 1 - shown * 0.65
	end
end

return PlaceLine
