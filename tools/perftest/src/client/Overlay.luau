--!strict
--[[
	Overlay (perf test): the readout and the buttons. Big touch targets so it works on a phone.
	Top-left: fps, p95 frame time, memory, moving BaseParts, option, soldier count.
	Bottom: option A / B / C, count 250 / 500 / 1000, camera, smoke, 3-minute capture.
]]

local Players = game:GetService("Players")

local Overlay = {}

export type Callbacks = {
	onOption: (option: string) -> (),
	onCount: (count: number) -> (),
	onCamera: () -> (),
	onSmoke: () -> (),
	onRagdolls: () -> (),
	onCapture: () -> (),
}

local statsLabel: TextLabel? = nil
local captureLabel: TextLabel? = nil
local buttons: { [string]: TextButton } = {}

local IDLE_COLOR = Color3.fromRGB(40, 40, 46)
local ACTIVE_COLOR = Color3.fromRGB(190, 140, 40)

local function label(parent: Instance, position: UDim2, size: UDim2): TextLabel
	local text = Instance.new("TextLabel")
	text.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	text.BackgroundTransparency = 0.35
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.Font = Enum.Font.Code
	text.TextScaled = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Position = position
	text.Size = size
	text.Text = ""
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = 18
	constraint.MinTextSize = 10
	constraint.Parent = text
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.Parent = text
	text.Parent = parent
	return text
end

local function button(parent: Instance, key: string, text: string, order: number, onClick: () -> ())
	local b = Instance.new("TextButton")
	b.Name = key
	b.LayoutOrder = order
	b.Size = UDim2.new(0, 64, 0, 48)
	b.BackgroundColor3 = IDLE_COLOR
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 16
	b.Text = text
	b.AutoButtonColor = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = b
	b.Activated:Connect(function()
		onClick()
	end)
	b.Parent = parent
	buttons[key] = b
end

function Overlay.build(callbacks: Callbacks)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui", 10) :: PlayerGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "PerfOverlay"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets

	statsLabel = label(gui, UDim2.new(0, 8, 0, 8), UDim2.new(0.6, 0, 0, 56))
	captureLabel = label(gui, UDim2.new(0, 8, 0, 68), UDim2.new(0.6, 0, 0, 28))

	local bar = Instance.new("Frame")
	bar.Name = "Buttons"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -8)
	bar.Size = UDim2.new(1, -16, 0, 104)
	bar.BackgroundTransparency = 1
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0, 72, 0, 48)
	layout.CellPadding = UDim2.new(0, 6, 0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = bar
	bar.Parent = gui

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	for _, option in { "A", "B", "C" } do
		button(bar, "Option" .. option, option, nextOrder(), function()
			callbacks.onOption(option)
		end)
	end
	for _, count in { 250, 500, 1000 } do
		button(bar, "Count" .. count, tostring(count), nextOrder(), function()
			callbacks.onCount(count)
		end)
	end
	button(bar, "Camera", "Cam", nextOrder(), callbacks.onCamera)
	button(bar, "Smoke", "Smoke", nextOrder(), callbacks.onSmoke)
	button(bar, "Ragdolls", "Rag", nextOrder(), callbacks.onRagdolls)
	button(bar, "Capture", "Rec 3m", nextOrder(), callbacks.onCapture)

	gui.Parent = playerGui
end

-- Highlight the active option, count and toggles.
function Overlay.setActive(option: string, count: number, smokeOn: boolean, capturing: boolean, ragdollsOn: boolean?)
	for key, b in buttons do
		local active = key == "Option" .. option
			or key == "Count" .. count
			or (key == "Smoke" and smokeOn)
			or (key == "Ragdolls" and ragdollsOn == true)
			or (key == "Capture" and capturing)
		b.BackgroundColor3 = if active then ACTIVE_COLOR else IDLE_COLOR
	end
end

function Overlay.setStats(text: string)
	if statsLabel then
		statsLabel.Text = text
	end
end

function Overlay.setCapture(text: string)
	if captureLabel then
		captureLabel.Text = text
	end
end

return Overlay
