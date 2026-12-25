--!strict
--[[
	ShopService (docs/lobby-panels.md "Shop", "Unit designer"; bible 9B.5): buying with gold, saving a
	regiment's look, picking the unit type. Every request is checked here, in the skill's order:
	rate (Util/LobbyRequests), types, known ids, ownership, state (in camp), then the server does it.
	- ShopBuy(itemId): Lobby/Shop.buy on the profile (gold and ownership checked there). A bundle's id too.
	- SetLook(unit, look): Looks/LookRules.validate (known ids, owned or free, allowed for that unit,
	  flag not blocked), then stored per unit type.
	- SetUnit(unit): the unit type taken to battle (open: free, owned, ALL_UNITS_OPEN, or a trial left).
	- Trials: Economy.TRIALS free battles with each locked type. MatchService calls marchedOut when a
	  player gets his regiment; that uses one, and the type stays his until that battle ends.
	What counts as owned is DataService.owned everywhere (a tester has it all, Util/Tester).
	"In camp": the Player attribute InCamp if anything sets it; else, with the field camp on
	(Workspace LobbyOn), not commanding a regiment (no RegimentId); else anything but MatchState
	"Battle". Nothing is sold or changed in a battle.

	For the round loop and the renderers:
	- ShopService.unitOf(player) -> "Line" | "Light" | "Cavalry": the unit type he chose.
	- ShopService.lookFor(userId, unit) -> look?: his saved look (Lobby/Wardrobe: only what he owns now) for that unit type (ReplicationService
	  puts it in the battle roster, so every client dresses his regiment the same).
	- The Player attributes Looks (JSON of his three looks) and UnitType, for the soldier and flag
	  outside his tent.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Shop = require(ReplicatedStorage.Shared.Lobby.Shop)
local Wardrobe = require(ReplicatedStorage.Shared.Lobby.Wardrobe)
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)

local ShopService = {}

local services: { [string]: any } = {}
local trialNow: { [Player]: { unit: string, round: number } } = {} -- the battle a trial was used on

function ShopService.inCamp(player: Player): boolean
	local flag = player:GetAttribute("InCamp")
	if type(flag) == "boolean" then
		return flag
	end
	if Workspace:GetAttribute("LobbyOn") == true then
		return player:GetAttribute("RegimentId") == nil
	end
	return Workspace:GetAttribute("MatchState") ~= "Battle"
end

local function onTrial(player: Player, unit: string): boolean
	local t = trialNow[player]
	return t ~= nil
		and t.unit == unit
		and t.round == services.MatchService.round()
		and services.MatchService.getState() == "Battle"
end

local function mayUse(player: Player, data: any, unit: string): boolean
	return Shop.unitWay(services.DataService.owned(player), data.trials, unit) ~= nil or onTrial(player, unit)
end

-- The unit type he takes to battle: the one he picked, or line infantry when that is locked again.
function ShopService.unitOf(player: Player): string
	local data = services.DataService.get(player)
	return if data and mayUse(player, data, data.unit) then data.unit else "Line"
end

-- He has just got a regiment of this type in a battle: a locked one uses up a free battle (once a battle).
function ShopService.marchedOut(player: Player, unit: string)
	local data = services.DataService.get(player)
	if data == nil or onTrial(player, unit) then
		return
	end
	if Shop.unitWay(services.DataService.owned(player), data.trials, unit) == "trial" then
		trialNow[player] = { unit = unit, round = services.MatchService.round() }
		services.DataService.update(player, function(d: any)
			d.trials[Catalog.UNITS[unit].item :: string] -= 1
		end)
	end
end

function ShopService.lookFor(userId: number, unit: string): LookRules.Look?
	local player = Players:GetPlayerByUserId(userId)
	local data = player and services.DataService.get(player)
	if data == nil or not Catalog.isUnit(unit) then
		return nil
	end
	return Wardrobe.wearable(
		data.looks[unit],
		unit,
		services.DataService.owned(player :: Player),
		Wardrobe.stars(data.regiments, unit),
		services.DataService.stock(player :: Player)
	)
end

-- What his regiment of this type takes to battle: Config/Arms ids by slot, and each one's tier.
function ShopService.armsFor(player: Player, unit: string): ({ [string]: string }?, { [string]: number }?)
	local look = ShopService.lookFor(player.UserId, unit)
	if look == nil then
		return nil, nil
	end
	return table.clone(look.arms), table.clone(look.tiers)
end

function ShopService.publishLooks(player: Player)
	local data = services.DataService.get(player)
	if data then
		player:SetAttribute(
			"Looks",
			HttpService:JSONEncode(
				Wardrobe.all(
					data.looks,
					services.DataService.owned(player),
					data.regiments,
					services.DataService.stock(player)
				)
			)
		)
	end
end

-- Is this unit type his to use (owned, open, or a free battle left)?
function ShopService.unitOpen(player: Player, unit: string): boolean
	local data = services.DataService.get(player)
	return data ~= nil and mayUse(player, data, unit)
end

local function buy(player: Player, itemId: any)
	if not LobbyRequests.allow(player, "buy") then
		return
	end
	local id = if type(itemId) == "string" and #itemId <= 40 then itemId else ""
	services.TelemetryService.shop(player, "Pressed buy")
	local data = services.DataService.get(player)
	local wait_ = services.DataService.refusal(player)
	if data == nil or wait_ then
		LobbyRequests.reply(player, "buy", false, wait_ or "loading", id)
		return
	end
	if not ShopService.inCamp(player) then
		LobbyRequests.reply(player, "buy", false, "battle", id)
		return
	end
	local _, reason = Shop.check({ gold = data.gold, owned = services.DataService.owned(player) }, id)
	if reason then
		LobbyRequests.reply(player, "buy", false, reason, id)
		return
	end
	local ok, why, price = false, nil :: string?, nil :: number?
	services.DataService.update(player, function(d: any)
		ok, why, price = Shop.buy(d, id)
	end)
	if ok then
		services.EconomyService.note(player, -(price or 0), "shop_buy", id)
		services.TelemetryService.shop(player, "Bought")
		ShopService.publishLooks(player) -- (a piece he had been wearing free pieces for)
	end
	LobbyRequests.reply(player, "buy", ok, why, id)
end

local function setLook(player: Player, unit: any, raw: any)
	if not LobbyRequests.allow(player, "look") then
		return
	end
	local data = services.DataService.get(player)
	local wait_ = services.DataService.refusal(player)
	if data == nil or wait_ then
		LobbyRequests.reply(player, "look", false, wait_ or "loading")
		return
	end
	if not ShopService.inCamp(player) then
		LobbyRequests.reply(player, "look", false, "battle")
		return
	end
	if not Catalog.isUnit(unit) then
		LobbyRequests.reply(player, "look", false, "unit")
		return
	end
	-- (A unit he still has free battles with can be dressed too.)
	local owned = services.DataService.owned(player)
	local look, why = LookRules.validate(
		raw,
		unit,
		owned,
		if mayUse(player, data, unit) then true else nil,
		Wardrobe.stars(data.regiments, unit),
		services.DataService.stock(player)
	)
	if look == nil then
		LobbyRequests.reply(player, "look", false, why, unit)
		return
	end
	services.DataService.update(player, function(d: any)
		d.looks[unit] = look
	end)
	ShopService.publishLooks(player)
	LobbyRequests.reply(player, "look", true, nil, unit)
end

local function setUnit(player: Player, unit: any)
	if not LobbyRequests.allow(player, "unit") then
		return
	end
	local data = services.DataService.get(player)
	local wait_ = services.DataService.refusal(player)
	if data == nil or wait_ or not Catalog.isUnit(unit) then
		LobbyRequests.reply(player, "unit", false, if data == nil or wait_ then wait_ or "loading" else "unit")
		return
	end
	if not mayUse(player, data, unit) then
		LobbyRequests.reply(player, "unit", false, "unitLocked", unit)
		return
	end
	if not ShopService.inCamp(player) then
		LobbyRequests.reply(player, "unit", false, "battle", unit)
		return
	end
	services.DataService.update(player, function(d: any)
		d.unit = unit
	end)
	LobbyRequests.reply(player, "unit", true, nil, unit)
end

function ShopService.init(s: { [string]: any })
	services = s
end

function ShopService.start()
	Remotes.event("ShopBuy").OnServerEvent:Connect(buy)
	Remotes.event("SetLook").OnServerEvent:Connect(setLook)
	Remotes.event("SetUnit").OnServerEvent:Connect(setUnit)
	services.DataService.onLoaded(function(player: Player)
		ShopService.publishLooks(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		trialNow[player] = nil
	end)
	services.ReplicationService.setLookProvider(ShopService.lookFor)
end

return ShopService
