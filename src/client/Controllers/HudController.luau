--!strict
--[[
	HudController (bible 9.2, 9.3): the battle HUD. So far, the context bar.
	- One ScreenGui (DisplayOrder 10) inside the safe area (ScreenInsets CoreUISafeInsets), built
	  once; refresh() only changes text and colors, never rebuilds.
	- Eight buttons along the bottom, each at least 56 px tall with 16 pt text, scale-sized with a
	  UISizeConstraint; below 600 px wide they wrap into two rows of four.
	- Buttons use Activated (mouse, touch and gamepad selection alike). Labels come from Strings via
	  the ContextBar model. InputController owns what a press does.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local ContextBar = require(script.Parent.Parent.Input.ContextBar)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Theme = require(script.Parent.Parent.UI.Theme)

local HudController = {}

local gui: ScreenGui? = nil
local bar: Frame? = nil
local grid: UIGridLayout? = nil
local buttons: { [string]: TextButton } = {}
local pressHandler: ((id: string, arg: any?) -> ())? = nil
local args: { [string]: any } = {}

local function layout()
	local camera = Workspace.CurrentCamera
	if not (camera and bar and grid) then
		return
	end
	local width = camera.ViewportSize.X
	local small = width < Theme.SmallScreen
	local cols = if small then 4 else #ContextBar.ORDER
	local rows = math.ceil(#ContextBar.ORDER / cols)
	local h = Theme.Touch.Battle
	local pad = Theme.Padding;
	(bar :: Frame).Size = UDim2.new(if small then 0.98 else 0.8, 0, 0, rows * h + (rows + 1) * pad);
	(grid :: UIGridLayout).CellSize = UDim2.new(1 / cols, -pad - pad / cols, 0, h)
end

local function makeButton(id: string, order: number, parent: Frame): TextButton
	local b = Instance.new("TextButton")
	b.Name = id
	b.LayoutOrder = order
	b.AutoButtonColor = true
	b.BackgroundColor3 = Theme.Colors.Surface
	b.TextColor3 = Theme.Colors.Text
	b.Font = Theme.Fonts.Body
	b.TextSize = Theme.TextSizes.Body
	b.TextWrapped = true
	b.Text = ""
	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Corner
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.Colors.Stroke
	stroke.Thickness = 1
	stroke.Parent = b
	local size = Instance.new("UISizeConstraint")
	size.MinSize = Vector2.new(Theme.Touch.Min, Theme.Touch.Battle)
	size.Parent = b
	b.Activated:Connect(function()
		local handler = pressHandler
		if handler and b.Active then
			handler(id, args[id])
		end
	end)
	b.Parent = parent
	return b
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "BattleHud"
	screen.DisplayOrder = Theme.DisplayOrder.Hud
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.Enabled = false

	local frame = Instance.new("Frame")
	frame.Name = "ContextBar"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -Theme.Padding)
	frame.BackgroundColor3 = Theme.Colors.Background
	frame.BackgroundTransparency = 0.25
	local corner = Instance.new("UICorner")
	corner.CornerRadius = Theme.Corner
	corner.Parent = frame
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, Theme.Padding)
	padding.PaddingBottom = UDim.new(0, Theme.Padding)
	padding.PaddingLeft = UDim.new(0, Theme.Padding)
	padding.PaddingRight = UDim.new(0, Theme.Padding)
	padding.Parent = frame
	local g = Instance.new("UIGridLayout")
	g.CellPadding = UDim2.new(0, Theme.Padding, 0, Theme.Padding)
	g.SortOrder = Enum.SortOrder.LayoutOrder
	g.HorizontalAlignment = Enum.HorizontalAlignment.Center
	g.Parent = frame
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(1100, math.huge)
	limit.Parent = frame
	frame.Parent = screen

	for i, id in ContextBar.ORDER do
		buttons[id] = makeButton(id, i, frame)
	end
	gui, bar, grid = screen, frame, g
	layout()
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
end

-- What a press does (InputController sets it).
function HudController.onPress(handler: (id: string, arg: any?) -> ())
	pressHandler = handler
end

-- Shows or hides the bar (no regiment, no bar).
function HudController.setVisible(visible: boolean)
	if gui then
		gui.Enabled = visible
	end
end

-- Redraws labels and states from the model. Cheap: call it when anything on the bar changes.
function HudController.refresh(view: ContextBar.View)
	for _, model in ContextBar.buttons(view, Strings) do
		local b = buttons[model.id]
		if b then
			if b.Text ~= model.label then
				b.Text = model.label
			end
			b.Active = model.enabled
			b.AutoButtonColor = model.enabled
			b.BackgroundColor3 = if not model.enabled
				then Theme.Colors.Disabled
				elseif model.on then Theme.Colors.SurfaceOn
				else Theme.Colors.Surface
			b.TextColor3 = if model.enabled then Theme.Colors.Text else Theme.Colors.TextDim
			args[model.id] = model.arg
		end
	end
end

-- For checks: the bar's buttons by id.
function HudController.buttons(): { [string]: TextButton }
	return buttons
end

function HudController.init(_controllers: { [string]: any }) end

function HudController.start()
	build()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end
end

return HudController
