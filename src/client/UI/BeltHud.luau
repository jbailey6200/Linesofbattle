--!strict
--[[
	BeltHud (docs/ui-concept/SPEC.md, "belt plate" concept, Jeremy Dec 21): the battle HUD.
	- Order belt, bottom center: brass oval plates on a strip of whitened leather, key above, name
	  below: Follow Z, Halt X, Fire F, Hold fire H, Charge C. The active order's plate fills with red
	  enamel; Fire is red only while a volley is loaded. Pressing dips the plate 3 px.
	- Formation strip, bottom right: Line, Column, Square; the current one filled pipeclay.
	- Regiment card, bottom left: name, men left of the full count, the two ranks drawn man by man (a
	  fallen man leaves a gap), morale and reload bars.
	- Top center: each side's tickets with the clock between them (in battle).
	- Phone: no belt strip; the plates sit in an arc above the jump button, 56 px or larger, no keys.
	Plates are built from UI shapes and gradients until the plate pictures are uploaded (ImageId).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Dial = require(script.Parent.Dial)
local DialHud = require(script.Parent.DialHud)
local Icons = require(script.Parent.Icons)
local PhoneLayout = require(script.Parent.PhoneLayout)
local Theme = require(script.Parent.Theme)
local PhoneSmallHud = require(script.Parent.PhoneSmallHud)
local UIConfig = require(script.Parent.UIConfig)

local BeltHud = {}
local hideJump: (on: boolean) -> ()

local C = Theme.Belt
local TITLE = Theme.Belt.TitleFont
local LABEL = Theme.Belt.LabelFont

-- Plates in belt order: the order id (as InputController knows it), its key and its glyph.
type PlateSpec = { id: string, key: string, touchOnly: boolean? }
local PLATES: { PlateSpec } = {
	{ id = "Position", key = "", touchOnly = true }, -- phones: arm laying out the line
	{ id = "Follow", key = "Z" },
	{ id = "Halt", key = "X" },
	{ id = "FireNow", key = "F" },
	{ id = "HoldFire", key = "H" },
	{ id = "Charge", key = "C" },
}

local ICONS = Icons.ICONS
local stroke1 = Icons.stroke
local FORMATIONS = { "Line", "Column", "Square" }

export type Handles = {
	gui: ScreenGui,
	plates: { [string]: { button: TextButton, fill: Frame, glyph: TextLabel, name: TextLabel } },
	formations: { [string]: TextButton },
	card: {
		frame: Frame,
		men: TextLabel,
		ticks: { Frame },
		morale: Frame,
		reload: Frame,
		state: TextLabel,
		stance: TextLabel,
	},
	top: { frame: Frame, left: Frame, right: Frame, leftText: TextLabel, rightText: TextLabel, clock: TextLabel },
	hint: TextLabel,
	open: Frame, -- item 10: the phone's spacing − and + over the Position plate, while it is lit
	dial: DialState, -- the phone dial (touch screens), and what it shows
}

local function label(parent: Instance, text: string, font: Enum.Font, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.Text = text
	l.Parent = parent
	return l
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function panel(parent: Instance, name: string): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = C.Lacquer
	f.BackgroundTransparency = 0.12
	f.BorderSizePixel = 0
	corner(f, 4)
	stroke(f, C.DarkBrass, 1)
	f.Parent = parent
	return f
end

local function isPhone(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- One brass oval plate with its enamel, glyph, key (PC) and name.
local function plate(parent: Instance, spec: any, size: number, onPress: (string) -> ())
	local holder = Instance.new("Frame")
	holder.Name = spec.id
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size + 22, size + 42)
	holder.Parent = parent
	local button = Instance.new("TextButton")
	button.Name = "Plate"
	button.Text = ""
	button.AutoButtonColor = false
	button.AnchorPoint = Vector2.new(0.5, 0)
	button.Position = UDim2.new(0.5, 0, 0, 16)
	button.Size = UDim2.fromOffset(size, size * 1.08)
	button.BackgroundColor3 = C.Brass
	button.Parent = holder
	local oval = Instance.new("UICorner")
	oval.CornerRadius = UDim.new(1, 0)
	oval.Parent = button
	local shine = Instance.new("UIGradient")
	shine.Rotation = 90
	shine.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex("F2D58A")),
		ColorSequenceKeypoint.new(0.55, C.Brass),
		ColorSequenceKeypoint.new(1, C.DarkBrass),
	})
	shine.Parent = button
	stroke(button, C.DarkBrass, 2)
	local fill = Instance.new("Frame")
	fill.Name = "Enamel"
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.Size = UDim2.fromScale(0.78, 0.78)
	fill.BackgroundColor3 = C.Enamel
	fill.Parent = button
	local inner = Instance.new("UICorner")
	inner.CornerRadius = UDim.new(1, 0)
	inner.Parent = fill
	local glyph = label(fill, "", Enum.Font.GothamBold, 1, C.Pipeclay) -- kept for the dim state
	glyph.Size = UDim2.fromScale(1, 1)
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromScale(1, 1)
	icon.Parent = fill
	local draw = ICONS[spec.id]
	if draw then
		draw(icon)
	end
	if not isPhone() and spec.key ~= "" then
		local key = label(holder, spec.key, TITLE, 15, C.Pipeclay)
		key.Name = "Key"
		key.BackgroundTransparency = 0
		key.BackgroundColor3 = C.Lacquer
		key.AnchorPoint = Vector2.new(0.5, 0)
		key.Position = UDim2.fromScale(0.5, 0)
		key.Size = UDim2.fromOffset(20, 18)
	end
	local names = Strings.Belt :: any
	local name = label(holder, names[spec.id] or spec.id, LABEL, 16, C.Lacquer)
	name.Font = Enum.Font.Garamond
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Position = UDim2.fromScale(0.5, 1)
	name.Size = UDim2.new(1, 8, 0, 18)
	if isPhone() then
		name.TextColor3 = C.Pipeclay
		name.TextStrokeTransparency = 0.4
	end
	button.Activated:Connect(function()
		button.Position = UDim2.new(0.5, 0, 0, 19) -- dips 3 px
		task.delay(0.08, function()
			button.Position = UDim2.new(0.5, 0, 0, 16)
		end)
		onPress(spec.id)
	end)
	return { button = button, fill = fill, glyph = glyph, name = name }
end

export type DialState = {
	dial: any?, -- DialHud.Handles or PhoneSmallHud.Handles (kind = "small")
	formationUntil: number, -- the formation choice is open until (os.clock)
	view: any?, -- the last bar view (InputController.view)
	men: number,
	full: number,
	reload: number, -- 0..1
	shown: { [string]: boolean }, -- hints already shown once
}

-- Roblox's touch jump button: hidden while the dial has its corner (its thumbstick stays).
local jumpConn: RBXScriptConnection? = nil
hideJump = function(on: boolean)
	local gui = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if gui == nil then
		return
	end
	local function apply(d: Instance)
		if d.Name == "JumpButton" and d:IsA("GuiObject") then
			d.Visible = not on
		end
	end
	for _, d in gui:GetDescendants() do
		apply(d)
	end
	if jumpConn then
		jumpConn:Disconnect()
		jumpConn = nil
	end
	if on then
		jumpConn = gui.DescendantAdded:Connect(apply) -- Roblox rebuilds TouchGui on respawn
	end
end

-- The dial's view from the bar view and the card's numbers.
local function dialView(st: DialState): Dial.View
	local v = st.view or {}
	local mode: Dial.Mode = "Orders"
	if v.locked then
		mode = "Locked"
	elseif v.positionArmed then
		mode = "Position"
	elseif os.clock() < st.formationUntil then
		mode = "Formation"
	end
	return {
		mode = mode,
		formation = v.formation or "Line",
		following = v.following == true,
		marching = v.marching == true,
		holdFire = v.holdFire == true,
		chargeReady = v.chargeReady ~= false,
		inRange = v.inRange ~= false,
		fallBack = v.fallBack == true,
	}
end

function BeltHud.redrawDial(st: DialState)
	local d = st.dial
	if d == nil then
		return
	end
	local v = dialView(st)
	local reloadSeconds = Catalog.reloadSeconds(st.view and st.view.role, st.view and st.view.arms) -- the heart shows whole seconds left
	local action, word, dim = Dial.heart(v, st.reload, (1 - st.reload) * reloadSeconds)
	if d.kind == "small" then
		PhoneSmallHud.update(d, v, st.reload, st.men, st.full, reloadSeconds)
		return
	end
	DialHud.update(
		d,
		Dial.items(v),
		{ action = action, word = word, dim = dim, mode = v.mode },
		st.reload,
		st.men,
		st.full
	)
end

-- A dial segment or the heart was pressed.
function BeltHud.dialAction(st: DialState, id: string, onPress: (id: string, arg: any?) -> ())
	local v = st.view or {}
	if id == "Formation" then
		st.formationUntil = os.clock() + Dial.FORMATION_SECONDS
		task.delay(Dial.FORMATION_SECONDS + 0.05, function()
			BeltHud.redrawDial(st)
		end)
	elseif string.sub(id, 1, 10) == "Formation:" then
		st.formationUntil = 0
		onPress("Formation", string.sub(id, 11))
	elseif id == "HoldFire" then
		onPress("HoldFire", not v.holdFire)
	elseif id == "Follow" then
		onPress("Follow", not v.following)
	elseif id == "Position" or id == "Halt" or id == "Charge" or id == "FireNow" then
		onPress(id, nil)
	else
		onPress("Dial:" .. id, nil) -- Place, Cancel, Closer, Wider, FallBack (InputController)
	end
	BeltHud.redrawDial(st)
end

function BeltHud.build(parent: Instance, onPress: (id: string, arg: any?) -> ()): Handles
	local gui = Instance.new("ScreenGui")
	gui.Name = "BeltHud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 11
	gui.Enabled = false
	local phone = isPhone()
	-- One scale for the whole HUD from the screen's height, kept within limits so it stays
	-- readable on a phone and doesn't balloon on a big monitor (gui-systems: scale, with limits).
	local scale = Instance.new("UIScale")
	local function rescale()
		local camera = workspace.CurrentCamera
		local h = if camera then camera.ViewportSize.Y else Theme.Belt.DesignHeight
		scale.Scale = math.clamp(h / Theme.Belt.DesignHeight, 0.7, 1.35)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
	scale.Parent = gui

	-- Order belt.
	local belt = Instance.new("Frame")
	belt.Name = "Belt"
	belt.BorderSizePixel = 0
	belt.BackgroundColor3 = C.Pipeclay
	belt.BackgroundTransparency = if phone then 1 else 0.02
	local plateSize = if phone then 60 else 64
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.HorizontalAlignment = Enum.HorizontalAlignment.Center
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 6)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = belt
	if phone then
		belt.AnchorPoint = Vector2.new(1, 1)
		belt.Position = UDim2.new(1, -150, 1, -16)
		belt.Size = UDim2.fromOffset(5 * (plateSize + 28), plateSize + 46)
	else
		belt.AnchorPoint = Vector2.new(0.5, 1)
		belt.Position = UDim2.new(0.5, 0, 1, -10)
		belt.Size = UDim2.fromOffset(5 * (plateSize + 28) + 24, plateSize + 56)
		corner(belt, 3)
		stroke(belt, Color3.fromHex("B9AF97"), 2)
	end
	belt.Parent = gui
	local plates = {}
	local touchOnly: { Frame } = {}
	for i, spec in PLATES do
		local p = plate(belt, spec, plateSize, function(id: string)
			onPress(id, nil)
		end)
		local holder = p.button.Parent :: Frame
		holder.LayoutOrder = i
		if spec.touchOnly then
			table.insert(touchOnly, holder)
		end
		plates[spec.id] = p
	end
	-- Touch-only plates show while the player's preferred input is touch, and follow a switch mid-game
	-- (a tablet with a keyboard plugged in, say). The belt resizes to the plates showing.
	local function fit()
		local touch = isPhone()
		local shown = 0
		for _, spec in PLATES do
			if touch or not spec.touchOnly then
				shown += 1
			end
		end
		for _, h in touchOnly do
			h.Visible = touch
		end
		local width = shown * (plateSize + 28)
		belt.Size = if phone
			then UDim2.fromOffset(width, plateSize + 46)
			else UDim2.fromOffset(width + 24, plateSize + 56)
	end
	fit()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)

	-- Item 10 on phones: two small buttons over the Position plate while it is lit, closing (−) or
	-- opening (+) the spacing of the line about to be dragged out.
	local open = Instance.new("Frame")
	open.Name = "Spacing"
	open.BackgroundTransparency = 1
	open.AnchorPoint = Vector2.new(0.5, 1)
	open.Position = UDim2.new(0.5, 0, 0, -4)
	open.Size = UDim2.fromOffset(plateSize + 24, 40)
	open.Visible = false
	open.Parent = plates["Position"].button.Parent :: Frame
	for k, spec in { { id = "OpenMinus", text = "−" }, { id = "OpenPlus", text = "+" } } do
		local b = Instance.new("TextButton")
		b.Name = spec.id
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.Position = UDim2.fromScale(if k == 1 then 0.22 else 0.78, 0.5)
		b.Size = UDim2.fromOffset(38, 38)
		b.BackgroundColor3 = C.Enamel
		b.AutoButtonColor = true
		b.Font = TITLE
		b.TextSize = 26
		b.TextColor3 = C.Pipeclay
		b.Text = spec.text
		corner(b, 19)
		stroke(b, C.Brass, 2)
		b.Parent = open
		b.Activated:Connect(function()
			onPress(spec.id, nil)
		end)
	end

	-- The one hint line above the plates (what to do, or why a key did nothing).
	local hintLabel =
		label(gui, if phone then (Strings.Belt :: any).RestTouch else (Strings.Belt :: any).Rest, LABEL, 18, C.Pipeclay)
	hintLabel.Name = "Hint"
	hintLabel.AnchorPoint = Vector2.new(0.5, 1)
	hintLabel.Position = UDim2.new(0.5, 0, 1, -(plateSize + 70))
	hintLabel.Size = UDim2.fromOffset(420, 24)
	hintLabel.TextStrokeTransparency = 0.35
	hintLabel.TextStrokeColor3 = C.Lacquer

	-- Formation strip.
	local strip = panel(gui, "Formations")
	strip.AnchorPoint = if phone then Vector2.new(1, 0) else Vector2.new(1, 1)
	strip.Position = if phone then UDim2.new(1, -10, 0, 10) else UDim2.new(1, -12, 1, -14)
	strip.Size = UDim2.fromOffset(330, 44)
	local srow = Instance.new("UIListLayout")
	srow.FillDirection = Enum.FillDirection.Horizontal
	srow.SortOrder = Enum.SortOrder.LayoutOrder
	srow.Parent = strip
	if not phone then
		local key = label(strip, "G", TITLE, 15, C.Pipeclay)
		key.Name = "Key"
		key.BackgroundTransparency = 0
		key.BackgroundColor3 = C.Lacquer
		key.AnchorPoint = Vector2.new(0.5, 1)
		key.Position = UDim2.new(0.5, 0, 0, -2)
		key.Size = UDim2.fromOffset(20, 18)
	end
	local formations = {}
	for i, name in FORMATIONS do
		local b = Instance.new("TextButton")
		b.Name = name
		b.LayoutOrder = i
		b.Size = UDim2.new(1 / 3, 0, 1, 0)
		b.BackgroundColor3 = C.Pipeclay
		b.BackgroundTransparency = 1
		b.Font = LABEL
		b.TextSize = 18
		b.TextColor3 = C.Pipeclay
		b.Text = (Strings.Formations :: any)[name] or name
		b.AutoButtonColor = false
		b.Activated:Connect(function()
			onPress("Formation", name)
		end)
		b.Parent = strip
		formations[name] = b
	end

	-- Regiment card (Jeremy Dec 21): the regiment's icon, its count as "32/40", and two labelled
	-- bars, Morale (with its state as a word when Shaken or worse) and Reload. One component for
	-- every size; more cards can stand side by side later (cardFor builds one into any parent).
	local cardFrame = panel(gui, "RegimentCard")
	cardFrame.AnchorPoint = if phone then Vector2.new(0, 0) else Vector2.new(0, 1)
	cardFrame.Position = if phone then UDim2.fromOffset(10, 56) else UDim2.new(0, 12, 1, -14)
	cardFrame.Size = UDim2.fromOffset(300, 112)
	local badge = Instance.new("Frame")
	badge.Name = "Icon"
	badge.Position = UDim2.fromOffset(12, 12)
	badge.Size = UDim2.fromOffset(48, 48)
	badge.BackgroundColor3 = C.Brass
	corner(badge, 24)
	stroke(badge, C.DarkBrass, 2)
	badge.Parent = cardFrame
	local enamel = Instance.new("Frame")
	enamel.AnchorPoint = Vector2.new(0.5, 0.5)
	enamel.Position = UDim2.fromScale(0.5, 0.5)
	enamel.Size = UDim2.fromScale(0.8, 0.8)
	enamel.BackgroundColor3 = C.Enamel
	corner(enamel, 19)
	enamel.Parent = badge
	-- Infantry: two crossed muskets with bayonets (shapes in the belt-plate style).
	stroke1(enamel, 0.5, 0.5, 0.09, 0.78, 32)
	stroke1(enamel, 0.5, 0.5, 0.09, 0.78, -32)
	local title = label(cardFrame, (Strings.Belt :: any).YourRegiment, TITLE, 22, C.Pipeclay)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Position = UDim2.fromOffset(70, 10)
	title.Size = UDim2.new(1, -150, 0, 26)
	local men = label(cardFrame, "", TITLE, 26, C.Brass)
	men.Name = "Count"
	men.TextXAlignment = Enum.TextXAlignment.Right
	men.Position = UDim2.new(1, -92, 0, 8)
	men.Size = UDim2.fromOffset(80, 30)
	local function bar(y: number, name: string, color: Color3): (Frame, TextLabel, TextLabel, Frame)
		local caption = label(cardFrame, name, LABEL, 17, C.Pipeclay)
		caption.TextXAlignment = Enum.TextXAlignment.Left
		caption.Position = UDim2.fromOffset(70, y - 2)
		caption.Size = UDim2.fromOffset(62, 20)
		local back = Instance.new("Frame")
		back.BorderSizePixel = 0
		back.BackgroundColor3 = Color3.fromHex("3A3C40")
		back.Position = UDim2.fromOffset(134, y)
		back.Size = UDim2.new(1, -146, 0, 16)
		back.Parent = cardFrame
		stroke(back, C.DarkBrass, 1)
		local fill = Instance.new("Frame")
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = color
		fill.Size = UDim2.fromScale(1, 1)
		fill.Parent = back
		local word = label(back, "", LABEL, 15, C.Lacquer)
		word.Size = UDim2.new(1, -6, 1, 0)
		word.TextXAlignment = Enum.TextXAlignment.Right
		word.TextStrokeTransparency = 1
		word.ZIndex = 2
		return fill, word, caption, back
	end
	local morale, state, moraleCaption, moraleBack = bar(48, (Strings.Belt :: any).Morale, C.Pipeclay)
	local reload, stance, reloadCaption, reloadBack = bar(78, (Strings.Belt :: any).Reload, C.Brass)
	-- Morale can be switched off (Balance.morale.enabled, Jeremy Dec 22): then the card shows men and
	-- reload only, the Reload bar moving up into the Morale row (BeltHud.card).
	local function moraleShown(on: boolean)
		moraleCaption.Visible = on
		moraleBack.Visible = on
		reloadCaption.Position = UDim2.fromOffset(70, (if on then 78 else 48) - 2)
		reloadBack.Position = UDim2.fromOffset(134, if on then 78 else 48)
	end
	moraleShown(workspace:GetAttribute("MoraleEnabled") == true)
	workspace:GetAttributeChangedSignal("MoraleEnabled"):Connect(function()
		moraleShown(workspace:GetAttribute("MoraleEnabled") == true)
	end)
	local ticks: { Frame } = {}

	-- Tickets and clock.
	local top = Instance.new("Frame")
	top.Name = "Tickets"
	top.BackgroundTransparency = 1
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 8)
	top.Size = UDim2.fromOffset(if phone then 420 else 680, 52)
	top.Visible = false
	top.Parent = gui
	local function ticketBar(anchorX: number, color: Color3): (Frame, TextLabel)
		local back = panel(top, "Side")
		back.AnchorPoint = Vector2.new(anchorX, 0.5)
		back.Position = UDim2.new(anchorX, 0, 0.5, 0)
		back.Size = UDim2.new(0.5, -60, 0, 30)
		local fill = Instance.new("Frame")
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = color
		fill.AnchorPoint = Vector2.new(1 - anchorX, 0)
		fill.Position = UDim2.fromScale(1 - anchorX, 0)
		fill.Size = UDim2.fromScale(1, 1)
		fill.Parent = back
		local n = label(back, "", TITLE, 20, C.Pipeclay)
		n.ZIndex = 2
		n.Size = UDim2.new(1, -12, 1, 0)
		n.Position = UDim2.fromOffset(6, 0)
		n.TextXAlignment = if anchorX == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		return fill, n
	end
	local left, leftText = ticketBar(0, C.Red)
	local right, rightText = ticketBar(1, C.Blue)
	local clockPanel = panel(top, "Clock")
	clockPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	clockPanel.Position = UDim2.fromScale(0.5, 0.5)
	clockPanel.Size = UDim2.fromOffset(120, 50)
	stroke(clockPanel, C.Brass, 2)
	local clock = label(clockPanel, "", TITLE, 32, C.Pipeclay)
	clock.Size = UDim2.fromScale(1, 1)

	--[[
		Item 20: touch screens get their own layout in real pixels (PhoneLayout): the plates in two
		short rows by the jump button, card top left, tickets top centre, formations top right. It is
		redone when the screen size or the preferred input changes; the PC layout is the one above,
		kept as built and put back when a touch device switches to mouse and keyboard.
		Dev only (Studio): workspace attribute DevTouchLayout = "844x390" lays out a touch screen of
		that size in the top left corner, with the jump button and thumbstick zones outlined.
	]]
	local screen = Instance.new("Frame")
	screen.Name = "Screen"
	screen.BackgroundTransparency = 1
	screen.Size = UDim2.fromScale(1, 1)
	screen.Parent = gui
	type Saved = { parent: Instance?, anchor: Vector2, position: UDim2, size: UDim2 }
	local saved: { [GuiObject]: Saved } = {}
	local movable: { GuiObject } = { belt, cardFrame, top, strip, hintLabel, open }
	for _, spec in PLATES do
		table.insert(movable, plates[spec.id].button.Parent :: Frame)
	end
	for _, e in movable do
		saved[e] = { parent = e.Parent, anchor = e.AnchorPoint, position = e.Position, size = e.Size }
		if e.Parent == gui then
			e.Parent = screen
			saved[e].parent = screen
		end
	end
	local function phoneScale(e: GuiObject, s: number)
		local u = e:FindFirstChild("PhoneScale") :: UIScale?
		if u == nil then
			local made = Instance.new("UIScale")
			made.Name = "PhoneScale"
			made.Parent = e
			u = made
		end
		(u :: UIScale).Scale = s
	end
	local function place(e: GuiObject, r: PhoneLayout.Rect, designW: number?, designH: number?)
		e.Parent = screen
		e.AnchorPoint = Vector2.zero
		e.Position = UDim2.fromOffset(r.x, r.y)
		if designW then
			-- Built at a design size; scaled to its rect (keeps the inside layout as designed).
			local s = math.min(r.w / designW, r.h / (designH or r.h))
			e.Size = UDim2.fromOffset(designW, designH or r.h / s)
			phoneScale(e, s)
		else
			e.Size = UDim2.fromOffset(r.w, r.h)
			phoneScale(e, 1)
		end
	end
	local devFrames: { Frame } = {}
	local function devOutline(name: string, r: PhoneLayout.Rect?)
		if r == nil then
			return
		end
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundTransparency = 0.8
		frame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		frame.Position = UDim2.fromOffset(r.x, r.y)
		frame.Size = UDim2.fromOffset(r.w, r.h)
		frame.Parent = screen
		table.insert(devFrames, frame)
	end
	-- The phone dial (Dec 22 design): on a touch screen the old plates, card, formation strip and
	-- hint are taken out of the GUI (not hidden behind the dial) and the dial takes the corner.
	local dialState: DialState =
		{ dial = nil, formationUntil = 0, view = nil, men = 0, full = 0, reload = 1, shown = {} }
	local removed: { GuiObject } = { belt, cardFrame, strip, hintLabel, open }
	for _, spec in PLATES do
		table.insert(removed, plates[spec.id].button.Parent :: Frame)
	end
	DialHud.connectRelease(function(): DialHud.Handles?
		local d = dialState.dial
		return if d and d.kind ~= "small" then d else nil
	end)
	local function dropDial()
		local d = dialState.dial
		if d then
			if d.kind == "small" then
				PhoneSmallHud.destroy(d)
			else
				DialHud.destroy(d)
			end
			dialState.dial = nil
		end
	end
	-- The formation choice closes on a tap anywhere off the dial.
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if
			not processed
			and input.UserInputType == Enum.UserInputType.Touch
			and os.clock() < dialState.formationUntil
		then
			dialState.formationUntil = 0
			BeltHud.redrawDial(dialState)
		end
	end)
	local function applyDial(w: number, h: number)
		scale.Scale = 1
		for _, e in removed do
			e.Parent = nil
		end
		-- Tickets and clock: one strip hanging from the top edge (304 x 34 with the dial; 74% of
		-- that with the small buttons, phone layout v3).
		local small = UIConfig.PHONE_LAYOUT == "small"
		local k = if small then 0.74 else 1
		place(top, { x = (w - 304 * k) / 2, y = 0, w = 304 * k, h = 34 * k }, 420, 47)
		dropDial()
		local function act(id: string)
			BeltHud.dialAction(dialState, id, onPress)
		end
		dialState.dial = if small then PhoneSmallHud.build(screen, w, h, act) else DialHud.build(screen, w, h, act)
		BeltHud.redrawDial(dialState)
		for _, f in devFrames do
			f:Destroy()
		end
		table.clear(devFrames)
		if workspace:GetAttribute("DevTouchLayout") then
			local l = PhoneLayout.compute(w, h)
			devOutline("DevStick", l.stick)
		end
		hideJump(true)
	end
	-- The old phone layout (UIConfig.PHONE_LAYOUT = "old"): plates by Roblox's jump button.
	local function applyPhoneOld(w: number, h: number)
		dropDial()
		hideJump(false)
		for e, v in saved do
			e.Parent = v.parent
		end
		scale.Scale = 1
		local l = PhoneLayout.compute(w, h)
		belt.Visible = false
		for _, spec in PLATES do
			local pl = plates[spec.id]
			local holder = pl.button.Parent :: Frame
			local r = l.plates[spec.id]
			if r then
				holder.Visible = true
				place(holder, r)
				local size = l.plateSize[spec.id]
				pl.button.AnchorPoint = Vector2.new(0.5, 0)
				pl.button.Position = UDim2.new(0.5, 0, 0, 0)
				pl.button.Size = UDim2.fromOffset(size, size)
				pl.name.TextSize = 12
				pl.name.Size = UDim2.new(1, 16, 0, PhoneLayout.LABEL)
				-- Readable on grass: pipeclay with a dark stroke, as the hint.
				pl.name.TextColor3 = C.Pipeclay
				pl.name.TextStrokeColor3 = C.Lacquer
				pl.name.TextStrokeTransparency = 0.25
				local key = holder:FindFirstChild("Key") :: GuiObject?
				if key then
					key.Visible = false -- no keyboard on a phone
				end
			end
		end
		place(cardFrame, l.card, 300, 112)
		place(top, l.top, 420, 52)
		place(strip, l.strip, 330, 44)
		local stripKey = strip:FindFirstChild("Key") :: GuiObject?
		if stripKey then
			stripKey.Visible = false -- no keyboard on a phone
		end
		if hintLabel.Text == (Strings.Belt :: any).Rest then
			hintLabel.Text = (Strings.Belt :: any).RestTouch
		end
		place(hintLabel, l.hint)
		hintLabel.TextSize = 15
		place(open, l.spacing)
		for _, f in devFrames do
			f:Destroy()
		end
		table.clear(devFrames)
		if workspace:GetAttribute("DevTouchLayout") then
			devOutline("DevJump", l.jump)
			devOutline("DevStick", l.stick)
		end
	end
	local function applyPhone(w: number, h: number)
		if UIConfig.PHONE_LAYOUT ~= "old" then
			applyDial(w, h)
		else
			applyPhoneOld(w, h)
		end
	end
	local function applyPC()
		dropDial()
		hideJump(false)
		for e, v in saved do
			e.Parent = v.parent
			e.AnchorPoint = v.anchor
			e.Position = v.position
			e.Size = v.size
			phoneScale(e, 1)
		end
		belt.Visible = true
		for _, spec in PLATES do
			local pl = plates[spec.id]
			pl.button.AnchorPoint = Vector2.new(0.5, 0)
			pl.button.Position = UDim2.new(0.5, 0, 0, 16)
			pl.button.Size = UDim2.fromOffset(plateSize, plateSize * 1.08)
			pl.name.TextSize = 18
			pl.name.Size = UDim2.new(1, 8, 0, 18)
			pl.name.TextColor3 = C.Lacquer
			pl.name.TextStrokeTransparency = 1
			local key = (pl.button.Parent :: Frame):FindFirstChild("Key") :: GuiObject?
			if key then
				key.Visible = true
			end
		end
		hintLabel.TextSize = 18
		local stripKey = strip:FindFirstChild("Key") :: GuiObject?
		if stripKey then
			stripKey.Visible = true
		end
		if hintLabel.Text == (Strings.Belt :: any).RestTouch then
			hintLabel.Text = (Strings.Belt :: any).Rest
		end
		for _, f in devFrames do
			f:Destroy()
		end
		table.clear(devFrames)
		rescale()
		fit()
	end
	local function relayout()
		local override = game:GetService("RunService"):IsStudio() and workspace:GetAttribute("DevTouchLayout")
		if typeof(override) == "string" then
			local w, h = string.match(override, "^(%d+)x(%d+)$")
			if w and h then
				screen.Size = UDim2.fromOffset(tonumber(w) :: number, tonumber(h) :: number)
				screen.BackgroundTransparency = 0.85 -- the previewed screen's edge shows
				screen.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
				applyPhone(tonumber(w) :: number, tonumber(h) :: number)
				return
			end
		end
		screen.Size = UDim2.fromScale(1, 1)
		screen.BackgroundTransparency = 1
		if isPhone() then
			local size = gui.AbsoluteSize
			applyPhone(size.X, size.Y)
		else
			applyPC()
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(relayout)
	workspace:GetAttributeChangedSignal("DevTouchLayout"):Connect(relayout)

	gui.Parent = parent
	task.defer(relayout)
	return {
		gui = gui,
		plates = plates :: any,
		formations = formations,
		card = {
			frame = cardFrame,
			men = men,
			ticks = ticks,
			morale = morale,
			reload = reload,
			state = state,
			stance = stance,
		},
		top = { frame = top, left = left, right = right, leftText = leftText, rightText = rightText, clock = clock },
		hint = hintLabel,
		open = open,
		dial = dialState,
	}
end

-- Plate and formation states from the context bar model (InputController.view()).
function BeltHud.refresh(h: Handles, view: any, loaded: boolean)
	h.dial.view = view
	BeltHud.redrawDial(h.dial)
	local function set(id: string, on: boolean, enabled: boolean)
		local p = h.plates[id]
		if p then
			p.fill.BackgroundColor3 = if on then C.Red else C.Enamel
			p.button.BackgroundTransparency = if enabled then 0 else 0.5
			local icon = p.fill:FindFirstChild("Icon")
			if icon then
				for _, s in icon:GetChildren() do
					if s:IsA("Frame") then
						s.BackgroundTransparency = if enabled then 0 else 0.6
					end
				end
			end
		end
	end
	local cavalry = view.role == "Cavalry"
	-- Locked into a charge (item 19): every order waits, so every plate is dimmed.
	local can: boolean = view.canOrder == true and view.locked ~= true
	set("Follow", view.following, can)
	set("Halt", false, can)
	set("FireNow", loaded and not view.holdFire, can and not cavalry)
	set("HoldFire", view.holdFire, can and not cavalry)
	-- Charge lit only with an enemy man within reach ("Too far to charge" otherwise).
	set("Charge", view.chargeArmed, can and view.formation ~= "Square" and view.chargeReady ~= false)
	set("Position", view.positionArmed == true, can)
	h.open.Visible = view.positionArmed == true and view.canOrder
	for name, b in h.formations do
		local current = name == view.formation
		b.BackgroundTransparency = if current then 0 else 1
		b.TextColor3 = if current then C.Lacquer else C.Pipeclay
	end
end

-- The regiment card: men left of full, each living man a tick (a gap where one fell).
function BeltHud.card(
	h: Handles,
	men: number,
	full: number,
	mask: { boolean }?,
	morale: number,
	state: string,
	reload: number
)
	local _ = mask
	local st = h.dial
	if st.men ~= men or st.full ~= full or math.abs(st.reload - reload) > 0.01 then
		st.men, st.full, st.reload = men, full, reload
		BeltHud.redrawDial(st)
	end
	local count = h.card.men
	local before = count:GetAttribute("Men")
	count.Text = Strings.format((Strings.Belt :: any).OfMen, { n = men, full = full })
	count:SetAttribute("Men", men)
	if type(before) == "number" and men < before then
		-- Men fell: the count pulses red and swells for a moment.
		count.TextColor3 = C.Red
		count.TextSize = 32
		task.delay(0.35, function()
			count.TextColor3 = C.Brass
			count.TextSize = 26
		end)
	end
	h.card.morale.Size = UDim2.fromScale(math.clamp(morale, 0, 1), 1)
	h.card.reload.Size = UDim2.fromScale(math.clamp(reload, 0, 1), 1)
	-- The state as a word on the morale bar, only when it matters (Shaken, Broken, Spent...).
	-- Charging / Engaged (item 19) on the Reload bar, which shows with morale on or off.
	local charge = state == "Charging" or state == "Engaged"
	h.card.stance.Text = if charge then (Strings.Morale :: any)[state] else ""
	local word = if state == "Steady" or charge then "" else (Strings.Morale :: any)[state] or state
	h.card.state.Text = word
end

-- The hint line's text (nil: the resting hint).
-- The resting hint for the current input: mouse and keys, or touch.
local function rest(): string
	local belt = Strings.Belt :: any
	return if isPhone() then belt.RestTouch else belt.Rest
end

function BeltHud.hint(h: Handles, text: string?)
	local d = h.dial.dial
	if d and d.kind == "small" then
		h.hint.Text = text or rest() -- the small layout keeps no hint line (no boxes)
		return
	end
	if d then
		-- On the dial: each hint shows the first time only, as one line above the men tab.
		if text and not h.dial.shown[text] then
			h.dial.shown[text] = true
			DialHud.hint(d, text)
		else
			DialHud.hint(d, nil)
		end
		return
	end
	h.hint.Text = text or rest()
end

-- Tickets for each side and the clock (shown in battle only).
function BeltHud.top(h: Handles, visible: boolean, t1: number, t2: number, full: number, secondsLeft: number)
	h.top.frame.Visible = visible
	if not visible then
		return
	end
	h.top.left.Size = UDim2.fromScale(math.clamp(t1 / math.max(full, 1), 0, 1), 1)
	h.top.right.Size = UDim2.fromScale(math.clamp(t2 / math.max(full, 1), 0, 1), 1)
	h.top.leftText.Text = tostring(math.floor(t1))
	h.top.rightText.Text = tostring(math.floor(t2))
	local s = math.max(0, math.floor(secondsLeft))
	h.top.clock.Text = string.format("%d:%02d", s // 60, s % 60)
end

return BeltHud
