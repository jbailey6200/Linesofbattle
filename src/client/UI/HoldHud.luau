--!strict
--[[
	HoldHud: what Take and Hold adds to the brass HUD, placed by HoldModel.
	- The score over the ribbons, and a badge for each node: it fills from below with the colour of
	  the banner on the pole, wears an arrow while the banner moves and a cross while both sides are
	  in the node.
	- One line about the node my regiment stands in, and a badge with its distance over each far pole.
	- While my regiment is down: the panel that asks where it comes back.
	- A thin gold ring round the badge of my brigade's objective (HoldHud.objective), when I have one.
	A ScreenGui of its own over BrassHud's. Built again only when the screen or the input changes.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Strings = require(ReplicatedStorage.Shared.Strings)
local BrassLayout = require(script.Parent.BrassLayout)
local HoldModel = require(script.Parent.HoldModel)
local Icons = require(script.Parent.Icons)
local Sheet = require(script.Parent.Sheet)
local SideColors = require(script.Parent.SideColors)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local HoldHud = {}

local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CREAM = Color3.fromHex("EFE6D0")
local GOLD = Color3.fromHex("F5D27A")
local INK = Color3.fromHex("3A2412")
local DARK = Color3.fromHex("15100C")
local BRASS = Color3.fromHex("C08C4E")
local EMPTY = Color3.fromHex("1B2230")
local FAR = 130 -- studs from which a pole wears its badge
local WORDS = (Strings :: any).Hold

type Rect = BrassLayout.Rect
type Badge = {
	face: Frame,
	gradient: UIGradient,
	rim: UIStroke,
	arrow: Frame,
	cross: Frame,
	goal: Frame, -- the thin gold ring: my brigade's objective
	shown: string, -- what it shows now, to change it only when that changes
}
type Card = { button: TextButton, badge: Badge?, name: TextLabel, note: TextLabel, rim: UIStroke }
type Marker = { gui: BillboardGui, badge: Badge, far: TextLabel, x: number, z: number }
export type Handles = {
	gui: ScreenGui,
	root: Frame,
	nodes: { any }, -- the map's NODES
	markers: { [number]: Marker },
	badges: { [number]: Badge },
	scores: { TextLabel },
	status: TextLabel?,
	panel: ImageLabel?,
	title: TextLabel?,
	cards: { [number]: Card },
	chosen: number?,
	objective: number?, -- the node my brigade is for (the ring), nil for none
	onChoose: (id: number) -> (),
	again: () -> (),
	touch: boolean,
	gone: boolean, -- destroyed: another map has its own
}
export type State = {
	nodes: { [number]: HoldModel.Node }, -- `up` as of now
	points: { number }?, -- nil: no numbers on the ribbons
	side: number,
	standing: number?, -- the node my regiment is in
	backIn: number?, -- seconds until my wiped-out regiment is back
	eye: Vector3,
}

local function isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or Workspace:GetAttribute("DevTouchLayout") == true
end

local function place(o: GuiObject, r: Rect)
	o.Position = UDim2.fromOffset(math.round(r.x), math.round(r.y))
	o.Size = UDim2.fromOffset(math.round(r.w), math.round(r.h))
end

local function corner(o: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = o
end

local function rim(o: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = thickness
	s.Parent = o
	return s
end

local function text(
	parent: Instance,
	words: string,
	r: Rect,
	size: number,
	color: Color3,
	outlined: boolean?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextSize = math.max(size, 10)
	l.TextColor3 = color
	l.Text = words
	place(l, r)
	if outlined then
		local s = Instance.new("UIStroke")
		s.Color = DARK
		s.Thickness = 1.5
		s.Transparency = 0.2
		s.Parent = l
	end
	l.Parent = parent
	return l
end

-- A square-ended piece of an icon, centred at (x, y) in the parent's 0..1 space.
local function block(p: Instance, x: number, y: number, w: number, h: number, deg: number, color: Color3?)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.Rotation = deg
	f.BackgroundColor3 = color or CREAM
	f.Parent = p
end

local DRAW: { [string]: (Instance) -> () } = {
	house = function(p)
		block(p, 0.5, 0.42, 0.4, 0.4, 45)
		block(p, 0.5, 0.6, 0.4, 0.34, 0)
		block(p, 0.5, 0.67, 0.12, 0.2, 0, DARK)
	end,
	church = function(p)
		block(p, 0.5, 0.24, 0.05, 0.24, 0)
		block(p, 0.5, 0.22, 0.17, 0.05, 0)
		block(p, 0.5, 0.45, 0.18, 0.18, 45)
		block(p, 0.5, 0.61, 0.24, 0.34, 0)
		block(p, 0.5, 0.69, 0.56, 0.18, 0)
		block(p, 0.5, 0.7, 0.1, 0.16, 0, DARK)
	end,
	mill = function(p)
		block(p, 0.5, 0.62, 0.2, 0.34, 0)
		block(p, 0.5, 0.74, 0.28, 0.1, 0)
		for _, deg in { 45, -45 } do
			block(p, 0.5, 0.4, 0.62, 0.09, deg)
		end
		block(p, 0.5, 0.4, 0.09, 0.09, 45, DARK)
	end,
	-- The town square: a five-pointed star out of tapering arms.
	star = function(p)
		for k = 0, 4 do
			local a = math.rad(k * 72 - 90)
			for _, part in { { 0.1, 0.22, 0.17 }, { 0.2, 0.2, 0.1 }, { 0.27, 0.12, 0.05 } } do
				block(p, 0.5 + math.cos(a) * part[1], 0.52 + math.sin(a) * part[1], part[2], part[3], k * 72 - 90)
			end
		end
	end,
	camp = function(p)
		block(p, 0.38, 0.52, 0.62, 0.1, -64)
		block(p, 0.62, 0.52, 0.62, 0.1, 64)
		block(p, 0.5, 0.76, 0.6, 0.07, 0)
	end,
}

-- The sheet's picture, or the icon out of plain pieces while the sheet has none.
local function show(parent: Instance, icon: string)
	if Sheet.has(icon) then
		local o = Instance.new("ImageLabel")
		o.BackgroundTransparency = 1
		o.Size = UDim2.fromScale(1, 1)
		Sheet.cut(o, icon)
		o.Parent = parent
	else
		DRAW[icon](parent)
	end
end

local function badge(parent: Instance, icon: string, r: Rect): Badge
	local face = Instance.new("Frame")
	face.Name = "Badge"
	face.BorderSizePixel = 0
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	place(face, r)
	corner(face, UDim.new(0.5, 0))
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(EMPTY)
	gradient.Parent = face
	local edge = rim(face, BRASS, math.max(1.5, r.w * 0.06))
	local picture = Instance.new("Frame")
	picture.Name = "Icon"
	picture.BackgroundTransparency = 1
	picture.Position = UDim2.fromScale(0.12, 0.1)
	picture.Size = UDim2.fromScale(0.76, 0.76)
	picture.ZIndex = 2
	show(picture, icon)
	picture.Parent = face
	if Sheet.has("ring") then
		-- The brass ring takes the plain rim's place; that then only lights up for a contested node.
		local ring = Instance.new("ImageLabel")
		ring.Name = "Ring"
		ring.BackgroundTransparency = 1
		ring.Position = UDim2.fromScale(-0.07, -0.07)
		ring.Size = UDim2.fromScale(1.14, 1.14)
		ring.ZIndex = 3
		Sheet.cut(ring, "ring")
		ring.Parent = face
	end
	-- The arrow and the cross sit on the rim, top right.
	local function mark(name: string): Frame
		local m = Instance.new("Frame")
		m.Name = name
		m.BackgroundColor3 = DARK
		m.BorderSizePixel = 0
		m.Position = UDim2.fromScale(0.7, -0.14)
		m.Size = UDim2.fromScale(0.44, 0.44)
		m.ZIndex = 4
		m.Visible = false
		corner(m, UDim.new(0.5, 0))
		rim(m, GOLD, 1)
		m.Parent = face
		return m
	end
	local arrow, cross = mark("Arrow"), mark("Cross")
	for _, k in { -1, 1 } do
		Icons.stroke(arrow, 0.5 + k * 0.13, 0.42, 0.42, 0.14, k * 45, GOLD)
		Icons.stroke(cross, 0.5, 0.5, 0.62, 0.14, k * 45, CREAM)
	end
	Icons.stroke(arrow, 0.5, 0.54, 0.14, 0.5, 0, GOLD)
	-- My brigade's objective: a thin gold ring just outside the badge, off unless it is this one.
	local goal = Instance.new("Frame")
	goal.Name = "Goal"
	goal.BackgroundTransparency = 1
	goal.Position = UDim2.fromScale(-0.16, -0.16)
	goal.Size = UDim2.fromScale(1.32, 1.32)
	goal.ZIndex = 3
	goal.Visible = false
	corner(goal, UDim.new(0.5, 0))
	rim(goal, GOLD, math.max(1, r.w * 0.04)).Transparency = 0.25
	goal.Parent = face
	face.Parent = parent
	return { face = face, gradient = gradient, rim = edge, arrow = arrow, cross = cross, goal = goal, shown = "" }
end

local function setBadge(b: Badge, n: HoldModel.Node?)
	local banner, up, rate = 0, 0, 0
	local contested = false
	if n then
		banner, up, rate, contested = n.banner, n.up, n.rate, n.contested
	end
	local key = `{banner}:{math.round(up * 50)}:{math.sign(rate)}:{contested}`
	if key == b.shown then
		return
	end
	b.shown = key
	local color = SideColors.get("badge", banner, EMPTY)
	if up >= 0.98 or up <= 0.02 then
		b.gradient.Color = ColorSequence.new(if up >= 0.98 then color else EMPTY)
	else
		b.gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, EMPTY),
			ColorSequenceKeypoint.new(1 - up - 0.005, EMPTY),
			ColorSequenceKeypoint.new(1 - up + 0.005, color),
			ColorSequenceKeypoint.new(1, color),
		})
	end
	b.cross.Visible = contested
	b.arrow.Visible = rate ~= 0 and not contested
	b.arrow.Rotation = if rate < 0 then 180 else 0
	b.rim.Color = if contested then GOLD else BRASS
end

local function buildPanel(h: Handles, at: HoldModel.Layout, size: number)
	local panel = Instance.new("ImageLabel")
	panel.Name = "Back"
	panel.BackgroundColor3 = Color3.fromHex("DCC394")
	panel.BorderSizePixel = 0
	panel.Active = true -- presses don't fall through to the field
	panel.Visible = false
	place(panel, at.panel)
	if Sheet.has("panelParchment") then
		Sheet.slice(panel, "panelParchment", size * 1.6)
	else
		corner(panel, UDim.new(0, 8))
		rim(panel, BRASS, 3)
	end
	local function inside(r: Rect): Rect
		return { x = r.x - at.panel.x, y = r.y - at.panel.y, w = r.w, h = r.h }
	end
	h.title = text(panel, "", inside(at.title), size * 1.35, INK)
	text(panel, WORDS.ChooseBack, inside(at.sub), size * 0.95, INK)
	for k, r in at.cards do
		local id = if k == 1 then 0 else HoldModel.ROW[k - 1]
		local b = Instance.new("TextButton")
		b.Name = "Card" .. id
		b.Text = ""
		b.AutoButtonColor = true
		b.BackgroundColor3 = Color3.fromHex("241C15")
		b.BorderSizePixel = 0
		place(b, inside(r))
		corner(b, UDim.new(0, 5))
		if Sheet.has("panelNavy") then
			Sheet.back(b, "panelNavy", size * 1.1)
		end
		local edge = rim(b, GOLD, 3)
		edge.Enabled = false
		local d = r.h * 0.4
		local spot = { x = (r.w - d) / 2, y = r.h * 0.11, w = d, h = d }
		local face: Badge? = nil
		if id == 0 then
			local tent = Instance.new("Frame")
			tent.BackgroundTransparency = 1
			place(tent, spot)
			show(tent, "camp")
			tent.Parent = b
		else
			face = badge(b, HoldModel.ICON[id], spot)
		end
		local function line(y: number, high: number, most: number, color: Color3): TextLabel
			-- Inside the navy frame's gold edge with the ForgeGUI sheet ("Town square" ran onto it).
			local side = if Sheet.has("panelNavy") then 0.1 else 0.04
			local l =
				text(b, "", { x = r.w * side, y = r.h * y, w = r.w * (1 - 2 * side), h = r.h * high }, most, color)
			l.TextScaled = true
			local limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = math.max(math.round(most), 10)
			limit.MinTextSize = 9
			limit.Parent = l
			return l
		end
		local card: Card = {
			button = b,
			badge = face,
			name = line(0.57, 0.19, size, CREAM),
			note = line(0.76, 0.18, size * 0.75, Color3.fromHex("CDBF9F")),
			rim = edge,
		}
		b.Activated:Connect(function()
			h.chosen = id
			UiSound.play("confirm")
			for other, c in h.cards do
				c.rim.Enabled = other == id
			end
			h.onChoose(id)
		end)
		b.Parent = panel
		h.cards[id] = card
	end
	panel.Parent = h.root
	h.panel = panel
end

local function rebuild(h: Handles)
	if h.gone then
		return
	end
	local size = h.root.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	h.root:ClearAllChildren()
	h.touch = isTouch()
	h.badges, h.cards, h.scores = {}, {}, {}
	local l = BrassLayout.new(size.X, size.Y, h.touch, BrassLayout.PLATES)
	local at = HoldModel.layout(l, size.X, size.Y)
	for _, r in l.ribbons do
		-- Over the ribbon's upper part: the plate under it covers the rest.
		local score = { x = r.x, y = r.y, w = r.w, h = r.h * 0.72 }
		table.insert(h.scores, text(h.root, "", score, r.h * 0.44, CREAM, true))
	end
	for k, id in HoldModel.ROW do
		h.badges[id] = badge(h.root, HoldModel.ICON[id], at.badges[k])
		h.badges[id].goal.Visible = h.objective == id
	end
	local words = if h.touch then 14 else 11.5 * l.unit
	local status = text(h.root, "", at.status, words, GOLD, true)
	status.Name = "Status"
	status.TextYAlignment = Enum.TextYAlignment.Top
	h.status = status
	buildPanel(h, at, words)
end

-- nodes: the map's NODES. topOf: where a node's marker hangs, over its pole.
function HoldHud.build(
	parent: Instance,
	nodes: { any },
	topOf: (node: any) -> Vector3,
	onChoose: (id: number) -> ()
): Handles
	local gui = Instance.new("ScreenGui")
	gui.Name = "HoldHud"
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- as BrassHud: they share BrassLayout
	gui.DisplayOrder = 12
	gui.Enabled = false
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	local h: Handles = {
		gui = gui,
		root = root,
		nodes = nodes,
		markers = {},
		badges = {},
		scores = {},
		status = nil,
		panel = nil,
		title = nil,
		cards = {},
		chosen = nil,
		objective = nil,
		onChoose = onChoose,
		again = function() end,
		touch = false,
		gone = false,
	}
	for _, n in nodes do
		local anchor = Instance.new("Attachment")
		anchor.Name = `NodeMarker{n.id}`
		anchor.WorldPosition = topOf(n)
		anchor.Parent = Workspace.Terrain
		local b = Instance.new("BillboardGui")
		b.Name = `Node{n.id}`
		b.Adornee = anchor
		b.AlwaysOnTop = true
		b.Size = UDim2.fromOffset(46, 50)
		b.ResetOnSpawn = false
		b.Enabled = false
		h.markers[n.id] = {
			gui = b,
			badge = badge(b, HoldModel.ICON[n.id], { x = 9, y = 5, w = 28, h = 28 }),
			far = text(b, "", { x = 0, y = 35, w = 46, h = 14 }, 12, CREAM, true),
			x = n.x,
			z = n.z,
		}
		b.Parent = parent
	end
	local function again()
		rebuild(h)
	end
	h.again = again
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(again)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(again)
	Workspace:GetAttributeChangedSignal("DevTouchLayout"):Connect(again)
	SideColors.changed(function()
		for _, m in h.markers do
			m.badge.shown = "" -- coloured again at the next update
		end
		again()
	end)
	gui.Parent = parent
	task.defer(again)
	return h
end

-- Takes it all down (the map changes: HoldController builds another).
function HoldHud.destroy(h: Handles)
	h.gone = true
	for _, m in h.markers do
		if m.gui.Adornee then
			m.gui.Adornee:Destroy()
		end
		m.gui:Destroy()
	end
	h.gui:Destroy()
end

-- Rings the badge of my brigade's objective (in the row and over its pole), or none with nil.
function HoldHud.objective(h: Handles, id: number?)
	if h.objective == id then
		return
	end
	h.objective = id
	for k, b in h.badges do
		b.goal.Visible = k == id
	end
	for k, m in h.markers do
		m.badge.goal.Visible = k == id
	end
end

function HoldHud.visible(h: Handles, on: boolean)
	h.gui.Enabled = on
	if not on then
		for _, m in h.markers do
			m.gui.Enabled = false
		end
	end
end

-- True while the respawn panel covers the order plates.
function HoldHud.update(h: Handles, s: State): boolean
	for k, label in h.scores do
		label.Text = if s.points then tostring(s.points[k]) else ""
	end
	for id, b in h.badges do
		setBadge(b, s.nodes[id])
	end
	for id, m in h.markers do
		local far = math.sqrt((m.x - s.eye.X) ^ 2 + (m.z - s.eye.Z) ^ 2)
		m.gui.Enabled = far > FAR
		if far > FAR then
			setBadge(m.badge, s.nodes[id])
			m.far.Text = tostring(math.round(far / 10) * 10)
		end
	end
	local down = s.backIn ~= nil and s.backIn > 0
	if h.status then
		local words = ""
		local id = s.standing
		local n = if id then s.nodes[id] else nil
		if n and not down then
			local what = HoldModel.status(n, s.side, WORDS)
			if what then
				for _, node in h.nodes do
					if node.id == id then
						words = `{node.name}\n{what}`
					end
				end
			end
		end
		h.status.Text = words
	end
	if h.panel and h.title then
		-- A gamepad starts on the camp's card (always open), and lets go when the panel does.
		local camp = h.cards[0]
		if down and not h.panel.Visible and camp then
			if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				GuiService.SelectedObject = camp.button
			end
		elseif not down and h.panel.Visible then
			local on = GuiService.SelectedObject
			if on and on:IsDescendantOf(h.panel) then
				GuiService.SelectedObject = nil
			end
		end
		h.panel.Visible = down
		if down then
			h.title.Text = Strings.format(WORDS.BackIn, { n = math.ceil(s.backIn :: number) })
			local names: { [number]: string } = {}
			for _, node in h.nodes do
				names[node.id] = node.name
			end
			for _, c in HoldModel.choices(names, s.nodes, s.side, WORDS) do
				local card = h.cards[c.id]
				card.name.Text, card.note.Text = c.name, c.note
				card.button.Active, card.button.AutoButtonColor = c.open, c.open
				card.button.Interactable = c.open
				local back = card.button:FindFirstChild("Back") :: ImageLabel?
				if back then
					-- A closed card stays navy, only darker: see-through, its cream words were lost on
					-- the parchment.
					back.ImageTransparency = 0
					back.ImageColor3 = if c.open then Color3.new(1, 1, 1) else Color3.fromRGB(105, 105, 105)
				else
					card.button.BackgroundTransparency = if c.open then 0 else 0.45
				end
				local dim = if back then 0.3 else 0.35
				card.name.TextTransparency = if c.open then 0 else dim
				card.note.TextTransparency = if c.open then 0 else dim
				if card.badge then
					setBadge(card.badge, s.nodes[c.id])
				end
				-- Lost it since: the choice no longer stands.
				if h.chosen == c.id and not c.open then
					h.chosen = nil
				end
				card.rim.Enabled = h.chosen == c.id
			end
		else
			h.chosen = nil
		end
	end
	return down
end

return HoldHud
