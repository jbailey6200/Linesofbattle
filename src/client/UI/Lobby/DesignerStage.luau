--!strict
--[[
	DesignerStage: the big man in the middle of the regiment designer. He stands in the camp itself,
	in front of your tent, dressed by the battle's own SoldierFactory, and the camera is placed so he
	fills the window's opening whatever the screen's shape. He is drawn on this client only.
	- open(opening): takes the camera; opening is the frame he should fill.
	- dress(look, unit, flag, holding): the look being tried; flag shows the bearer with the colours. holding: the
	  Config/Arms slot he should show off (a rider's pistol comes out; a man on foot brings his musket across).
	- turn(radians): the player drags him round.
	- close(): puts the camera, his horse and everyone hidden back.
	While it is open, your own two men by the tent and players standing in the way are hidden (you usually opened it from this tent).
]]

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Camp = require(ReplicatedStorage.Shared.Maps.Camp)
local CampPeople = require(script.Parent.Parent.Parent.Controllers.CampPeople)
local Horses = require(script.Parent.Parent.Parent.Render.Horses)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)

local DesignerStage = {}

local STEP = "DesignerStage"
local SPOT = Vector3.new(Camp.X + 33, 0, Camp.Z - 5) -- between your two men, a little toward the fire
local ROOT_UP = 3 -- a standing man's root above the ground (CampPeople)
local RIDER_UP = CFrame.new(0, 1.05, 0) -- a rider's root above the saddle (RegimentView)
local HIDE_NEAR = 26 -- players this close to him are hidden
local START_TURN = math.rad(20)
local BACK = 23 -- studs: the camera backs off no further, or it stands in the fire. The lens widens instead

-- What to fit in the opening: how tall and wide, its middle above the ground, and how far to his
-- right the middle is (a bearer's flag flies on his right).
-- The lens widens for the tall ones, so the camera never backs into the fire.
type Fit = { tall: number, wide: number, middle: number, right: number, lens: number }
local FOOT: Fit = { tall = 7.4, wide = 5.2, middle = 3.6, right = 0, lens = 34 }
local ARMED: Fit = { tall = 9.2, wide = 5.6, middle = 4.4, right = 0, lens = 38 } -- his musket across him, all of it
local HORSE: Fit = { tall = 13.6, wide = 8.5, middle = 6.2, right = 0, lens = 46 }
-- From his boots to the top of the pole (10.3 studs), no more: the flag is what's being chosen.
local FLAG: Fit = { tall = 11.2, wide = 7.4, middle = 5.2, right = 1.6, lens = 44 }

local opening: GuiObject? = nil
local rig: SoldierFactory.Rig? = nil
local horse: Horses.Horse? = nil
local fit: Fit = FOOT
local bearer = false
local showing: string? = nil
local yaw = START_TURN
local savedCamera: { cf: CFrame, kind: Enum.CameraType, fov: number }? = nil
local promptsWere = true
local extras: { Instance } = {}
local hidden: { [BasePart | Decal]: boolean } = {}
local names: { [Humanoid]: Enum.HumanoidDisplayDistanceType } = {}

local toCamera = (Vector3.new(Camp.X, 0, Camp.Z) - SPOT).Unit -- the camera stands on the fire's side

-- Places the camera so the fit fills the opening: measured with WorldToScreenPoint, which counts
-- screen points the same way as AbsolutePosition (notches and the top bar included).
local function frameHim()
	local camera, o = Workspace.CurrentCamera, opening
	if camera == nil or o == nil or o.AbsoluteSize.Y < 10 then
		return
	end
	camera.FieldOfView = fit.lens
	local right = toCamera:Cross(Vector3.yAxis).Unit -- his own right, as he faces the camera
	local target = SPOT + Vector3.new(0, fit.middle, 0) + right * fit.right
	local function look(distance: number, shift: Vector3)
		local eye = target + toCamera * distance + shift
		camera.CFrame = CFrame.lookAt(eye, eye - toCamera)
	end
	local try = 20
	look(try, Vector3.zero)
	local middle = camera:WorldToScreenPoint(target)
	local above = camera:WorldToScreenPoint(target + Vector3.yAxis)
	local perStud = math.abs(middle.Y - above.Y)
	if perStud < 0.01 then
		return
	end
	local size, at = o.AbsoluteSize, o.AbsolutePosition
	local wanted = math.min(size.Y / fit.tall, size.X / fit.wide)
	local distance = try * perStud / wanted
	if distance > BACK then -- (a phone's opening is a small share of its screen)
		camera.FieldOfView = math.deg(2 * math.atan(math.tan(math.rad(fit.lens / 2)) * distance / BACK))
		distance = BACK
	end
	local dx = (at.X + size.X / 2 - middle.X) / wanted
	local dy = (at.Y + size.Y / 2 - middle.Y) / wanted
	look(distance, camera.CFrame.RightVector * -dx + Vector3.new(0, dy, 0))
end

local function hideCrowd()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") and (root.Position - SPOT).Magnitude < HIDE_NEAR then
			for _, d in character:GetDescendants() do
				if d:IsA("BasePart") or d:IsA("Decal") then
					(d :: any).LocalTransparencyModifier = 1
					hidden[d :: any] = true
				elseif d:IsA("Humanoid") and names[d] == nil then
					names[d] = d.DisplayDistanceType
					d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
			end
		end
	end
end

local function step(dt: number)
	local r = rig
	if r then
		local facing = toCamera
		local turned = CFrame.lookAt(Vector3.zero, facing) * CFrame.Angles(0, yaw, 0)
		local now = os.clock()
		local h = horse
		if h then
			local ahead = turned.LookVector
			h.root.CFrame = Horses.stand(h, SPOT.X, SPOT.Z, math.atan2(ahead.X, ahead.Z), true)
			Horses.animate(h, 0, dt, 1)
			r.root.CFrame = Horses.seat(h, h.root.CFrame) * RIDER_UP
			local name, u = Horses.riderClip(h, now, 1)
			name = SoldierFactory.riderClip(r, name)
			local pistol = if showing == "pistol" and r.carried then r.carried.pistol else nil
			if SoldierFactory.sidearm(r, pistol) and pistol then
				name, u = "ride_pistol_aim", 1
			end
			SoldierFactory.playClip(r, name, u, now, false)
		else
			r.root.CFrame = turned + SPOT + Vector3.new(0, ROOT_UP, 0)
			if bearer then
				SoldierFactory.pose(r, SoldierFactory.BEARER_ARM, 0, 0, false)
			elseif r.r15 then
				SoldierFactory.playClip(r, if showing then "port" else "shoulder", 0, now, false)
			end
		end
	end
	hideCrowd()
	frameHim()
end

local function dropHorse()
	local h = horse
	if h then
		horse = nil
		Horses.release(h)
	end
end

function DesignerStage.dress(look: any, unit: string, flag: boolean, holding: string?)
	if savedCamera == nil then
		return
	end
	local mounted = unit == "Cavalry" and not flag
	if flag ~= bearer then
		yaw = if flag then 0 else START_TURN
	end
	bearer = flag
	showing = holding
	fit = if flag then FLAG elseif mounted then HORSE elseif holding then ARMED else FOOT
	local r = rig
	if r and (r.mounted == true) ~= mounted then
		SoldierFactory.release(r) -- up or down from a horse: a man who stands as he should
		r = nil
	end
	local man = r or SoldierFactory.acquire()
	SoldierFactory.sidearm(man, nil)
	rig = man
	local custom = SoldierFactory.custom(look, unit)
	SoldierFactory.clipOff(man)
	SoldierFactory.dress(man, SoldierFactory.sideLook(1), 1, flag, 1, unit ~= "Cavalry", unit == "Light", custom)
	if mounted then
		SoldierFactory.mount(man, true)
		if horse == nil then
			horse = Horses.acquire(1, 1, nil, nil)
		end
		if horse then
			Horses.dress(horse, custom.coat, custom.facings)
		end
	else
		dropHorse()
	end
end

function DesignerStage.turn(by: number)
	yaw += by
end

function DesignerStage.open(frame: GuiObject)
	opening = frame
	yaw = START_TURN
	if savedCamera then
		return
	end
	local camera = Workspace.CurrentCamera
	savedCamera = { cf = camera.CFrame, kind = camera.CameraType, fov = camera.FieldOfView }
	camera.CameraType = Enum.CameraType.Scriptable
	camera:SetAttribute("HeldBy", STEP) -- the officer's own follow camera keeps off it (CameraController)
	CampPeople.standAside(true)
	promptsWere = ProximityPromptService.Enabled
	ProximityPromptService.Enabled = false
	GuiService.SelectedObject = nil
	-- The camp behind him goes soft, and a warm lamp by the camera lights his front.
	local blur = Instance.new("DepthOfFieldEffect")
	blur.Name = "DesignerBlur"
	blur.FocusDistance = 24
	blur.InFocusRadius = 14
	blur.NearIntensity = 0
	blur.FarIntensity = 0.3 -- (more, and the bright tent bleeds over his hat)
	blur.Parent = Lighting
	local lamp = Instance.new("Part")
	lamp.Name = "DesignerLamp"
	lamp.Anchored = true
	lamp.CanCollide, lamp.CanQuery, lamp.CanTouch = false, false, false
	lamp.Transparency = 1
	lamp.Size = Vector3.one
	lamp.CFrame = CFrame.new(SPOT + toCamera * 9 + Vector3.new(0, 8, 0))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 238, 214)
	light.Brightness = 0.7
	light.Range = 24
	light.Parent = lamp
	lamp.Parent = Workspace
	extras = { blur, lamp }
	-- After the camera and character scripts, which would show your own character again.
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Last.Value, step)
end

function DesignerStage.close()
	local s = savedCamera
	if s == nil then
		return
	end
	savedCamera = nil
	opening = nil
	RunService:UnbindFromRenderStep(STEP)
	local r = rig
	if r then
		rig = nil
		SoldierFactory.clipOff(r)
		SoldierFactory.release(r)
	end
	dropHorse()
	bearer = false
	for _, e in extras do
		e:Destroy()
	end
	table.clear(extras)
	for part in hidden do
		(part :: any).LocalTransparencyModifier = 0
	end
	table.clear(hidden)
	for humanoid, kind in names do
		humanoid.DisplayDistanceType = kind
	end
	table.clear(names)
	CampPeople.standAside(false)
	ProximityPromptService.Enabled = promptsWere
	local camera = Workspace.CurrentCamera
	camera.FieldOfView = s.fov
	camera.CFrame = s.cf
	camera.CameraType = if s.kind == Enum.CameraType.Scriptable then Enum.CameraType.Custom else s.kind
	camera:SetAttribute("HeldBy", nil)
end

return DesignerStage
