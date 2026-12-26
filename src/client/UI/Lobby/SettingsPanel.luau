--!strict
--[[
	SettingsPanel: Config/Settings on one page, from the Settings button in camp and the cog in battle.
	Two sounds as bars of ten steps (tap a step, or - and +), three switches, and the two sides' colours
	as they look now. A change works at once (the Player attribute the rest of the client watches) and
	is sent to the server (SetSetting) once the taps stop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local Kit = require(script.Parent.Kit)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Settings = require(ReplicatedStorage.Shared.Config.Settings)
local SideColors = require(script.Parent.Parent.SideColors)
local Strings = require(ReplicatedStorage.Shared.Strings)
local UiSound = require(script.Parent.Parent.Parent.Sound.UiSound)

local SettingsPanel = {}

local S: any = (Strings :: any).Settings
local STEPS = 10
local SEND_AFTER = 0.5
local ROW, TOP, VIEW = 60, 72, 332 -- the list is VIEW tall and scrolls when there are more rows

function SettingsPanel.value(key: string): any
	local v = Players.LocalPlayer:GetAttribute(Settings.ATTRIBUTE .. key)
	local def = Settings.get(key)
	return if v == nil and def then def.default else v
end

local tokens: { [string]: number } = {}
local function set(key: string, value: any)
	local clean = Settings.clean(key, value)
	if clean == nil then
		return
	end
	Players.LocalPlayer:SetAttribute(Settings.ATTRIBUTE .. key, clean)
	tokens[key] = (tokens[key] or 0) + 1
	local mine = tokens[key]
	task.delay(SEND_AFTER, function()
		if tokens[key] == mine then
			Remotes.event("SetSetting"):FireServer(key, clean)
		end
	end)
end

function SettingsPanel.build(root: Frame, panels: any): any
	local frame = panels.frame(root, S.Title)
	local gold = frame:FindFirstChild("Gold")
	if gold and gold:IsA("GuiObject") then
		gold.Visible = false -- nothing to buy here
	end
	local redraw: { () -> () } = {}
	local list = Kit.scroller(frame, UDim2.fromOffset(680, VIEW), UDim2.fromOffset(30, TOP))
	list.Name = "List"
	for i, def in Settings.LIST do
		local key = def.key
		local row = Instance.new("Frame")
		row.Name = key
		row.BackgroundTransparency = 1
		row.Size = UDim2.fromOffset(660, ROW)
		row.Position = UDim2.fromOffset(0, (i - 1) * ROW)
		row.Parent = list
		if i > 1 then
			local rule = Instance.new("Frame")
			rule.BorderSizePixel = 0
			rule.BackgroundColor3 = Kit.BRASS
			rule.BackgroundTransparency = 0.7
			rule.Size = UDim2.new(1, 0, 0, 1)
			rule.Parent = row
		end
		local note = S.Notes[key]
		local name = Kit.label(row, S.Names[key] or key, Kit.TEXT_SIZE, Kit.TEXT, true)
		name.Size = UDim2.fromOffset(300, if note then 26 else ROW)
		name.Position = UDim2.fromOffset(0, if note then 6 else 0)
		name.TextXAlignment = Enum.TextXAlignment.Left
		if note then
			local n = Kit.label(row, note, 15, Kit.DIM)
			n.Size = UDim2.fromOffset(330, 22)
			n.Position = UDim2.fromOffset(0, 32)
			n.TextXAlignment = Enum.TextXAlignment.Left
		end
		if type(def.default) == "number" then
			local less = Kit.button(row, "-", "navy", UDim2.fromOffset(54, 52), UDim2.fromOffset(310, 4))
			less.Name = "Less"
			local more = Kit.button(row, "+", "navy", UDim2.fromOffset(54, 52), UDim2.fromOffset(606, 4))
			more.Name = "More"
			local steps: { Frame } = {}
			for k = 1, STEPS do
				-- The tap is the full height; the mark in it is slim.
				local b = Instance.new("TextButton")
				b.Name = `Step{k}`
				b.Text = ""
				b.BackgroundTransparency = 1
				b.Selectable = false
				b.Size = UDim2.fromOffset(17, 52)
				b.Position = UDim2.fromOffset(372 + (k - 1) * 17, 4)
				b.Parent = row
				local mark = Instance.new("Frame")
				mark.BorderSizePixel = 0
				mark.Size = UDim2.fromOffset(13, 24)
				mark.Position = UDim2.fromOffset(2, 14)
				mark.Parent = b
				Kit.corner(mark, 2)
				steps[k] = mark
				b.Activated:Connect(function()
					set(key, k / STEPS)
					UiSound.play("click")
				end)
			end
			local amount = Kit.label(row, "", 16, Kit.TEXT, true)
			amount.Size = UDim2.fromOffset(56, 52)
			amount.Position = UDim2.fromOffset(546, 4)
			local function step(by: number)
				local now = math.floor((SettingsPanel.value(key) :: number) * STEPS + 0.5)
				set(key, math.clamp(now + by, 0, STEPS) / STEPS)
			end
			less.Activated:Connect(function()
				step(-1)
			end)
			more.Activated:Connect(function()
				step(1)
			end)
			table.insert(redraw, function()
				local v = SettingsPanel.value(key) :: number
				for k, mark in steps do
					local on = k <= math.floor(v * STEPS + 0.5)
					mark.BackgroundColor3 = if on then Kit.GOLD_ICON else Kit.NAVY_DARK
				end
				amount.Text = if v <= 0 then S.Mute else Strings.format(S.Percent, { n = math.floor(v * 100 + 0.5) })
			end)
		else
			local b = Kit.button(row, "", "navy", UDim2.fromOffset(110, 52), UDim2.fromOffset(550, 4))
			b.Name = "Switch"
			b.Activated:Connect(function()
				set(key, SettingsPanel.value(key) ~= true)
			end)
			local chips: { Frame } = {}
			if key == "SideColors" then
				for side = 1, 2 do
					local chip = Instance.new("Frame")
					chip.Name = `Side{side}`
					chip.BorderSizePixel = 0
					chip.Size = UDim2.fromOffset(84, 34)
					chip.Position = UDim2.fromOffset(350 + (side - 1) * 96, 13)
					Kit.corner(chip, 4)
					Kit.stroke(chip, Kit.BRASS, 1.5)
					local words = Kit.label(chip, "", 15, Kit.TEXT, true)
					words.Name = "Name"
					words.Size = UDim2.fromScale(1, 1)
					chip.Parent = row
					chips[side] = chip
				end
			end
			table.insert(redraw, function()
				local on = SettingsPanel.value(key) == true
				b.Text = if on then S.On else S.Off
				Kit.skin(b, if on then "red" else "navy")
				for side, chip in chips do
					chip.BackgroundColor3 = SideColors.get("strong", side);
					(chip:FindFirstChild("Name") :: any).Text = SideColors.name(side, Strings)
				end
			end)
		end
	end
	-- Below the settings: who made what (docs/licenses.md).
	local credits = Instance.new("Frame")
	credits.Name = "Credits"
	credits.BackgroundTransparency = 1
	credits.Size = UDim2.fromOffset(660, 44 + #S.Credits * 24)
	credits.Position = UDim2.fromOffset(0, #Settings.LIST * ROW + 8)
	credits.Parent = list
	local head = Kit.label(credits, S.CreditsTitle, Kit.TEXT_SIZE, Kit.TEXT, true)
	head.Size = UDim2.fromOffset(300, 30)
	head.TextXAlignment = Enum.TextXAlignment.Left
	for i, line in S.Credits do
		local l = Kit.label(credits, line, 16, Kit.DIM)
		l.Size = UDim2.fromOffset(640, 24)
		l.Position = UDim2.fromOffset(0, 32 + (i - 1) * 24)
		l.TextXAlignment = Enum.TextXAlignment.Left
	end
	local function show()
		for _, fn in redraw do
			fn()
		end
	end
	for _, def in Settings.LIST do
		Players.LocalPlayer:GetAttributeChangedSignal(Settings.ATTRIBUTE .. def.key):Connect(show)
	end
	show()
	return { show = show }
end

return SettingsPanel
