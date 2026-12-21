--!strict
--[[
	Officer check (8.7). Test harness only, built into tools/netcheck's place.
	  game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "OfficerCheck")
	1. The player's officer stands anchored at regiment 1's center rear (Command mode).
	2. The client presses Follow and walks the officer 30 studs to the side; the server must have
	   switched him to Follow (unanchored), the client to the chase camera, and the regiment must
	   move toward him.
	3. The client presses Follow again: back to Command, anchored at the rear.
	4. A mounted officer built on the server has his horse's hooves on the ground and his seat on
	   the saddle.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "OfficerCheck" then
	return
end

-- Start the fighting after a 3 s Deploy, as before the match loop existed.
require(game:GetService("ServerScriptService").Server.Services.MatchService).setTimers(3, 15 * 60, 20)

local services = game:GetService("ServerScriptService").Server.Services
local BattleService = require(services.BattleService)
local OfficerService = require(services.OfficerService)
local OfficerRules = require(ReplicatedStorage.Shared.Net.OfficerRules)

local lines: { string } = {}
local passed = true
local function expect(cond: boolean, what: string)
	table.insert(lines, (if cond then "ok " else "FAILED ") .. what)
	passed = passed and cond
end

local report = Instance.new("RemoteEvent")
report.Name = "OfficerCheckReport"
report.Parent = ReplicatedStorage
local phase = Instance.new("StringValue")
phase.Name = "OfficerCheckPhase"
phase.Value = "wait"
phase.Parent = ReplicatedStorage
local clientNotes: { [string]: any } = {}
report.OnServerEvent:Connect(function(_p: Player, key: string, value: any)
	clientNotes[key] = value
end)

local deadline = os.clock() + 150
local function waitFor(cond: () -> boolean): boolean
	while os.clock() < deadline do
		if cond() then
			return true
		end
		task.wait(0.2)
	end
	return false
end

local player: Player? = nil
waitFor(function(): boolean
	player = Players:GetPlayers()[1]
	return player ~= nil and OfficerService.officerOf(player :: Player) ~= nil
end)
local p = player :: Player
local officer = OfficerService.officerOf(p)
local state = BattleService.current()
local r = state.regiments[1]
if officer then
	task.wait(1)
	local x, z = OfficerRules.commandPoint(r)
	local pos = officer.root.Position
	expect(officer.root.Anchored, "Command mode: root anchored")
	expect(
		math.abs(pos.X - x) < 1.5 and math.abs(pos.Z - z) < 1.5,
		string.format("at the rear (%.1f, %.1f) vs (%.1f, %.1f)", pos.X, pos.Z, x, z)
	)
	expect(
		p.Character == officer.model,
		`officer is the player's Character ({p.Character and p.Character:GetFullName()} vs {officer.model:GetFullName()})`
	)
	expect(p:GetAttribute("OfficerMode") == "Command", "OfficerMode Command")

	local startX = r.x
	phase.Value = "follow"
	waitFor(function(): boolean
		return clientNotes.walked ~= nil
	end)
	expect(clientNotes.camera == "Chase", `client camera in Follow: {clientNotes.camera}`)
	expect(not officer.root.Anchored, "Follow mode: root unanchored")
	expect(r.following == true, "regiment in Follow")
	task.wait(4)
	expect(
		math.abs(r.x - startX) > 8,
		string.format("regiment followed the officer sideways (%.1f → %.1f)", startX, r.x)
	)

	phase.Value = "command"
	waitFor(function(): boolean
		return clientNotes.back ~= nil
	end)
	task.wait(0.5)
	expect(officer.root.Anchored and p:GetAttribute("OfficerMode") == "Command", "back to Command, anchored")
	expect(clientNotes.cameraBack == "Command", `client camera back: {clientNotes.cameraBack}`)
else
	expect(false, "no officer was built")
end

-- A mounted officer, built here and checked.
local mounted = OfficerService.build("MountedCheck", "Cavalry", CFrame.new(200, 3, 200))
if mounted then
	mounted.root.CFrame = CFrame.new(200, 3 + mounted.hipHeight, 200)
	mounted.model.Parent = workspace
	task.wait(0.2)
	local horse = mounted.model:FindFirstChild("Horse") :: Model?
	local lowest = math.huge
	if horse then
		for _, d in horse:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 then
				lowest = math.min(lowest, d.Position.Y - d.Size.Y / 2)
			end
		end
	end
	local saddle = horse and horse:FindFirstChild("SaddleAttachment", true) :: Attachment?
	local torso = mounted.model:FindFirstChild("Torso") :: BasePart?
	local seat = torso and torso.Position.Y - torso.Size.Y / 2
	expect(horse ~= nil, "mounted officer has a horse")
	expect(lowest > -1.5 and lowest < 1.5, string.format("hooves near the ground (lowest part %.2f)", lowest))
	if saddle and seat then
		expect(
			math.abs(saddle.WorldPosition.Y - seat) < 0.6,
			string.format("seat on the saddle (seat %.2f, saddle %.2f)", seat, saddle.WorldPosition.Y)
		)
	end
	mounted.model:Destroy()
else
	expect(false, "mounted officer build failed")
end

local result = (if passed then "PASS " else "FAIL ") .. table.concat(lines, "; ")
print("[OfficerCheck] " .. result)
StudioTestService:EndTest(result)
