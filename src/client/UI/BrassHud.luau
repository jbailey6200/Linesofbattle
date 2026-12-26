--!strict
--[[
	BrassHud: Jeremy's UI concept (Dec 22), drawn from BrassLayout (what is where, what it says).
	- One sheet of pictures, cut by UI/Sheet (our own brass art, or the ForgeGUI frames).
	  Without one (UIConfig.HUD_SHEET is empty) plain framed shapes and Icons stand in.
	- The same calls as BeltHud (build, refresh, card, hint, top) plus map, so HudController can
	  use either (UIConfig.HUD).
	- Nothing is rebuilt while playing except when the screen, the input or the row of plates
	  changes; otherwise only text, tint and size change.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Strings = require(ReplicatedStorage.Shared.Strings)
local BrassLayout = require(script.Parent.BrassLayout)
local Icons = require(script.Parent.Icons)
local Sheet = require(script.Parent.Sheet)
local SideColors = require(script.Parent.SideColors)
local Theme = require(script.Parent.Theme)
local UIConfig = require(script.Parent.UIConfig)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local BrassHud = {}

local GLOW = { x = 30 / 249, y = 30 / 222, w = 309 / 249, h = 282 / 222 } -- plateLit's glow round it
local CREAM = Color3.fromHex("EFE6D0")
local INK = Color3.fromHex("3A2412")
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local MAP_RANGE = 320 -- studs from the middle of the map to its rim
local TIP_AFTER = 0.35 -- seconds the mouse rests on a plate before its parchment shows
-- The stamina bar's fill: pale green, never the ribbons' red or blue; amber under STAMINA_LOW.
local STAMINA_OK = Color3.fromHex("C9DB8E")
local STAMINA_TIRED = Color3.fromHex("E3A13B")
local STAMINA_LOW = 25
-- Stand-ins while there is no sheet.
local GLYPHS: { [string]: string } = {
	follow = "Follow",
	halt = "Halt",
	fire = "FireNow",
	hold = "HoldFire",
	charge = "Charge",
	sabres = "Charge",
	position = "Position",
	line = "Line",
	column = "Column",
	cancel = "Cancel",
	run = "Run",
	round = "Round",
	canister = "Canister",
	limber = "Limber",
	unlimber = "Unlimber",
	square = "Square",
	wedge = "Wedge",
	stakes = "Stakes",
}

type Rect = BrassLayout.Rect
type Plate = {
	frame: ImageButton,
	glow: ImageLabel,
	back: ImageLabel,
	icon: ImageLabel,
	name: TextLabel,
	key: ImageLabel?,
	keyText: TextLabel?,
	glyph: ImageLabel?, -- the gamepad button's own picture, in the key's place
	keyW: number,
	mouse: Frame?, -- the mouse picture, while the wheel does this plate
	item: BrassLayout.Item?,
	wait: TextLabel,
}
export type Handles = {
	gui: ScreenGui,
	root: Frame,
	onPress: (id: string, arg: any?) -> (),
	layout: BrassLayout.Layout?,
	plates: { Plate },
	shape: string, -- the screen, input and row the plates were built for
	view: any?,
	loaded: number,
	men: number,
	full: number,
	topShown: boolean,
	platesShown: boolean,
	top: {
		left: ImageLabel,
		right: ImageLabel,
		leftText: TextLabel,
		rightText: TextLabel,
		clock: TextLabel,
		all: { GuiObject },
	}?,
	-- The stamina bar under each side's ribbon (only my own side's shows): frame, fill, words.
	stamina: { { frame: GuiObject, fill: Frame, inner: Rect } }?,
	pair: { TextLabel }?, -- Take and Hold: the line about my pair, under each side's stamina bar
	staminaSide: number?,
	myMen: TextLabel?,
	hint: TextLabel?,
	hintText: string?,
	near: boolean, -- the officer stands with his men (they load faster)
	map: { face: Frame, arrow: GuiObject, dots: { [number]: Frame } }?,
	tip: Frame?,
	tipAt: { plate: Plate, rect: Rect, words: string }?, -- the plate the parchment is over
}

local function isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or workspace:GetAttribute("DevTouchLayout") == true
end

local function isPad(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and not isTouch()
end

-- A gamepad button's short name, for a pad Roblox has no picture for.
local PAD_WORDS: { [string]: string } = {
	DPadUp = "Up",
	DPadDown = "Down",
	DPadLeft = "Left",
	DPadRight = "Right",
}
local function padWords(name: string): string
	return PAD_WORDS[name] or (string.gsub(name, "Button", ""))
end

local function padPicture(name: string): string
	local ok, image = pcall(function(): string
		return UserInputService:GetImageForKeyCode((Enum.KeyCode :: any)[name])
	end)
	return if ok and type(image) == "string" then image else ""
end

local function place(o: GuiObject, r: Rect)
	o.Position = UDim2.fromOffset(math.round(r.x), math.round(r.y))
	o.Size = UDim2.fromOffset(math.round(r.w), math.round(r.h))
end

local cut = Sheet.cut

-- One picture of the sheet (or a plain framed box in its place).
local function picture(parent: Instance, name: string, r: Rect, plain: Color3?): ImageLabel
	local o = Instance.new("ImageLabel")
	o.Name = name
	o.BackgroundTransparency = 1
	o.BorderSizePixel = 0
	place(o, r)
	cut(o, name)
	if UIConfig.HUD_SHEET == "" and plain then
		o.BackgroundTransparency = 0.05
		o.BackgroundColor3 = plain
		local s = Instance.new("UIStroke")
		s.Color = Theme.Belt.Brass
		s.Thickness = 2
		s.Parent = o
	end
	o.Parent = parent
	return o
end

local function text(parent: Instance, words: string, r: Rect, size: number, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextSize = size
	l.TextColor3 = color or CREAM
	l.Text = words
	place(l, r)
	l.Parent = parent
	return l
end

local function outline(l: TextLabel)
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromHex("15100C")
	s.Thickness = 1.5
	s.Transparency = 0.25
	s.Parent = l
end

local function hideTip(h: Handles)
	if h.tip then
		h.tip:Destroy()
		h.tip = nil
	end
	h.tipAt = nil
end

-- The parchment over a plate: what the order does (mouse only).
local function showTip(h: Handles, p: Plate, r: Rect)
	local it, l = p.item, h.layout
	hideTip(h)
	if it == nil or it.tip == nil or l == nil then
		return
	end
	local u = l.unit
	local w, ht = 130 * u, 57 * u
	local holder = Instance.new("Frame")
	holder.Name = "Tip"
	holder.BackgroundTransparency = 1
	holder.ZIndex = 20
	local x = math.clamp(r.x + r.w / 2 - w / 2, 8, h.root.AbsoluteSize.X - w - 8)
	place(holder, { x = x, y = r.y - 16 * u - ht, w = w, h = ht })
	picture(holder, "parchment", { x = 0, y = 0, w = w, h = ht }, Color3.fromHex("D9BE8E"))
	text(holder, it.label, { x = 0, y = ht * 0.1, w = w, h = ht * 0.28 }, 11 * u, INK)
	local body = text(holder, it.tip, { x = w * 0.08, y = ht * 0.46, w = w * 0.84, h = ht * 0.44 }, 8.2 * u, INK)
	body.TextWrapped = true
	holder.Parent = h.root
	h.tip = holder
	h.tipAt = { plate = p, rect = r, words = it.label .. it.tip }
end

-- A mouse with its wheel, and an arrow the way it is rolled ("Up" or "Down" shows).
local function wheelPicture(parent: GuiObject, r: Rect, plate: Rect): Frame
	local m = Instance.new("Frame")
	m.Name = "Wheel"
	m.BackgroundTransparency = 1
	m.ZIndex = 5
	m.Visible = false
	place(m, { x = r.x - plate.x, y = r.y - plate.y, w = r.w, h = r.h })
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.fromScale(1, 1)
	body.BackgroundColor3 = Color3.fromHex("241C15")
	body.BorderSizePixel = 0
	body.ZIndex = 5
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = body
	local rim = Instance.new("UIStroke")
	rim.Color = Color3.fromHex("C08C4E")
	rim.Thickness = math.max(1.5, r.w * 0.07)
	rim.Parent = body
	Icons.stroke(body, 0.5, 0.36, 0.2, 0.26, 0, CREAM)
	body.Parent = m
	for name, dir in { Up = -1, Down = 1 } :: { [string]: number } do
		local arrow = Instance.new("Frame")
		arrow.Name = name
		arrow.BackgroundTransparency = 1
		arrow.ZIndex = 6
		-- Beside the mouse, clear of it, so it reads at a glance.
		arrow.Position = UDim2.fromScale(1.12, 0.2)
		arrow.Size = UDim2.fromScale(0.7, 0.6)
		for _, side in { -1, 1 } do
			Icons.stroke(arrow, 0.5 + side * 0.2, 0.5 + dir * 0.3, 0.6, 0.14, side * dir * -45, CREAM)
		end
		Icons.stroke(arrow, 0.5, 0.5, 0.16, 0.8, 0, CREAM)
		arrow.Parent = m
	end
	m.Parent = parent
	return m
end

local function buildPlate(h: Handles, k: number, l: BrassLayout.Layout): Plate
	local r = l.plates[k]
	local b = Instance.new("ImageButton")
	b.Name = "Plate" .. k
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	place(b, r)
	local glow =
		picture(b, "plateLit", { x = -GLOW.x * r.w, y = -GLOW.y * r.h, w = GLOW.w * r.w, h = GLOW.h * r.h }, nil)
	glow.Visible = false
	local back = picture(b, "plate", { x = 0, y = 0, w = r.w, h = r.h }, Theme.Belt.Enamel)
	local side = r.h * (if l.touch then 0.5 else 0.47)
	local icon = picture(
		b,
		"follow",
		{ x = (r.w - side) / 2, y = r.h * (if l.touch then 0.13 else 0.24), w = side, h = side },
		nil
	)
	icon.ZIndex = 3
	local name = text(
		b,
		"",
		if l.touch
			then { x = r.w * 0.05, y = r.h * 0.68, w = r.w * 0.9, h = r.h * 0.26 }
			else { x = r.w * 0.07, y = r.h * 0.7, w = r.w * 0.86, h = r.h * 0.24 },
		11
	)
	name.ZIndex = 3
	name.TextScaled = true -- "Form Square" shrinks to fit, the short names stay at the full size
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = math.round(if l.touch then math.max(11 * l.unit / 0.77, 12) else 11.4 * l.unit)
	limit.MinTextSize = if l.touch then 10 else 7
	limit.Parent = name
	local wait = text(b, "", { x = 0, y = r.h * 0.12, w = r.w, h = r.h * 0.56 }, r.h * 0.4, Theme.Belt.Brass)
	wait.ZIndex = 4
	outline(wait)
	local plate: Plate = {
		frame = b,
		glow = glow,
		back = back,
		icon = icon,
		name = name,
		key = nil,
		keyText = nil,
		glyph = nil,
		keyW = if l.keys[k] then math.round(l.keys[k].w) else 0,
		mouse = nil,
		item = nil,
		wait = wait,
	}
	local kr = l.keys[k]
	if kr then
		local key = picture(b, "key", { x = kr.x - r.x, y = kr.y - r.y, w = kr.w, h = kr.h }, Color3.fromHex("241C15"))
		key.ZIndex = 5
		local kt = text(key, "", { x = 0, y = 0, w = kr.w, h = kr.h }, 10.5 * l.unit)
		kt.ZIndex = 6
		plate.key, plate.keyText = key, kt
		local glyph = Instance.new("ImageLabel")
		glyph.Name = "Glyph"
		glyph.BackgroundTransparency = 1
		glyph.ScaleType = Enum.ScaleType.Fit
		glyph.ZIndex = 6
		glyph.Visible = false
		local g = kr.w * 1.25 -- a little bigger than the key it stands for
		place(glyph, { x = r.w / 2 - g / 2, y = kr.y - r.y + kr.h / 2 - g / 2, w = g, h = g })
		glyph.Parent = b
		plate.glyph = glyph
		plate.mouse = wheelPicture(b, l.wheels[k], r)
	end
	b.Activated:Connect(function()
		local it = plate.item
		if it == nil then
			return
		end
		-- Pressed: it dips.
		b.Position = UDim2.fromOffset(math.round(r.x), math.round(r.y + 3))
		task.delay(0.08, function()
			b.Position = UDim2.fromOffset(math.round(r.x), math.round(r.y))
		end)
		hideTip(h)
		UiSound.play(if it.dim then "deny" else "click")
		h.onPress(it.id, it.arg)
	end)
	if not l.touch then
		local over = 0
		b.MouseEnter:Connect(function()
			over += 1
			local mine = over
			task.delay(TIP_AFTER, function()
				if over == mine and b.Parent then
					showTip(h, plate, r)
				end
			end)
		end)
		b.MouseLeave:Connect(function()
			over += 1
			hideTip(h)
		end)
	end
	b.Parent = h.root
	return plate
end

local function setPlate(p: Plate, it: BrassLayout.Item, loaded: number, reloadSeconds: number, pad: boolean)
	local changed = p.item == nil or (p.item :: any).icon ~= it.icon
	p.item = it
	p.glow.Visible = it.on == true
	p.back.Visible = it.on ~= true or UIConfig.HUD_SHEET == ""
	if UIConfig.HUD_SHEET == "" then
		p.back.BackgroundColor3 = if it.on then Theme.Belt.Red else Theme.Belt.Enamel
	end
	if changed then
		p.icon:ClearAllChildren()
		if Sheet.has(it.icon) then
			cut(p.icon, it.icon)
		else
			p.icon.Image = "" -- not on the sheet (Run): drawn from strokes
			local draw = (Icons.ICONS :: any)[GLYPHS[it.icon] or it.icon] :: any
			if draw ~= nil then
				local go = draw :: (Instance) -> ()
				go(p.icon)
			end
		end
	end
	p.name.Text = it.label
	-- Loading: Fire counts its seconds down over a faint icon.
	local guns = it.id == "Round" or it.id == "Canister" -- (on the one being loaded)
	local loading = (it.id == "FireNow" or (guns and it.on == true)) and loaded < 1
	p.wait.Text = if loading then tostring(math.max(1, math.ceil((1 - loaded) * reloadSeconds))) else ""
	local fade = if it.dim then 0.5 else 0
	p.icon.ImageTransparency = if loading then 0.8 else fade
	for _, c in p.icon:GetChildren() do
		if c:IsA("Frame") then
			c.BackgroundTransparency = fade
		end
	end
	p.name.TextTransparency = fade
	p.back.ImageTransparency = if it.dim then 0.35 else 0
	if p.key and p.keyText then
		p.key.ImageTransparency = fade
		p.keyText.TextTransparency = fade
		-- After a gamepad: Roblox's picture of its button, or the button's name on the key.
		local glyph = if pad and it.pad then padPicture(it.pad) else ""
		local words = if pad and it.pad then padWords(it.pad) else it.key
		if p.glyph then
			p.glyph.Visible = glyph ~= ""
			p.glyph.Image = glyph
			p.glyph.ImageTransparency = fade
		end
		p.keyText.Text = words or ""
		p.key.Visible = words ~= nil and glyph == ""
		-- "Enter" needs a wider tab than a letter.
		local wide = if #(words or "") > 2 then 2.1 elseif #(words or "") > 1 then 1.3 else 1
		p.key.Size = UDim2.fromOffset(p.keyW * wide, p.key.Size.Y.Offset)
		p.key.Position = UDim2.fromOffset(p.frame.Size.X.Offset / 2 - p.keyW * wide / 2, p.key.Position.Y.Offset)
		p.keyText.Size = UDim2.fromScale(1, 1)
	end
	if p.mouse then
		p.mouse.Visible = it.wheel ~= nil and not pad
		for _, c in p.mouse:GetChildren() do
			if c:IsA("GuiObject") and c.Name ~= "Body" then
				c.Visible = c.Name == (if it.wheel == 1 then "Up" else "Down")
			end
		end
	end
end

local function buildTop(h: Handles, l: BrassLayout.Layout)
	local all: { GuiObject } = {}
	local function add<T>(o: T): T
		table.insert(all, o :: any)
		return o
	end
	-- Behind each ribbon the same ribbon dark: it shows as men are lost and the bright one shortens.
	local fills: { ImageLabel } = {}
	for k, name in { "ribbonRed", "ribbonBlue" } do
		local r = l.ribbons[k]
		local dark = add(picture(h.root, name, r, Theme.Belt.Lacquer))
		dark.ImageColor3 = Color3.fromRGB(70, 66, 66)
		local clip = add(Instance.new("Frame"))
		clip.Name = name .. "Left"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Parent = h.root
		place(clip, r)
		local bright =
			picture(clip, name, { x = 0, y = 0, w = r.w, h = r.h }, if k == 1 then Theme.Belt.Red else Theme.Belt.Blue)
		if k == 1 and SideColors.orange() and UIConfig.HUD_SHEET ~= "" then
			-- The sheet has no orange ribbon: the red one's cloth covered, its gold edges left.
			local cloth = Instance.new("Frame")
			cloth.Name = "Cloth"
			cloth.BorderSizePixel = 0
			cloth.BackgroundColor3 = SideColors.get("bar", 1)
			cloth.BackgroundTransparency = 0.12
			cloth.Position = UDim2.fromScale(0.07, 0.075)
			cloth.Size = UDim2.fromScale(0.93, 0.47)
			cloth.Parent = bright
		end
		table.insert(fills, bright)
	end
	local counts: { TextLabel } = {}
	for k, r in l.counts do
		local back = add(picture(h.root, "men", r, Color3.fromHex("241C15")))
		if k == 2 then
			-- The right one mirrored: the sheet cut from its other edge.
			local s = Sheet.rect("men")
			back.ImageRectOffset = Vector2.new(s[1] + s[3], s[2])
			back.ImageRectSize = Vector2.new(-s[3], s[4])
		end
		back.ZIndex = 2
		-- At least 10 px: on a phone r.h * 0.5 came to 7 px, too small to read (Dec 22 check).
		local t = text(back, "", { x = 0, y = 0, w = r.w, h = r.h * 0.94 }, math.max(r.h * 0.5, 10))
		t.ZIndex = 3
		table.insert(counts, t)
	end
	local clockBack = add(picture(h.root, "clock", l.clock, Color3.fromHex("241C15")))
	clockBack.ZIndex = 4
	local clock = text(clockBack, "", { x = 0, y = 0, w = l.clock.w, h = l.clock.h }, l.clock.h * 0.48)
	clock.ZIndex = 5
	for _, o in all do
		o.Visible = h.topShown
	end
	h.top = { left = fills[1], right = fills[2], leftText = counts[1], rightText = counts[2], clock = clock, all = all }
	-- The stamina bars (Dec 22): a slim navy bar with a pale green fill (amber when tired) and its name.
	local bars = {}
	for _, r in l.stamina do
		local frame: GuiObject
		if Sheet.has("buttonNavy") then
			local f = Instance.new("ImageLabel")
			Sheet.slice(f, "buttonNavy", math.min(r.h * 0.45, 6))
			frame = f
		else
			local f = Instance.new("Frame")
			f.BackgroundColor3 = Color3.fromHex("241C15")
			local s = Instance.new("UIStroke")
			s.Color = Theme.Belt.Brass
			s.Thickness = 1.5
			s.Parent = f
			frame = f
		end
		frame.Name = "Stamina"
		frame.ZIndex = 2
		frame.Visible = false
		place(frame, r)
		frame.Parent = h.root
		local pad = math.max(2, math.round(r.h * 0.2))
		local inner = { x = pad, y = pad, w = r.w - 2 * pad, h = r.h - 2 * pad }
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = STAMINA_OK
		fill.ZIndex = 3
		place(fill, inner)
		fill.Parent = frame
		local words = text(
			frame,
			(Strings.Hud :: any).Stamina,
			{ x = 0, y = 0, w = r.w, h = r.h },
			math.max(r.h * (if l.touch then 0.62 else 0.74), 10)
		)
		-- Cream with a dark edge: it reads over the pale fill and the empty navy alike.
		outline(words)
		words.ZIndex = 4
		table.insert(bars, { frame = frame, fill = fill, inner = inner })
	end
	h.stamina = bars
	-- The line about my pair (Take and Hold): small cream words with a dark edge, no plate.
	local lines = {}
	for k, r in l.pair do
		local words = text(h.root, "", r, math.max(r.h * 0.78, 10))
		words.Name = "PairLine"
		words.TextXAlignment = if k == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		words.TextTruncate = Enum.TextTruncate.AtEnd
		words.ZIndex = 2
		words.Visible = false
		outline(words)
		table.insert(lines, words)
	end
	h.pair = lines
end

local function buildMap(h: Handles, l: BrassLayout.Layout)
	local r = l.map
	local face = Instance.new("Frame")
	face.Name = "Map"
	place(face, { x = r.x + r.w * 0.07, y = r.y + r.h * 0.07, w = r.w * 0.86, h = r.h * 0.86 })
	face.BackgroundColor3 = Color3.fromHex("56653A")
	face.BackgroundTransparency = 0.1
	face.BorderSizePixel = 0
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = face
	face.Parent = h.root
	local rim = picture(h.root, "compass", r, nil)
	rim.ZIndex = 4
	for _, c in { { "N", 0.5, 0.068 }, { "E", 0.932, 0.5 }, { "S", 0.5, 0.932 }, { "W", 0.068, 0.5 } } do
		local s = r.w * 0.16
		local at = { x = r.w * (c[2] :: number) - s / 2, y = r.h * (c[3] :: number) - s / 2, w = s, h = s }
		-- At least 10 px and outlined: 6 px cream on the green face was unreadable on a phone.
		local t = text(rim, c[1] :: string, at, math.max(r.w * 0.075, 10))
		outline(t)
		t.ZIndex = 5
	end
	-- Me: an arrow the way the camera looks.
	local arrow = Instance.new("Frame")
	arrow.Name = "Me"
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	arrow.Size = UDim2.fromScale(0.13, 0.13)
	arrow.BackgroundTransparency = 1
	arrow.ZIndex = 3
	for _, k in { -1, 1 } do
		Icons.stroke(arrow, 0.5 + k * 0.2, 0.5, 0.24, 0.95, k * -22, Color3.new(1, 1, 1))
	end
	arrow.Parent = face
	h.map = { face = face, arrow = arrow, dots = {} }
end

local function rebuild(h: Handles)
	local size = h.root.AbsoluteSize
	if size.X < 10 or size.Y < 10 then
		return
	end
	local touch = isTouch()
	local list = BrassLayout.items(h.view or { role = "Line", formation = "Line" }, touch, h.loaded, Strings)
	local pad = isPad()
	local placing = h.view ~= nil and h.view.positionArmed == true
	local shape = `{size.X}x{size.Y}:{touch}:{#list}:{placing}:{SideColors.orange()}`
	if shape ~= h.shape then
		h.shape = shape
		hideTip(h)
		h.root:ClearAllChildren()
		local l = BrassLayout.new(size.X, size.Y, touch, #list)
		h.layout = l
		if l.rail then
			local rail = Instance.new("Frame")
			rail.Name = "Rail"
			rail.BorderSizePixel = 0
			rail.BackgroundColor3 = Color3.fromHex("A87840")
			place(rail, l.rail)
			local s = Instance.new("UIStroke")
			s.Color = Color3.fromHex("120C07")
			s.Parent = rail
			local tip = Instance.new("Frame")
			tip.Name = "End"
			tip.AnchorPoint = Vector2.new(0.5, 0.5)
			tip.Position = UDim2.fromScale(1, 0.5)
			tip.Size = UDim2.fromOffset(5 * l.unit, 5 * l.unit)
			tip.Rotation = 45
			tip.BorderSizePixel = 0
			tip.BackgroundColor3 = Color3.fromHex("C08C4E")
			tip.Parent = rail
			rail.Parent = h.root
		end
		h.plates = {}
		for k = 1, #list do
			h.plates[k] = buildPlate(h, k, l)
		end
		if l.glass and not placing then -- (a finger is dragging the line out then)
			local r = l.glass :: Rect
			local b = Instance.new("ImageButton")
			b.Name = "Spyglass"
			b.BackgroundTransparency = 1
			b.AutoButtonColor = false
			place(b, r)
			picture(b, "slot", { x = 0, y = 0, w = r.w, h = r.h }, Theme.Belt.Enamel)
			picture(b, "telescope", { x = r.w * 0.05, y = r.h * 0.15, w = r.w * 0.9, h = r.h * 0.7 }, nil).ZIndex = 2
			if UIConfig.HUD_SHEET == "" then
				text(b, (Strings.Hud :: any).Spyglass, { x = 0, y = 0, w = r.w, h = r.h }, r.h * 0.2).ZIndex = 3
			end
			b.Activated:Connect(function()
				h.onPress("Spyglass")
			end)
			b.Parent = h.root
		end
		if l.eagle then
			-- A sure way up and down besides the pinch (Jeremy Dec 24).
			local r = l.eagle :: Rect
			local b = Instance.new("ImageButton")
			b.Name = "Eagle"
			b.BackgroundTransparency = 1
			b.AutoButtonColor = false
			place(b, r)
			picture(b, "slot", { x = 0, y = 0, w = r.w, h = r.h }, Theme.Belt.Enamel)
			local face = Instance.new("Frame")
			face.BackgroundTransparency = 1
			face.Size = UDim2.fromScale(0.62, 0.62)
			face.Position = UDim2.fromScale(0.19, 0.19)
			face.ZIndex = 2
			face.Parent = b
			Icons.ICONS.Above(face)
			b.Activated:Connect(function()
				UiSound.play("click")
				h.onPress("Eagle")
			end)
			b.Parent = h.root
		end
		buildTop(h, l)
		buildMap(h, l)
		local cog = Instance.new("ImageButton")
		cog.Name = "Settings"
		cog.BackgroundTransparency = 1
		cog.AutoButtonColor = false
		place(cog, l.settings)
		picture(cog, "slot", { x = 0, y = 0, w = l.settings.w, h = l.settings.h }, Theme.Belt.Enamel)
		local face = Instance.new("Frame")
		face.BackgroundTransparency = 1
		face.Size = UDim2.fromScale(0.62, 0.62)
		face.Position = UDim2.fromScale(0.19, 0.19)
		face.ZIndex = 2
		face.Parent = cog
		Icons.ICONS.Settings(face)
		cog.Activated:Connect(function()
			UiSound.play("click")
			h.onPress("Settings")
		end)
		cog.Parent = h.root
		local mine: TextLabel
		if touch then
			mine = text(h.root, "", l.men, 13)
			outline(mine)
		else
			local back = picture(h.root, "men", l.men, Color3.fromHex("241C15"))
			mine = text(back, "", { x = l.men.w * 0.06, y = 0, w = l.men.w * 0.94, h = l.men.h * 0.92 }, 10.5 * l.unit)
		end
		h.myMen = mine
		local hint = text(h.root, "", l.hint, if touch then 14 else 10.5 * l.unit)
		hint.Name = "Hint"
		outline(hint)
		h.hint = hint
		BrassHud.hint(h, h.hintText)
		BrassHud.men(h)
	end
	for k, it in list do
		h.plates[k].frame.Visible = h.platesShown
		setPlate(h.plates[k], it, h.loaded, Catalog.reloadSeconds(h.view and h.view.role, h.view and h.view.arms), pad)
	end
	-- The plate under the mouse changed its words (Charge turning "Too Tired"): the parchment follows.
	local at = h.tipAt
	if at and at.plate.item and at.words ~= (at.plate.item.label .. (at.plate.item.tip or "")) then
		showTip(h, at.plate, at.rect)
	end
end

function BrassHud.build(parent: Instance, onPress: (id: string, arg: any?) -> ()): Handles
	local gui = Instance.new("ScreenGui")
	gui.Name = "BrassHud"
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- parts of a plate stay on it
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- the ribbons hang beside Roblox's buttons
	gui.DisplayOrder = 11
	gui.Enabled = false
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	local h: Handles = {
		gui = gui,
		root = root,
		onPress = onPress,
		layout = nil,
		plates = {},
		shape = "",
		view = nil,
		loaded = 1,
		men = 0,
		full = 0,
		topShown = false,
		platesShown = true,
		top = nil,
		myMen = nil,
		hint = nil,
		hintText = nil,
		near = false,
		map = nil,
		tip = nil,
	}
	local function again()
		rebuild(h)
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(again)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(again)
	workspace:GetAttributeChangedSignal("DevTouchLayout"):Connect(again)
	SideColors.changed(again)
	gui.Parent = parent
	task.defer(again)
	return h
end

function BrassHud.refresh(h: Handles, view: any, _loaded: boolean)
	h.view = view
	rebuild(h)
end

function BrassHud.men(h: Handles)
	if h.myMen then
		h.myMen.Text = Strings.format((Strings.Hud :: any).MyMen, { n = h.men, full = h.full })
	end
end

function BrassHud.card(
	h: Handles,
	men: number,
	full: number,
	_mask: { boolean }?,
	_morale: number,
	_state: string,
	reload: number
)
	if men ~= h.men or full ~= h.full then
		h.men, h.full = men, full
		BrassHud.men(h)
	end
	local whole = Catalog.reloadSeconds(h.view and h.view.role, h.view and h.view.arms)
	if math.ceil((1 - reload) * whole) ~= math.ceil((1 - h.loaded) * whole) then
		h.loaded = reload
		rebuild(h)
	end
	h.loaded = reload
end

-- One line over the items when there is something to say (no resting hint: the concept is clean).
function BrassHud.hint(h: Handles, words: string?)
	h.hintText = words
	if h.hint then
		-- With nothing to say: the small mark that the officer is near.
		local quiet = words == nil or words == ""
		local mark = quiet and h.near
		h.hint.Text = if mark then (Strings.Hud :: any).OfficerNear else words or ""
		h.hint.TextColor3 = if mark then STAMINA_OK else CREAM
	end
end

-- The officer stands with his men, and they load faster for it (Player attribute OfficerNear).
function BrassHud.officerNear(h: Handles, near: boolean)
	if near ~= h.near then
		h.near = near
		BrassHud.hint(h, h.hintText)
	end
end

-- Where the first battles' prompt goes (pixels of the safe area), nil before the first build.
function BrassHud.promptAt(h: Handles): BrassLayout.Rect?
	return if h.layout then h.layout.prompt else nil
end

-- Away while something else stands in their place (Take and Hold's respawn panel).
function BrassHud.showPlates(h: Handles, visible: boolean)
	if visible == h.platesShown then
		return
	end
	h.platesShown = visible
	for _, p in h.plates do
		p.frame.Visible = visible
	end
	local rail = h.root:FindFirstChild("Rail") :: Frame?
	if rail then
		rail.Visible = visible
	end
	if not visible then
		hideTip(h)
	end
end

-- under: words for the two plates below the ribbons in place of the men left.
function BrassHud.top(
	h: Handles,
	visible: boolean,
	t1: number,
	t2: number,
	full: number,
	secondsLeft: number,
	under: { string }?
)
	local t = h.top
	if visible ~= h.topShown then
		h.topShown = visible
		for _, o in if t then t.all else {} do
			o.Visible = visible
		end
	end
	if t == nil or h.layout == nil or not visible then
		return
	end
	-- Each ribbon shortens toward the clock as its side loses men.
	for k, share in { t1 / math.max(full, 1), t2 / math.max(full, 1) } do
		local r = h.layout.ribbons[k]
		local bright = if k == 1 then t.left else t.right
		local clip = bright.Parent :: Frame
		local w = r.w * math.clamp(share, 0, 1)
		if k == 1 then
			place(clip, { x = r.x + r.w - w, y = r.y, w = w, h = r.h })
			bright.Position = UDim2.fromOffset(math.round(w - r.w), 0)
		else
			place(clip, { x = r.x, y = r.y, w = w, h = r.h })
		end
	end
	local men = (Strings.Hud :: any).Men
	t.leftText.Text = if under then under[1] else Strings.format(men, { n = math.floor(t1) })
	t.rightText.Text = if under then under[2] else Strings.format(men, { n = math.floor(t2) })
	local s = math.max(0, math.floor(secondsLeft))
	t.clock.Text = string.format("%d:%02d", s // 60, s % 60)
end

-- My regiment's stamina (0..100) under my own side's ribbon; side nil hides it (no regiment, or not
-- in battle).
function BrassHud.stamina(h: Handles, side: number?, value: number)
	local bars = h.stamina
	if bars == nil then
		return
	end
	for k, b in bars do
		b.frame.Visible = side == k and h.topShown
	end
	local b = if side then bars[side] else nil
	if b == nil then
		return
	end
	local share = math.clamp(value / 100, 0, 1)
	local r = b.inner
	b.fill.Size = UDim2.fromOffset(math.round(r.w * share), math.round(r.h))
	-- Each empties toward the clock, as its ribbon does: the left one keeps to its right end.
	local x = if side == 1 then r.x + r.w * (1 - share) else r.x
	b.fill.Position = UDim2.fromOffset(math.round(x), math.round(r.y))
	b.fill.BackgroundColor3 = if value < STAMINA_LOW then STAMINA_TIRED else STAMINA_OK
end

-- The line about my pair under my own side's stamina bar; nil or "" hides it (no pair).
function BrassHud.pairLine(h: Handles, side: number?, words: string?)
	for k, l in h.pair or {} do
		local show = side == k and h.topShown and words ~= nil and words ~= ""
		l.Visible = show
		if show then
			l.Text = words :: string
		end
	end
end

-- node: a place to hold instead of a regiment, a round mark (side 0: nobody's).
export type Dot = { id: number, x: number, z: number, side: number, mine: boolean, node: boolean? }

-- The map: a bar for each regiment still standing, me in the middle, north (+z) up.
function BrassHud.map(h: Handles, dots: { Dot }, atX: number, atZ: number, lookX: number, lookZ: number)
	local m = h.map
	if m == nil then
		return
	end
	m.arrow.Rotation = math.deg(math.atan2(-lookX, lookZ))
	local seen: { [number]: boolean } = {}
	for _, d in dots do
		seen[d.id] = true
		local f = m.dots[d.id]
		if f == nil then
			f = Instance.new("Frame")
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.BorderSizePixel = 0
			f.ZIndex = 2
			local s = Instance.new("UIStroke")
			s.Color = Color3.fromHex("120C07")
			s.Parent = f
			if d.node then
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0.5, 0)
				c.Parent = f
				s.Color = CREAM
				f.ZIndex = 1 -- the regiments go over it
			end
			f.Parent = m.face
			m.dots[d.id] = f
		end
		f.Size = if d.node then UDim2.fromScale(0.1, 0.1) else UDim2.fromScale(if d.mine then 0.17 else 0.12, 0.045)
		f.BackgroundColor3 = SideColors.get("map", d.side)
		local x, y = BrassLayout.onMap(d.x, d.z, atX, atZ, MAP_RANGE)
		f.Position = UDim2.fromScale(x, y)
	end
	for id, f in m.dots do
		if not seen[id] then
			f:Destroy()
			m.dots[id] = nil
		end
	end
end

return BrassHud
