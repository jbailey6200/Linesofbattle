--!strict
--[[
	Shop (docs/lobby-panels.md "Shop"): the gold-buying rule, the same on the server (ShopService, the
	only place that buys) and in the panel (what a button says). Pure (Lune and Roblox).
	Checks in order: the item exists and is sold, it isn't already owned (or open), the gold is there.
	Gold can never go below 0: `buy` spends only after every check passes.
	data is a profile, or anything with its `gold` and `owned` (the panel passes its view's; the server
	adds what a tester has, Util/Tester). A bundle id (Config/Economy BUNDLES) works wherever an item id does.
]]

local Catalog = require("../Config/Catalog")
local Lobby = require("../Config/Economy")
local LookRules = require("../Looks/LookRules")

local Shop = {}

-- How a player may take a unit type to battle: "open" (free, owned, or open to all), "trial" (a free
-- battle left), or nil (locked).
function Shop.unitWay(owned: any, trials: any, unit: string): ("open" | "trial")?
	if LookRules.unitOpen(owned, unit) then
		return "open"
	end
	local def = Catalog.UNITS[unit]
	local n = if def and def.item and type(trials) == "table" then trials[def.item] else nil
	return if type(n) == "number" and n > 0 then "trial" else nil
end

function Shop.bundle(id: any): Lobby.Bundle?
	for _, b in Lobby.BUNDLES do
		if b.id == id then
			return b
		end
	end
	return nil
end

-- What a bundle's items cost one by one.
function Shop.bundleSum(b: Lobby.Bundle): number
	local sum = 0
	for _, id in b.items do
		local item = Catalog.get(id)
		sum += if item then item.price else 0
	end
	return sum
end

--[[
	What a bundle costs this player now: its price, less the share of it he already owns (each item
	weighs what it costs alone), down to a whole ten. Returns (price, reason, missing item ids):
	- price, nil: he can buy it.
	- price, "gold": this is the price, but he hasn't the gold.
	- nil, "owned" (he has every item) or "unknown".
]]
function Shop.bundlePrice(data: any, id: any): (number?, string?, { string })
	local b = Shop.bundle(id)
	if b == nil then
		return nil, "unknown", {}
	end
	local missing: { string } = {}
	local left = 0
	for _, itemId in b.items do
		if not LookRules.owns(data.owned, itemId) then
			local item = Catalog.get(itemId)
			table.insert(missing, itemId)
			left += if item then item.price else 0
		end
	end
	if #missing == 0 then
		return nil, "owned", missing
	end
	local price = b.price
	if #missing < #b.items then
		price = math.max(10, math.floor(b.price * left / Shop.bundleSum(b) / 10) * 10)
	end
	if type(data.gold) ~= "number" or data.gold < price then
		return price, "gold", missing
	end
	return price, nil, missing
end

-- (price, nil) if this profile may buy the item now, else (nil, reason):
-- "unknown", "notForSale", "open" (a unit open to all while ALL_UNITS_OPEN), "owned", "gold".
function Shop.check(data: any, itemId: any, allOpen: boolean?): (number?, string?)
	if Shop.bundle(itemId) then
		local price, reason = Shop.bundlePrice(data, itemId)
		return if reason then nil else price, reason
	end
	local item = Catalog.get(itemId)
	if item == nil then
		return nil, "unknown"
	end
	if not item.shop or item.free or item.price <= 0 then
		return nil, "notForSale"
	end
	if data.owned[item.id] == true then
		return nil, "owned"
	end
	if item.kind == "unit" and LookRules.owns(nil, item.id, allOpen) then
		return nil, "open"
	end
	if type(data.gold) ~= "number" or data.gold < item.price then
		return nil, "gold"
	end
	return item.price, nil
end

-- Buys it: takes the gold and adds the item. Returns (ok, reason, price).
function Shop.buy(data: any, itemId: any, allOpen: boolean?): (boolean, string?, number?)
	local price, reason = Shop.check(data, itemId, allOpen)
	if price == nil then
		return false, reason, nil
	end
	local _, _, missing = Shop.bundlePrice(data, itemId)
	data.gold -= price
	for _, id in if Shop.bundle(itemId) then missing else { itemId } do
		data.owned[id] = true
	end
	return true, nil, price
end

--[[
	Paid for with Robux (PurchaseService): gives an item, or a bundle's missing items. Returns the gold to
	give for what he already owned (an item's price; the owned share of a bundle's price), so a second
	purchase is never for nothing. nil: not one of ours.
]]
function Shop.grantPaid(data: any, id: string): number?
	local b = Shop.bundle(id)
	if b then
		local price, _, missing = Shop.bundlePrice(data, id)
		for _, itemId in missing do
			data.owned[itemId] = true
		end
		return b.price - (price or 0)
	end
	local item = Catalog.get(id)
	if item == nil or item.free then
		return nil
	end
	if data.owned[id] == true then
		return item.price
	end
	data.owned[id] = true
	return 0
end

return Shop
