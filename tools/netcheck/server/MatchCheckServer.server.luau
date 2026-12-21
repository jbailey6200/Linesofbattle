--!strict
--[[
	Match check (the match loop, 10.1). Test harness only, built into tools/netcheck's place.
	  game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "MatchCheck")
	Short rounds (Deploy 25 s, Battle 60 s, Results 6 s). The client presses Ready in Deploy, which
	must start the battle early; the server then ends it on tickets; the client must show Victory
	with the reason and losses; then a second round must start with a new battle, and the client
	must follow it with no script errors.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "MatchCheck" then
	return
end

local services = game:GetService("ServerScriptService").Server.Services
local BattleService = require(services.BattleService)
local MatchService = require(services.MatchService)
MatchService.setTimers(25, 60, 6)

local report = Instance.new("RemoteEvent")
report.Name = "MatchCheckReport"
report.Parent = ReplicatedStorage
local notes: { [string]: any } = {}
report.OnServerEvent:Connect(function(_p: Player, key: string, value: any)
	notes[key] = value
end)

local lines: { string } = {}
local passed = true
local function expect(cond: boolean, what: string)
	table.insert(lines, (if cond then "ok " else "FAILED ") .. what)
	passed = passed and cond
end
local deadline = os.clock() + 150
local function waitFor(cond: () -> boolean): boolean
	while os.clock() < deadline do
		if cond() then
			return true
		end
		task.wait(0.1)
	end
	return false
end

waitFor(function(): boolean
	return #Players:GetPlayers() > 0
end)
local deployStarted = os.clock()
local round1 = MatchService.round()
expect(
	waitFor(function(): boolean
		return MatchService.getState() == "Battle"
	end),
	"Deploy ends"
)
expect(notes.readySent == true, "the client pressed Ready")
expect(
	os.clock() - deployStarted < 12,
	string.format("Ready started it early (%.1f s after the player was in)", os.clock() - deployStarted)
)
local deployText = notes.deployBanner
expect(
	type(deployText) == "string" and string.find(deployText, "Battle starts in", 1, true) ~= nil,
	`client deploy banner: {deployText}`
)
local battleId = BattleService.battleId()
task.wait(3)
local state = BattleService.current()
expect(state.deploying == false, "the Sim left deploy mode")
state.tickets[2] = 0
expect(
	waitFor(function(): boolean
		return MatchService.getState() == "Results"
	end),
	"the battle ends on tickets"
)
expect(Workspace:GetAttribute("MatchWinner") == 1, `winner {Workspace:GetAttribute("MatchWinner")}`)
expect(Workspace:GetAttribute("MatchReason") == "tickets", `reason {Workspace:GetAttribute("MatchReason")}`)
waitFor(function(): boolean
	return notes.results ~= nil
end)
expect(
	type(notes.results) == "string" and string.find(notes.results, "Victory", 1, true) ~= nil,
	`client results: {notes.results}`
)
expect(
	waitFor(function(): boolean
		return MatchService.getState() == "Deploy" and MatchService.round() == round1 + 1
	end),
	"round 2 begins"
)
expect(BattleService.battleId() ~= battleId, "with a new battle")
waitFor(function(): boolean
	return notes.round2 ~= nil
end)
expect(notes.round2 == BattleService.battleId(), `client follows round 2 (battle {notes.round2})`)
expect(notes.errors == "none", `client errors: {notes.errors}`)
local result = (if passed then "PASS " else "FAIL ") .. table.concat(lines, "; ")
print("[MatchCheck] " .. result)
StudioTestService:EndTest(result)
