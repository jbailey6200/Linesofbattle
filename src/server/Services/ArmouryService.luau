--!strict
--[[
	ArmouryService (docs/lobby-panels.md "Packs"): weapons and packs, all on the server. Remote Armoury(action, id, tier),
	answered with LobbyReply ("armoury", ok, reason, { action, id, tier, gold }). Checked in the skill's order: rate, types,
	his profile loaded and writable, in camp, then the rules (Lobby/PackRules, Lobby/Armoury) inside one profile write.
	- open(packId): takes the gold, rolls (PackRules), sends PackOpened(packId, cards). Gold can be bought for Robux, so a
	  pack is a paid random item: refused to players PolicyService says are restricted (or when it can't say).
	- buy(id, tier): one weapon at a set price (Config/Packs DIRECT), only for those players.
	- combine(id, tier): two into one of the next tier. sell(id, tier): one spare copy for gold.
	Weapons never go from player to player.
]]

local PolicyService = game:GetService("PolicyService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Armoury = require(ReplicatedStorage.Shared.Lobby.Armoury)
local PackRules = require(ReplicatedStorage.Shared.Lobby.PackRules)
local Packs = require(ReplicatedStorage.Shared.Config.Packs)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)

local ArmouryService = {}

local services: { [string]: any } = {}
local rng = Random.new()
local allowed: { [Player]: boolean } = {} -- PolicyService has said he may be offered paid random items

-- True until PolicyService says otherwise.
function ArmouryService.restricted(player: Player): boolean
	return allowed[player] ~= true
end

local ASK_TRIES, ASK_WAIT = 4, 5
local function ask(player: Player)
	for try = 1, ASK_TRIES do
		local ok, info = pcall(function(): any
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if player.Parent == nil then
			return
		end
		if ok and type(info) == "table" then
			allowed[player] = info.ArePaidRandomItemsRestricted == false
			services.DataService.push(player)
			return
		end
		task.wait(ASK_WAIT * try)
	end
	warn("[ArmouryService] PolicyService did not answer: no packs are offered to that player.")
end

local function int(a: number, b: number): number
	return rng:NextInteger(a, b)
end

type Done = { ok: boolean, why: string?, gold: number? }
local ACTIONS: { [string]: (Player, string, any) -> Done } = {}

function ACTIONS.open(player: Player, id: string): Done
	if ArmouryService.restricted(player) then
		return { ok = false, why = "restricted" }
	end
	local why = PackRules.refusal(services.DataService.get(player), id)
	if why then
		return { ok = false, why = why }
	end
	local cards: { PackRules.Card }? = nil
	local back: number? = nil
	services.DataService.update(player, function(data: any)
		cards, why, back = PackRules.open(data, id, int)
	end)
	if cards == nil then
		return { ok = false, why = why }
	end
	local pack = Packs.get(id) :: Packs.Pack
	services.EconomyService.note(player, -pack.price, "pack_open", id)
	services.EconomyService.note(player, back or 0, "pack_repeat", id)
	services.ShopService.publishLooks(player) -- (a piece he had been wearing free pieces for)
	Remotes.event("PackOpened"):FireClient(player, id, cards)
	return { ok = true }
end

function ACTIONS.combine(player: Player, id: string, tier: any): Done
	local ok, why = false, nil :: string?
	services.DataService.update(player, function(data: any)
		ok, why = Armoury.combine(data, id, tier)
	end)
	if ok then
		services.ShopService.publishLooks(player)
	end
	return { ok = ok, why = why }
end

function ACTIONS.sell(player: Player, id: string, tier: any): Done
	local why = Armoury.sellRefusal(services.DataService.stock(player), id, tier)
	if why then
		return { ok = false, why = why }
	end
	local gold: number? = nil
	services.DataService.update(player, function(data: any)
		gold, why = Armoury.sell(data, id, tier)
		if gold then
			services.EconomyService.grantInto(data, gold, "weapon_sell")
		end
	end)
	if gold then
		services.EconomyService.note(player, gold, "weapon_sell", id)
	end
	return { ok = gold ~= nil, why = why, gold = gold }
end

function ACTIONS.buy(player: Player, id: string, tier: any): Done
	if not ArmouryService.restricted(player) then
		return { ok = false, why = "packs" }
	end
	local price: number?, why: string? = nil, nil
	services.DataService.update(player, function(data: any)
		price, why = Armoury.buy(data, id, tier)
	end)
	if price then
		services.EconomyService.note(player, -price, "weapon_buy", id)
		services.ShopService.publishLooks(player)
	end
	return { ok = price ~= nil, why = why }
end

local function request(player: Player, action: any, id: any, tier: any)
	if not LobbyRequests.allow(player, "armoury") then
		return
	end
	local act = if type(action) == "string" then ACTIONS[action] else nil
	if act == nil or type(id) ~= "string" or #id > 40 or (tier ~= nil and type(tier) ~= "number") then
		LobbyRequests.reply(player, "armoury", false, "arms")
		return
	end
	local done: Done
	local wait_ = services.DataService.refusal(player)
	if wait_ then
		done = { ok = false, why = wait_ } :: Done
	elseif not services.ShopService.inCamp(player) then
		done = { ok = false, why = "battle" } :: Done
	else
		done = act(player, id, tier)
	end
	LobbyRequests.reply(
		player,
		"armoury",
		done.ok,
		done.why,
		{ action = action, id = id, tier = tier, gold = done.gold }
	)
end

function ArmouryService.init(s: { [string]: any })
	services = s
end

function ArmouryService.start()
	Remotes.event("Armoury").OnServerEvent:Connect(request)
	Players.PlayerAdded:Connect(ask)
	for _, player in Players:GetPlayers() do
		task.spawn(ask, player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		allowed[player] = nil
	end)
end

return ArmouryService
