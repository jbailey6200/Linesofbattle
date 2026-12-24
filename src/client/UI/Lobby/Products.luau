--!strict
--[[
	Products: a catalog item's Robux price and its purchase prompt, for the regiment window (docs/lobby-panels.md
	"Regiment window"). The product ids are Config/Economy ITEM_PRODUCTS; while an id is 0 there is no price and
	so no button. Prices are read live from Roblox, never written down. The server grants the item (PurchaseService).
	- Products.price(itemId): the price, or nil while there is none (asks Roblox once; changed fires when it's here).
	- Products.prompt(itemId): Roblox's own purchase window; false if it was turned down a moment ago.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)

local Products = {}

local prices: { [number]: number } = {}
local asked: { [number]: boolean } = {}
local declinedAt: { [number]: number } = {}
local lastPrompt = -math.huge
local hooks: { () -> () } = {}
local listening = false

local function product(itemId: string): number
	return Economy.ITEM_PRODUCTS[itemId] or 0
end

function Products.changed(fn: () -> ())
	table.insert(hooks, fn)
end

function Products.price(itemId: string): number?
	local id = product(itemId)
	if id <= 0 then
		return nil
	end
	if prices[id] == nil and not asked[id] then
		asked[id] = true
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(id, Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
				prices[id] = info.PriceInRobux
				for _, fn in hooks do
					task.spawn(fn)
				end
			else
				asked[id] = nil -- asked again the next time it is shown
			end
		end)
	end
	return prices[id]
end

function Products.prompt(itemId: string): boolean
	local id = product(itemId)
	if id <= 0 or os.clock() - lastPrompt < 2 then
		return false
	end
	if os.clock() - (declinedAt[id] or -math.huge) < Economy.PROMPT_COOLDOWN then
		return false
	end
	if not listening then
		listening = true
		MarketplaceService.PromptProductPurchaseFinished:Connect(function(_, productId: number, bought: boolean)
			if not bought then
				declinedAt[productId] = os.clock()
			end
		end)
	end
	lastPrompt = os.clock()
	MarketplaceService:PromptProductPurchase(Players.LocalPlayer, id)
	return true
end

return Products
