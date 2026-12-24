--!strict
--[[
	Kit: the camp panels' parts, in the battle HUD's ForgeGUI skins (UI/Sheet: panelNavy, panelParchment,
	buttonRed, buttonNavy) with a plain brass-edged fallback when the sheet isn't there. Every size is
	in the panels' design pixels (LobbyPanels.DESIGN, 720 x 420); LobbyPanels scales the whole panel to
	the screen (about 0.86 on a phone), so a button of Kit.BUTTON_H (52) or more is 44 px or more to a
	thumb there. Every button clicks (Sound/UiSound). Text that could
	be long shrinks to fit (TextScaled with a UITextSizeConstraint) instead of being clipped.
]]

local Sheet = require(script.Parent.Parent.Sheet)
local Theme = require(script.Parent.Parent.Theme)
local UiSound = require(script.Parent.Parent.Parent.Sound.UiSound)
local LobbyIcons = require(script.Parent.LobbyIcons)

local Kit = {}

Kit.NAVY = Color3.fromRGB(24, 36, 62)
Kit.NAVY_DARK = Color3.fromRGB(16, 22, 38)
Kit.PARCHMENT = Color3.fromRGB(226, 206, 160)
Kit.INK = Color3.fromRGB(44, 32, 20)
Kit.TEXT = Theme.Colors.Text
Kit.DIM = Color3.fromRGB(190, 180, 160)
Kit.BRASS = Theme.Belt.Brass
Kit.RED = Color3.fromRGB(150, 32, 26)
Kit.GOOD = Color3.fromRGB(40, 110, 60)
Kit.GOLD_ICON = Color3.fromRGB(232, 182, 52)

Kit.FONT = Font.fromEnum(Enum.Font.Merriweather)
Kit.FONT_BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

Kit.TEXT_SIZE = 18
Kit.SMALL = 17
Kit.TITLE = 28
Kit.BUTTON_H = 52

function Kit.stroke(o: GuiObject, colour: Color3?, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = colour or Kit.BRASS
	s.Thickness = thickness or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = o
	return s
end

function Kit.corner(o: GuiObject, px: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px or 6)
	c.Parent = o
end

-- A frame in one of the sheet's skins ("panelNavy" or "panelParchment").
function Kit.panel(parent: Instance, skin: string, size: UDim2, pos: UDim2?): Frame
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos or UDim2.new()
	f.BorderSizePixel = 0
	f.Parent = parent
	if Sheet.has(skin) then
		f.BackgroundTransparency = 1
		local img = Instance.new("ImageLabel")
		img.Name = "Skin"
		img.Size = UDim2.fromScale(1, 1)
		img.ZIndex = 0
		Sheet.slice(img, skin, 22)
		img.Parent = f
	else
		f.BackgroundColor3 = if skin == "panelParchment" then Kit.PARCHMENT else Kit.NAVY
		Kit.corner(f, 8)
		Kit.stroke(f, Kit.BRASS, 2)
	end
	return f
end

-- A label. fit: shrink to fit the box (never clipped), at most `size`.
function Kit.label(parent: Instance, text: string, size: number?, colour: Color3?, bold: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.FontFace = if bold then Kit.FONT_BOLD else Kit.FONT
	l.TextColor3 = colour or Kit.TEXT
	l.TextScaled = true
	l.TextWrapped = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size or Kit.TEXT_SIZE
	limit.MinTextSize = 13 -- 12 px or more on a phone, 14 or more at 1080p (panels scale)
	limit.Parent = l
	l.Parent = parent
	return l
end

-- A button with the sheet's red or navy frame. Returns the button; .Activated fires on tap or click.
function Kit.button(parent: Instance, text: string, kind: "red" | "navy", size: UDim2, pos: UDim2?): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos or UDim2.new()
	b.AutoButtonColor = true
	b.Text = text
	b.FontFace = Kit.FONT_BOLD
	b.TextColor3 = Kit.TEXT
	b.TextScaled = true
	b.TextWrapped = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = Kit.TEXT_SIZE + 2
	limit.MinTextSize = 12
	limit.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
	pad.Parent = b
	b.BorderSizePixel = 0
	b.Parent = parent
	Kit.skin(b, kind)
	b.Activated:Connect(function()
		UiSound.play("click")
	end)
	return b
end

-- The frame behind a button fills the whole button: UIPadding moves every child, the frame too, so it is
-- grown back by the padding. (Without this the frame was smaller than its button and words ran over it.)
local function fillPadding(b: GuiObject)
	local pad, back = b:FindFirstChildOfClass("UIPadding"), b:FindFirstChild("Back")
	if pad and back and back:IsA("GuiObject") then
		local l, r, t, d =
			pad.PaddingLeft.Offset, pad.PaddingRight.Offset, pad.PaddingTop.Offset, pad.PaddingBottom.Offset
		back.Position = UDim2.fromOffset(-l, -t)
		back.Size = UDim2.new(1, l + r, 1, t + d)
	end
end

function Kit.skin(b: GuiObject, kind: "red" | "navy")
	local name = if kind == "red" then "buttonRed" else "buttonNavy"
	if Sheet.has(name) then
		local first = b:FindFirstChild("Back") == nil
		Sheet.back(b, name, 14)
		fillPadding(b)
		local pad = b:FindFirstChildOfClass("UIPadding")
		if first and pad then
			for _, side in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
				pad:GetPropertyChangedSignal(side):Connect(function()
					fillPadding(b)
				end)
			end
		end
	else
		b.BackgroundColor3 = if kind == "red" then Kit.RED else Kit.NAVY_DARK
		if b:FindFirstChildOfClass("UICorner") == nil then
			Kit.corner(b, 6)
			Kit.stroke(b, Kit.BRASS, 2)
		end
	end
end

-- A row of tabs. Returns set(name) to show one as chosen; onPick(name) when tapped. byWords: each as
-- wide as its words need instead of all the same.
function Kit.tabs(
	parent: Instance,
	names: { string },
	labels: { [string]: string },
	size: UDim2,
	pos: UDim2,
	onPick: (string) -> (),
	byWords: boolean?
): (string) -> ()
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = size
	row.Position = pos
	row.Parent = parent
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row
	local buttons: { [string]: TextButton } = {}
	local total = 0
	for _, name in names do
		total += #(labels[name] or name) + 4
	end
	for i, name in names do
		local w = if byWords then (#(labels[name] or name) + 4) / total else 1 / math.max(1, #names)
		local b = Kit.button(row, labels[name] or name, "navy", UDim2.new(w, -6, 1, 0))
		b.LayoutOrder = i
		b.Activated:Connect(function()
			onPick(name)
		end)
		buttons[name] = b
	end
	return function(chosen: string)
		for name, b in buttons do
			Kit.skin(b, if name == chosen then "red" else "navy")
		end
	end
end

-- A small gold coin and an amount ("1,500").
function Kit.comma(n: number): string
	local s = tostring(math.floor(n))
	local out = s
	while true do
		local k
		out, k = string.gsub(out, "^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			break
		end
	end
	return out
end

function Kit.coin(parent: Instance, px: number, pos: UDim2?, many: boolean?): GuiObject
	local pic = LobbyIcons.put(parent, if many then "coins" else "coin", UDim2.fromOffset(px, px), pos)
	if pic then
		return pic -- the icon sheet's coin
	end
	local c = Instance.new("Frame")
	c.Size = UDim2.fromOffset(px, px)
	c.Position = pos or UDim2.new()
	c.BackgroundColor3 = Kit.GOLD_ICON
	c.BorderSizePixel = 0
	Kit.corner(c, px)
	Kit.stroke(c, Color3.fromRGB(150, 104, 30), 1.5)
	c.Parent = parent
	return c
end

-- A padlock mark in a corner (locked items). onEdge: on the top right corner's edge, off a button's
-- words (Dec 23 look check: it hid the price on worded buttons).
function Kit.lock(parent: GuiObject, px: number, onEdge: boolean?)
	local anchor = if onEdge then Vector2.new(0.5, 0.5) else Vector2.new(1, 1)
	local at = if onEdge then UDim2.new(1, -3, 0, 3) else UDim2.new(1, -2, 1, -2)
	local pic = LobbyIcons.put(parent, "lock", UDim2.fromOffset(px + 4, px + 4), at)
	if pic then
		pic.Name = "Lock"
		pic.AnchorPoint = anchor
		pic.ZIndex = 5
		return
	end
	local l = Instance.new("Frame")
	l.Name = "Lock"
	l.Size = UDim2.fromOffset(px, px)
	l.AnchorPoint = if onEdge then Vector2.new(0.5, 0.5) else Vector2.new(1, 1)
	l.Position = if onEdge then UDim2.new(1, -3, 0, 3) else UDim2.new(1, -2, 1, -2)
	l.BackgroundColor3 = Color3.fromRGB(30, 26, 22)
	l.BorderSizePixel = 0
	l.ZIndex = 5
	Kit.corner(l, px)
	Kit.stroke(l, Kit.BRASS, 1.5)
	local body = Instance.new("Frame")
	body.Size = UDim2.fromScale(0.44, 0.34)
	body.Position = UDim2.fromScale(0.28, 0.42)
	body.BackgroundColor3 = Kit.BRASS
	body.BorderSizePixel = 0
	body.ZIndex = 6
	body.Parent = l
	local shackle = Instance.new("Frame")
	shackle.Size = UDim2.fromScale(0.3, 0.24)
	shackle.Position = UDim2.fromScale(0.35, 0.2)
	shackle.BackgroundTransparency = 1
	shackle.ZIndex = 6
	Kit.stroke(shackle, Kit.BRASS, 1.5)
	shackle.Parent = l
	l.Parent = parent
end

-- A list that scrolls when its content is taller than the box.
function Kit.scroller(parent: Instance, size: UDim2, pos: UDim2?): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Size = size
	s.Position = pos or UDim2.new()
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 6
	s.ScrollBarImageColor3 = Kit.BRASS
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new()
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.Parent = parent
	return s
end

function Kit.clear(o: Instance)
	for _, c in o:GetChildren() do
		if not c:IsA("UIBase") then
			c:Destroy()
		end
	end
end

return Kit
