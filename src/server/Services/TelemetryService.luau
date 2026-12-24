--!strict
--[[
	TelemetryService: what happens in the game, for Roblox's own charts (AnalyticsService, Creator
	Dashboard). Off in Studio; every call is in a pcall, and nothing in the game waits for one.
	- Onboarding funnel (Util/Funnel.ONBOARDING): a new player's first steps, up to his second battle. How
	  far he got is kept in his profile, so it goes on when he comes back, and is logged once.
	- step, shop, economy, custom: called by the other services. First order and first volley are watched
	  here (the Player attribute OrdersAccepted, the battle's Volley events).
	- Custom events: "Unit used" (type, mode), "Mode voted", "Load failed" (why), "Idle", "Robux purchase".
	No names, no user ids and nothing a player wrote goes into a custom field.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Funnel = require(ServerScriptService.Server.Util.Funnel)

local TelemetryService = {}

local ON = not RunService:IsStudio()

local services: { [string]: any } = {}
local visits: { [Player]: { id: string, done: number } } = {} -- the shop funnel of the panel open now

local function log(what: string, fn: () -> ())
	if not ON then
		return
	end
	local ok, err = pcall(fn)
	if not ok then
		warn(`[TelemetryService] {what}: {err}`)
	end
end

-- He has reached a step of the onboarding funnel (does nothing if it isn't his next one).
function TelemetryService.step(player: Player, name: string)
	local data = services.DataService.get(player)
	if data == nil or services.DataService.refusal(player) ~= nil then
		return
	end
	local n = Funnel.next(Funnel.ONBOARDING, data.onboarding, name)
	if n == nil then
		return
	end
	services.DataService.note(player, function(d: any)
		d.onboarding = n
	end)
	log("onboarding", function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, n, name)
	end)
end

-- The camp's panels: a new visit each time one opens.
function TelemetryService.shop(player: Player, name: string)
	if name == Funnel.SHOP[1] then
		visits[player] = { id = if ON then HttpService:GenerateGUID(false) else "", done = 0 }
	end
	local visit = visits[player]
	local n = if visit then Funnel.next(Funnel.SHOP, visit.done, name) else nil
	if visit == nil or n == nil then
		return
	end
	visit.done = n
	log("shop", function()
		AnalyticsService:LogFunnelStepEvent(player, "Shop", visit.id, n, name)
	end)
end

-- Gold in (amount above 0) or out. balance: after it.
function TelemetryService.economy(player: Player, amount: number, balance: number, reason: string, item: string?)
	local kind = Funnel.kind(reason)
	if kind == nil then
		return
	end
	log("economy", function()
		AnalyticsService:LogEconomyEvent(
			player,
			if amount > 0 then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
			"Gold",
			math.abs(amount),
			balance,
			kind,
			item or reason
		)
	end)
end

function TelemetryService.custom(player: Player, name: string, fields: { string }?)
	log(name, function()
		local keys = {
			Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
			Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
			Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
		}
		local custom = {}
		for i, value in fields or {} do
			custom[keys[i]] = value
		end
		AnalyticsService:LogCustomEvent(player, name, 1, custom)
	end)
end

-- A player has a regiment in a battle (march out, Play).
function TelemetryService.marchedOut(player: Player, unit: string, mode: string)
	TelemetryService.step(player, "Marched out")
	TelemetryService.step(player, "Second battle") -- (counts once the first one is finished)
	TelemetryService.custom(player, "Unit used", { unit, mode })
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("OrdersAccepted"):Connect(function()
		TelemetryService.step(player, "First order")
	end)
end

function TelemetryService.init(s: { [string]: any })
	services = s
end

function TelemetryService.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		visits[player] = nil
	end)
	services.DataService.onLoaded(function(player: Player)
		TelemetryService.step(player, "Joined")
		if player.Character then
			TelemetryService.step(player, "Camp ready") -- (his body was there before his profile)
		end
	end)
	services.BattleService.onTick(function(state: any)
		for _, e in state.events do
			if e.kind == "Volley" then
				local owner = services.OrderService.ownerOf(e.regiment)
				if owner then
					TelemetryService.step(owner, "First volley")
				end
			end
		end
	end)
end

return TelemetryService
