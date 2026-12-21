--!strict
--[[
	Order check (M1 task 1.5). Test harness only, built into tools/netcheck's place.
	  game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "OrderCheck")
	Each client presses context-bar orders through the real InputController and Order remote, checks
	its bar (8 buttons, at least 56 px tall, visible), and one floods 30 orders in a second. After
	tick 150 the server checks: distinct regiments per player, orders applied to the right regiment
	only, the flood capped by the rate limiter, and a bad formation refused.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "OrderCheck" then
	return
end

-- Start the fighting after a 3 s Deploy, as before the match loop existed.
require(game:GetService("ServerScriptService").Server.Services.MatchService).setTimers(3, 15 * 60, 20)

local BattleService = require(game:GetService("ServerScriptService").Server.Services.BattleService)

local report = Instance.new("RemoteEvent")
report.Name = "OrderCheckReport"
report.Parent = ReplicatedStorage

local clientReports: { [Player]: { [string]: any } } = {}
report.OnServerEvent:Connect(function(player: Player, data: any)
	clientReports[player] = data
end)

local deadline = os.clock() + 120
local function done(): boolean
	local n = 0
	for _ in clientReports do
		n += 1
	end
	local state = BattleService.current()
	return n >= 2 and state ~= nil and state.tick >= 150
end
while os.clock() < deadline and not done() do
	task.wait(0.5)
end

local lines: { string } = {}
local now = BattleService.current()
table.insert(lines, `regiment 2 now {now and now.regiments[2].moraleState}`)
local passed = true
local function expect(cond: boolean, what: string)
	if not cond then
		passed = false
		table.insert(lines, "FAILED " .. what)
	end
end

local state = BattleService.current()
local r1 = state and state.regiments[1]
local r2 = state and state.regiments[2]
local ids: { [number]: boolean } = {}
for _, p in Players:GetPlayers() do
	local id = p:GetAttribute("RegimentId")
	expect(type(id) == "number" and not ids[id :: number], `{p.Name} has a regiment of their own`)
	if type(id) == "number" then
		ids[id] = true
	end
	local acc, drop, rej =
		p:GetAttribute("OrdersAccepted"), p:GetAttribute("OrdersDropped"), p:GetAttribute("OrdersRejected")
	local why = p:GetAttribute("LastOrderRejected")
	table.insert(lines, `{p.Name}: regiment {id}, accepted {acc}, dropped {drop}, rejected {rej} (last: {why})`)
end
for p, r in clientReports do
	expect(r.buttons == 8, `{p.Name} bar has 8 buttons ({r.buttons})`)
	expect(r.minHeight >= 56, `{p.Name} buttons at least 56 px ({r.minHeight})`)
	expect(r.visible == true, `{p.Name} bar visible`)
	table.insert(lines, `{p.Name} bar: {r.buttons} buttons, min {r.minHeight} px, viewport {r.viewport}`)
end
expect(r1 ~= nil and r1.formation == "Column", `regiment 1 in Column ({r1 and r1.formation})`)
expect(r1 ~= nil and r1.holdFire == true, "regiment 1 holding fire")
expect(
	r1 ~= nil and ((r1.move ~= nil and math.abs(r1.move.z - -90) < 0.1) or math.abs(r1.z - -90) < 1),
	`regiment 1 moving to or at z -90 ({r1 and r1.z})`
)
expect(r2 ~= nil and r2.formation == "Line", `regiment 2 still in Line (bad formation refused) ({r2 and r2.formation})`)
expect(r2 ~= nil and r2.holdFacing == true, "regiment 2 holding facing")
local flooder: Player? = nil
for _, p in Players:GetPlayers() do
	if p:GetAttribute("RegimentId") == 2 then
		flooder = p
	end
end
expect(flooder ~= nil and ((flooder :: Player):GetAttribute("OrdersDropped") :: number? or 0) >= 15, "flood dropped")
local result = (if passed then "PASS " else "FAIL ") .. table.concat(lines, "; ")
print("[OrderCheck] " .. result)
StudioTestService:EndTest(result)
