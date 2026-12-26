--!strict
--[[
	Letter: a letter on parchment, read before the result of a battle that has one (Config/CampaignScenes
	`letter`), and again from the campaign map. Its lines come one after the other, a voice may read it, and at
	the end the seal comes down. The button is there from the start; a letter shown after a battle closes itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Strings = require(ReplicatedStorage.Shared.Strings)
local CampaignMap = require(script.Parent.CampaignMap)
local Sheet = require(script.Parent.Sheet)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local Letter = {}

local FONT = "rbxasset://fonts/families/Merriweather.json"
local BOLD, BODY = Font.new(FONT, Enum.FontWeight.Bold), Font.new(FONT, Enum.FontWeight.Regular)
local HAND = Font.new("rbxasset://fonts/families/Fondamento.json") -- his signature
local INK, PAPER = Color3.fromHex("3A2412"), Color3.fromHex("E8DCB8")
local EACH = 0.9 -- seconds a line takes to come
local STAMP = 0.28

local gui: ScreenGui? = nil
local step: RBXScriptConnection? = nil
local closed: (() -> ())? = nil

function Letter.open(): boolean
	return gui ~= nil
end

function Letter.close()
	if step then
		step:Disconnect()
		step = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
	local f = closed
	closed = nil
	if f then
		f()
	end
end

-- letter: { to, words = { paragraph }, from, button }; seconds: until it closes itself (nil: never); quick: all
-- of it at once; done: when it is closed, however that was.
function Letter.show(letter: any, seconds: number?, quick: boolean, done: (() -> ())?)
	Letter.close()
	closed = done
	local view = Workspace.CurrentCamera.ViewportSize
	local k = math.clamp(math.min(view.Y / 560, view.X / 760), 0.62, 1.7)
	local g = Instance.new("ScreenGui")
	g.Name = "Letter"
	g.ResetOnSpawn = false
	g.ScreenInsets = Enum.ScreenInsets.None
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = 16
	local shade = Instance.new("TextButton") -- (takes the taps meant for what is behind it)
	shade.Name = "Dim"
	shade.Text = ""
	shade.AutoButtonColor = false
	shade.Selectable = false
	shade.BorderSizePixel = 0
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.45
	shade.Size = UDim2.fromScale(1, 1)
	shade.Parent = g
	local w = math.round(math.min(500 * k, view.X * 0.94))
	local h = math.round(math.min(470 * k, view.Y * 0.95))
	local page = Instance.new("ImageLabel")
	page.Name = "Page"
	page.AnchorPoint = Vector2.new(0.5, 0.5)
	page.Position = UDim2.fromScale(0.5, 0.5)
	page.Size = UDim2.fromOffset(w, h)
	page.BorderSizePixel = 0
	page.BackgroundColor3 = PAPER
	if Sheet.has("panelParchment") then
		page.BackgroundTransparency = 1
		Sheet.slice(page, "panelParchment", math.round(18 * k))
	end
	page.Parent = shade
	local pad = math.round(34 * k)
	local size = math.max(12, math.round(16.5 * k))
	local lines: { TextLabel } = {}
	local text = Instance.new("Frame")
	text.Name = "Text"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(pad, math.round(26 * k))
	text.Size = UDim2.fromOffset(w - 2 * pad, h - math.round(100 * k))
	text.Parent = page
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, math.round(size * 0.6))
	list.Parent = text
	local function say(words: string, font: Font, big: number, right: boolean?)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.FontFace = font
		l.TextSize = big
		l.TextColor3 = INK
		l.TextWrapped = true
		l.TextXAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.LayoutOrder = #lines
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Size = UDim2.new(1, 0, 0, 0)
		l.Text = words
		l.Parent = text
		table.insert(lines, l)
	end
	say(letter.to, BOLD, math.round(size * 1.15))
	for _, words in letter.words do
		say(words, BODY, size)
	end
	say(letter.from, HAND, math.round(size * 1.9), true)
	local foot = math.max(44, math.round(46 * k))
	local r = math.round(27 * k)
	local seal = CampaignMap.seal(page, pad + r * 1.2, h - math.round(20 * k) - foot / 2, r)
	seal.Name = "Stamp"
	local scale = Instance.new("UIScale")
	scale.Parent = seal
	local go = Instance.new("ImageButton")
	go.Name = "Go"
	go.AnchorPoint = Vector2.new(1, 1)
	go.Position = UDim2.new(1, -pad, 1, -math.round(20 * k))
	go.Size = UDim2.fromOffset(math.round(math.max(150, 190 * k)), foot)
	go.BackgroundColor3 = Color3.fromHex("97302B")
	if Sheet.has("buttonRed") then
		Sheet.slice(go, "buttonRed", 12)
	end
	go.Parent = page
	local what = Instance.new("TextLabel")
	what.BackgroundTransparency = 1
	what.FontFace = BOLD
	what.TextSize = math.max(13, math.round(16 * k))
	what.TextColor3 = Color3.fromHex("F3EAD3")
	what.Text = letter.button or (Strings.Campaign :: any).Close
	what.Size = UDim2.fromScale(1, 1)
	what.Parent = go
	go.Activated:Connect(Letter.close)
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	gui = g
	UiSound.play("open")

	local from = os.clock() - (if quick then 100 else 0)
	local stampAt = 0.4 + EACH * #lines + 0.3
	local down = quick
	local function draw()
		local t = os.clock() - from
		for i, l in lines do
			l.TextTransparency = 1 - math.clamp((t - 0.4 - EACH * (i - 1)) / EACH, 0, 1)
		end
		local u = math.clamp((t - stampAt) / STAMP, 0, 1)
		seal.Visible = u > 0
		scale.Scale = 1 + 1.1 * (1 - u) ^ 2
		if u >= 1 and not down then
			down = true
			UiSound.play("rank")
		end
		if seconds and t >= seconds then
			Letter.close()
		end
	end
	draw()
	step = RunService.RenderStepped:Connect(draw)
end

return Letter
