--!strict
--[[
	SoldierRenderer (bible 8.2, 9B.4): draws every regiment from the interpolated poses.
	- One RegimentView per regiment, rigs from SoldierFactory's pool (warmed at BattleStart).
	- LOD tiers by distance from the camera: near (< 120 studs) every frame and posed, up to the near
	  budget (PC 300, phone 120); mid (120 to 350) at 10 Hz; far (> 350) at 5 Hz. Regiments off screen
	  are not updated. Far meshes / rank strips come later (8.2); far soldiers are full rigs for now.
	- One workspace:BulkMoveTo per frame for every moved root.
	SnapshotController calls update(dt) from the one RenderStepped loop (4.3).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

ReplicatedStorage:WaitForChild("Shared", 10)
local SnapshotCodec = require(ReplicatedStorage.Shared.Net.SnapshotCodec)
local RegimentView = require(script.Parent.Parent.Render.RegimentView)
local SoldierFactory = require(script.Parent.SoldierFactory)

local SoldierRenderer = {}

local NEAR, MID = 120, 350
local MID_INTERVAL, FAR_INTERVAL = 0.1, 0.2
local NEAR_BUDGET_PC, NEAR_BUDGET_PHONE = 300, 120
local STEP_HZ = 1.6

local views: { RegimentView.View } = {}
local byId: { [number]: RegimentView.View } = {}
local clock = 0
local partsList: { BasePart } = {}
local cframeList: { CFrame } = {}
local stats = { moved = 0, regiments = 0 }

local function nearBudget(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch then NEAR_BUDGET_PHONE else NEAR_BUDGET_PC
end

function SoldierRenderer.clear()
	for _, v in views do
		RegimentView.destroy(v)
	end
	table.clear(views)
	table.clear(byId)
end

-- Builds the views for a new battle's roster ({ id, side, slots }).
function SoldierRenderer.battleStarted(roster: { { id: number, side: number, slots: number } })
	SoldierRenderer.clear()
	local total = 0
	for _, r in roster do
		total += r.slots
	end
	SoldierFactory.warm(total)
	for _, r in roster do
		local v = RegimentView.new(r.id, r.side, r.slots)
		table.insert(views, v)
		byId[r.id] = v
	end
end

function SoldierRenderer.stats(): { moved: number, regiments: number }
	return stats
end

-- poses: interpolated regiment poses (x, z relative to the map origin); masks: alive per regiment.
function SoldierRenderer.update(dt: number, poses: { [number]: any }, masks: { [number]: { boolean } }, info: any)
	clock += dt
	table.clear(partsList)
	table.clear(cframeList)
	local camera = workspace.CurrentCamera
	local camPos = camera.CFrame.Position
	local nearLeft = nearBudget()
	local swingAngle = math.sin(clock * STEP_HZ * math.pi) * 0.5
	local moved = 0
	for _, v in views do
		local pose = poses[v.id]
		if pose then
			local x, z = pose.x + info.originX, pose.z + info.originZ
			local mask = masks[v.id]
			local formation = SnapshotCodec.FORMATIONS[pose.formation] or "Line"
			if mask then
				local changed = formation ~= v.formation
				for i = 1, v.slots do
					if mask[i] ~= v.mask[i] then
						changed = true
						break
					end
				end
				if changed then
					RegimentView.relayout(v, formation, mask, clock)
				end
			end
			local center = Vector3.new(x, 3, z)
			local dist = (center - camPos).Magnitude
			local _, onScreen = camera:WorldToViewportPoint(center)
			local visible = onScreen or dist < NEAR
			local interval = if dist < NEAR then 0 elseif dist < MID then MID_INTERVAL else FAR_INTERVAL
			if visible and clock >= v.nextUpdate then
				v.nextUpdate = clock + interval
				local marching = pose.speed > 0
				local swing: number? = if dist < NEAR then (if marching then swingAngle else 0) else nil
				local m
				m, nearLeft = RegimentView.update(v, x, z, pose.facing, clock, swing, nearLeft, partsList, cframeList)
				moved += m
			end
		end
	end
	if #partsList > 0 then
		workspace:BulkMoveTo(partsList, cframeList, Enum.BulkMoveMode.FireCFrameChanged)
	end
	stats.moved = moved
	stats.regiments = #views
end

function SoldierRenderer.init(_controllers: { [string]: any }) end

function SoldierRenderer.start() end

return SoldierRenderer
