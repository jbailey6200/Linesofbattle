--!strict
--[[
	LobbyState: the client's copy of its own profile view (ProfileView from DataService: gold, owned
	items, unit, looks, calendar, kills) and the camp's requests to the server. Display only: every
	request is checked again on the server, and the panels show what the server answers (LobbyReply).
	- LobbyState.view(): the latest view, or nil before the profile has loaded.
	- LobbyState.changed(fn): fn(view) on every new view. LobbyState.replied(fn): fn(action, ok, reason, extra).
	- LobbyState.owns(id): owned, free, or an open unit (Looks/LookRules.owns, the server's own rule).
	- The gold is also the Player attribute Gold (set by the server), for the top-right gold.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

ReplicatedStorage:WaitForChild("Shared", 10)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local LobbyState = {}

local current: { [string]: any }? = nil
local ownedSet: { [string]: boolean } = {}
local changedHooks: { (any) -> () } = {}
local replyHooks: { (string, boolean, string?, any) -> () } = {}
local boardHooks: { (any) -> () } = {}
local payHooks: { (any) -> () } = {}
local started = false

function LobbyState.view(): { [string]: any }?
	return current
end

function LobbyState.gold(): number
	local g = Players.LocalPlayer:GetAttribute("Gold")
	return if type(g) == "number" then g elseif current then current.gold else 0
end

function LobbyState.owned(): { [string]: boolean }
	return ownedSet
end

function LobbyState.owns(id: string): boolean
	return LookRules.owns(ownedSet, id, if current then current.allOpen else nil)
end

function LobbyState.allOpen(): boolean
	return current ~= nil and current.allOpen == true
end

function LobbyState.changed(fn: (any) -> ())
	table.insert(changedHooks, fn)
end

function LobbyState.replied(fn: (string, boolean, string?, any) -> ())
	table.insert(replyHooks, fn)
end

function LobbyState.board(fn: (any) -> ())
	table.insert(boardHooks, fn)
end

function LobbyState.paid(fn: (any) -> ())
	table.insert(payHooks, fn)
end

-- Requests (the server checks and rate limits each one).
function LobbyState.claim()
	Remotes.event("ClaimReward"):FireServer()
end

function LobbyState.buy(itemId: string)
	Remotes.event("ShopBuy"):FireServer(itemId)
end

function LobbyState.saveLook(unit: string, look: any)
	Remotes.event("SetLook"):FireServer(unit, look)
end

function LobbyState.setUnit(unit: string)
	Remotes.event("SetUnit"):FireServer(unit)
end

function LobbyState.placeStar(unit: string, stat: string)
	Remotes.event("PlaceStar"):FireServer(unit, stat)
end

function LobbyState.fetchBoard()
	Remotes.event("FetchBoard"):FireServer()
end

function LobbyState.test(what: string)
	Remotes.event("LobbyTest"):FireServer(what)
end

-- In camp: the same rule as the server's (ShopService.inCamp).
function LobbyState.inCamp(): boolean
	local me = Players.LocalPlayer
	local flag = me:GetAttribute("InCamp")
	if type(flag) == "boolean" then
		return flag
	end
	if workspace:GetAttribute("LobbyOn") == true then
		return me:GetAttribute("RegimentId") == nil
	end
	return workspace:GetAttribute("MatchState") ~= "Battle"
end

-- Is the field camp on (Take and Hold with the lobby)? Then the camp's buttons open the panels.
function LobbyState.campOn(): boolean
	return workspace:GetAttribute("LobbyOn") == true
end

function LobbyState.start()
	if started then
		return
	end
	started = true
	Remotes.event("ProfileView").OnClientEvent:Connect(function(view: any)
		if type(view) ~= "table" then
			return
		end
		current = view
		table.clear(ownedSet)
		for _, id in if type(view.owned) == "table" then view.owned else {} do
			ownedSet[id] = true
		end
		for _, fn in changedHooks do
			task.spawn(fn, view)
		end
	end)
	Remotes.event("LobbyReply").OnClientEvent:Connect(function(action: any, ok: any, reason: any, extra: any)
		for _, fn in replyHooks do
			task.spawn(fn, tostring(action), ok == true, if type(reason) == "string" then reason else nil, extra)
		end
	end)
	Remotes.event("BoardView").OnClientEvent:Connect(function(view: any)
		for _, fn in boardHooks do
			task.spawn(fn, view)
		end
	end)
	Remotes.event("BattlePay").OnClientEvent:Connect(function(pay: any)
		for _, fn in payHooks do
			task.spawn(fn, pay)
		end
	end)
end

-- Words for the server's reasons (LobbyReply).
LobbyState.REASONS = table.freeze({
	gold = "Not enough gold.",
	owned = "You already have it.",
	open = "Open to everyone for now.",
	notForSale = "Not for sale.",
	unknown = "Unknown item.",
	battle = "Not during a battle.",
	loading = "Your regiment's papers are still loading.",
	claimed = "Already collected today. Come back tomorrow.",
	notOwned = "You don't own every piece yet.",
	flagBlocked = "That flag isn't allowed.",
	unitLocked = "That unit is locked.",
	hat = "That hat isn't for this unit.",
	coat = "That coat isn't for this unit.",
	extra = "That kit isn't for this unit.",
	combo = "The sash and the double sash can't be worn together.",
	arms = "That weapon isn't for this unit.",
	colour = "Unknown colour.",
	pattern = "Unknown pattern.",
	emblem = "Unknown emblem.",
	shape = "Something went wrong.",
	unit = "Unknown unit.",
	stat = "Unknown skill.",
	noStar = "No star to place yet.",
	maxed = "That skill has all its stars.",
}) :: { [string]: string }

return LobbyState
