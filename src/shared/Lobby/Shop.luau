--!strict
--[[
	Shop (docs/lobby-panels.md "Shop"): the gold-buying rule, the same on the server (ShopService, the
	only place that buys) and in the panel (what a button says). Pure (Lune and Roblox).
	Checks in order: the item exists and is sold, it isn't already owned (or open), the gold is there.
	Gold can never go below 0: `buy` spends only after every check passes.
]]

local Catalog = require("../Config/Catalog")
local LookRules = require("../Looks/LookRules")

local Shop = {}

-- (price, nil) if this profile may buy the item now, else (nil, reason):
-- "unknown", "notForSale", "open" (a unit open to all while ALL_UNITS_OPEN), "owned", "gold".
function Shop.check(data: any, itemId: any, allOpen: boolean?): (number?, string?)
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
	data.gold -= price
	data.owned[itemId] = true
	return true, nil, price
end

return Shop
