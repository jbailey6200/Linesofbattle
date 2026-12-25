--!strict
--[[
	PhoneSmallHud (phone layout v3, Dec 22): draws PhoneSmall's round buttons and turns taps on them
	into the same actions the dial sent (BeltHud.dialAction). No plates, no boxes.
	- Fire: red, 92% solid, with a 4 px brass ring when loaded; dark at 50% with the brass ring
	  filling clockwise from the top and the seconds left while loading; Place / Engaged by mode.
	- Jump (held, the character keeps jumping), Position (pipeclay while placing), Orders (opens the
	  row; open, it is pipeclay with an X). The row closes after a pick (not the formation, which
	  cycles), on the X, or on a tap anywhere else.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Icons = require(script.Parent.Icons)
local PhoneSmall = require(script.Parent.PhoneSmall)
local Theme = require(script.Parent.Theme)

local C = Theme.Belt
local TITLE, LABEL = Theme.Belt.TitleFont, Theme.Belt.LabelFont
local DARK = Color3.fromHex("0B0D10")
local RED = Color3.fromHex("97302B")

local PhoneSmallHud = {}

type Button = { button: TextButton, icon: Frame, stroke: UIStroke }

export type Handles = {
	kind: "small",
	root: Frame,
	layout: PhoneSmall.Layout,
	fire: Button & { word: TextLabel, arc: { right: UIGradient, left: UIGradient }, track: Frame, clips: { Frame } },
	jump: Button,
	position: Button,
	orders: Button,
	row: { Button & { label: TextLabel } },
	men: TextLabel,
	open: boolean,
	items: { PhoneSmall.Item },
	fireAction: string,
	key: string,
	onAction: (id: string) -> (),
	redraw: (() -> ())?,
	conns: { RBXScriptConnection },
}

local function round(parent: Instance, name: string, c: PhoneSmall.Circle, z: number): Button
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = ""
	b.AutoButtonColor = false
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromOffset(c.x, c.y)
	b.Size = UDim2.fromOffset(2 * c.r, 2 * c.r)
	b.BackgroundColor3 = DARK
	b.BackgroundTransparency = 0.62
	b.BorderSizePixel = 0
	b.ZIndex = z
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = b
	local st = Instance.new("UIStroke")
	st.Color = C.Pipeclay
	st.Transparency = 0.45
	st.Thickness = 1.2
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = b
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.72, 0.72)
	icon.ZIndex = z + 1
	icon.Parent = b
	b.Parent = parent
	return { button = b, icon = icon, stroke = st }
end

local function drawIcon(frame: Frame, name: string, dark: boolean)
	for _, c in frame:GetChildren() do
		c:Destroy()
	end
	local key = string.match(name, "^Formation:(.+)$") or name
	if key == "HoldFire" and dark then
		key = "HoldFireOn"
	end
	local draw = Icons.ICONS[key]
	if draw then
		draw(frame)
	end
	for _, s in frame:GetChildren() do
		if s:IsA("Frame") then
			s.ZIndex = frame.ZIndex
			if dark and s.BackgroundColor3 == C.Pipeclay then
				s.BackgroundColor3 = C.Lacquer
			end
		end
	end
end

local function lit(b: Button, on: boolean)
	b.button.BackgroundColor3 = if on then C.Pipeclay else DARK
	b.button.BackgroundTransparency = if on then 0 else 0.62
end

function PhoneSmallHud.build(parent: Instance, w: number, ht: number, onAction: (id: string) -> ()): Handles
	local l = PhoneSmall.layout(w, ht)
	local root = Instance.new("Frame")
	root.Name = "PhoneSmall"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(w, ht)
	root.Parent = parent

	-- Fire, with its reload ring (two clipped halves of a full ring, each stroke gradient with a
	-- hard step: turning the right half's fills 0-50%, the left half's 50-100%).
	local fb = round(root, "Fire", l.fire, 5)
	fb.stroke.Thickness = 4
	fb.stroke.Color = C.Brass
	fb.icon.Size = UDim2.fromScale(0.82, 0.82)
	local word = Instance.new("TextLabel")
	word.Name = "Seconds"
	word.BackgroundTransparency = 1
	word.Font = TITLE
	word.TextSize = math.round(25 * l.s)
	word.TextColor3 = C.Pipeclay
	word.Size = UDim2.fromScale(1, 1)
	word.ZIndex = 7
	word.Parent = fb.button
	local ringR, ringT = l.fire.r - 2 * l.s, 4 * l.s
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.BackgroundTransparency = 1
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Position = UDim2.fromOffset(l.fire.x, l.fire.y)
	track.Size = UDim2.fromOffset(2 * ringR, 2 * ringR)
	track.ZIndex = 6
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0.5, 0)
	tc.Parent = track
	local ts = Instance.new("UIStroke")
	ts.Color = Color3.new(0, 0, 0)
	ts.Transparency = 0.65
	ts.Thickness = ringT
	ts.Parent = track
	track.Parent = root
	local clips: { Frame } = {}
	local function half(name: string, right: boolean): UIGradient
		local hw = ringR + ringT
		local clip = Instance.new("Frame")
		clip.Name = name
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromOffset(hw, 2 * hw)
		clip.Position = UDim2.fromOffset(if right then l.fire.x else l.fire.x - hw, l.fire.y - hw)
		clip.ZIndex = 7
		clip.Parent = root
		table.insert(clips, clip)
		local ring = Instance.new("Frame")
		ring.BackgroundTransparency = 1
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromOffset(if right then 0 else hw, hw)
		ring.Size = UDim2.fromOffset(2 * ringR, 2 * ringR)
		ring.ZIndex = 7
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(0.5, 0)
		rc.Parent = ring
		local st = Instance.new("UIStroke")
		st.Color = C.Brass
		st.Thickness = ringT
		st.Parent = ring
		ring.Parent = clip
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.499, 0),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Rotation = if right then 0 else 180
		g.Parent = st
		return g
	end
	local arc = { right = half("ReloadRight", true), left = half("ReloadLeft", false) }

	local jump = round(root, "Jump", l.jump, 5)
	drawIcon(jump.icon, "Jump", false)
	local position = round(root, "Position", l.position, 5)
	drawIcon(position.icon, "Flag", false)
	local orders = round(root, "Orders", l.orders, 5)
	drawIcon(orders.icon, "Orders", false)

	local row = {}
	for k = 1, 4 do
		local b = round(root, "Row" .. k, { x = 0, y = 0, r = l.rowR }, 5) :: any
		b.icon.Size = UDim2.fromScale(0.74, 0.74)
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Font = LABEL
		label.TextSize = math.round(PhoneSmall.LABEL * l.s)
		label.TextColor3 = C.Pipeclay
		label.TextStrokeColor3 = Color3.new(0, 0, 0)
		label.TextStrokeTransparency = 0.45
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Size = UDim2.fromOffset(90 * l.s, 16 * l.s)
		label.ZIndex = 6
		label.Parent = root
		b.label = label
		b.button.Visible = false
		label.Visible = false
		row[k] = b
	end

	local men = Instance.new("TextLabel")
	men.Name = "Men"
	men.BackgroundTransparency = 1
	men.Font = LABEL
	men.TextSize = math.round(14 * l.s)
	men.TextColor3 = C.Pipeclay
	men.TextStrokeColor3 = Color3.new(0, 0, 0)
	men.TextStrokeTransparency = 0.35
	men.AnchorPoint = Vector2.new(0.5, 1)
	men.Position = UDim2.fromOffset(l.men.x, l.men.y + 4 * l.s)
	men.Size = UDim2.fromOffset(90 * l.s, 18 * l.s)
	men.ZIndex = 5
	men.Parent = root

	local h: Handles = {
		kind = "small",
		root = root,
		layout = l,
		fire = {
			button = fb.button,
			icon = fb.icon,
			stroke = fb.stroke,
			word = word,
			arc = arc,
			track = track,
			clips = clips,
		},
		jump = jump,
		position = position,
		orders = orders,
		row = row,
		men = men,
		open = false,
		items = {},
		fireAction = "None",
		key = "",
		onAction = onAction,
		redraw = nil,
		conns = {},
	}
	local function redraw()
		local f = h.redraw
		if f then
			f()
		end
	end

	fb.button.Activated:Connect(function()
		if h.fireAction ~= "None" then
			onAction(h.fireAction)
		end
	end)
	position.button.Activated:Connect(function()
		h.open = false
		onAction("Position")
	end)
	orders.button.Activated:Connect(function()
		h.open = not h.open
		redraw()
	end)
	for k, b in row do
		b.button.Activated:Connect(function()
			local it = h.items[k]
			if it == nil or it.dim then
				return
			end
			if string.sub(it.id, 1, 10) ~= "Formation:" then
				h.open = false
			end
			onAction(it.id)
			redraw()
		end)
	end
	-- A tap anywhere else shuts the row.
	table.insert(
		h.conns,
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or not h.open then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				h.open = false
				redraw()
			end
		end)
	)

	-- Jump: held, the character keeps jumping as Roblox's own button does.
	local held: RBXScriptConnection? = nil
	local function setJump(on: boolean)
		local character = Players.LocalPlayer and Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Jump = on
		end
	end
	local function stopJump()
		if held then
			held:Disconnect()
			held = nil
		end
		lit(jump, false)
		setJump(false)
	end
	jump.button.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType ~= Enum.UserInputType.Touch
			and input.UserInputType ~= Enum.UserInputType.MouseButton1
		then
			return
		end
		lit(jump, true)
		drawIcon(jump.icon, "Jump", true)
		setJump(true)
		if held == nil then
			held = RunService.Heartbeat:Connect(function()
				setJump(true)
			end)
		end
	end)
	jump.button.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType ~= Enum.UserInputType.Touch
			and input.UserInputType ~= Enum.UserInputType.MouseButton1
		then
			return
		end
		stopJump()
		drawIcon(jump.icon, "Jump", false)
	end)
	root.Destroying:Connect(stopJump)
	return h
end

-- Draws a view: the Fire button, the Position and Orders buttons, the row, the men.
function PhoneSmallHud.update(
	h: Handles,
	v: PhoneSmall.View,
	loaded: number,
	men: number,
	_full: number,
	seconds: number?
)
	local l = h.layout
	local reloadSeconds = seconds or 20 -- about a musket's; Fire shows whole seconds left
	local action, word, dim = PhoneSmall.fire(v, loaded, (1 - loaded) * reloadSeconds)
	h.fireAction = action
	local items = PhoneSmall.items(v, h.open) or {}
	local key = `{v.mode}{action}{word}{dim}{h.open}`
	for _, it in items do
		key ..= `{it.id}{it.label}{it.on}{it.dim}`
	end
	if key ~= h.key then
		h.key = key
		h.items = items
		-- Fire.
		local loadedNow = action == "FireNow"
		local f = h.fire
		f.button.BackgroundColor3 = if loadedNow then RED else DARK
		f.button.BackgroundTransparency = if loadedNow then (if dim then 0.3 else 0.08) else 0.5
		f.stroke.Color = C.Brass
		f.stroke.Transparency = if loadedNow then 0 else 1
		if loadedNow then
			drawIcon(f.icon, "FireNow", false)
			f.word.Text = ""
		elseif action == "Place" then
			drawIcon(f.icon, "Place", false)
			f.word.Text = ""
		else
			drawIcon(f.icon, "", false)
			f.word.Text = word
			f.word.TextSize = if #word > 3 then math.round(13 * l.s) else math.round(25 * l.s)
		end
		-- Position and Orders.
		local placing = v.mode == "Position"
		lit(h.position, placing)
		drawIcon(h.position.icon, "Flag", placing)
		lit(h.orders, h.open)
		drawIcon(h.orders.icon, if h.open then "Cancel" else "Orders", h.open)
		h.orders.button.Visible = not placing
		-- The row.
		local circles = PhoneSmall.row(l, #items)
		for k, b in h.row do
			local it = items[k]
			local c = circles[k]
			b.button.Visible = it ~= nil
			b.label.Visible = it ~= nil
			if it and c then
				b.button.Position = UDim2.fromOffset(c.x, c.y)
				b.label.Position = UDim2.fromOffset(c.x, c.y + c.r + 2 * l.s)
				b.label.Text = it.label
				lit(b, it.on == true)
				b.button.BackgroundTransparency = if it.on then 0 elseif it.dim then 0.8 else 0.62
				drawIcon(b.icon, it.icon or it.id, it.on == true)
				for _, s in b.icon:GetChildren() do
					if s:IsA("Frame") then
						s.BackgroundTransparency = if it.dim then 0.55 else 0
					end
				end
				b.label.TextTransparency = if it.dim then 0.45 else 0
			end
		end
	end
	-- The reload ring fills while loading; full ring hidden once loaded (the brass border shows).
	local p = math.clamp(loaded, 0, 1)
	local loading = action == "None" and v.mode ~= "Locked"
	h.fire.track.Visible = loading
	for _, clip in h.fire.clips do
		clip.Visible = loading
	end
	h.fire.arc.right.Rotation = 180 * math.min(p, 0.5) / 0.5
	h.fire.arc.left.Rotation = 180 + 180 * math.max(p - 0.5, 0) / 0.5
	h.men.Text = `{men} men`
end

function PhoneSmallHud.destroy(h: Handles)
	for _, c in h.conns do
		c:Disconnect()
	end
	h.root:Destroy()
end

return PhoneSmallHud
