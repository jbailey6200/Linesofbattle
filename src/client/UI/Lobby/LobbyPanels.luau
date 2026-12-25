--!strict
--[[
	LobbyPanels: the camp's panels, one open at a time (docs/lobby-design.md "The screen"). The top-right
	buttons and the camp's ProximityPrompts (the other branch) only call:
		LobbyPanels.has(name)          -- is there such a panel
		LobbyPanels.open("Regiment")   -- the unit designer (Regiment button, your tent)
		LobbyPanels.open("Shop")       -- the quartermaster (Shop button, the quartermaster)
		LobbyPanels.open("Reward")     -- the login reward (Reward button, the pay chest)
		LobbyPanels.open("TopKills")   -- the most kills board (Top kills button, the kills board;
		                               -- "Board" works too)
		LobbyPanels.close(), LobbyPanels.isOpen(name?), LobbyPanels.onChanged(fn(name?))
	Opening one closes the one before. While one is open the screen behind is dimmed and blocked, the
	character's controls and the touch stick and jump button are off (so nothing sits under them), and
	the panel stays inside the safe area. The X closes it, a tap beside it, or a gamepad's B (Escape is
	Roblox's own menu and never reaches a game). A gamepad starts on the panel's first button.
	On a phone a panel uses the top bar's height too, so its buttons are a thumb's size; its title keeps
	clear of Roblox's own buttons. When the march out is near (Player attribute MarchSoon) a strip over
	the panel says so, with the seconds left; tapping it closes the panel too.
	Panels are made the first time they open. Each panel module returns { build(root, api) } and its
	object may have show(arg?), hide(), and mayClose(): false while it asks the player something first (unsaved
	changes). The X and Escape ask it (LobbyPanels.ask); marching out to a battle does not.
	A module with WINDOW = { minHeight, maxHeight, minWidth, maxWidth } is a window of its own (the
	designer): as big as the screen allows, with nothing dimmed behind it (it draws its own surround).
	Its object's resize(width, height, clear, scale) is called when the size changes. On a phone it also uses
	the top bar's height; clear is how much of its top left lies under Roblox's own buttons.
	Require from client code: StarterPlayerScripts.Client.UI.Lobby.LobbyPanels.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Kit = require(script.Parent.Kit)
local Motion = require(script.Parent.Parent.Motion)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Theme = require(script.Parent.Parent.Theme)
local TimeWords = require(script.Parent.Parent.TimeWords)
local UiSound = require(script.Parent.Parent.Parent.Sound.UiSound)

local LobbyPanels = {}

LobbyPanels.DESIGN = Vector2.new(720, 420) -- the panels' design size, scaled to the screen

export type Panel = {
	show: ((arg: any?) -> ())?,
	hide: (() -> ())?,
	mayClose: (() -> boolean)?,
	resize: ((width: number, height: number, clear: number, scale: number) -> ())?,
	soonAt: { X: number, Y: number, Width: number }?, -- a window's own place for the "battle starts" strip
}
type Entry = { module: any, panel: Panel?, root: Frame? }

local entries: { [string]: Entry } = {}
local ALIASES: { [string]: string } = { Board = "TopKills" }

local function real(name: string): string
	return ALIASES[name] or name
end
local currentName: string? = nil
local gui: ScreenGui? = nil
local dimGui: ScreenGui? = nil
local holder: Frame? = nil
local scaler: UIScale? = nil
local dimButton: TextButton? = nil
local hooks: { (string?) -> () } = {}
local touchWas: boolean? = nil
local titles: { [Instance]: TextLabel } = {} -- the panels' titles, kept clear of Roblox's buttons
local soon: TextButton? = nil -- the march out strip

-- Adds a panel module under a name (ShopController does it for the four panels).
function LobbyPanels.register(name: string, module: any)
	entries[name] = { module = module }
end

-- Is there a panel by this name? (CampController shows a button only for panels that exist.)
function LobbyPanels.has(name: string): boolean
	return entries[real(name)] ~= nil
end

function LobbyPanels.onChanged(fn: (string?) -> ())
	table.insert(hooks, fn)
end

function LobbyPanels.isOpen(name: string?): boolean
	if name == nil then
		return currentName ~= nil
	end
	return currentName == real(name)
end

function LobbyPanels.current(): string?
	return currentName
end

local SMALL = 600 -- a screen shorter than this is a phone

-- How much of the open panel's top left lies under Roblox's own buttons, in design pixels.
local function clearOf(g: ScreenGui, width: number, k: number): number
	if g.ScreenInsets ~= Enum.ScreenInsets.DeviceSafeInsets then
		return 0
	end
	local leftEdge = g.AbsolutePosition.X + (g.AbsoluteSize.X - width * k) / 2
	return math.max(0, (GuiService.TopbarInset.Min.X - leftEdge) / k)
end

local function placeSoon(clear: number)
	if soon then
		soon.Position = UDim2.fromOffset(clear + 8, 8)
		soon.Size = UDim2.new(1, -clear - 140, 0, 52) -- short of the X, and of the wider Back of the pack odds
	end
end

local function fit()
	local s, h, g = scaler, holder, gui
	if s == nil or h == nil or g == nil then
		return
	end
	local size = g.AbsoluteSize
	local e = if currentName then entries[currentName] else nil
	local window = if e then e.module.WINDOW else nil
	if e and window then
		local room = size - Vector2.new(12, 8)
		if size.Y > SMALL then
			room = size * 0.94 -- a computer screen: a little of the camp shows round the window
		end
		local k = math.clamp(math.min(room.X / window.minWidth, room.Y / window.minHeight), 0.5, 2.6)
		local width = math.clamp(math.floor(room.X / k), window.minWidth, window.maxWidth)
		local height = math.clamp(math.floor(room.Y / k), window.minHeight, window.maxHeight)
		s.Scale = k
		h.Size = UDim2.fromOffset(width, height)
		local clear = clearOf(g, width, k)
		placeSoon(clear)
		if e.panel and e.panel.resize then
			e.panel.resize(width, height, clear, k)
			local at = e.panel.soonAt -- where this window has room for the strip (its top is full of buttons)
			if soon and at then
				soon.Position = UDim2.fromOffset(at.X, at.Y)
				soon.Size = UDim2.fromOffset(at.Width, 52)
			end
		end
		return
	end
	local d = LobbyPanels.DESIGN
	h.Size = UDim2.fromOffset(d.X, d.Y)
	-- Grows with the window (Dec 23 look check: text too small on PC).
	local k = math.clamp(math.min((size.X - 12) / d.X, (size.Y - 8) / d.Y), 0.5, 2.4)
	s.Scale = k
	local clear = clearOf(g, d.X, k)
	placeSoon(clear)
	local title = if e and e.root then titles[e.root] else nil
	if title then
		title.Position = UDim2.fromOffset(math.max(22, clear + 6), 12)
	end
end

local function setup()
	if gui ~= nil then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	assert(playerGui, "LobbyPanels: no PlayerGui")
	-- The dim layer covers the whole screen, even under Roblox's top bar, and swallows taps.
	local dg = Instance.new("ScreenGui")
	dg.Name = "LobbyDim"
	dg.ResetOnSpawn = false
	dg.IgnoreGuiInset = true
	dg.DisplayOrder = Theme.DisplayOrder.Modal - 1
	dg.Enabled = false
	local dim = Instance.new("TextButton")
	dim.Name = "Dim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.Parent = dg
	dimButton = dim
	dim.Activated:Connect(function()
		-- A tap beside a panel closes it; a window of its own (the designer) may hold unsaved work.
		local e = if currentName then entries[currentName] else nil
		if e and not e.module.WINDOW then
			LobbyPanels.close()
		end
	end)
	dg.Parent = playerGui
	dimGui = dg
	-- The panels, inside the safe area (CoreUISafeInsets: clear of the top bar and notches).
	local g = Instance.new("ScreenGui")
	g.Name = "LobbyPanels"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = false
	g.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = Theme.DisplayOrder.Modal
	g.Enabled = false
	local h = Instance.new("Frame")
	h.Name = "Holder"
	h.AnchorPoint = Vector2.new(0.5, 0.5)
	h.Position = UDim2.fromScale(0.5, 0.5)
	h.Size = UDim2.fromOffset(LobbyPanels.DESIGN.X, LobbyPanels.DESIGN.Y)
	h.BackgroundTransparency = 1
	h.Parent = g
	local s = Instance.new("UIScale")
	s.Parent = h
	g.Parent = playerGui
	gui, holder, scaler = g, h, s
	local strip = Kit.button(h, "", "red", UDim2.new(1, -92, 0, 52), UDim2.fromOffset(8, 8))
	strip.Name = "MarchSoon"
	strip.ZIndex = 50
	strip.Visible = false
	strip.Activated:Connect(function()
		LobbyPanels.close()
	end)
	soon = strip
	g:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

local function controls(on: boolean)
	local ok, module = pcall(function()
		local scripts = Players.LocalPlayer:FindFirstChild("PlayerScripts")
		local pm = scripts and scripts:FindFirstChild("PlayerModule")
		return if pm then (require :: any)(pm) else nil
	end)
	if ok and module then
		pcall(function()
			local c = module:GetControls()
			if on then
				c:Enable()
			else
				c:Disable()
			end
		end)
	end
	if on then
		if touchWas ~= nil then
			GuiService.TouchControlsEnabled = touchWas
			touchWas = nil
		end
	else
		if touchWas == nil then
			touchWas = GuiService.TouchControlsEnabled
		end
		GuiService.TouchControlsEnabled = false
	end
end

local function closeKey(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin and currentName then
		LobbyPanels.ask()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

function LobbyPanels.close()
	local name = currentName
	if name == nil then
		return
	end
	currentName = nil
	local e = entries[name]
	if e and e.root then
		e.root.Visible = false
	end
	if e and e.panel and e.panel.hide then
		e.panel.hide()
	end
	if gui then
		gui.Enabled = false
	end
	if dimGui then
		dimGui.Enabled = false
	end
	ContextActionService:UnbindAction("LobbyPanelClose")
	controls(true)
	GuiService.SelectedObject = nil
	UiSound.play("close")
	for _, fn in hooks do
		task.spawn(fn, nil)
	end
end

-- Closes it, unless it has something to ask first.
function LobbyPanels.ask()
	local e = if currentName then entries[currentName] else nil
	if e and e.panel and e.panel.mayClose and not e.panel.mayClose() then
		return
	end
	LobbyPanels.close()
end

-- Opens a panel by name (closing any other). arg goes to its show (e.g. a tab).
function LobbyPanels.open(asked: string, arg: any?)
	local name = real(asked)
	local e = entries[name]
	if e == nil then
		warn(`[LobbyPanels] no panel named {name}`)
		return
	end
	if currentName == name then
		if e.panel and e.panel.show then
			e.panel.show(arg)
		end
		return
	end
	LobbyPanels.close()
	setup()
	local h = holder :: Frame
	if e.root == nil then
		local root = Instance.new("Frame")
		root.Name = name
		root.Size = UDim2.fromScale(1, 1)
		root.BackgroundTransparency = 1
		root.Parent = h
		e.root = root
		e.panel = e.module.build(root, LobbyPanels)
	end
	(e.root :: Frame).Visible = true
	currentName = name;
	(gui :: ScreenGui).Enabled = true;
	(dimGui :: ScreenGui).Enabled = true
	if dimButton then
		dimButton.BackgroundTransparency = if e.module.WINDOW then 1 else 0.45
	end
	controls(false)
	ContextActionService:BindActionAtPriority(
		"LobbyPanelClose",
		closeKey,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.ButtonB
	)
	local camera = Workspace.CurrentCamera
	local phone = camera ~= nil and camera.ViewportSize.Y < SMALL;
	(gui :: ScreenGui).ScreenInsets = if phone
		then Enum.ScreenInsets.DeviceSafeInsets
		else Enum.ScreenInsets.CoreUISafeInsets
	fit()
	if e.panel and e.panel.show then
		e.panel.show(arg)
	end
	Motion.slideIn(h, UDim2.fromScale(0.5, 0.5), 16)
	UiSound.play("open")
	LobbyPanels.march()
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		LobbyPanels.select(e.root :: Frame)
	end
	for _, fn in hooks do
		task.spawn(fn, name)
	end
end

-- Puts a gamepad on the first button of something: the one with the attribute First, else the first
-- one that isn't the X.
function LobbyPanels.select(root: Instance)
	local first: GuiObject? = nil
	for _, d in root:GetDescendants() do
		if d:IsA("GuiButton") and d.Visible and d.Selectable then
			if d:GetAttribute("First") == true then
				first = d
				break
			elseif first == nil or first.Name == "Close" then
				first = d
			end
		end
	end
	GuiService.SelectedObject = first
end

-- The strip over an open panel when the march out is near: he would miss it with a panel open.
function LobbyPanels.march()
	local strip = soon
	if strip == nil or currentName == nil then
		return
	end
	local ends = Workspace:GetAttribute("MatchEndsAt")
	local left = if type(ends) == "number" then ends - Workspace:GetServerTimeNow() else math.huge
	local near = Players.LocalPlayer:GetAttribute("MarchSoon") == true
		and Workspace:GetAttribute("MatchState") == "Camp"
		and left < 60
	if near then
		local e = entries[currentName :: string]
		local words = Strings.Lobby :: any
		strip.Text = Strings.format(
			if e and e.panel and e.panel.soonAt then words.SoonShort else words.Soon,
			{ time = TimeWords.clock(left) }
		)
	end
	if near and not strip.Visible then
		UiSound.play("deny")
	end
	strip.Visible = near
end

-- The panel's frame, title and close X (every panel starts with it).
function LobbyPanels.frame(root: Frame, title: string): (Frame, TextLabel)
	local d = LobbyPanels.DESIGN
	local f = Kit.panel(root, "panelNavy", UDim2.fromOffset(d.X, d.Y))
	local t = Kit.label(f, title, Kit.TITLE, Kit.TEXT, true)
	t.Size = UDim2.new(0, 290, 0, 40)
	t.Position = UDim2.fromOffset(22, 12)
	t.TextXAlignment = Enum.TextXAlignment.Left
	titles[root] = t
	local x = Kit.button(f, "X", "navy", UDim2.fromOffset(54, 52), UDim2.new(1, -66, 0, 8))
	x.Name = "Close"
	x.Activated:Connect(LobbyPanels.close)
	-- The gold, top right of every panel (the top-right gold is under the dim).
	local gold = Instance.new("Frame")
	gold.Name = "Gold"
	gold.BackgroundTransparency = 1
	gold.Size = UDim2.fromOffset(150, 44)
	gold.Position = UDim2.new(1, -222, 0, 12)
	gold.Parent = f
	Kit.coin(gold, 24, UDim2.fromOffset(0, 10))
	local amount = Kit.label(gold, "0", Kit.TEXT_SIZE + 2, Kit.TEXT, true)
	amount.Name = "Amount"
	amount.Size = UDim2.new(1, -32, 1, 0)
	amount.Position = UDim2.fromOffset(32, 0)
	amount.TextXAlignment = Enum.TextXAlignment.Left
	local function show()
		local g = Players.LocalPlayer:GetAttribute("Gold")
		amount.Text = Kit.comma(if type(g) == "number" then g else 0)
	end
	Players.LocalPlayer:GetAttributeChangedSignal("Gold"):Connect(show)
	show()
	return f, t
end

-- Marching out to a battle closes any panel (nothing is changed in a battle). With the field camp on,
-- that is getting a regiment (a player with a panel open stays in camp: CampController tells the
-- server he is busy); without it, the battle starting.
local function leftCamp()
	local me = Players.LocalPlayer
	local flag = me:GetAttribute("InCamp")
	local away = if type(flag) == "boolean"
		then not flag
		elseif Workspace:GetAttribute("LobbyOn") == true then me:GetAttribute("RegimentId") ~= nil
		else Workspace:GetAttribute("MatchState") == "Battle"
	if away then
		LobbyPanels.close()
	end
end
task.spawn(function()
	while true do
		task.wait(0.25)
		LobbyPanels.march()
	end
end)
Workspace:GetAttributeChangedSignal("MatchState"):Connect(leftCamp)
Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(leftCamp)
Players.LocalPlayer:GetAttributeChangedSignal("InCamp"):Connect(leftCamp)

return LobbyPanels
