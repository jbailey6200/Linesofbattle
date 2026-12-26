--!strict
--[[
	PlayerListController (Jeremy, Dec 25): the list of who is in the battle, their unit, kills and casualties.
	- Keys: Tab. Held, it shows until let go; a quick tap leaves it up until the next. Roblox's own player list, which
	  has the same key, is switched off.
	- Touch: a button in the top bar beside Roblox's chat button opens and closes it.
	- The numbers are the server's Roll<id> attributes (ProgressionService, once a second); ranks are each Player's
	  attribute OfficerRank. Only drawn while it is up. It goes away when a panel opens.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Model = require(ReplicatedStorage.Shared.Lobby.PlayerListModel)
local Roll = require(ReplicatedStorage.Shared.Lobby.Roll)
local Strings = require(ReplicatedStorage.Shared.Strings)
local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local PlayerList = require(script.Parent.Parent.UI.PlayerList)

local PlayerListController = {}

local TAP = 0.25 -- seconds: let go sooner than this and it stays up
local ORDER = 60 -- over the HUD, under the panels
local gui: ScreenGui? = nil
local scaler: UIScale? = nil
local drawn: Frame? = nil
local shown = false
local pressedAt = 0
local opened = false -- this press opened it
local stale = false

local function lines(): { [number]: Roll.Line }
	local out: { [number]: Roll.Line } = {}
	if Workspace:GetAttribute("MatchState") == "Camp" then
		return out
	end
	for key, raw in Workspace:GetAttributes() do
		local id = tonumber(string.match(key, "^Roll(%d+)$"))
		local line = if id then Roll.read(raw) else nil
		if id and line then
			out[id] = line
		end
	end
	return out
end

local function draw()
	local g, s = gui, scaler
	if g == nil or s == nil then
		return
	end
	local people: { Model.Person } = {}
	for _, p in Players:GetPlayers() do
		local rank = p:GetAttribute("OfficerRank")
		table.insert(
			people,
			{ userId = p.UserId, name = p.DisplayName, rank = if type(rank) == "number" then rank else 1 }
		)
	end
	local me = Players.LocalPlayer
	local xp = me:GetAttribute("OfficerXp")
	local view = Model.view(
		lines(),
		people,
		me.UserId,
		if type(xp) == "number" then xp else 0,
		Strings,
		workspace:GetAttribute("CampaignBattle")
	)
	local old = drawn
	local f = PlayerList.draw(g, view)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	s.Scale = Model.scale(g.AbsoluteSize.X, g.AbsoluteSize.Y, Model.height(view))
	s.Parent = f
	drawn = f
	if old then
		old:Destroy()
	end
end

local function show(on: boolean)
	local g = gui
	if g == nil or on == shown or (on and LobbyPanels.isOpen()) then
		return
	end
	shown = on
	if on then
		draw()
	end
	g.Enabled = on
end

-- Something on the list changed: drawn again once, however many attributes came together.
local function changed()
	if shown and not stale then
		stale = true
		task.delay(0.1, function()
			stale = false
			if shown then
				draw()
			end
		end)
	end
end

local function button(playerGui: Instance)
	local bar = Instance.new("ScreenGui")
	bar.Name = "PlayerListButton"
	bar.ResetOnSpawn = false
	bar.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets -- begins where Roblox's own buttons end
	bar.DisplayOrder = ORDER
	local b = Instance.new("TextButton")
	b.Name = "Players"
	b.Text = ""
	b.Size = UDim2.fromOffset(44, 44)
	b.AnchorPoint = Vector2.new(0, 0.5)
	b.Position = UDim2.new(0, 6, 0.5, 0)
	b.BackgroundColor3 = Color3.fromRGB(18, 18, 21)
	b.BackgroundTransparency = 0.08
	b.BorderSizePixel = 0
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = b
	PlayerList.icon(b)
	b.Parent = bar
	b.Activated:Connect(function()
		show(not shown)
	end)
	local function fit()
		bar.Enabled = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	fit()
	bar.Parent = playerGui
end

function PlayerListController.init(_controllers: { [string]: any }) end

function PlayerListController.start()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	end)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local g = Instance.new("ScreenGui")
	g.Name = "PlayerList"
	g.ResetOnSpawn = false
	g.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = ORDER
	g.Enabled = false
	gui, scaler = g, Instance.new("UIScale")
	g.Parent = playerGui
	g:GetPropertyChangedSignal("AbsoluteSize"):Connect(changed)
	button(playerGui)

	UserInputService.InputBegan:Connect(function(input: InputObject, taken: boolean)
		if input.UserInputType == Enum.UserInputType.Touch and not taken then
			show(false) -- a tap anywhere but on a button puts the list away
			return
		end
		if input.KeyCode ~= Enum.KeyCode.Tab or UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen then
			return
		end
		pressedAt = os.clock()
		opened = not shown
		show(true)
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Tab and not (opened and os.clock() - pressedAt < TAP) then
			show(false)
		end
	end)
	LobbyPanels.onChanged(function(name: string?)
		if name then
			show(false)
		end
	end)
	Workspace.AttributeChanged:Connect(function(key: string)
		if key == "MatchState" or string.match(key, "^Roll%d+$") then
			changed()
		end
	end)
	Players.PlayerAdded:Connect(changed)
	Players.PlayerRemoving:Connect(changed)
end

return PlayerListController
