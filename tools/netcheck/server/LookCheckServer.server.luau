--!strict
-- Look check, server side (see LookCheckClient): collects the client's report and ends the test.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "LookCheck" then
	return
end

-- Start the fighting after a 3 s Deploy, as before the match loop existed.
require(game:GetService("ServerScriptService").Server.Services.MatchService).setTimers(3, 15 * 60, 20)

local remote = Instance.new("RemoteEvent")
remote.Name = "LookCheckReport"
remote.Parent = ReplicatedStorage
local got: { [string]: any }? = nil
remote.OnServerEvent:Connect(function(_p: Player, r: any)
	got = r
end)
local deadline = os.clock() + 90
while got == nil and os.clock() < deadline do
	task.wait(0.5)
end
local r = got or {}
local passed = (r.rigsWithDetail or 0) > 0
	and (r.farBlocks or 0) > 0
	and type(r.card) == "string"
	and string.find(r.card, "men", 1, true) ~= nil
	and (r.cardDraws or 0) > 0
	and r.errors == "none"
	and type(r.sounds) == "string"
	and r.sounds ~= ""
local parts = {}
for _, k in
	{
		"rigsWithDetail",
		"detailPartsAvg",
		"muskets",
		"cardDraws",
		"card",
		"sounds",
		"farBlocks",
		"errors",
		"matchState",
	}
do
	table.insert(parts, `{k}: {tostring(r[k])}`)
end
local result = (if passed then "PASS " else "FAIL ") .. table.concat(parts, "; ")
print("[LookCheck] " .. result)
StudioTestService:EndTest(result)
