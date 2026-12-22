--!strict
--[[
	SpyglassController (Jeremy's UI concept, Dec 22: item 3). Raising it puts Roblox's camera at the
	officer's eye, narrows the view and draws the round field with its brass rim; the wheel (or a
	second press of a phone's button) draws the tube out or in or lowers it. Looking only: orders by
	letter key still work, dragging lines out doesn't until it is lowered.
	Lowered by its key, V, the officer going, or the battle ending.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SpyglassController = {}

local FIELDS = { 22, 14, 9 } -- degrees of view: about 3x, 5x and 8x
local BRASS = Color3.fromHex("C08C4E")

local controllers: { [string]: any } = {}
local up = false
local step = 1
local gui: ScreenGui? = nil
local saved: { field: number, min: number, max: number, mouse: number }? = nil

function SpyglassController.isUp(): boolean
	return up
end

-- The dark round the field: a circle with a stroke wide enough to cover the screen.
local function overlay(): ScreenGui
	local g = gui
	if g then
		return g
	end
	local new = Instance.new("ScreenGui")
	new.Name = "Spyglass"
	new.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	new.ResetOnSpawn = false
	new.IgnoreGuiInset = true
	new.DisplayOrder = 8 -- under the bar
	local function ring(name: string, size: number, thickness: number, colour: Color3, order: number): UIStroke
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromScale(size, size)
		f.SizeConstraint = Enum.SizeConstraint.RelativeYY
		f.BackgroundTransparency = 1
		f.ZIndex = order
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		local s = Instance.new("UIStroke")
		s.Color = colour
		s.Thickness = thickness
		s.Parent = f
		f.Parent = new
		return s
	end
	local dark = ring("Dark", 0.86, 1000, Color3.fromHex("0B0907"), 1)
	ring("Rim", 0.86, 7, BRASS, 2)
	local function fit()
		local size = new.AbsoluteSize
		dark.Thickness = math.max(size.X, size.Y) -- past every corner
	end
	new:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	new.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	fit()
	gui = new
	return new
end

local function field(degrees: number, seconds: number)
	TweenService
		:Create(Workspace.CurrentCamera, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { FieldOfView = degrees })
		:Play()
	-- The view turns as slowly as it is narrow, so aiming it stays easy.
	UserInputService.MouseDeltaSensitivity = math.clamp(degrees / 70, 0.1, 1)
end

function SpyglassController.lower()
	local s = saved
	if not up or s == nil then
		return
	end
	up, saved = false, nil
	overlay().Enabled = false
	controllers.CameraController.wheelLocked = false
	local player = Players.LocalPlayer
	player.CameraMinZoomDistance = s.min
	player.CameraMaxZoomDistance = s.max
	field(s.field, 0.15)
	UserInputService.MouseDeltaSensitivity = s.mouse
	-- Roblox's camera stays at the eye until told otherwise: back behind the officer.
	player.CameraMinZoomDistance = math.clamp(15, s.min, s.max)
	task.delay(0.3, function()
		if not up then
			player.CameraMinZoomDistance = s.min
		end
	end)
end

-- Raises or lowers it. False when it can't be used now (the eagle view, no officer).
function SpyglassController.toggle(): boolean
	if up then
		SpyglassController.lower()
		return true
	end
	local player = Players.LocalPlayer
	local character = player.Character
	if controllers.CameraController.isOverhead() or character == nil or character:FindFirstChild("Head") == nil then
		return false
	end
	up, step = true, 1
	saved = {
		field = Workspace.CurrentCamera.FieldOfView,
		min = player.CameraMinZoomDistance,
		max = player.CameraMaxZoomDistance,
		mouse = UserInputService.MouseDeltaSensitivity,
	}
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	controllers.CameraController.wheelLocked = true
	overlay().Enabled = true
	field(FIELDS[step], 0.25)
	return true
end

function SpyglassController.init(c: { [string]: any })
	controllers = c
end

function SpyglassController.start()
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if up and input.UserInputType == Enum.UserInputType.MouseWheel and input.Position.Z ~= 0 then
			step = math.clamp(step + (if input.Position.Z > 0 then 1 else -1), 1, #FIELDS)
			field(FIELDS[step], 0.15)
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.V then
			SpyglassController.lower()
		end
	end)
	Players.LocalPlayer.CharacterRemoving:Connect(SpyglassController.lower)
	Workspace:GetAttributeChangedSignal("MatchState"):Connect(function()
		if Workspace:GetAttribute("MatchState") == "Results" then
			SpyglassController.lower()
		end
	end)
end

return SpyglassController
