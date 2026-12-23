--!strict
--[[
	Receipts (bible 11.6, SE-3, monetization-systems.md "The ProcessReceipt Contract"): the one Robux
	receipt rule, used by PurchaseService's ProcessReceipt. Pure: the session lookup, the grant and the
	save are passed in, so the Lune specs replay receipts.
	1. No loaded, writable profile (the player left, or his load failed): "notProcessed" (Roblox tries
	   again later, also when he rejoins).
	2. The PurchaseId is in purchases.recent: already granted. If that grant is written, "granted";
	   if it is still waiting to be written, write now and answer by the result.
	3. Unknown product: "notProcessed" (logged; never granted, never "granted").
	4. Grant into the profile, record the PurchaseId, write at once: "granted" only once written.
	A purchase is never granted twice: the PurchaseId is recorded in the same profile, in the same
	write, as what it bought.
]]

export type Deps = {
	session: (userId: number) -> any?, -- SessionStore session (active, readOnly, data, unsaved)
	grant: (data: any, productId: number) -> boolean, -- false: not a product we sell
	save: (session: any) -> boolean,
	now: () -> number,
	keep: number, -- receipts kept per profile
	trim: (map: { [string]: number }, keep: number) -> (),
	log: (line: string) -> (),
}

export type Receipt = {
	PlayerId: number,
	ProductId: number,
	PurchaseId: string,
	CurrencySpent: number?,
	PlaceIdWherePurchased: number?,
}

local Receipts = {}

function Receipts.process(receipt: Receipt, deps: Deps): "granted" | "notProcessed"
	if type(receipt) ~= "table" or type(receipt.PurchaseId) ~= "string" or type(receipt.PlayerId) ~= "number" then
		return "notProcessed"
	end
	local session = deps.session(receipt.PlayerId)
	if session == nil or session.readOnly or not session.active then
		return "notProcessed"
	end
	local data = session.data
	local id = receipt.PurchaseId
	if data.purchases.recent[id] ~= nil then
		if session.unsaved[id] then
			if deps.save(session) then
				session.unsaved[id] = nil
				return "granted"
			end
			return "notProcessed"
		end
		return "granted"
	end
	if not deps.grant(data, receipt.ProductId) then
		deps.log(`[Receipt] unknown product {receipt.ProductId} for {receipt.PlayerId} ({id}): not granted`)
		return "notProcessed"
	end
	data.purchases.recent[id] = deps.now()
	data.purchases.count += 1
	deps.trim(data.purchases.recent, deps.keep)
	session.unsaved[id] = true
	deps.log(
		`[Receipt] Player={receipt.PlayerId} Product={receipt.ProductId} PurchaseId={id} Robux={receipt.CurrencySpent or 0} Place={receipt.PlaceIdWherePurchased or 0}`
	)
	if deps.save(session) then
		session.unsaved[id] = nil
		return "granted"
	end
	return "notProcessed"
end

return Receipts
