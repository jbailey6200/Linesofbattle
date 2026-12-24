--!strict
--[[
	ShopController: starts the camp's panels (UI/Lobby): the profile view (LobbyState), the four panels
	under their names (LobbyPanels.register), and:
	- the login reward opens by itself once a session when a reward is waiting, only in camp, and only
	  when no other panel is open;
	- after a battle, a short pay note (BattlePay: the gold and kills the server paid).
	The camp's buttons and prompts (CampController) open the panels.
]]

local Players = game:GetService("Players")

local Kit = require(script.Parent.Parent.UI.Lobby.Kit)
local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local LobbyState = require(script.Parent.Parent.UI.Lobby.LobbyState)
local Theme = require(script.Parent.Parent.UI.Theme)

local ShopController = {}

local autoOpened = false

local function maybeOpenReward()
	local view = LobbyState.view()
	if autoOpened or view == nil or not view.calendar.canClaim then
		return
	end
	if not LobbyState.campOn() or not LobbyState.inCamp() or LobbyPanels.isOpen() then
		return
	end
	autoOpened = true
	LobbyPanels.open("Reward")
end

local function payNote(playerGui: Instance, pay: any)
	if type(pay) ~= "table" or type(pay.gold) ~= "number" then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "LobbyPay"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = Theme.DisplayOrder.Toast
	local note = Kit.panel(gui, "panelParchment", UDim2.fromOffset(340, 64), UDim2.new(0.5, -170, 0, 120))
	local text = Kit.label(
		note,
		`Your regiment killed {Kit.comma(pay.kills or 0)}. Pay: {Kit.comma(pay.gold)} gold, {Kit.comma(pay.xp or 0)} experience.`,
		Kit.TEXT_SIZE,
		Kit.INK,
		true
	)
	text.Size = UDim2.new(1, -20, 1, -12)
	text.Position = UDim2.fromOffset(10, 6)
	gui.Parent = playerGui
	task.delay(8, function()
		gui:Destroy()
	end)
end

function ShopController.init(_controllers: { [string]: any })
	LobbyPanels.register("Reward", require(script.Parent.Parent.UI.Lobby.RewardPanel))
	LobbyPanels.register("TopKills", require(script.Parent.Parent.UI.Lobby.BoardPanel))
	LobbyPanels.register("Regiment", require(script.Parent.Parent.UI.Lobby.DesignerPanel))
	LobbyPanels.register("Shop", require(script.Parent.Parent.UI.Lobby.ShopPanel))
end

function ShopController.start()
	LobbyState.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	if playerGui == nil then
		return
	end
	LobbyState.changed(function()
		task.defer(maybeOpenReward)
	end)
	LobbyPanels.onChanged(function(name: string?)
		if name == nil then
			task.delay(0.5, maybeOpenReward)
		end
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("InCamp"):Connect(maybeOpenReward)
	Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(maybeOpenReward)
	workspace:GetAttributeChangedSignal("LobbyOn"):Connect(maybeOpenReward)
	LobbyState.paid(function(pay: any)
		payNote(playerGui, pay)
	end)
end

return ShopController
