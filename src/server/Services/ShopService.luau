--!strict
--[[
	ShopService (docs/lobby-panels.md "Shop", "Unit designer"; bible 9B.5): buying with gold, saving a
	regiment's look, picking the unit type. Every request is checked here, in the skill's order:
	rate (Util/LobbyRequests), types, known ids, ownership, state (in camp), then the server does it.
	- ShopBuy(itemId): Lobby/Shop.buy on the profile (gold and ownership checked there).
	- SetLook(unit, look): Looks/LookRules.validate (known ids, owned or free, allowed for that unit,
	  flag not blocked), then stored per unit type.
	- SetUnit(unit): the unit type taken to battle (open: free, owned, or ALL_UNITS_OPEN).
	"In camp": the Player attribute InCamp if anything sets it; else, with the field camp on
	(Workspace LobbyOn), not commanding a regiment (no RegimentId); else anything but MatchState
	"Battle". Nothing is sold or changed in a battle.

	For the round loop and the renderers:
	- ShopService.unitOf(player) -> "Line" | "Light" | "Cavalry": the unit type he chose.
	- ShopService.lookFor(userId, unit) -> look?: his saved look for that unit type (ReplicationService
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
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)

local ShopService = {}

local services: { [string]: any } = {}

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

function ShopService.unitOf(player: Player): string
	local data = services.DataService.get(player)
	return if data then data.unit else "Line"
end

function ShopService.lookFor(userId: number, unit: string): LookRules.Look?
	local player = Players:GetPlayerByUserId(userId)
	local data = player and services.DataService.get(player)
	if data == nil or not Catalog.isUnit(unit) then
		return nil
	end
	return data.looks[unit]
end

local function publishLooks(player: Player)
	local data = services.DataService.get(player)
	if data then
		player:SetAttribute("Looks", HttpService:JSONEncode(data.looks))
	end
end

local function buy(player: Player, itemId: any)
	if not LobbyRequests.allow(player, "buy") then
		return
	end
	local id = if type(itemId) == "string" and #itemId <= 40 then itemId else ""
	local data = services.DataService.get(player)
	if data == nil then
		LobbyRequests.reply(player, "buy", false, "loading", id)
		return
	end
	if not ShopService.inCamp(player) then
		LobbyRequests.reply(player, "buy", false, "battle", id)
		return
	end
	local _, reason = Shop.check(data, id)
	if reason then
		LobbyRequests.reply(player, "buy", false, reason, id)
		return
	end
	local ok, why = false, nil :: string?
	services.DataService.update(player, function(d: any)
		ok, why = Shop.buy(d, id)
	end)
	LobbyRequests.reply(player, "buy", ok, why, id)
end

local function setLook(player: Player, unit: any, raw: any)
	if not LobbyRequests.allow(player, "look") then
		return
	end
	local data = services.DataService.get(player)
	if data == nil then
		LobbyRequests.reply(player, "look", false, "loading")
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
	local look, why = LookRules.validate(raw, unit, data.owned)
	if look == nil then
		LobbyRequests.reply(player, "look", false, why, unit)
		return
	end
	services.DataService.update(player, function(d: any)
		d.looks[unit] = look
	end)
	publishLooks(player)
	LobbyRequests.reply(player, "look", true, nil, unit)
end

local function setUnit(player: Player, unit: any)
	if not LobbyRequests.allow(player, "unit") then
		return
	end
	local data = services.DataService.get(player)
	if data == nil or not Catalog.isUnit(unit) then
		LobbyRequests.reply(player, "unit", false, if data then "unit" else "loading")
		return
	end
	if not LookRules.unitOpen(data.owned, unit) then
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
		publishLooks(player)
	end)
	services.ReplicationService.setLookProvider(ShopService.lookFor)
end

return ShopService
