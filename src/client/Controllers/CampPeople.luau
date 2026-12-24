--!strict
--[[
	CampPeople (docs/lobby-design.md "The camp"): the men who stand in the field camp, from
	Maps/Camp.people. Your own soldier and flag bearer by your tent wear the look you saved for the unit
	type you picked (Player attributes Looks and UnitType), and change when you save a new one; the
	sentries, the quartermaster and the paymaster wear their side's uniform. Drawn on this client only,
	with the battle's own soldiers (SoldierFactory), so everyone sees his own two men there.
	Only while the server runs the camp (Workspace LobbyOn).
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local Camp = require(ReplicatedStorage.Shared.Maps.Camp)
local SoldierFactory = require(script.Parent.SoldierFactory)

local CampPeople = {}

local ROOT_Y = 3 -- a standing man's root above what he stands on (RegimentView TORSO_Y)
local FAR = 400 -- past this the camp is out of sight: nobody is posed

type Man = { person: Camp.Person, rig: SoldierFactory.Rig }
local men: { Man } = {}
local aside = false -- your own two men are out of the way (the regiment window is open)

-- The saved look and the unit type, or the default line look until the profile is here.
local function myLook(): (any, string)
	local player = Players.LocalPlayer
	local unit = player:GetAttribute("UnitType")
	local u = if type(unit) == "string" then unit else "Line"
	local raw = player:GetAttribute("Looks")
	if type(raw) == "string" then
		local ok, looks = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(looks) == "table" then
			return (looks :: any)[u], u
		end
	end
	return nil, u
end

-- Puts him at his post, or out of sight under the camp while your own two men stand aside.
local function stand(man: Man)
	local p = man.person
	local at = Vector3.new(p.x, if aside and p.mine then -500 else p.y + ROOT_Y, p.z)
	man.rig.root.CFrame = CFrame.lookAt(at, at + Vector3.new(math.sin(p.facing), 0, math.cos(p.facing)))
end

local function dress(man: Man)
	local p, rig = man.person, man.rig
	local bearer = p.role == "bearer"
	local side = SoldierFactory.sideLook(p.side)
	if p.mine then
		local look, unit = myLook()
		local custom = SoldierFactory.custom(look, unit)
		SoldierFactory.dress(rig, side, 1, bearer, p.side, unit ~= "Cavalry", unit == "Light", custom)
	else
		-- (foot: with the new uniform set on, they wear their side's dress like the bots in battle)
		SoldierFactory.dress(rig, side, p.side, bearer, p.side, SoldierFactory.NEW)
	end
	if p.role == "clerk" then
		for _, name in { "Musket", "MusketMetal", "Bayonet" } do
			local part = rig.model:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				part.Transparency = 1
			end
		end
	end
	stand(man)
end

-- The regiment window shows its own man between your two: they would stand beside him, dressed alike.
function CampPeople.standAside(on: boolean)
	aside = on
	for _, man in men do
		if man.person.mine then
			stand(man)
		end
	end
end

local function dressMine()
	for _, man in men do
		if man.person.mine then
			dress(man)
		end
	end
end

local function pose()
	local camera = Workspace.CurrentCamera
	local here = Vector3.new(Camp.X, 0, Camp.Z)
	if camera == nil or (camera.CFrame.Position - here).Magnitude > FAR then
		return
	end
	local now = os.clock()
	for _, man in men do
		local role = man.person.role
		if role == "bearer" then
			SoldierFactory.pose(man.rig, SoldierFactory.BEARER_ARM, 0, 0, false)
		elseif role ~= "clerk" and man.rig.r15 then
			SoldierFactory.playClip(man.rig, "shoulder", 0, now, false)
		end
	end
end

local function begin()
	local people = Camp.people()
	SoldierFactory.warm(#people)
	for _, person in people do
		local man: Man = { person = person, rig = SoldierFactory.acquire() }
		table.insert(men, man)
		dress(man)
	end
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal("Looks"):Connect(dressMine)
	player:GetAttributeChangedSignal("UnitType"):Connect(dressMine)
	RunService.RenderStepped:Connect(pose)
end

function CampPeople.init(_controllers: { [string]: any }) end

function CampPeople.start()
	if Workspace:GetAttribute("LobbyOn") == true then
		task.spawn(begin)
		return
	end
	local once: RBXScriptConnection
	once = Workspace:GetAttributeChangedSignal("LobbyOn"):Connect(function()
		if Workspace:GetAttribute("LobbyOn") == true then
			once:Disconnect()
			task.spawn(begin)
		end
	end)
end

return CampPeople
