--!strict
--[[
	TurnBanner: a band across the top of the picture for the few great turns of a campaign battle: a place lost or
	taken back, the next stage. It opens from the middle, stays and closes. A new one takes the last one's place.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Theme)

local TurnBanner = {}

local BOLD = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CREAM = Color3.fromHex("F3EAD3")
local TONES = {
	lost = { band = Color3.fromHex("5E1A17"), edge = Color3.fromHex("D9AE55") },
	won = { band = Color3.fromHex("1D3A2A"), edge = Color3.fromHex("F0CB6B") },
	plain = { band = Color3.fromHex("1C2433"), edge = Color3.fromHex("D9AE55") },
}
local OPEN, CLOSE = 0.35, 0.4 -- seconds
TurnBanner.AT = 0.27 -- how far down the screen its middle is: under the clock and the tickets

local gui: ScreenGui? = nil
local step: RBXScriptConnection? = nil

function TurnBanner.clear()
	if step then
		step:Disconnect()
		step = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
end

function TurnBanner.show(words: string, tone: string?, seconds: number?)
	TurnBanner.clear()
	local colours = (TONES :: any)[tone or "plain"] or TONES.plain
	local view = workspace.CurrentCamera.ViewportSize
	local k = math.clamp(view.Y / 600, 0.72, 1.6)
	local g = Instance.new("ScreenGui")
	g.Name = "TurnBanner"
	g.ResetOnSpawn = false
	g.ScreenInsets = Enum.ScreenInsets.None
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = Theme.DisplayOrder.Toast
	-- Between the orders at the left and the minimap at the right, which leave less room on a phone.
	local share = if view.Y < 500 then 0.33 else 0.47
	local wide, tall = math.round(math.min(view.X * share, 760 * k)), math.round(58 * k)
	local clip = Instance.new("Frame")
	clip.Name = "Band"
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.AnchorPoint = Vector2.new(0.5, 0.5)
	clip.Position = UDim2.fromScale(0.5, TurnBanner.AT)
	clip.Parent = g
	local band = Instance.new("Frame")
	band.Name = "Cloth"
	band.BorderSizePixel = 0
	band.BackgroundColor3 = colours.band
	band.BackgroundTransparency = 0.12
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromScale(0.5, 0.5)
	band.Size = UDim2.fromOffset(wide, tall)
	band.Parent = clip
	-- It thins out toward its ends.
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0),
		NumberSequenceKeypoint.new(0.88, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = band
	for _, y in { 0, 1 } do
		local edge = Instance.new("Frame")
		edge.Name = "Edge"
		edge.BorderSizePixel = 0
		edge.BackgroundColor3 = colours.edge
		edge.AnchorPoint = Vector2.new(0, y)
		edge.Position = UDim2.fromScale(0, y)
		edge.Size = UDim2.new(1, 0, 0, math.max(2, math.round(2 * k)))
		edge.Parent = band
		fade:Clone().Parent = edge
	end
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = BOLD
	l.TextColor3 = CREAM
	l.TextSize = math.round(25 * k)
	l.TextScaled = true
	l.Text = words
	l.Position = UDim2.fromScale(0.08, 0.16)
	l.Size = UDim2.fromScale(0.84, 0.68)
	l.ZIndex = 2
	local most = Instance.new("UITextSizeConstraint")
	most.MaxTextSize = math.round(25 * k)
	most.Parent = l
	l.Parent = band
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	gui = g
	local from, long = os.clock(), seconds or 4
	local function draw()
		local t = os.clock() - from
		if t >= long then
			TurnBanner.clear()
			return
		end
		local u = math.min(math.clamp(t / OPEN, 0, 1), math.clamp((long - t) / CLOSE, 0, 1))
		clip.Size = UDim2.fromOffset(math.round(wide * (1 - (1 - u) ^ 3)), tall)
		l.TextTransparency = 1 - u
	end
	draw()
	step = RunService.RenderStepped:Connect(draw)
end

return TurnBanner
