--!strict
--[[
	PurchaseService
	ProcessReceipt (single owner), game passes, subscriptions, ads. Sets ProcessReceipt in init().

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local PurchaseService = {}

function PurchaseService.init(_services: { [string]: any }) end

function PurchaseService.start() end

return PurchaseService
