--!strict
--[[
	ShopController: starts the camp's panels (UI/Lobby): the profile view (LobbyState), the panels under
	their names (LobbyPanels.register; Settings is SettingsController's), and:
	- the login reward opens by itself once a session when a reward is waiting, only in camp, with no
	  other panel or the battle's card open, and not when the march out is too near to read it;
	- after a battle, the results card (UI/ResultsCard) from the server's BattlePay;
	- a refused request always says why: on its own open panel, else as a short note (UI/Toast).
	The camp's buttons and prompts (CampController) open the panels.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Experience = require(ReplicatedStorage.Shared.Lobby.Experience)
local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local LobbyState = require(script.Parent.Parent.UI.Lobby.LobbyState)
local Packs = require(ReplicatedStorage.Shared.Config.Packs)
local ResultsCard = require(script.Parent.Parent.UI.ResultsCard)
local ResultsModel = require(script.Parent.Parent.UI.ResultsModel)
local SideColors = require(script.Parent.Parent.UI.SideColors)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Toast = require(script.Parent.Parent.UI.Toast)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local ShopController = {}

local autoOpened = false
local REWARD_NEEDS = 20 -- seconds of countdown left

local function maybeOpenReward()
	local view = LobbyState.view()
	if autoOpened or view == nil or not view.calendar.canClaim or LobbyState.readOnly() then
		return
	end
	if not LobbyState.campOn() or not LobbyState.inCamp() or LobbyPanels.isOpen() or ResultsCard.isOpen() then
		return
	end
	local ends = Workspace:GetAttribute("MatchEndsAt")
	if
		Workspace:GetAttribute("MatchState") == "Camp"
		and Workspace:GetAttribute("MatchWaiting") ~= true
		and type(ends) == "number"
		and ends - Workspace:GetServerTimeNow() < REWARD_NEEDS
	then
		return -- it would keep him from this battle: next time in camp
	end
	autoOpened = true
	LobbyPanels.open("Reward")
end

local function number(v: any): number?
	return if type(v) == "number" then v else nil
end

local function showResults(playerGui: Instance, pay: any)
	-- (The battle he had left, ended because he started a campaign battle: the gold came, the card would cover it.)
	if type(pay) ~= "table" or Workspace:GetAttribute("MatchMode") == "Campaign" then
		return
	end
	local me = Players.LocalPlayer
	local last: ResultsModel.Last = {
		winner = number(Workspace:GetAttribute("MatchWinner")),
		side = number(me:GetAttribute("BattleSide")) or number(me:GetAttribute("Side")),
		mode = Workspace:GetAttribute("MatchMode") :: any,
		seconds = number(Workspace:GetAttribute("MatchSeconds")),
		reason = Workspace:GetAttribute("MatchReason") :: any,
	}
	-- What his next star costs in all, for the bar.
	local cost: number? = nil
	local view = LobbyState.view()
	local unit = if type(pay.result) == "table" then pay.result.unit else pay.unit
	local reg = if view and type(view.regiments) == "table" then (view.regiments :: any)[unit] else nil
	if reg and type(reg.xp) == "number" then
		local _, _, next_ = Experience.earned(reg.xp, unit)
		cost = next_
	end
	local v = ResultsModel.view(pay, last, function(side: number): string
		return SideColors.name(side, Strings)
	end, cost, Strings, LobbyState.gold() >= (Packs.get("pack_foot") :: Packs.Pack).price)
	LobbyPanels.close()
	ResultsCard.show(playerGui, v, function()
		LobbyPanels.open("Regiment")
	end, function()
		LobbyPanels.open("Shop", "packs")
	end)
end

-- Which open panel shows the answer to a request itself.
local ANSWERED: { [string]: { string } } = {
	buy = { "Shop", "Regiment" },
	armoury = { "Shop", "Regiment" },
	claim = { "Reward" },
	look = { "Regiment" },
	unit = { "Regiment" },
	star = { "Regiment" },
}

local function refused(action: string, ok: boolean, reason: string?)
	if ok then
		return
	end
	for _, panel in ANSWERED[action] or {} do
		if LobbyPanels.isOpen(panel) then
			return
		end
	end
	Toast.show(LobbyState.reason(reason), if action == "camp" then 8 else nil)
	UiSound.play("deny")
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
	LobbyState.replied(refused)
	LobbyState.paid(function(pay: any)
		-- (a moment for the regiment and the battle's attributes to arrive with it)
		task.delay(0.3, function()
			showResults(playerGui, pay)
		end)
	end)
	ResultsCard.onChanged(function()
		if not ResultsCard.isOpen() then
			task.delay(0.5, maybeOpenReward)
		end
	end)
	-- Off to the next battle: the card goes at once.
	Players.LocalPlayer:GetAttributeChangedSignal("RegimentId"):Connect(function()
		if Players.LocalPlayer:GetAttribute("RegimentId") ~= nil then
			ResultsCard.close()
		end
	end)
end

return ShopController
