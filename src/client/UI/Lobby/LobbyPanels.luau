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
	the panel stays inside the safe area (clear of Roblox's top-left menu). Escape or the X closes it.
	Panels are made the first time they open. Each panel module returns { build(root, api) } and its
	object may have show(arg?), hide().
	Require from client code: StarterPlayerScripts.Client.UI.Lobby.LobbyPanels.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Parent.Theme)

local LobbyPanels = {}

LobbyPanels.DESIGN = Vector2.new(720, 420) -- the panels' design size, scaled to the screen

export type Panel = { show: ((arg: any?) -> ())?, hide: (() -> ())? }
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
local aside = false -- the open panel stands at the right, the world shows at the left (the designer)
local dimButton: TextButton? = nil
local hooks: { (string?) -> () } = {}
local touchWas: boolean? = nil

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

local function fit()
	local s, h, g = scaler, holder, gui
	if s == nil or h == nil or g == nil then
		return
	end
	local size = g.AbsoluteSize
	local d = LobbyPanels.DESIGN
	local k = math.min((size.X - 16) / d.X, (size.Y - 12) / d.Y)
	if aside then
		-- leave the left of the screen to your men, and the top right to the lobby's buttons
		k = math.min(k, size.X * 0.55 / d.X, (size.Y - 250) / d.Y)
	end
	s.Scale = math.clamp(k, 0.5, 2.4) -- grows with the window (Dec 23 look check: text too small on PC)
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
		LobbyPanels.close()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

-- The open panel at the right of the screen with no dimming (the designer in camp shows your men
-- at the left, regiment-pc.jpg), or back in the middle. Taps on the world stay blocked either way.
function LobbyPanels.aside(on: boolean)
	aside = on
	local h, dim = holder, dimButton
	if h then
		h.AnchorPoint = if on then Vector2.new(1, 1) else Vector2.new(0.5, 0.5)
		h.Position = if on then UDim2.new(1, -8, 1, -8) else UDim2.fromScale(0.5, 0.5)
	end
	if dim then
		dim.BackgroundTransparency = if on then 1 else 0.45
	end
	fit()
end

function LobbyPanels.close()
	local name = currentName
	if name == nil then
		return
	end
	currentName = nil
	if aside then
		LobbyPanels.aside(false)
	end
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
	for _, fn in hooks do
		task.spawn(fn, nil)
	end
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
	controls(false)
	ContextActionService:BindActionAtPriority(
		"LobbyPanelClose",
		closeKey,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Escape,
		Enum.KeyCode.ButtonB
	)
	fit()
	if e.panel and e.panel.show then
		e.panel.show(arg)
	end
	for _, fn in hooks do
		task.spawn(fn, name)
	end
end

-- The panel's frame, title and close X (every panel starts with it).
function LobbyPanels.frame(root: Frame, title: string): (Frame, TextLabel)
	local d = LobbyPanels.DESIGN
	local f = Kit.panel(root, "panelNavy", UDim2.fromOffset(d.X, d.Y))
	local t = Kit.label(f, title, Kit.TITLE, Kit.TEXT, true)
	t.Size = UDim2.new(0, 300, 0, 40)
	t.Position = UDim2.fromOffset(22, 12)
	t.TextXAlignment = Enum.TextXAlignment.Left
	local x = Kit.button(f, "X", "navy", UDim2.fromOffset(48, 44), UDim2.new(1, -62, 0, 12))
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
Workspace:GetAttributeChangedSignal("MatchState"):Connect(leftCamp)
Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(leftCamp)
Players.LocalPlayer:GetAttributeChangedSignal("InCamp"):Connect(leftCamp)

return LobbyPanels
