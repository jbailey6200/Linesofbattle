--!strict
--[[
	DialHud (phone HUD, Dec 22 design: docs/ui/phone-dial/SPEC.md): draws the corner dial that Dial
	lays out, and turns touches on it into actions.
	- Disc: lacquer, 28% see-through, brass rim; ring segments with thin brass dividers, an icon and
	  a 14 px label each; the heart (Fire / loading / Place / Engaged) inside a smooth brass ring
	  that fill as the volley loads; the men tab on the dial's left foot; one hint line above it.
	- Touches: a band of invisible Active frames covers the disc, so a touch that starts on the dial
	  is the GUI's (the camera doesn't turn and the ground isn't ordered). Which segment it is comes
	  from the touch's angle and distance (Dial.hit), never from boxes. A press fills the segment's
	  disc with pipeclay for 0.1 s; the action fires when the finger lifts on the same segment.
	Built in real pixels from Dial.layout; rebuilt when the screen's size changes.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Dial = require(script.Parent.Dial)
local Icons = require(script.Parent.Icons)
local Theme = require(script.Parent.Theme)

local C = Theme.Belt
local TITLE, LABEL = Theme.Belt.TitleFont, Theme.Belt.LabelFont
local PRESS_SECONDS = 0.1

local DialHud = {}

export type Handles = {
	root: Frame,
	layout: Dial.Layout,
	segments: { { holder: Frame, glow: Frame, icon: Frame, label: TextLabel } },
	dividers: { Frame },
	heart: { disc: Frame, icon: Frame, word: TextLabel, sub: TextLabel },
	reloadArc: { right: UIGradient, left: UIGradient },
	men: { frame: Frame, count: TextLabel, rest: TextLabel },
	jump: TextButton,
	hint: TextLabel,
	hits: { GuiObject },
	items: { Dial.Item },
	heartAction: string,
	key: string,
	onAction: (id: string) -> (),
	pressed: { input: InputObject, target: (string | number)? }?,
}

local function circle(
	parent: Instance,
	name: string,
	cx: number,
	cy: number,
	r: number,
	color: Color3,
	t: number
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(cx, cy)
	f.Size = UDim2.fromOffset(2 * r, 2 * r)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = t
	f.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	f.Parent = parent
	return f
end

local function text(parent: Instance, font: Enum.Font, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.Parent = parent
	return l
end

-- Builds the dial for a w x h px screen in `parent`. onAction gets a segment or heart id.
function DialHud.build(parent: Instance, w: number, h: number, onAction: (id: string) -> ()): Handles
	local l = Dial.layout(w, h)
	local root = Instance.new("Frame")
	root.Name = "Dial"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 5
	root.Parent = parent

	local disc = circle(root, "Disc", l.cx, l.cy, l.ro, C.Lacquer, 0.28)
	local rim = Instance.new("UIStroke")
	rim.Color = C.Brass
	rim.Thickness = 1.6
	rim.Parent = disc

	-- Up to five segments (glow, icon, label) and four dividers, shown as the mode needs.
	local segments = {}
	for i = 1, 5 do
		local holder = Instance.new("Frame")
		holder.Name = "Segment" .. i
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Size = UDim2.fromOffset(64 * l.s, 64 * l.s)
		holder.Parent = root
		local glow = circle(holder, "Glow", 32 * l.s, 32 * l.s, 31 * l.s, C.Pipeclay, 0)
		glow.Visible = false
		local icon = Instance.new("Frame")
		icon.Name = "Icon"
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.new(0.5, 0, 0.5, -8 * l.s)
		icon.Size = UDim2.fromOffset(32 * l.s, 32 * l.s)
		icon.Parent = holder
		local label = text(holder, LABEL, math.max(Dial.TEXT, math.round(Dial.TEXT * l.s)), C.Pipeclay)
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, 0.5, 10 * l.s)
		label.Size = UDim2.fromOffset(84 * l.s, 18)
		label.TextStrokeColor3 = C.Lacquer
		label.TextStrokeTransparency = 0.4
		segments[i] = { holder = holder, glow = glow, icon = icon, label = label }
	end
	local dividers = {}
	for i = 1, 4 do
		local d = Instance.new("Frame")
		d.Name = "Divider" .. i
		d.BorderSizePixel = 0
		d.BackgroundColor3 = C.Brass
		d.BackgroundTransparency = 0.62
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Parent = root
		dividers[i] = d
	end

	-- The heart's reload ring: a smooth arc filling clockwise from the top, with no images. Two
	-- clipped halves each hold a full ring whose stroke gradient is solid on one side of a hard step:
	-- turning the right half's gradient fills 0-50%, the left half's 50-100% (with a faint track).
	local ringR, ringT = l.ri - 4 * l.s, 5 * l.s
	local track = circle(root, "ReloadTrack", l.cx, l.cy, ringR, C.Brass, 1)
	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = C.Brass
	trackStroke.Thickness = ringT
	trackStroke.Transparency = 0.8
	trackStroke.Parent = track
	track.ZIndex = 3
	local function arcHalf(name: string, right: boolean): UIGradient
		local clip = Instance.new("Frame")
		clip.Name = name
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		local hw = ringR + ringT
		clip.Size = UDim2.fromOffset(hw, 2 * hw)
		clip.Position = UDim2.fromOffset(if right then l.cx else l.cx - hw, l.cy - hw)
		clip.ZIndex = 4
		clip.Parent = root
		local ring = circle(clip, "Ring", if right then 0 else hw, hw, ringR, C.Brass, 1)
		ring.ZIndex = 4
		local st = Instance.new("UIStroke")
		st.Color = C.Brass
		st.Thickness = ringT
		st.Parent = ring
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.499, 0),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Rotation = if right then 0 else 180 -- solid side away from this half: empty
		g.Parent = st
		return g
	end
	local reloadArc = { right = arcHalf("ReloadRight", true), left = arcHalf("ReloadLeft", false) }
	local heart = circle(root, "Heart", l.cx, l.cy, l.ri - 8 * l.s, C.Red, 0)
	heart.ZIndex = 2
	local heartIcon = Instance.new("Frame")
	heartIcon.Name = "Icon"
	heartIcon.BackgroundTransparency = 1
	heartIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	heartIcon.Position = UDim2.new(0.5, 0, 0.5, -9 * l.s)
	heartIcon.Size = UDim2.fromOffset(34 * l.s, 34 * l.s)
	heartIcon.ZIndex = 3
	heartIcon.Parent = heart
	local word = text(heart, TITLE, math.round(17 * l.s), C.Pipeclay)
	word.AnchorPoint = Vector2.new(0.5, 0.5)
	word.Position = UDim2.new(0.5, 0, 0.5, 14 * l.s)
	word.Size = UDim2.fromOffset(90 * l.s, 22)
	word.ZIndex = 3
	local sub = text(heart, LABEL, math.max(Dial.TEXT, math.round(13.5 * l.s)), C.Pipeclay)
	sub.AnchorPoint = Vector2.new(0.5, 0.5)
	sub.Position = UDim2.new(0.5, 0, 0.5, 18 * l.s)
	sub.Size = UDim2.fromOffset(90 * l.s, 18)
	sub.ZIndex = 3

	-- The men tab and the hint line.
	local tab = Dial.menTab(l)
	local menFrame = Instance.new("Frame")
	menFrame.Name = "Men"
	menFrame.BackgroundColor3 = C.Lacquer
	menFrame.BackgroundTransparency = 0.2
	menFrame.BorderSizePixel = 0
	menFrame.Position = UDim2.fromOffset(tab.x, tab.y)
	menFrame.Size = UDim2.fromOffset(tab.w, tab.h + 8)
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(0, 6)
	mc.Parent = menFrame
	local ms = Instance.new("UIStroke")
	ms.Color = C.Brass
	ms.Thickness = 1.4
	ms.Parent = menFrame
	menFrame.Parent = root
	local count = text(menFrame, TITLE, math.round(21 * l.s), C.Brass)
	count.TextXAlignment = Enum.TextXAlignment.Right
	count.Position = UDim2.fromOffset(4, 0)
	count.Size = UDim2.fromOffset(34 * l.s, tab.h)
	local rest = text(menFrame, LABEL, math.max(Dial.TEXT, math.round(14 * l.s)), C.Pipeclay)
	rest.TextXAlignment = Enum.TextXAlignment.Left
	rest.Position = UDim2.fromOffset(4 + 38 * l.s, 0)
	rest.Size = UDim2.fromOffset(tab.w - 42 * l.s, tab.h)
	local hr = Dial.hintLine(l)
	local hint = text(root, LABEL, 15, C.Pipeclay)
	hint.Name = "Hint"
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.Position = UDim2.fromOffset(hr.x, hr.y)
	hint.Size = UDim2.fromOffset(hr.w, hr.h)
	hint.TextStrokeColor3 = C.Lacquer
	hint.TextStrokeTransparency = 0.25
	hint.Text = ""

	-- Jump (Jeremy Dec 22: keep jump): our own button over the dial's top, in its style. Held, the
	-- character keeps jumping as Roblox's own does (Humanoid.Jump each frame while pressed).
	local jx, jy, jr = Dial.jump(l)
	local jump = Instance.new("TextButton")
	jump.Name = "Jump"
	jump.Text = ""
	jump.AutoButtonColor = false
	jump.AnchorPoint = Vector2.new(0.5, 0.5)
	jump.Position = UDim2.fromOffset(jx, jy)
	jump.Size = UDim2.fromOffset(2 * jr, 2 * jr)
	jump.BackgroundColor3 = C.Lacquer
	jump.BackgroundTransparency = 0.28
	jump.BorderSizePixel = 0
	jump.Active = true
	jump.ZIndex = 11
	local jc = Instance.new("UICorner")
	jc.CornerRadius = UDim.new(0.5, 0)
	jc.Parent = jump
	local js = Instance.new("UIStroke")
	js.Color = C.Brass
	js.Thickness = 1.6
	js.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	js.Parent = jump
	-- An up chevron: two brass bars meeting at the top.
	for k = -1, 1, 2 do
		local bar = Instance.new("Frame")
		bar.Name = "Chevron"
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(0.5, k * 0.24 * jr, 0.5, -0.04 * jr)
		bar.Size = UDim2.fromOffset(0.66 * jr, math.max(3, 0.16 * jr))
		bar.Rotation = k * 40 -- left bar rises to the right, right bar falls: an up chevron
		bar.BackgroundColor3 = C.Brass
		bar.BorderSizePixel = 0
		bar.ZIndex = 12
		bar.Parent = jump
	end
	jump.Parent = root
	local held: RBXScriptConnection? = nil
	local function setJump(on: boolean)
		local character = Players.LocalPlayer and Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Jump = on
		end
	end
	jump.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType ~= Enum.UserInputType.Touch
			and input.UserInputType ~= Enum.UserInputType.MouseButton1
		then
			return
		end
		jump.BackgroundColor3 = C.Pipeclay
		setJump(true)
		if held == nil then
			held = RunService.Heartbeat:Connect(function()
				setJump(true)
			end)
		end
	end)
	jump.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType ~= Enum.UserInputType.Touch
			and input.UserInputType ~= Enum.UserInputType.MouseButton1
		then
			return
		end
		jump.BackgroundColor3 = C.Lacquer
		if held then
			held:Disconnect()
			held = nil
		end
		setJump(false)
	end)
	jump.Destroying:Connect(function()
		if held then
			held:Disconnect()
			held = nil
		end
	end)

	local handles: Handles = {
		root = root,
		layout = l,
		segments = segments,
		dividers = dividers,
		heart = { disc = heart, icon = heartIcon, word = word, sub = sub },
		reloadArc = reloadArc,
		men = { frame = menFrame, count = count, rest = rest },
		jump = jump,
		hint = hint,
		hits = {},
		items = {},
		heartAction = "None",
		key = "",
		onAction = onAction,
		pressed = nil,
	}

	-- The touch band: horizontal strips covering the disc's part on the screen.
	local top = math.max(0, l.cy - l.ro)
	local strip = 12
	local y = top
	while y < h do
		local mid = math.clamp(y + strip / 2, l.cy - l.ro, l.cy + l.ro)
		local half = math.sqrt(math.max(0, l.ro * l.ro - (mid - l.cy) ^ 2))
		local f = Instance.new("TextButton")
		f.Name = "Touch"
		f.Text = ""
		f.AutoButtonColor = false
		f.BackgroundTransparency = 1
		f.Active = true
		f.Position = UDim2.fromOffset(l.cx - half, y)
		f.Size = UDim2.fromOffset(2 * half, strip)
		f.ZIndex = 10
		f.Parent = root
		table.insert(handles.hits, f)
		f.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType ~= Enum.UserInputType.Touch
				and input.UserInputType ~= Enum.UserInputType.MouseButton1
			then
				return
			end
			local at = root.AbsolutePosition
			local target = Dial.hit(l, input.Position.X - at.X, input.Position.Y - at.Y, math.max(#handles.items, 1))
			handles.pressed = { input = input, target = target }
			DialHud.flash(handles, target)
		end)
		y += strip
	end
	return handles
end

-- The press flash: the touched segment's disc goes pipeclay for 0.1 s.
function DialHud.flash(h: Handles, target: (string | number)?)
	if type(target) == "number" then
		local seg = h.segments[target]
		if seg and seg.holder.Visible then
			local was = seg.glow.Visible
			seg.glow.Visible = true
			task.delay(PRESS_SECONDS, function()
				local item = h.items[target]
				seg.glow.Visible = was and (item ~= nil and item.on == true)
			end)
		end
	elseif target == "heart" then
		local disc = h.heart.disc
		local was = disc.BackgroundColor3
		disc.BackgroundColor3 = C.Pipeclay
		task.delay(PRESS_SECONDS, function()
			disc.BackgroundColor3 = was
		end)
	end
end

-- A finger lifted: the action, if it lifted on what it pressed.
function DialHud.release(h: Handles, input: InputObject)
	local p = h.pressed
	if p == nil or p.input ~= input then
		return
	end
	h.pressed = nil
	local at = h.root.AbsolutePosition
	local target = Dial.hit(h.layout, input.Position.X - at.X, input.Position.Y - at.Y, math.max(#h.items, 1))
	if target ~= p.target then
		return
	end
	if target == "heart" then
		if h.heartAction ~= "None" then
			h.onAction(h.heartAction)
		end
	elseif type(target) == "number" then
		local item = h.items[target]
		if item and not item.dim then
			h.onAction(item.id)
		end
	end
end

local function drawIcon(frame: Frame, id: string, dark: boolean)
	for _, c in frame:GetChildren() do
		c:Destroy()
	end
	local name = string.match(id, "^Formation:(.+)$") or id
	if id == "HoldFire" and dark then
		name = "HoldFireOn"
	end
	local draw = Icons.ICONS[name]
	if draw then
		draw(frame)
		if dark then
			for _, s in frame:GetChildren() do
				if s:IsA("Frame") and s.BackgroundColor3 == Color3.fromHex("ECE5D3") then
					s.BackgroundColor3 = C.Lacquer
				end
			end
		end
	end
end

-- Draws a view: the ring's items, the heart, the reload arc and the men.
function DialHud.update(
	h: Handles,
	items: { Dial.Item },
	heart: { action: string, word: string, dim: boolean, mode: string },
	loaded: number, -- 0..1
	men: number,
	full: number
)
	local l = h.layout
	local key = heart.mode .. heart.action .. heart.word .. tostring(heart.dim)
	for _, it in items do
		key ..= `{it.id}{it.label}{it.on}{it.dim}`
	end
	if key ~= h.key then
		h.key = key
		h.items = items
		h.heartAction = heart.action
		local n = #items
		for i, seg in h.segments do
			local it = items[i]
			seg.holder.Visible = it ~= nil
			if it then
				local x, y = Dial.segmentCentre(l, i, n)
				seg.holder.Position = UDim2.fromOffset(x, y)
				seg.glow.Visible = it.on == true
				seg.label.Text = it.label
				local dark = it.on == true
				seg.label.TextColor3 = if dark then C.Lacquer else C.Pipeclay
				seg.label.TextStrokeTransparency = if dark then 1 else 0.4
				drawIcon(seg.icon, it.id, dark)
				local fade = if it.dim then 0.6 else 0
				seg.label.TextTransparency = fade
				for _, s in seg.icon:GetChildren() do
					if s:IsA("Frame") then
						s.BackgroundTransparency = fade
					end
				end
			end
		end
		local step = (Dial.A0 - Dial.A1) / math.max(n, 1)
		for i, d in h.dividers do
			d.Visible = i < n
			if i < n then
				local a = math.rad(Dial.A0 - step * i)
				local r0, r1 = l.ri + 14 * l.s, l.ro - 8 * l.s
				local rm = (r0 + r1) / 2
				d.Position = UDim2.fromOffset(l.cx + rm * math.cos(a), l.cy - rm * math.sin(a))
				d.Size = UDim2.fromOffset(r1 - r0, 1)
				d.Rotation = -math.deg(a)
			end
		end
		local hd = h.heart
		local place = heart.action == "Place"
		local loading = heart.word:match("^%d+ s$") ~= nil
		hd.disc.BackgroundColor3 = if place
			then Color3.fromHex("2F5A3A")
			elseif loading or heart.mode == "Locked" then Color3.fromHex("3A2A28")
			else C.Red
		hd.disc.BackgroundTransparency = if heart.dim and not loading then 0.45 else 0
		drawIcon(hd.icon, if place then "Place" elseif loading or heart.mode == "Locked" then "" else "FireNow", false)
		hd.word.Text = heart.word
		hd.word.TextSize = if loading then math.round(25 * l.s) else math.round(17 * l.s)
		hd.word.Position = UDim2.new(0.5, 0, 0.5, if loading or heart.mode == "Locked" then -4 * l.s else 14 * l.s)
		hd.sub.Text = if loading then "loading" else ""
	end
	local p = math.clamp(loaded, 0, 1)
	h.reloadArc.right.Rotation = 180 * math.min(p, 0.5) / 0.5
	h.reloadArc.left.Rotation = 180 + 180 * math.max(p - 0.5, 0) / 0.5
	h.men.count.Text = tostring(men)
	h.men.rest.Text = `of {full} men`
end

-- The one hint line (first time only is the caller's choice); nil clears it.
function DialHud.hint(h: Handles, s: string?)
	h.hint.Text = s or ""
end

-- Lifts end presses wherever the finger is (connect once).
function DialHud.connectRelease(get: () -> Handles?)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local h = get()
		if h then
			DialHud.release(h, input)
		end
	end)
end

function DialHud.destroy(h: Handles)
	h.root:Destroy()
end

return DialHud
