--!strict
--[[
	Word check (7B.20). Test harness only, built into tools/netcheck's place.
	  game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "WordCheck")
	At tick 100 the server disorders regiment 2 (snapshot flag) and breaks regiment 1 (a
	MoraleState record). Passes when the client floated DISORDERED over 2 and ROUTING over 1.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "WordCheck" then
	return
end

-- Start the fighting after a 3 s Deploy, as before the match loop existed.
require(game:GetService("ServerScriptService").Server.Services.MatchService).setTimers(3, 15 * 60, 20)

local BattleService = require(game:GetService("ServerScriptService").Server.Services.BattleService)

local report = Instance.new("RemoteEvent")
report.Name = "WordCheckReport"
report.Parent = ReplicatedStorage
local got: { string }? = nil
report.OnServerEvent:Connect(function(_player: Player, words: any)
	got = words
end)

local deadline = os.clock() + 90
while os.clock() < deadline do
	local state = BattleService.current()
	if state and state.tick >= 100 then
		break
	end
	task.wait(0.2)
end
local state = BattleService.current()
state.regiments[2].disorderedUntil = state.time + 6
state.regiments[1].morale = 0
while os.clock() < deadline and got == nil do
	task.wait(0.2)
end
local words = got or {}
local seen = table.concat(words, " ")
local passed = table.find(words, "2:Disordered") ~= nil and table.find(words, "1:Routing") ~= nil
local result = (if passed then "PASS " else "FAIL ") .. "client words: " .. seen
print("[WordCheck] " .. result)
StudioTestService:EndTest(result)
