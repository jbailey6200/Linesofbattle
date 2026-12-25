--!strict
--[[
	UnitTestController: the unit testing ground's panel (workspace GameMode "UnitTest", Jeremy
	Dec 23). Nothing at all in the other modes.
	- Pick your unit and the enemy's (Line, Light, Cavalry, Artillery) and how many of each (1 or 2); Start /
	  Reset puts them down 250 studs apart facing each other.
	- Enemy orders as buttons, for every enemy regiment nobody commands.
	- "Command the enemy": then the Command row also lists the enemy's regiments; picking one hands
	  it to you, and the usual order plates (InputController) order it about.
	- One ScreenGui in the safe area, beside the brass HUD and clear of it (UnitTestLayout); a Test
	  button shows and hides the panel, which scrolls when it doesn't fit (a phone).
	Everything goes to the server on the UnitTest remote, which checks it (UnitTestMode).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local GunNames = require(ReplicatedStorage.Shared.Config.GunNames)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Theme = require(script.Parent.Parent.UI.Theme)
local UnitTestLayout = require(script.Parent.Parent.UI.UnitTestLayout)

local UnitTestController = {}

local on = Workspace:GetAttribute("GameMode") == "UnitTest"
local S: any = (Strings :: any).UnitTest
local KINDS = { "Line", "Light", "Cavalry", "Artillery" }
local RIDERS = { "Sabre", "Lance", "Pistols" } -- what the horse carries
local ORDERS = { "stand", "hold", "walk", "run", "charge", "square", "column", "line" }

local BELT = Theme.Belt
local PLATE = BELT.Enamel
local LIT = BELT.Brass
local TEXT = BELT.Pipeclay
local DARK = BELT.Lacquer

-- What the player has picked (sent with Start).
local pick = { mine = "Line", mineCount = 1, enemy = "Line", enemyCount = 1, riders = "Sabre", guns = "british" }
local shown = true

type Parts = {
	screen: ScreenGui,
	toggle: TextButton,
	panel: ScrollingFrame,
	list: UIListLayout,
	pickButtons: { [string]: { [string]: TextButton } }, -- "mine" / "enemy" / "mineCount" / "enemyCount"
	control: TextButton,
	commandRow: Frame,
	commandButtons: { [number]: TextButton },
}
local parts: Parts? = nil
local row = 34

local function send(action: string, ...: any)
	Remotes.event("UnitTest"):FireServer(action, ...)
end

local function corner(parent: Instance)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = parent
end

local function button(parent: Instance, text: string, order: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = text
	b.LayoutOrder = order
	b.AutoButtonColor = true
	b.BackgroundColor3 = PLATE
	b.BorderSizePixel = 0
	b.Font = Theme.Fonts.Body
	b.TextColor3 = TEXT
	b.TextSize = 14
	b.TextWrapped = true
	b.Text = text
	corner(b)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = BELT.DarkBrass
	stroke.Thickness = 1
	stroke.Parent = b
	b.Size = UDim2.new(1, 0, 0, row)
	b.Parent = parent
	return b
end

local function light(b: TextButton, lit: boolean)
	b.BackgroundColor3 = if lit then LIT else PLATE
	b.TextColor3 = if lit then DARK else TEXT
end

local function label(parent: Instance, text: string, order: number): TextLabel
	local l = Instance.new("TextLabel")
	l.LayoutOrder = order
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, 18)
	l.Font = Theme.Fonts.Title
	l.TextSize = 14
	l.TextColor3 = LIT
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	return l
end

-- A row of equal buttons (or a grid of `cols` columns).
local function strip(parent: Instance, order: number, cols: number, n: number): (Frame, UIGridLayout)
	local f = Instance.new("Frame")
	f.LayoutOrder = order
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, row * math.ceil(n / cols) + 4 * (math.ceil(n / cols) - 1))
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(4, 4)
	-- A pixel to spare: with the exact width, rounding pushed the third of three onto a line nobody sees.
	grid.CellSize = UDim2.new(1 / cols, math.floor(-4 + 4 / cols) - 1, 0, row)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = f
	f.Parent = parent
	return f, grid
end

local function refreshPicks()
	local p = parts
	if p == nil then
		return
	end
	for key, set in p.pickButtons do
		for value, b in set do
			light(b, tostring((pick :: any)[key]) == value)
		end
	end
end

-- The Command row: my side's regiments, and the enemy's with the toggle on; mine is lit.
local function refreshCommand()
	local p = parts
	if p == nil then
		return
	end
	for _, b in p.commandButtons do
		b:Destroy()
	end
	table.clear(p.commandButtons)
	local roster = Workspace:GetAttribute("UnitTestRoster")
	local control = Players.LocalPlayer:GetAttribute("UnitTestEnemyControl") == true
	p.control.Text = `{S.CommandEnemy}: {if control then S.On else S.Off}`
	light(p.control, control)
	local own = Players.LocalPlayer:GetAttribute("RegimentId")
	local entries: { { id: number, text: string } } = {}
	if type(roster) == "string" then
		local mine, enemy = string.match(roster, "^([%d,]*);([%d,]*)$")
		for k, id in string.split(mine or "", ",") do
			if tonumber(id) then
				table.insert(entries, { id = tonumber(id) :: number, text = Strings.format(S.MineN, { n = k }) })
			end
		end
		if control then
			for k, id in string.split(enemy or "", ",") do
				if tonumber(id) then
					table.insert(entries, { id = tonumber(id) :: number, text = Strings.format(S.EnemyN, { n = k }) })
				end
			end
		end
	end
	local cols = 2
	local rows = math.max(1, math.ceil(#entries / cols))
	p.commandRow.Size = UDim2.new(1, 0, 0, row * rows + 4 * (rows - 1))
	for k, e in entries do
		local b = button(p.commandRow, e.text, k)
		light(b, own == e.id)
		b.Activated:Connect(function()
			send("command", e.id)
		end)
		p.commandButtons[e.id] = b
	end
end

-- Size and place everything for this screen (UnitTestLayout).
local function layout()
	local p = parts
	if p == nil then
		return
	end
	local size = p.screen.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return
	end
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local l = UnitTestLayout.new(size.X, size.Y, touch)
	p.toggle.Position = UDim2.fromOffset(l.toggle.x, l.toggle.y)
	p.toggle.Size = UDim2.fromOffset(l.toggle.w, l.toggle.h)
	p.panel.Position = UDim2.fromOffset(l.panel.x, l.panel.y)
	local content = p.list.AbsoluteContentSize.Y + 16
	p.panel.Size = UDim2.fromOffset(l.panel.w, math.min(content, l.panel.h))
	p.panel.CanvasSize = UDim2.fromOffset(0, content)
end

local function build()
	-- The button height for this screen (touch: 44 px), fixed for the session.
	local camera = Workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	row = UnitTestLayout.new(view.X, view.Y, UserInputService.PreferredInput == Enum.PreferredInput.Touch).row
	local screen = Instance.new("ScreenGui")
	screen.Name = "UnitTestPanel"
	screen.DisplayOrder = Theme.DisplayOrder.Hud + 1
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets

	local toggle = Instance.new("TextButton")
	toggle.Name = "Toggle"
	toggle.BackgroundColor3 = DARK
	toggle.BackgroundTransparency = 0.1
	toggle.BorderSizePixel = 0
	toggle.Font = Theme.Fonts.Title
	toggle.TextSize = 14
	toggle.TextColor3 = LIT
	toggle.Text = S.Hide
	corner(toggle)
	local tstroke = Instance.new("UIStroke")
	tstroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	tstroke.Color = LIT
	tstroke.Parent = toggle
	toggle.Parent = screen

	local panel = Instance.new("ScrollingFrame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = DARK
	panel.BackgroundTransparency = 0.12
	panel.BorderSizePixel = 0
	panel.ScrollBarThickness = 4
	panel.ScrollBarImageColor3 = LIT
	panel.ScrollingDirection = Enum.ScrollingDirection.Y
	panel.Active = true
	corner(panel)
	local pstroke = Instance.new("UIStroke")
	pstroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	pstroke.Color = BELT.DarkBrass
	pstroke.Parent = panel
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 5)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel
	panel.Parent = screen

	local p: Parts = {
		screen = screen,
		toggle = toggle,
		panel = panel,
		list = list,
		pickButtons = {},
		control = nil :: any,
		commandRow = nil :: any,
		commandButtons = {},
	}
	parts = p

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	label(panel, S.Title, nextOrder())
	for _, side in { "mine", "enemy" } do
		label(panel, if side == "mine" then S.Yours else S.Enemy, nextOrder())
		local kinds = strip(panel, nextOrder(), 2, #KINDS)
		p.pickButtons[side] = {}
		for k, kind in KINDS do
			local b = button(kinds, S[kind], k)
			p.pickButtons[side][kind] = b
			b.Activated:Connect(function()
				(pick :: any)[side] = kind
				refreshPicks()
			end)
		end
		local counts = strip(panel, nextOrder(), 2, 2)
		local key = side .. "Count"
		p.pickButtons[key] = {}
		for n = 1, 2 do
			local b = button(counts, tostring(n), n)
			p.pickButtons[key][tostring(n)] = b
			b.Activated:Connect(function()
				(pick :: any)[key] = n
				refreshPicks()
			end)
		end
	end
	label(panel, S.Riders, nextOrder())
	local riders = strip(panel, nextOrder(), 3, #RIDERS)
	p.pickButtons.riders = {}
	for k, name in RIDERS do
		local b = button(riders, S[name], k)
		p.pickButtons.riders[name] = b
		b.Activated:Connect(function()
			pick.riders = name
			refreshPicks()
		end)
	end
	label(panel, S.GunKind, nextOrder())
	local guns = strip(panel, nextOrder(), 2, #GunNames.ORDER)
	p.pickButtons.guns = {}
	for k, name in GunNames.ORDER do
		local b = button(guns, (S.GunNames :: any)[name], k)
		p.pickButtons.guns[name] = b
		b.Activated:Connect(function()
			pick.guns = name
			refreshPicks()
		end)
	end
	local start = button(panel, S.Start, nextOrder())
	start.Font = Theme.Fonts.Title
	light(start, true)
	start.Activated:Connect(function()
		send("start", pick.mine, pick.mineCount, pick.enemy, pick.enemyCount, pick.riders, pick.guns)
	end)
	label(panel, S.EnemyOrders, nextOrder())
	local orders = strip(panel, nextOrder(), 2, #ORDERS)
	for k, name in ORDERS do
		button(orders, S[name], k).Activated:Connect(function()
			send("order", name)
		end)
	end
	local control = button(panel, S.CommandEnemy, nextOrder())
	control.Activated:Connect(function()
		send("control", Players.LocalPlayer:GetAttribute("UnitTestEnemyControl") ~= true)
	end)
	p.control = control
	label(panel, S.Command, nextOrder())
	local commandRow = strip(panel, nextOrder(), 2, 2)
	p.commandRow = commandRow

	toggle.Activated:Connect(function()
		shown = not shown
		panel.Visible = shown
		toggle.Text = if shown then S.Hide else S.Show
	end)
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(layout)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(layout)
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	refreshPicks()
	refreshCommand()
	layout()
end

-- The setup the server last started ("Line,1,Cavalry,2,Sabre,british"): the picks follow it.
local function readSetup()
	local raw = Workspace:GetAttribute("UnitTestSetup")
	if type(raw) ~= "string" then
		return
	end
	local a, an, b, bn, riders, guns = string.match(raw, "^(%a+),(%d),(%a+),(%d),(%a+),(%w+)$")
	if a and an and b and bn and riders and guns then
		pick = {
			mine = a,
			mineCount = tonumber(an) :: number,
			enemy = b,
			enemyCount = tonumber(bn) :: number,
			riders = riders,
			guns = guns,
		}
		refreshPicks()
	end
end

function UnitTestController.on(): boolean
	return on
end

function UnitTestController.init(_controllers: { [string]: any }) end

function UnitTestController.start()
	if not on then
		return
	end
	build()
	readSetup()
	Workspace:GetAttributeChangedSignal("UnitTestSetup"):Connect(readSetup)
	Workspace:GetAttributeChangedSignal("UnitTestRoster"):Connect(refreshCommand)
	Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(refreshCommand)
	Players.LocalPlayer:GetAttributeChangedSignal("UnitTestEnemyControl"):Connect(refreshCommand)
end

return UnitTestController
