--!strict
--[[
	KillMarkers (Dec 24, Jeremy: "when your regiment hits somebody and they die, a little red skull and
	crossbones should pop up like a hit marker"): one small skull over each enemy man your own
	regiment kills, where he falls, as he falls (SoldierRenderer times it with his ball). A quick
	pop, about 0.8 s, the same size on screen near or far (it reads at 150 studs). Pooled and
	capped only for speed: made as needed, and only past the cap is the oldest reused.

	The picture: UIConfig.KILL_SKULL_IMAGE, if set, is shown as an ImageLabel; empty (the default)
	builds the skull from shapes (Render/SkullShape) in KillMarkers.build.
]]

local UserInputService = game:GetService("UserInputService")

local SkullShape = require(script.Parent.SkullShape)
local UIConfig = require(script.Parent.Parent.UI.UIConfig)

local KillMarkers = {}

KillMarkers.SIZE_PC, KillMarkers.SIZE_PHONE = 36, 30 -- pixels on screen
KillMarkers.POOL_PC, KillMarkers.POOL_PHONE = 48, 24 -- made as needed, up to this many at once
KillMarkers.ABOVE = 1.5 -- studs over where he stood (his chest), so the falling body doesn't cover it
KillMarkers.INSET = 0.08 -- of the marker's box left round the shapes (the bones' knobs reach out)

type Marker = {
	gui: BillboardGui,
	att: Attachment,
	group: CanvasGroup,
	scale: UIScale,
	born: number,
	active: boolean,
}

local pool: { Marker } = {}
local clock = 0

local function rgb(c: SkullShape.RGB): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function isPhone(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- Builds the skull into `parent` (filling it). The one place the picture is made: set
-- UIConfig.KILL_SKULL_IMAGE to an approved image and it shows that instead.
function KillMarkers.build(parent: GuiObject)
	local image = UIConfig.KILL_SKULL_IMAGE
	if image ~= "" then
		local label = Instance.new("ImageLabel")
		label.Name = "Skull"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Image = image
		label.ScaleType = Enum.ScaleType.Fit
		label.Parent = parent
		return
	end
	local inset = KillMarkers.INSET
	local span = 1 - 2 * inset
	for _, s in SkullShape.shapes() do
		local f = Instance.new("Frame")
		f.Name = s.name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(inset + s.x * span, inset + s.y * span)
		f.Size = UDim2.fromScale(s.w * span, s.h * span)
		f.Rotation = s.rot
		f.BackgroundColor3 = rgb(s.color)
		f.BorderSizePixel = 0
		f.ZIndex = s.z
		if s.corner > 0 then
			local c = Instance.new("UICorner")
			-- Scale is a share of the frame's short side: 0.5 rounds the ends fully (a circle, a pill).
			c.CornerRadius = UDim.new(s.corner, 0)
			c.Parent = f
		end
		if s.rim then
			local stroke = Instance.new("UIStroke")
			stroke.Color = rgb(SkullShape.RIM)
			stroke.Thickness = 1.5
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = f
		end
		f.Parent = parent
	end
end

local function newMarker(size: number): Marker
	local att = Instance.new("Attachment")
	att.Name = "KillMarker"
	att.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = "KillMarker"
	gui.Size = UDim2.fromOffset(size, size)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 100000
	gui.ResetOnSpawn = false
	gui.Adornee = att
	gui.Enabled = false
	local group = Instance.new("CanvasGroup")
	group.BackgroundTransparency = 1
	group.AnchorPoint = Vector2.new(0.5, 0.5)
	group.Position = UDim2.fromScale(0.5, 0.5)
	group.Size = UDim2.fromScale(1, 1)
	group.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = group
	KillMarkers.build(group)
	gui.Parent = att -- in the world under its attachment: no PlayerGui needed
	return { gui = gui, att = att, group = group, scale = scale, born = -math.huge, active = false }
end

-- A free marker: an idle one, else a new one while under the cap, else the oldest (only past the
-- cap: a skull is never cut short below it).
local function take(): Marker
	local oldest: Marker? = nil
	for _, m in pool do
		if not m.active then
			return m
		end
		if oldest == nil or m.born < oldest.born then
			oldest = m
		end
	end
	local cap = if isPhone() then KillMarkers.POOL_PHONE else KillMarkers.POOL_PC
	if #pool < cap or oldest == nil then
		local m = newMarker(if isPhone() then KillMarkers.SIZE_PHONE else KillMarkers.SIZE_PC)
		table.insert(pool, m)
		return m
	end
	return oldest
end

KillMarkers.pops = 0 -- skulls shown (a Studio check)

-- Pops a skull over the man who stood at `at` (world).
function KillMarkers.pop(at: Vector3)
	local m = take()
	KillMarkers.pops += 1
	m.att.WorldPosition = at + Vector3.new(0, KillMarkers.ABOVE, 0)
	m.born = clock
	m.active = true
	m.gui.StudsOffsetWorldSpace = Vector3.zero
	m.scale.Scale = 0.3
	m.group.GroupTransparency = 0
	m.gui.Enabled = true
end

-- Every frame (SoldierRenderer.update).
function KillMarkers.step(dt: number)
	clock += dt
	for _, m in pool do
		if m.active then
			local scale, fade, rise = SkullShape.anim(clock - m.born)
			if scale == nil then
				m.active = false
				m.gui.Enabled = false
			else
				m.scale.Scale = scale
				m.group.GroupTransparency = fade
				m.gui.StudsOffsetWorldSpace = Vector3.new(0, rise, 0)
			end
		end
	end
end

return KillMarkers
