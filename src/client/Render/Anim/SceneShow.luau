--!strict
--[[
	SceneShow: a melee scene on a loop before the camera, for looking at one closely (the unit testing
	ground only). On the client, set workspace's attributes:
	  MeleeShow   a scene of SceneList ("exchange", "kill_three", ...) or "all", one after another; nil: off
	  MeleeArms   who has a sabre where the scene leaves it open: "sbs" for a, b (c) and d in turn; default bayonets
	  MeleeSlow   how fast it runs (default 1; 0.25 for a quarter)
	  MeleeAt     (read only) the scene being shown and its second, "bind 1.35"
	The men stand 16 studs ahead of where the camera was when the scene was asked for.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ArmsKit = require(script.Parent.Parent.ArmsKit)
local Bouts = require(script.Parent.Bouts)
local Current = require(ReplicatedStorage.Shared.Maps.Current)
local SceneList = require(script.Parent.SceneList)
local SoldierFactory = require(script.Parent.Parent.Parent.Controllers.SoldierFactory)

local SceneShow = {}

local AHEAD, TORSO_Y, REST = 16, 3, 0.8
local SABRE: ArmsKit.Carried = { blade = "side_briquet" }
local ROLES = { "a", "b", "c", "d" }

local on = Workspace:GetAttribute("GameMode") == "UnitTest"
local names: { string } = {}
for name in SceneList.SCENES do
	table.insert(names, name)
end
table.sort(names)

local men: { [string]: SoldierFactory.Rig } = {}
local swords: { [string]: boolean } = {} -- which of them have the sabre
local shown: string? = nil -- the attribute the men stand for
local armed: any = nil -- ... and MeleeArms
local index, clock = 1, 0
local place: Bouts.Bout? = nil

local function clear()
	for _, rig in men do
		SoldierFactory.release(rig)
	end
	table.clear(men)
	place = nil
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
	if shown == nil or (shown ~= "all" and SceneList.SCENES[shown] == nil) then
		return
	end
	local list = if shown == "all" then names else { shown }
	local slow = Workspace:GetAttribute("MeleeSlow")
	clock += dt * (if type(slow) == "number" then math.clamp(slow, 0, 2) else 1)
	local name = list[index]
	local scene = SceneList.SCENES[name]
	if clock > scene.seconds + REST then
		index, clock = index % #list + 1, 0
		name = list[index]
		scene = SceneList.SCENES[name]
	end
	if place == nil then
		local at = Workspace.CurrentCamera.CFrame
		local flat = Vector3.new(at.LookVector.X, 0, at.LookVector.Z).Unit
		local mid = at.Position + flat * AHEAD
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
			local clip, at = SoldierFactory.handClip(rig, `{if sword then "hand_" else ""}{name}_{role}`, u, now)
			SoldierFactory.playClip(rig, clip, at, now, false)
		end
	end
	Workspace:SetAttribute("MeleeAt", string.format("%s %.2f", name, math.min(clock, scene.seconds)))
end

return SceneShow
