--!strict
--[[
	PurchaseService (bible 11.6, SE-3, docs/lobby-panels.md "Shop"): Robux. The one ProcessReceipt
	handler, set in init() before any player can buy, follows Util/Receipts: grant into the profile,
	record the PurchaseId in the same profile, write it, and only then answer PurchaseGranted. A
	PurchaseId already recorded is never granted again.
	Products come from Config/Economy: GOLD_PACKS (gold) and ITEM_PRODUCTS (an item, e.g. a unit unlock).
	Every product id there is 0 (unset) for now, so nothing can be bought and the client hides every
	Robux button. Do NOT create products on Roblox: Jeremy does that or says yes first.
	The client prompts (MarketplaceService:PromptProductPurchase) only from the shop, on a tap; prices
	are read live there (GetProductInfo).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local Profile = require(ReplicatedStorage.Shared.Lobby.Profile)
local Receipts = require(ServerScriptService.Server.Util.Receipts)

local PurchaseService = {}

local services: { [string]: any } = {}

-- What a product gives, into a profile's data. False: not one of ours.
local function grant(data: any, productId: number): boolean
	if type(productId) ~= "number" or productId <= 0 then
		return false
	end
	for _, pack in Lobby.GOLD_PACKS do
		if pack.productId == productId then
			return services.EconomyService.grantInto(data, pack.gold, "robux_pack")
		end
	end
	for itemId, id in Lobby.ITEM_PRODUCTS do
		if id == productId and Catalog.get(itemId) then
			data.owned[itemId] = true
			return true
		end
	end
	return false
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local ok, result = pcall(Receipts.process, receipt, {
		session = function(userId: number): any?
			return services.DataService.sessionByUserId(userId)
		end,
		grant = grant,
		save = function(session: any): boolean
			return services.DataService.saveNow(session)
		end,
		now = function(): number
			return os.time()
		end,
		keep = Lobby.SAVE.keepReceipts,
		trim = Profile.trim,
		log = function(line: string)
			print(line)
		end,
	})
	if ok and result == "granted" then
		local player = game:GetService("Players"):GetPlayerByUserId(receipt.PlayerId)
		if player then
			services.DataService.push(player)
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if not ok then
		warn(`[PurchaseService] receipt failed: {result}`)
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

function PurchaseService.init(s: { [string]: any })
	services = s
	MarketplaceService.ProcessReceipt = processReceipt
end

function PurchaseService.start() end

return PurchaseService
