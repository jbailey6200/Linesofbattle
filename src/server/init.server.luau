--!strict
--[[
	Server bootstrap (bible 4.1).
	Requires every service in boot order, calls init(services) on all of them, then start() on all of them.
	init() only wires references and never yields. MatchService is last so the server loop starts last.
]]

local BOOT_ORDER: { string } = {
	"DataService",
	"EconomyService",
	"PurchaseService", -- sets ProcessReceipt in init(), before any player can buy
	"ProgressionService",
	"ShopService",
	"ArmouryService",
	"LeaderboardService",
	"SocialService",
	"TelemetryService",
	"ReplicationService",
	"MapService",
	"AIService",
	"OfficerService",
	"OrderService",
	"BattleService",
	"TutorialService",
	"LobbyService", -- the field camp (Take and Hold), before MatchService starts its loop
	"CampaignService", -- campaign battles (Config/Campaigns), a pause in the camp's loop
	"MatchService",
}

local servicesFolder = script:FindFirstChild("Services")
assert(servicesFolder, "Server bootstrap: Services folder is missing")

local services: { [string]: any } = {}
for _, name in BOOT_ORDER do
	local moduleScript = servicesFolder:FindFirstChild(name)
	assert(moduleScript and moduleScript:IsA("ModuleScript"), `Server bootstrap: missing service {name}`)
	services[name] = (require :: any)(moduleScript)
end

for _, name in BOOT_ORDER do
	services[name].init(services)
end

for _, name in BOOT_ORDER do
	services[name].start()
end
