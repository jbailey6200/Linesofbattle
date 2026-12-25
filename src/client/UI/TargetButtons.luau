--!strict
--[[
	TargetButtons (Dec 24, Jeremy: "a 'select' or 'target' button over enemy units when you press the
	fire or charge button"): one small brass-edged button over each enemy regiment the player can
	choose from (Input/TargetChoice says which), the same size on screen near or far and drawn over
	smoke and buildings. A tap or click on one calls onPick(id). InputController moves them every frame
	(place) and puts them away (hide).
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Theme)

local TargetButtons = {}

TargetButtons.ABOVE = 7 -- studs over the men's chests (over the red marker's height)
TargetButtons.SIZE_PC = Vector2.new(84, 30)
TargetButtons.SIZE_PHONE = Vector2.new(104, 40) -- a thumb's width

type Item = { gui: BillboardGui, att: Attachment, button: TextButton, note: TextLabel }

local items: { [number]: Item } = {}
local onPick: ((number) -> ())? = nil

local function make(id: number): Item
	local att = Instance.new("Attachment")
	att.Name = `TargetButton{id}`
	att.Parent = workspace.Terrain
	local gui = Instance.new("BillboardGui")
	gui.Name = `TargetButton{id}`
	gui.AlwaysOnTop = true
	gui.Active = true
	gui.ClipsDescendants = false -- (the note stands above it)
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Adornee = att
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local size = if touch then TargetButtons.SIZE_PHONE else TargetButtons.SIZE_PC
	gui.Size = UDim2.fromOffset(size.X, size.Y)
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Size = UDim2.fromScale(1, 1)
	button.AutoButtonColor = true
	button.BackgroundColor3 = Theme.Belt.Red
	button.TextColor3 = Theme.Belt.Pipeclay
	button.Font = Enum.Font.GothamBold
	button.TextScaled = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.Belt.Brass
	stroke.Thickness = 2
	stroke.Parent = button
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.18, 0)
	pad.PaddingBottom = UDim.new(0.18, 0)
	pad.PaddingLeft = UDim.new(0.08, 0)
	pad.PaddingRight = UDim.new(0.08, 0)
	pad.Parent = button
	button.Parent = gui
	button.Activated:Connect(function()
		local fn = onPick
		if fn then
			fn(id)
		end
	end)
	local note = Instance.new("TextLabel")
	note.Name = "Note"
	note.AnchorPoint = Vector2.new(0.5, 1)
	note.Position = UDim2.new(0.5, 0, 0, -5)
	note.Size = UDim2.fromOffset(200, 18)
	note.BackgroundTransparency = 1
	note.TextColor3 = Theme.Belt.Pipeclay
	note.Font = Enum.Font.GothamBold
	note.TextSize = if touch then 15 else 14
	note.Visible = false
	local edge = Instance.new("UIStroke") -- (legible over smoke and grass)
	edge.Thickness = 1.5
	edge.Parent = note
	note.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return { gui = gui, att = att, button = button, note = note }
end

-- Buttons over these enemies (id -> the middle of his men), labelled `label`; any other is put
-- away. `pick` is called with the id of the one tapped. notes: a line over some of the buttons.
function TargetButtons.place(
	at: { [number]: Vector3 },
	label: string,
	pick: (number) -> (),
	notes: { [number]: string }?
)
	onPick = pick
	for id, item in items do
		if at[id] == nil then
			item.gui.Enabled = false
		end
	end
	for id, pos in at do
		local item = items[id]
		if item == nil then
			item = make(id)
			items[id] = item
		end
		item.att.WorldPosition = pos + Vector3.new(0, TargetButtons.ABOVE, 0)
		item.button.Text = label
		local note = if notes then notes[id] else nil
		item.note.Text = note or ""
		item.note.Visible = note ~= nil
		item.gui.Enabled = true
	end
end

-- The enemy whose button is at this point (an input's, below the top bar), if any.
function TargetButtons.at(point: Vector2): number?
	local camera = workspace.CurrentCamera
	for id, item in items do
		if item.gui.Enabled and camera then
			local p, seen = camera:WorldToScreenPoint(item.att.WorldPosition)
			local size = item.gui.Size
			if
				seen
				and math.abs(point.X - p.X) <= size.X.Offset / 2
				and math.abs(point.Y - p.Y) <= size.Y.Offset / 2
			then
				return id
			end
		end
	end
	return nil
end

function TargetButtons.hide()
	onPick = nil
	for _, item in items do
		item.gui.Enabled = false
	end
end

return TargetButtons
