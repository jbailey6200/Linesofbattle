--!strict
--[[
	Look check (uniforms, far blocks, regiment card, sounds, poses). Test harness only, built into
	tools/netcheck's place.
	  game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "LookCheck")
	The client reports what the game drew: coat pieces per side, far blocks with the camera pinned
	far away, the regiment card (drawn by the game loop), the sound pool's ids, where posed muskets
	point, and any client script error.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= "LookCheck" then
	return
end

local player = Players.LocalPlayer
local controllers = (script.Parent :: any):WaitForChild("Client").Controllers
local HudController = (require :: any)(controllers.HudController)
local report: { [string]: any } = {}
local errors: { string } = {}
game:GetService("ScriptContext").Error:Connect(function(message: string, trace: string)
	if #errors < 3 and not table.find(errors, message) then
		table.insert(errors, message .. " @ " .. string.sub(trace, 1, 160))
	end
end)

task.wait(20) -- the battle is on and the lines are firing

-- Uniforms: coat pieces on near rigs, by coat.
local detailParts, rigsWithDetail = 0, 0
for _, d in Workspace:GetDescendants() do
	if d:IsA("Model") and d.Name == "Detail" then
		rigsWithDetail += 1
		detailParts += #d:GetChildren()
	end
end
report.rigsWithDetail = rigsWithDetail
report.detailPartsAvg = if rigsWithDetail > 0 then math.round(detailParts / rigsWithDetail) else 0

-- Muskets: where they point on posed rigs (the y of each look vector), shouldered vs level.
local up, level, down = 0, 0, 0
for _, d in Workspace:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Musket" and d.Position.Y > -100 then
		local y = d.CFrame.LookVector.Y
		if y > 0.7 then
			up += 1
		elseif y < -0.7 then
			down += 1
		else
			level += 1
		end
	end
end
report.muskets = `up {up}, level {level}, down {down}`
local allMuskets = 0
for _, d in Workspace:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Musket" then
		allMuskets += 1
	end
end
report.matchState =
	`{Workspace:GetAttribute("MatchState")} round {Workspace:GetAttribute("MatchRound")}, muskets anywhere {allMuskets}`

-- Card: drawn by the game's own loop (never by this script), with its texts.
local card = HudController.cardFrame()
local cardText = {}
if card then
	for _, d in card:GetDescendants() do
		if d:IsA("TextLabel") and d.Visible and d.Text ~= "" then
			table.insert(cardText, d.Text)
		end
	end
end
report.cardDraws = HudController.cardDraws()
report.card = if card then `{table.concat(cardText, " | ")}` else "missing"

-- Sounds that have played.
local ids: { [string]: boolean } = {}
for _, d in Workspace:GetDescendants() do
	if d:IsA("Sound") and d.SoundId ~= "" then
		ids[d.SoundId] = true
	end
end
local idList = {}
for id in ids do
	table.insert(idList, id)
end
report.sounds = table.concat(idList, ", ")

-- Far: pin the camera 900 studs back and up, then count the blocks shown.
player:SetAttribute("CameraEye", Vector3.new(0, 500, -900))
player:SetAttribute("CameraTarget", Vector3.new(0, 0, 0))
task.wait(3)
local shown = 0
for _, d in Workspace:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "FarSoldier" and d.Position.Y > -100 then
		shown += 1
	end
end
report.farBlocks = shown
player:SetAttribute("CameraEye", nil)
player:SetAttribute("CameraTarget", nil)

report.errors = if #errors > 0 then table.concat(errors, " || ") else "none"
local remote = ReplicatedStorage:WaitForChild("LookCheckReport", 10) :: RemoteEvent
remote:FireServer(report)
