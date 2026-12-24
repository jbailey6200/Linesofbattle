--!strict
--[[
	RobuxPrices: the live Robux prices of our products (MarketplaceService), asked for all together
	before anything is drawn, once each. get(id) is a number, "loading", or "failed" (the lookup went
	wrong: load again to retry). Never yields its caller.
]]

local MarketplaceService = game:GetService("MarketplaceService")

local RobuxPrices = {}

local prices: { [number]: any } = {}

function RobuxPrices.get(productId: number): any
	return prices[productId] or "loading"
end

-- done: called once every lookup has answered (at once if there was nothing to ask).
function RobuxPrices.load(ids: { number }, done: () -> ())
	local waiting = 0
	for _, id in ids do
		if id > 0 and (prices[id] == nil or prices[id] == "failed") then
			prices[id] = "loading"
			waiting += 1
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(id, Enum.InfoType.Product)
				end)
				local robux = if ok and type(info) == "table" then info.PriceInRobux else nil
				prices[id] = if type(robux) == "number" then robux else "failed"
				waiting -= 1
				if waiting == 0 then
					done()
				end
			end)
		end
	end
end

return RobuxPrices
