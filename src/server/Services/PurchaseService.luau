--!strict
--[[
	PurchaseService (bible 11.6, SE-3, docs/lobby-panels.md "Shop"): Robux. The one ProcessReceipt
	handler, set in init() before any player can buy, follows Util/Receipts: grant into the profile,
	record the PurchaseId in the same profile, write it, and only then answer PurchaseGranted. A
	PurchaseId already recorded is never granted again.
	Products come from Config/Economy: GOLD_PACKS (gold), ITEM_PRODUCTS (an item, e.g. a unit unlock) and
	BUNDLES (several items). What he already owned of it comes back as its gold price (Shop.grantPaid).
	On a stand-in or read-only profile a receipt is refused (Receipts), and Roblox sends it again later;
	ProfileView.readOnly tells the client to show no Robux button then.
	Every product id there is 0 (unset) for now, so nothing can be bought and the client hides every
	Robux button. Do NOT create products on Roblox: Jeremy does that or says yes first.
	The client prompts (MarketplaceService:PromptProductPurchase) only from the shop, on a tap; prices
	are read live there (GetProductInfo).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local Profile = require(ReplicatedStorage.Shared.Lobby.Profile)
local Shop = require(ReplicatedStorage.Shared.Lobby.Shop)
local Receipts = require(ServerScriptService.Server.Util.Receipts)

local PurchaseService = {}

local services: { [string]: any } = {}

local function idOf(productId: number): string?
	for itemId, id in Lobby.ITEM_PRODUCTS do
		if id == productId then
			return itemId
		end
	end
	for _, b in Lobby.BUNDLES do
		if b.productId == productId then
			return b.id
		end
	end
	return nil
end

-- What a product gives, into a profile's data. False: not one of ours. note(gold, reason, what) hears
-- how much gold came with it.
local function grant(data: any, productId: number, note: (number, string, string) -> ()): boolean
	if type(productId) ~= "number" or productId <= 0 then
		return false
	end
	for _, pack in Lobby.GOLD_PACKS do
		if pack.productId == productId then
			note(pack.gold, "robux_pack", pack.key)
			return services.EconomyService.grantInto(data, pack.gold, "robux_pack")
		end
	end
	local id = idOf(productId)
	local gold = if id then Shop.grantPaid(data, id) else nil
	if id == nil or gold == nil then
		return false
	end
	if gold > 0 then
		services.EconomyService.grantInto(data, gold, "robux_repeat")
	end
	note(gold, "robux_repeat", id)
	return true
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local got: { gold: number, reason: string, what: string }? = nil
	local ok, result = pcall(Receipts.process, receipt, {
		session = function(userId: number): any?
			return services.DataService.sessionByUserId(userId)
		end,
		grant = function(data: any, productId: number): boolean
			return grant(data, productId, function(gold: number, reason: string, what: string)
				got = { gold = gold, reason = reason, what = what }
			end)
		end,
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
			local g = got :: { gold: number, reason: string, what: string }? -- (nil: a receipt seen before)
			if g then
				services.EconomyService.note(player, g.gold, g.reason, g.what)
				services.TelemetryService.custom(player, "Robux purchase", { g.what })
			end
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
