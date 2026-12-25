--!strict
--[[
	BrigadeController (docs/campaigns.md): switching between your regiments, when you command more than one
	(Player attribute Brigade, "1,3": some campaign battles). With one, nothing here shows or does anything.
	- A button each at the left edge (UI/BrigadeLayout): its name and men, a strength bar, gold round the one
	  your orders go to (Player attribute RegimentId, the server's).
	- press(id): the SelectRegiment remote. Another one: your orders go to it from now on, the rest keep
	  doing the last thing they were told, and you stay where you are. The same one again: you go to it.
	- The same from the keys 1 to 4, gamepad R3 (the next one) and a tap on its men (InputController).
	Drawn five times a second.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Brigade = require(ReplicatedStorage.Shared.Campaign.Brigade)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local Strings = require(ReplicatedStorage.Shared.Strings)
local BrigadeLayout = require(script.Parent.Parent.UI.BrigadeLayout)
local Sheet = require(script.Parent.Parent.UI.Sheet)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local BrigadeController = {}

local L: any = Strings.Brigade
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local CREAM = Color3.fromHex("EFE6D0")
local GOLD = Color3.fromHex("E2B84E")
local NAVY = Color3.fromHex("1C2433")
local ALARM = Color3.fromHex("FF8A70")
local BAR = Color3.fromHex("B5423B")
local EVERY = 0.2

type Button = { name: TextLabel, line: TextLabel, fill: Frame, ring: UIStroke }

local controllers: { [string]: any } = {}
local remote: RemoteEvent? = nil
local root: Frame? = nil
local buttons: { [number]: Button } = {}
local shape = ""

local function me(name: string): any
	return Players.LocalPlayer:GetAttribute(name)
end

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
		or Workspace:GetAttribute("DevTouchLayout") == true
end

-- Every regiment of mine, in the order of their buttons; none with one or no regiment.
function BrigadeController.ids(): { number }
	return Brigade.read(me("Brigade"))
end

function BrigadeController.press(id: number)
	local r = remote
	if r == nil or table.find(BrigadeController.ids(), id) == nil then
		return
	end
	UiSound.play("click")
	if id == me("RegimentId") and controllers.CameraController.isOverhead() then
		controllers.CameraController.snap() -- from above, the view goes to it too
	end
	r:FireServer(id)
end

-- The key 1 to 4: that button.
function BrigadeController.pick(index: number)
	local id = BrigadeController.ids()[index]
	if id then
		BrigadeController.press(id)
	end
end

-- Gamepad: the one after the one you command.
function BrigadeController.next()
	local id = Brigade.after(BrigadeController.ids(), me("RegimentId"))
	if id then
		BrigadeController.press(id)
	end
end

local function words(parent: Instance, size: number, y: number, h: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextSize = size
	l.TextColor3 = CREAM
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Position = UDim2.new(0, 9, y, 0)
	l.Size = UDim2.new(1, -14, h, 0)
	l.Text = ""
	l.Parent = parent
	return l
end

local function build(frame: Frame, ids: { number })
	for _, c in frame:GetChildren() do
		c:Destroy()
	end
	table.clear(buttons)
	local height, finger = frame.AbsoluteSize.Y, touch()
	local k = BrigadeLayout.scale(height, finger)
	for i, at in BrigadeLayout.rects(height, finger, #ids) do
		local id = ids[i]
		local b = Instance.new("ImageButton")
		b.Name = `Regiment{id}`
		b.AutoButtonColor = true
		b.Position = UDim2.fromOffset(math.round(at.x), math.round(at.y))
		b.Size = UDim2.fromOffset(math.round(at.w), math.round(at.h))
		if Sheet.has("buttonNavy") then
			Sheet.slice(b, "buttonNavy", 12)
		else
			b.BackgroundColor3 = NAVY
			b.BackgroundTransparency = 0.05
		end
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, math.round(6 * k))
		corner.Parent = b
		local ring = Instance.new("UIStroke")
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Color = GOLD
		ring.Thickness = 3
		ring.Parent = b
		local name = words(b, 13 * k, 0.1, 0.36)
		local plain = controllers.LabelController.nameOf(id) or ""
		name.Text = if finger then plain else `{i}  {plain}`
		local line = words(b, 12 * k, 0.44, 0.32)
		local back = Instance.new("Frame")
		back.BorderSizePixel = 0
		back.BackgroundColor3 = Color3.fromHex("15171A")
		back.Position = UDim2.new(0, 9, 0.8, 0)
		back.Size = UDim2.new(1, -18, 0, math.max(3, math.round(4 * k)))
		back.Parent = b
		local fill = Instance.new("Frame")
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = BAR
		fill.Size = UDim2.fromScale(1, 1)
		fill.Parent = back
		b.Activated:Connect(function()
			BrigadeController.press(id)
		end)
		b.Parent = frame
		buttons[id] = { name = name, line = line, fill = fill, ring = ring }
	end
end

local function update()
	local frame = root
	if frame == nil then
		return
	end
	local ids = BrigadeController.ids()
	local on = #ids > 1 and me("CampaignResult") == nil
	frame.Visible = on
	if not on then
		shape = ""
		return
	end
	local size = frame.AbsoluteSize
	local info = controllers.SnapshotController.info()
	local key = `{me("Brigade")}:{size.Y}:{touch()}:{if info then #info.regiments else 0}`
	if size.Y < 10 or info == nil then
		return
	end
	if key ~= shape then
		shape = key
		build(frame, ids)
	end
	local active = me("RegimentId")
	local poses = controllers.SnapshotController.poses()
	for _, r in info.regiments do
		local b = buttons[r.id]
		if b then
			local pose = poses[r.id]
			local men = if pose then pose.strength else 0
			local backAt = Workspace:GetAttribute(`RegimentBack{r.id}`)
			local backIn = if type(backAt) == "number" then backAt - Workspace:GetServerTimeNow() else nil
			local state = if pose then SnapshotCodec.MORALE_STATES[pose.moraleState] else nil
			local text, alarm = BrigadeLayout.status(men, state, backIn, L)
			b.line.Text = text
			b.line.TextColor3 = if alarm then ALARM else CREAM
			b.fill.Size = UDim2.fromScale(math.clamp(men / math.max(1, (r.slots or 42) - 2), 0, 1), 1)
			b.ring.Enabled = r.id == active
			b.name.TextColor3 = if r.id == active then GOLD else CREAM
		end
	end
end

function BrigadeController.init(c: { [string]: any })
	controllers = c
end

function BrigadeController.start()
	remote = Remotes.event("SelectRegiment")
	local gui = Instance.new("ScreenGui")
	gui.Name = "Brigade"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- (as the campaign's plate over it)
	gui.DisplayOrder = 12
	local frame = Instance.new("Frame")
	frame.Name = "Root"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Visible = false
	frame.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	root = frame
	-- Switched: which one, and how to go to it.
	local before: any = me("RegimentId")
	Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(function()
		local id = me("RegimentId")
		local ids = BrigadeController.ids()
		if #ids > 1 and id ~= before and table.find(ids, before) then
			local name = controllers.LabelController.nameOf(id) or ""
			controllers.HudController.hint((string.gsub(L.Switched, "{name}", name)), 3)
		end
		before = id
		update()
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= EVERY then
			elapsed = 0
			update()
		end
	end)
end

return BrigadeController
