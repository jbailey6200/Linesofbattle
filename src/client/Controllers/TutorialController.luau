--!strict
--[[
	TutorialController: the first battles' prompts (UI/Teach says which and when, UI/PromptLine draws
	it over the order plates). Only for a player with less experience than three battles give; nothing
	extra is saved. One line at a time: his side and the goal, then Follow, Position, Run, the eagle view
	and the spyglass in turn, and Fire or Charge the moment they can be used. A step goes once he has
	done it, however he did it (key, plate or button).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local LobbyPanels = require(script.Parent.Parent.UI.Lobby.LobbyPanels)
local LobbyState = require(script.Parent.Parent.UI.Lobby.LobbyState)
local PromptLine = require(script.Parent.Parent.UI.PromptLine)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local SideColors = require(script.Parent.Parent.UI.SideColors)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Teach = require(script.Parent.Parent.UI.Teach)
local TimeWords = require(script.Parent.Parent.UI.TimeWords)
local UiSound = require(script.Parent.Parent.Sound.UiSound)

local TutorialController = {}

local EVERY = 0.2
local controllers: { [string]: any } = {}
local state: Teach.State? = nil
local done: { [string]: boolean } = {}
local learner = false -- judged once a battle, so it doesn't stop halfway

local function input(): Teach.Input
	local p = UserInputService.PreferredInput
	return if p == Enum.PreferredInput.Touch or Workspace:GetAttribute("DevTouchLayout") == true
		then "touch"
		elseif p == Enum.PreferredInput.Gamepad then "pad"
		else "pc"
end

local function mySide(): number
	local side = Players.LocalPlayer:GetAttribute("Side")
	if type(side) == "number" then
		return side
	end
	local id = Players.LocalPlayer:GetAttribute("RegimentId")
	return if type(id) == "number" and id % 2 == 0 then 2 else 1
end

local function goal(): string
	local mode = Workspace:GetAttribute("MatchMode") or Workspace:GetAttribute("GameMode")
	local t: any = Strings.Teach
	local campaign = Workspace:GetAttribute("CampaignGoal")
	if mode == "Campaign" and type(campaign) == "string" then
		return campaign
	end
	local side = SideColors.name(mySide(), Strings)
	if mode == "TakeAndHold" then
		return Teach.holdGoal(Current.NODES or {}, side, t, Strings.format)
	end
	return Strings.format(t.GoalDeathmatch, { side = side })
end

local function now(): Teach.Now?
	local v = controllers.InputController.view()
	if v == nil then
		return nil
	end
	return {
		role = v.role,
		canOrder = v.canOrder and v.locked ~= true,
		loaded = controllers.HudController.loaded(),
		inRange = v.inRange == true,
		chargeReady = v.chargeReady == true and v.formation ~= "Square",
		tired = (v.stamina or 100) < 25,
		placing = v.positionArmed == true,
	}
end

local function did(step: string)
	if state then
		if not state.done[step] and state.step == step then
			UiSound.play("confirm")
		end
		Teach.did(state, step, os.clock())
	else
		done[step] = true
	end
end

local ORDER_STEPS: { [string]: string } = { FireNow = "Fire", Charge = "Charge" }

local function onOrder(order: { [string]: any })
	local kind = order.kind
	if kind == "Follow" then
		local v = controllers.InputController.view()
		if v and not v.following then
			did("Follow")
		end
	elseif kind == "Move" and (order.files ~= nil or order.placed) then
		did("Position")
	elseif kind == "Pace" and order.run then
		did("Run")
	elseif ORDER_STEPS[kind] then
		did(ORDER_STEPS[kind])
	end
end

function TutorialController.init(c: { [string]: any })
	controllers = c
end

function TutorialController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FirstBattles"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- as BrassHud: its pixels
	gui.DisplayOrder = 13
	local line = PromptLine.build(gui)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui", 10)
	controllers.InputController.onOrder(onOrder)
	local me = Players.LocalPlayer
	task.spawn(function()
		while true do
			task.wait(EVERY)
			local fighting = me:GetAttribute("RegimentId") ~= nil
				and Workspace:GetAttribute("MatchState") == "Battle"
				and me:GetAttribute("CampaignResult") == nil
			if not fighting then
				state = nil
				PromptLine.set(line, "", false, nil)
				continue
			end
			if state == nil then
				local view = LobbyState.view()
				learner = view ~= nil and not LobbyState.readOnly() and Teach.isNew(view.regiments)
				state = Teach.new(os.clock(), done)
			end
			-- A regiment nobody orders goes to a bot: the server says when, 15 s before. For everyone.
			local idle = me:GetAttribute("IdleAt")
			local left = if type(idle) == "number" then idle - Workspace:GetServerTimeNow() else -1
			local words, good = "", false
			if left > 0 then
				words = Strings.format((Strings.Hud :: any).Idle, { time = TimeWords.clock(left) })
			elseif learner then
				words, good = Teach.line(state :: any, now(), goal(), Strings.Teach, input(), os.clock())
			end
			if controllers.CameraController.isOverhead() then
				did("Eagle")
			end
			if controllers.SpyglassController.isUp() then
				did("Spyglass")
			end
			local hidden = LobbyPanels.isOpen() or GuiService.MenuIsOpen or not controllers.HudController.ordersShown()
			PromptLine.set(line, if hidden then "" else words, good, controllers.HudController.promptAt())
		end
	end)
end

return TutorialController
