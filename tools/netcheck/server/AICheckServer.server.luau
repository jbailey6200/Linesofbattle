--!strict
--[[
	AI check (M1 task 1.6). Test harness only, built into tools/netcheck's place.
	  game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "AICheck")
	One player commands regiment 1 and gives no orders; the AI general plays regiment 2 (and the
	unowned battery). Passes when, 60 s in, regiment 2 has closed to engagement range and targets
	regiment 1. (The AI may play regiment 1 for the seconds before the player joins.)
]]

local Players = game:GetService("Players")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "AICheck" then
	return
end

-- Start the fighting after a 3 s Deploy, as before the match loop existed.
require(game:GetService("ServerScriptService").Server.Services.MatchService).setTimers(3, 15 * 60, 20)

local services = game:GetService("ServerScriptService").Server.Services
local AIService = require(services.AIService)
local BattleService = require(services.BattleService)

local deadline = os.clock() + 120
while os.clock() < deadline do
	local state = BattleService.current()
	if state and state.tick >= 600 and #Players:GetPlayers() >= 1 then
		break
	end
	task.wait(0.5)
end

local state = BattleService.current()
local r1, r2 = state.regiments[1], state.regiments[2]
local d = math.sqrt((r1.x - r2.x) ^ 2 + (r1.z - r2.z) ^ 2)
local planner = AIService.planners()[2]
local log = planner and planner.log
local touched1 = false
for _, p in AIService.planners() do
	if p.memory[1] ~= nil then
		touched1 = true
	end
end
local owner = Players:GetPlayers()[1]
local passed = d < 160 and r2.assignedTargetId == 1 and owner:GetAttribute("RegimentId") == 1
local result = (if passed then "PASS " else "FAIL ")
	.. string.format(
		"tick %d: regiment 2 at %.0f studs from regiment 1, target %s, %s; AI had regiment 1 before the player joined: %s; log %s",
		state.tick,
		d,
		tostring(r2.assignedTargetId),
		r2.moraleState,
		tostring(touched1),
		if log then tostring(#log) else "off"
	)
print("[AICheck] " .. result)
StudioTestService:EndTest(result)
