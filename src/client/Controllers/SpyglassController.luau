--!strict
--[[
	SpyglassController (Jeremy Dec 22): the officer has his sword in hand; holding Shift takes out the
	spyglass and looks through it at once, letting go puts it away. A phone has one button for it.
	Up, Roblox's camera is at the officer's eye with a narrow view and a round field with its brass
	rim; the wheel draws the tube out or in. Orders by letter key still work; dragging lines out
	doesn't until it is down. V, the officer going and the end of the battle put it away too.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local SpyglassController = {}

local FIELDS = { 22, 14, 9 } -- degrees of view: about 3x, 5x and 8x
local FADE_RINGS, FADE_WIDTH = 14, 0.008 -- the dark edge of the lens; width as a share of the height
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
	local black = Color3.fromHex("0B0907")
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
	local dark = ring("Dark", 0.94, 1000, black, 1)
	ring("Rim", 0.94, 7, BRASS, 3)
	-- The lens darkens toward its edge: thin rings inside the rim, each fainter than the last.
	local fade: { UIStroke } = {}
	for k = 1, FADE_RINGS do
		local s = ring("Fade", 0.94 - 2 * FADE_WIDTH * k, 1, black, 2)
		s.Transparency = 0.12 + 0.88 * (k / (FADE_RINGS + 1)) ^ 0.7
		table.insert(fade, s)
	end
	local function fit()
		local size = new.AbsoluteSize
		dark.Thickness = math.max(size.X, size.Y) -- past every corner
		for _, s in fade do
			s.Thickness = size.Y * FADE_WIDTH
		end
	end
	new:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	new.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	fit()
	gui = new
	return new
end

local zoomTween: Tween? = nil
local zoomTarget = 70 -- where the running zoom tween ends

local function field(degrees: number, seconds: number)
	-- One zoom at a time: a raise's longer tween still running after a quick release left the view at
	-- about 20 degrees (ten quick taps of Shift, Dec 22 check).
	if zoomTween then
		zoomTween:Cancel()
	end
	local t = TweenService:Create(
		Workspace.CurrentCamera,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad),
		{ FieldOfView = degrees }
	)
	zoomTween = t
	zoomTarget = degrees
	t:Play()
	-- The view turns as slowly as it is narrow, so aiming it stays easy.
	UserInputService.MouseDeltaSensitivity = math.clamp(degrees / 70, 0.1, 1)
end

-- With a mouse the whole screen is the glass (the keys still give orders); touch keeps its buttons.
local function showBar(on: boolean)
	local hud = (Players.LocalPlayer:FindFirstChild("PlayerGui") :: any):FindFirstChild("BrassHud")
	local root = hud and hud:FindFirstChild("Root")
	if root then
		root.Visible = on or UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
end

function SpyglassController.lower()
	local s = saved
	if not up or s == nil then
		return
	end
	up, saved = false, nil
	Remotes.event("Spyglass"):FireServer(false)
	overlay().Enabled = false
	showBar(true)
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

-- Raises it to the eye. False when it can't be used now (the eagle view, no officer).
function SpyglassController.raise(): boolean
	if up then
		return true
	end
	local player = Players.LocalPlayer
	local character = player.Character
	if controllers.CameraController.isOverhead() or character == nil or character:FindFirstChild("Head") == nil then
		return false
	end
	up = true
	-- Raised again while the last lowering is still easing out: keep where that ends, not the
	-- half-way view (quick taps otherwise crept the normal view narrower each time).
	local current = zoomTween
	local resting = if current and current.PlaybackState == Enum.PlaybackState.Playing
		then zoomTarget
		else Workspace.CurrentCamera.FieldOfView
	saved = {
		field = resting,
		min = player.CameraMinZoomDistance,
		max = player.CameraMaxZoomDistance,
		mouse = UserInputService.MouseDeltaSensitivity,
	}
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	controllers.CameraController.wheelLocked = true
	Remotes.event("Spyglass"):FireServer(true)
	overlay().Enabled = true
	showBar(false)
	field(FIELDS[step], 0.25)
	return true
end

-- Each frame: what he holds is at his eye, so it is out of his own view (the server swaps the sword
-- for the spyglass meanwhile, for everyone else).
local hidden = false

function SpyglassController.update()
	local character = Players.LocalPlayer.Character
	if character == nil or (not up and not hidden) then
		return
	end
	-- His whole self out of his own view while it is up: the tool, and his torso, arms and mount too
	-- (looking down from the saddle the lens showed his own torso; Dec 22 check). Roblox's first person
	-- only hides the head and hats.
	local horse = character:FindFirstChild("Horse") -- (hidden always: OfficerHorse draws his)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") and not (horse and d:IsDescendantOf(horse)) then
			d.LocalTransparencyModifier = if up then 1 else 0
		end
	end
	hidden = up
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
