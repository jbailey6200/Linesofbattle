--!strict
--[[
	Charge lines (item 19): two lines on the grass across my regiment's front while an enemy is near
	or a charge is on. The far, faint one is the reach (a Charge order needs the nearest enemy man
	inside it); the nearer one is the lock distance (inside it both regiments are committed). The
	lock line is brass, and turns red once my regiment is locked into a charge.
	Pure layout in ChargeLines.segments (tested in Lune); ChargeLines.draw lays the parts.
]]

local ChargeLines = {}

ChargeLines.SHOW_BEYOND = 40 -- studs past the reach at which the lines appear
ChargeLines.STEP = 6 -- studs per strip (follows the ground; the reach line dashes every other one)

export type Segment = { ax: number, az: number, bx: number, bz: number, line: "reach" | "lock" }

-- The two lines for a front centred at (x, z) facing `facing`, `width` studs wide.
function ChargeLines.segments(
	x: number,
	z: number,
	facing: number,
	width: number,
	reach: number,
	lock: number
): { Segment }
	local fx, fz = math.sin(facing), math.cos(facing)
	local rx, rz = fz, -fx
	local half = width / 2
	local out: { Segment } = {}
	for _, pair in { { reach, "reach" }, { lock, "lock" } } do
		local d = pair[1] :: number
		local cx, cz = x + fx * d, z + fz * d
		table.insert(out, {
			ax = cx - rx * half,
			az = cz - rz * half,
			bx = cx + rx * half,
			bz = cz + rz * half,
			line = pair[2] :: any,
		})
	end
	return out
end

-- Should the lines show? An enemy man within reach + SHOW_BEYOND, or a charge on.
function ChargeLines.visible(gap: number, reach: number, charging: boolean, locked: boolean): boolean
	return charging or locked or gap <= reach + ChargeLines.SHOW_BEYOND
end

local pool: { Part } = {}

local function part(i: number): Part
	local p = pool[i]
	if p == nil then
		p = Instance.new("Part")
		p.Name = "ChargeLine"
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

-- Lays the lines (or hides them when `segments` is empty). groundY gives the grass height.
function ChargeLines.draw(
	segments: { Segment },
	locked: boolean,
	colours: { reach: Color3, lock: Color3, locked: Color3 },
	groundY: (number, number) -> number
)
	local used = 0
	for _, s in segments do
		local length = math.sqrt((s.bx - s.ax) ^ 2 + (s.bz - s.az) ^ 2)
		local steps = math.max(1, math.ceil(length / ChargeLines.STEP))
		local prev = Vector3.new(s.ax, groundY(s.ax, s.az) + 0.25, s.az)
		for i = 1, steps do
			local t = i / steps
			local px, pz = s.ax + (s.bx - s.ax) * t, s.az + (s.bz - s.az) * t
			local cur = Vector3.new(px, groundY(px, pz) + 0.25, pz)
			local len = (cur - prev).Magnitude
			if len > 0.05 then
				used += 1
				local p = part(used)
				p.Size = Vector3.new(if s.line == "lock" then 0.5 else 0.3, 0.1, len)
				p.CFrame = CFrame.lookAt((prev + cur) / 2, cur)
				p.Color = if s.line == "reach" then colours.reach elseif locked then colours.locked else colours.lock
				-- The reach a faint white dash line, the lock line solid.
				p.Transparency = if s.line == "reach" then (if i % 2 == 0 then 1 else 0.55) else 0.25
				p.Parent = workspace
			end
			prev = cur
		end
	end
	for i = used + 1, #pool do
		pool[i].Parent = nil
	end
end

return ChargeLines
