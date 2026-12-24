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

-- The designer's unsaved look while it is open (CampPeople.preview), worn by your two men.
local trying: { look: any, unit: string }? = nil

local function dress(man: Man)
	local p, rig = man.person, man.rig
	local bearer = p.role == "bearer"
	local side = SoldierFactory.sideLook(p.side)
	if p.mine then
		local look, unit = myLook()
		if trying then
			look, unit = trying.look, trying.unit
		end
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
	local at = Vector3.new(p.x, p.y + ROOT_Y, p.z)
	rig.root.CFrame = CFrame.lookAt(at, at + Vector3.new(math.sin(p.facing), 0, math.cos(p.facing)))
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

-- The designer: dress your two men in the look being tried (nil puts the saved one back).
function CampPeople.preview(look: any?, unit: string?)
	trying = if look and unit then { look = look, unit = unit } else nil
	dressMine()
end

-- Where to look at your two men from, so they stand large in the left part of the screen with the
-- designer open on the right (regiment-pc.jpg). Nil before the camp is up.
function CampPeople.frame(): CFrame?
	local sum, n = Vector3.zero, 0
	for _, man in men do
		if man.person.mine then
			sum += man.rig.root.Position
			n += 1
		end
	end
	if n == 0 then
		return nil
	end
	local mid = sum / n
	local fire = Vector3.new(Camp.X, mid.Y, Camp.Z)
	local out = (fire - mid).Unit -- the men face the fire: look at them from that side
	local right = out:Cross(Vector3.yAxis).Unit
	local eye = mid + out * 24 + Vector3.new(0, 2, 0) - right * 10
	return CFrame.lookAt(eye, mid + Vector3.new(0, 0.4, 0) - right * 10)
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
