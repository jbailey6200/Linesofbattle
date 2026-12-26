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
local Armoury = require(ReplicatedStorage.Shared.Lobby.Armoury)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Strings = require(ReplicatedStorage.Shared.Strings)

local LobbyState = {}

local current: { [string]: any }? = nil
local ownedSet: { [string]: boolean } = {}
local changedHooks: { (any) -> () } = {}
local replyHooks: { (string, boolean, string?, any) -> () } = {}
local boardHooks: { (any) -> () } = {}
local payHooks: { (any) -> () } = {}
local packHooks: { (string, { any }) -> () } = {}
local fresh: { [string]: boolean } = {} -- weapons out of a pack not looked at yet: a red "!" in the Arms tab
local seen: { [string]: boolean } = {} -- earned finishes looked at, guides shown (Lobby/Seen; the server keeps both)
local looked: { [string]: boolean } = {} -- told the server this visit: an older view on its way doesn't bring it back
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
	return LobbyState.tester() or LookRules.owns(ownedSet, id, if current then current.allOpen else nil)
end

function LobbyState.allOpen(): boolean
	return current ~= nil and current.allOpen == true
end

-- A test account: everything is his for nothing (the server's word).
function LobbyState.tester(): boolean
	return current ~= nil and current.tester == true
end

-- His save hasn't loaded (yet): what he does now isn't kept, and nothing can be bought.
function LobbyState.readOnly(): boolean
	return current ~= nil and (current.readOnly == true or current.loading == true)
end

function LobbyState.trials(): any
	return if current then current.trials else nil
end

-- His weapons and which regiments carry them (Lobby/Armoury).
function LobbyState.stock(): Armoury.Stock
	local view = current
	return {
		armoury = if view and type(view.armoury) == "table" then view.armoury :: any else {},
		looks = if view and type(view.looks) == "table" then view.looks :: any else {},
		all = LobbyState.tester(),
	}
end

-- Packs in a row with nothing Fine or better, by pack id.
function LobbyState.pity(): any
	return if current then current.pity else nil
end

-- Packs can't be offered to him (PolicyService, on the server).
function LobbyState.restricted(): boolean
	return current ~= nil and current.restricted == true
end

function LobbyState.fresh(): { [string]: boolean }
	return fresh
end

function LobbyState.seen(): { [string]: boolean }
	return seen
end

-- He has looked at these: kept in his profile, so no "!" or guide comes back for them.
function LobbyState.look(ids: { string })
	local new: { string } = {}
	for _, id in ids do
		if fresh[id] or not seen[id] then
			table.insert(new, id)
		end
		fresh[id], seen[id], looked[id] = nil, true, true
	end
	if #new > 0 then
		Remotes.event("Seen"):FireServer(new)
	end
end

-- His campaign record (Campaign/CampaignRules).
function LobbyState.campaigns(): any
	return if current then current.campaigns else nil
end

function LobbyState.opened(fn: (packId: string, cards: { any }) -> ())
	table.insert(packHooks, fn)
end

-- "open" a pack, or "combine", "sell", "buy" a weapon of a tier.
function LobbyState.armoury(action: string, id: string, tier: number?)
	Remotes.event("Armoury"):FireServer(action, id, tier)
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
		for id in if type(view.fresh) == "table" then view.fresh else {} do
			if not looked[id] then
				fresh[id] = true
			end
		end
		for id in if type(view.seen) == "table" then view.seen else {} do
			seen[id] = true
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
	Remotes.event("PackOpened").OnClientEvent:Connect(function(packId: any, cards: any)
		if type(packId) ~= "string" or type(cards) ~= "table" then
			return
		end
		for _, c in cards do
			if c.tier then
				fresh[c.id], looked[c.id] = true, nil
			end
		end
		for _, fn in packHooks do
			task.spawn(fn, packId, cards)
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

-- Words for the server's reasons (LobbyReply): Strings.Reply. A reason we have no words for still says
-- something.
LobbyState.REASONS = (Strings :: any).Reply :: { [string]: string }

function LobbyState.reason(code: string?): string
	return LobbyState.REASONS[code or "other"] or LobbyState.REASONS.other
end

return LobbyState
