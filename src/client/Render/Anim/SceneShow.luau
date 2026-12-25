--!strict
--[[
	SceneShow: a melee scene on a loop before the camera, for looking at one closely (the unit testing
	ground only). On the client, set workspace's attributes:
	  MeleeShow   a scene of SceneList ("exchange", "kill_three", ...) or "all", one after another; nil: off;
	              or one of cavalry's ("pass_kill", "halt_press", "rr_kill", ...), or "cavalry" for all of those
	  MeleeArms   who has a sabre where the scene leaves it open: "sbs" for a, b (c) and d in turn; default bayonets;
	              cavalry: the horseman's, then the other's: "s" a sabre, "l" a lance, "b" a bayonet ("sb", "ls", "sl")
	  MeleeSlow   how fast it runs (default 1; 0.25 for a quarter)
	  MeleeAt     (read only) the scene being shown and its second, "bind 1.35"
	  MeleeCam    a Vector3: the camera watches the scene from X degrees round it, Y studs up, Z studs off; nil: yours
	  MeleeSpot   a Vector3: where the scene stands (X and Z)
	The men stand 16 studs ahead of where the camera was when the scene was asked for; with MeleeCam 60, clear of
	the officer.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ArmsKit = require(script.Parent.Parent.ArmsKit)
local Bouts = require(script.Parent.Bouts)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local Horses = require(script.Parent.Parent.Horses)
local Ragdoll = require(script.Parent.Parent.Ragdoll)
local RiderFall = require(script.Parent.RiderFall)
local RideScenes = require(script.Parent.RideScenes)
local SceneList = require(script.Parent.SceneList)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)

local SceneShow = {}

local AHEAD, CLEAR_AHEAD, TORSO_Y, REST = 16, 60, 3, 0.8
local SABRE: ArmsKit.Carried = { blade = "side_briquet" }
local ROLES = { "a", "b", "c", "d" }

local on = Workspace:GetAttribute("GameMode") == "UnitTest"
local names: { string } = {}
for name in SceneList.SCENES do
	table.insert(names, name)
end
table.sort(names)
local rides: { string } = {}
for name in SceneList.RIDES do
	table.insert(rides, name)
end
table.sort(rides)

local men: { [string]: SoldierFactory.Rig } = {}
local limp: { [string]: boolean } = {} -- a horseman killed: a ragdoll now
local horses: { [string]: Horses.Horse } = {}
local swords: { [string]: boolean } = {} -- which of them have the sabre
local shown: string? = nil -- the attribute the men stand for
local armed: any = nil -- ... and MeleeArms
local index, clock = 1, 0
local place: Bouts.Bout? = nil

local function clear(stay: boolean?)
	for role, rig in men do
		if limp[role] then
			Ragdoll.restore(rig)
		end
		SoldierFactory.release(rig)
	end
	table.clear(men)
	table.clear(limp)
	for _, h in horses do
		Horses.release(h)
	end
	table.clear(horses)
	if not stay then
		place = nil
	end
end

local RIDER_UP = CFrame.new(0, 1.05, 0) -- as RegimentView's

-- Where the horse (or the man on foot) in `role` is `t` seconds into a cavalry scene, about a middle.
local function ridePlace(name: string, role: string, t: number, lance: boolean): (number, number, number)
	local s = SceneList.RIDES[name]
	local along = SceneList.PASS_SPEED * (t - s.contacts[1]) + RideScenes.SEAT
	if s.kind == "pass" then
		if role == "d" then
			return 0, 0, math.pi
		end
		return SceneList.PASS_LANE, along - (if lance then SceneList.PASS_REACH_LANCE else SceneList.PASS_REACH), 0
	elseif s.kind == "halt" then
		if role == "d" then
			return RideScenes.beside(0, 0, 0)
		end
		return 0, 0, 0
	elseif s.kind == "rr" then
		if role == "q" then
			return RideScenes.other(0, 0, 0)
		end
		return 0, 0, 0
	end
	local side = (SceneList.SIDE_BY_SIDE - 0.3) / 2
	if role == "q" then
		return -side, 1.6 - along, math.pi
	end
	return side, along - 1.6, 0
end

local function showRide(name: string, dt: number, now: number, parts: { BasePart }, cframes: { CFrame })
	local scene = SceneList.RIDES[name]
	local p = place :: Bouts.Bout
	local arms = tostring(armed or "")
	local sin, cos = math.sin(p.yaw), math.cos(p.yaw)
	for k, role in { "r", if scene.kind == "rr" or scene.kind == "rrpass" then "q" else "d" } do
		local arm = string.sub(arms, k, k)
		local lance = arm == "l"
		local x, z, yaw = ridePlace(name, role, clock, lance)
		x, z, yaw = p.x + x * cos + z * sin, p.z - x * sin + z * cos, yaw + p.yaw
		local look = SoldierFactory.sideLook(k)
		local rig = men[role]
		if rig == nil then
			rig = SoldierFactory.acquire()
			local carried: ArmsKit.Carried? = if role ~= "d"
				then (if lance then { blade = "lance_french" } else nil)
				elseif arm == "s" then SABRE
				else nil
			SoldierFactory.dress(rig, look, k, false, k, role == "d", false, nil, carried)
			men[role] = rig
			if role ~= "d" then
				horses[role] = Horses.acquire(k, 1, look.coat, look.facings) :: any
			end
		end
		SoldierFactory.gait(rig, "", 1)
		local u = math.clamp(clock / scene.seconds, 0, 1)
		local h = horses[role]
		if h then
			local hc = Horses.stand(h, x, z, yaw)
			Horses.animate(h, if scene.kind == "pass" or scene.kind == "rrpass" then SceneList.PASS_SPEED else 0, dt, k)
			SoldierFactory.mount(rig, true)
			table.insert(parts, h.root)
			table.insert(cframes, hc)
			if limp[role] then
				continue
			end
			local seat = Horses.seat(h, hc) * RIDER_UP
			if scene.dead == role and scene.kill and clock >= scene.kill + RideScenes.LIMP then
				-- As in a battle (RegimentView's unhorse): off to his left, limp.
				limp[role] = true
				SoldierFactory.clipOff(rig)
				local speed = if scene.kind == "rrpass" then SceneList.PASS_SPEED else 0
				local vx, vy, vz = RiderFall.velocity(math.sin(yaw), math.cos(yaw), 1, speed)
				Ragdoll.start(rig, 0, 0, k, nil, Vector3.new(vx, vy, vz))
				continue
			end
			table.insert(parts, rig.root)
			table.insert(cframes, seat)
			SoldierFactory.playClip(rig, SoldierFactory.riderClip(rig, `ride_{name}_{role}`), u, now, false)
		elseif role == "d" then
			local pos = Vector3.new(x, TORSO_Y + Current.height(x, z), z)
			table.insert(parts, rig.root)
			table.insert(cframes, CFrame.lookAt(pos, pos + Vector3.new(math.sin(yaw), 0, math.cos(yaw))))
			-- (No sabre's mesh, no sabre: he fights with the bayonet, as in a battle.)
			local sword = arm == "s" and ArmsKit.hand(rig.model) ~= nil
			local clip, at = SoldierFactory.handClip(rig, `{if sword then "hand_" else ""}{name}_d`, u, now)
			SoldierFactory.playClip(rig, clip, at, now, false)
		end
	end
end

-- The loop's own camera (MeleeCam), after the game's has moved.
if on then
	RunService:BindToRenderStep("MeleeCam", Enum.RenderPriority.Last.Value, function()
		local cam = Workspace:GetAttribute("MeleeCam")
		local p = place
		local camera = Workspace.CurrentCamera
		if shown == nil or p == nil or typeof(cam) ~= "Vector3" then
			if camera:GetAttribute("HeldBy") == "MeleeCam" then
				camera:SetAttribute("HeldBy", nil)
			end
			return
		end
		local yaw = p.yaw + math.rad(cam.X)
		local x, z = p.x + math.sin(p.yaw) * SceneList.D / 2, p.z + math.cos(p.yaw) * SceneList.D / 2
		local at = Vector3.new(x, Current.height(x, z) + 4, z)
		local from = at + Vector3.new(math.sin(yaw) * cam.Z, cam.Y - 4, math.cos(yaw) * cam.Z)
		camera:SetAttribute("HeldBy", "MeleeCam") -- (CameraController keeps off it)
		camera.CFrame = CFrame.lookAt(from, at)
	end)
end

function SceneShow.step(dt: number, now: number, parts: { BasePart }, cframes: { CFrame })
	if not on then
		return
	end
	local ask = Workspace:GetAttribute("MeleeShow")
	local carry = Workspace:GetAttribute("MeleeArms")
	if ask ~= shown or carry ~= armed then
		clear()
		armed = carry
		shown = if type(ask) == "string" then ask else nil
		index, clock = 1, 0
	end
	local many = shown == "all" or shown == "cavalry"
	if shown == nil or (not many and SceneList.SCENES[shown] == nil and SceneList.RIDES[shown] == nil) then
		return
	end
	local list = if shown == "all" then names elseif shown == "cavalry" then rides else { shown }
	local slow = Workspace:GetAttribute("MeleeSlow")
	clock += dt * (if type(slow) == "number" then math.clamp(slow, 0, 2) else 1)
	local name = list[index]
	local ride = SceneList.RIDES[name]
	local scene = SceneList.SCENES[name]
	if clock > (if ride then ride.seconds else scene.seconds) + REST then
		index, clock = index % #list + 1, 0
		name = list[index]
		scene = SceneList.SCENES[name]
		ride = SceneList.RIDES[name]
		if ride then
			clear(true) -- (whoever died gets up as a new man)
		end
	end
	if place == nil then
		local at = Workspace.CurrentCamera.CFrame
		local flat = Vector3.new(at.LookVector.X, 0, at.LookVector.Z).Unit
		local spot = Workspace:GetAttribute("MeleeSpot")
		local off = if typeof(Workspace:GetAttribute("MeleeCam")) == "Vector3" then CLEAR_AHEAD else AHEAD
		local mid = if typeof(spot) == "Vector3" then spot else at.Position + flat * off
		-- Across the view: the lone man on the right, facing left.
		local yaw = math.atan2(flat.X, flat.Z) + math.pi / 2
		place = {
			men = {},
			x = mid.X - math.sin(yaw) * SceneList.D / 2,
			z = mid.Z - math.cos(yaw) * SceneList.D / 2,
			yaw = yaw,
			since = 0,
			pause = 0,
			count = 0,
		}
	end
	if ride then
		showRide(name, dt, now, parts, cframes)
		Workspace:SetAttribute("MeleeAt", string.format("%s %.2f", name, math.min(clock, ride.seconds)))
		return
	end
	local n = 0
	for k, role in ROLES do
		local arms = scene.arms[role]
		local rig = men[role]
		local sword = false
		if arms then
			n += 1
			sword = arms == "s" or (arms == "bs" and string.sub(tostring(armed or ""), n, n) == "s")
		end
		if rig and (arms == nil or swords[role] ~= sword) then
			SoldierFactory.release(rig)
			men[role] = nil
			rig = nil :: any
		end
		if arms then
			if rig == nil then
				rig = SoldierFactory.acquire()
				local side = if role == "d" then 2 else 1
				local look = SoldierFactory.sideLook(side)
				SoldierFactory.dress(rig, look, k, false, side, true, false, nil, if sword then SABRE else nil)
				men[role] = rig
				swords[role] = sword
			end
			local x, z, yaw = Bouts.mark(place :: Bouts.Bout, role)
			local pos = Vector3.new(x, TORSO_Y + Current.height(x, z), z)
			table.insert(parts, rig.root)
			table.insert(cframes, CFrame.lookAt(pos, pos + Vector3.new(math.sin(yaw), 0, math.cos(yaw))))
			SoldierFactory.gait(rig, "", 1)
			local u = math.clamp(clock / scene.seconds, 0, 1)
			local part = `{if sword then "hand_" else ""}{name}_{role}`
			if sword and ArmsKit.hand(rig.model) == nil then
				part = if arms == "s" then "scene_guard" else `{name}_{role}` -- no sabre's mesh: the bayonet
			end
			local clip, at = SoldierFactory.handClip(rig, part, u, now)
			SoldierFactory.playClip(rig, clip, at, now, false)
		end
	end
	Workspace:SetAttribute("MeleeAt", string.format("%s %.2f", name, math.min(clock, scene.seconds)))
end

return SceneShow
