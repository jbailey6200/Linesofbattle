--!strict
--[[
	EconomyService (bible 4.2, SE-2): the only writer of gold. Every grant and spend runs here on the
	server with a reason code (Util/Reasons); the client only ever shows the number (the player's Gold
	attribute and ProfileView). Gold is a whole number and never goes below 0. Each move is also told to
	TelemetryService (note), so Roblox's economy charts show where gold comes from and where it goes.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local Reasons = require(ServerScriptService.Server.Util.Reasons)

local EconomyService = {}

local services: { [string]: any } = {}

local function amountOk(amount: any): boolean
	return type(amount) == "number"
		and amount == amount
		and amount > 0
		and amount == math.floor(amount)
		and amount < 1e9
end

-- Counts a move that is already in his profile (amount below 0: spent), with the item it went on.
function EconomyService.note(player: Player, amount: number, reason: string, item: string?)
	if amount ~= 0 and services.DataService.refusal(player) == nil then
		services.TelemetryService.economy(player, amount, services.DataService.get(player).gold, reason, item)
	end
end

-- Adds gold. Returns false if the amount or reason is bad or the profile isn't loaded.
function EconomyService.grant(player: Player, amount: number, reason: string): boolean
	if not amountOk(amount) or not Reasons.valid(reason) then
		return false
	end
	local ok = services.DataService.update(player, function(data: any)
		data.gold += amount
	end)
	EconomyService.note(player, amount, reason)
	return ok
end

-- Takes gold if there is enough. Returns true if taken.
function EconomyService.spend(player: Player, amount: number, reason: string): boolean
	if not amountOk(amount) or not Reasons.valid(reason) then
		return false
	end
	local data = services.DataService.get(player)
	if data == nil or data.gold < amount then
		return false
	end
	local ok = services.DataService.update(player, function(d: any)
		d.gold -= amount
	end)
	EconomyService.note(player, -amount, reason)
	return ok
end

-- Inside a profile write already under way (receipts, the shop's buy): the same checks, on data.
function EconomyService.grantInto(data: any, amount: number, reason: string): boolean
	if not amountOk(amount) or not Reasons.valid(reason) then
		return false
	end
	data.gold += amount
	return true
end

function EconomyService.init(s: { [string]: any })
	services = s
end

function EconomyService.start()
	-- (The starter gold is in the profile when it is made: Lobby/Profile.fresh.)
	services.DataService.onLoaded(function(player: Player)
		local s = services.DataService.session(player)
		if s and s.fresh then
			s.fresh = false
			EconomyService.note(player, s.data.gold, "starter")
		end
	end)
end

return EconomyService
