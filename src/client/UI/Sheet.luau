--!strict
--[[
	Sheet: the HUD's one sheet of pictures (UIConfig.HUD_SHEET, 1024 x 1024) and how to cut it.
	- Two sheets share these places: our own brass one (docs/ui/brass) and the one with ForgeGUI
	  frames (Jeremy Dec 22: "use the forgegui as much as we can"). The parts in FORGE are only on
	  the second (UIConfig.HUD_FORGE), so ask Sheet.has before using one.
	- cut: a whole picture. slice: a frame that stretches in the middle and keeps its corners.
	  back: a stretched frame behind the words of a TextButton.
]]

local UIConfig = require(script.Parent.UIConfig)

local Sheet = {}

-- x, y, width, height on the sheet.
local PARTS: { [string]: { number } } = {
	plateLit = { 4, 4, 309, 282 },
	plate = { 320, 4, 249, 222 },
	parchment = { 576, 4, 390, 171 },
	clock = { 4, 292, 282, 120 },
	ribbonRed = { 292, 292, 429, 104 },
	ribbonBlue = { 4, 418, 429, 104 },
	key = { 728, 292, 66, 60 },
	men = { 440, 418, 240, 60 },
	slot = { 800, 292, 186, 144 },
	follow = { 4, 730, 128, 128 },
	halt = { 138, 730, 128, 128 },
	fire = { 272, 730, 128, 128 },
	charge = { 406, 730, 128, 128 },
	hold = { 540, 730, 128, 128 },
	square = { 674, 730, 128, 128 },
	line = { 808, 730, 128, 128 },
	column = { 4, 864, 128, 128 },
	wedge = { 138, 864, 128, 128 },
	stakes = { 272, 864, 128, 128 },
	position = { 406, 864, 128, 128 },
	sabres = { 540, 864, 128, 128 },
	compass = { 850, 445, 170, 170 },
	cancel = { 674, 864, 128, 128 },
	sabre = { 4, 580, 186, 144 },
	pistol = { 196, 580, 186, 144 },
	telescope = { 388, 580, 186, 144 },
}
local FORGE: { [string]: { number } } = {
	-- Take and Hold's nodes, and the brass ring round a badge.
	house = { 584, 530, 96, 96 },
	church = { 684, 530, 96, 96 },
	mill = { 584, 628, 96, 96 },
	star = { 684, 628, 96, 96 },
	camp = { 808, 864, 96, 96 },
	ring = { 908, 864, 96, 96 },
	-- Stretching frames.
	panelParchment = { 576, 180, 120, 104 },
	panelNavy = { 702, 180, 120, 104 },
	buttonNavy = { 828, 180, 130, 50 },
	buttonRed = { 828, 236, 130, 50 },
	-- A ribbon of any length: its tail, and a piece of the band to stretch (from ribbonRed).
	ribbonTail = { 292, 293, 60, 67 },
	ribbonBand = { 400, 293, 200, 67 },
}
-- Corner of each stretching frame, in the sheet's pixels.
local CORNER: { [string]: number } = { panelParchment = 28, panelNavy = 28, buttonNavy = 20, buttonRed = 20 }

function Sheet.has(name: string): boolean
	return UIConfig.HUD_SHEET ~= "" and (PARTS[name] ~= nil or (UIConfig.HUD_FORGE and FORGE[name] ~= nil))
end

function Sheet.rect(name: string): { number }
	return PARTS[name] or FORGE[name]
end

function Sheet.cut(o: ImageLabel | ImageButton, name: string)
	local s = Sheet.rect(name)
	o.Image = UIConfig.HUD_SHEET
	o.ImageRectOffset = Vector2.new(s[1], s[2])
	o.ImageRectSize = Vector2.new(s[3], s[4])
end

-- corner: how big the frame's corners are on the screen, in pixels.
function Sheet.slice(o: ImageLabel | ImageButton, name: string, corner: number)
	Sheet.cut(o, name)
	local s, c = Sheet.rect(name), CORNER[name]
	o.BackgroundTransparency = 1
	o.ScaleType = Enum.ScaleType.Slice
	o.SliceCenter = Rect.new(c, c, s[3] - c, s[4] - c)
	o.SliceScale = corner / c
end

-- The words of a TextButton drawn by a child label, so they stay in front of the frame Sheet.back puts
-- behind them (a child always draws over its parent's own words, whatever its ZIndex).
local WORD_PROPS = {
	"Text",
	"TextColor3",
	"TextSize",
	"TextScaled",
	"TextWrapped",
	"TextXAlignment",
	"TextYAlignment",
	"RichText",
	"FontFace",
	"TextStrokeColor3",
	"TextStrokeTransparency",
}

local function lift(button: TextButton)
	local words = Instance.new("TextLabel")
	words.Name = "Words"
	words.Size = UDim2.fromScale(1, 1)
	words.BackgroundTransparency = 1
	words.ZIndex = 1
	local function copy(prop: string)
		(words :: any)[prop] = (button :: any)[prop]
	end
	for _, prop in WORD_PROPS do
		copy(prop)
		button:GetPropertyChangedSignal(prop):Connect(function()
			copy(prop)
		end)
	end
	local limit = button:FindFirstChildWhichIsA("UITextSizeConstraint")
	if limit then
		limit:Clone().Parent = words
	end
	button.TextTransparency = 1
	words.Parent = button
end

-- A frame behind the words of a button. Its ScreenGui must use ZIndexBehavior.Sibling: the frame is a
-- child with ZIndex -1, under the button's other children; a TextButton's own words move to a child
-- label above it (lift). Call it again with another name to change the frame.
function Sheet.back(button: GuiObject, name: string, corner: number)
	local o = button:FindFirstChild("Back") :: ImageLabel?
	local image: ImageLabel
	if o then
		image = o
	else
		image = Instance.new("ImageLabel")
		image.Name = "Back"
		image.Size = UDim2.fromScale(1, 1)
		image.ZIndex = -1
		image.Parent = button
		button.BackgroundTransparency = 1
		if button:IsA("TextButton") then
			lift(button)
		end
	end
	Sheet.slice(image, name, corner)
end

return Sheet
